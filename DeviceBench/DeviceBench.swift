import CoreML
import LibreYOLO26
import PhotosUI
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication, configurationForConnecting session: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: nil, sessionRole: session.role)
    config.delegateClass = SceneDelegate.self
    return config
  }
}
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let scene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: scene)
    window.rootViewController = DeviceBench()
    self.window = window
    window.makeKeyAndVisible()
  }
}
final class DeviceBench: UIViewController, PHPickerViewControllerDelegate, UIDocumentPickerDelegate
{
  private var image: UIImage?
  private var task = ""
  private var units = 0
  private let results = UITextView()
  private let source = UIButton(type: .system), run = UIButton(type: .system)
  private let spinner = UIActivityIndicatorView(style: .medium)
  private let stack = UIStackView()
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemGroupedBackground
    stack.axis = .vertical
    stack.spacing = 10
    view.addSubview(stack)
    stack.translatesAutoresizingMaskIntoConstraints = false
    let safe = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
      stack.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
      stack.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
      stack.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
    ])
    let suffixes = ["", "-cls", "-obj365", "-poseSplit", "-seg", "-obb"]
    picker(
      "Nano task",
      ["Detection", "Classification", "Objects365", "Pose", "Segmentation", "Oriented boxes"]
    ) { [weak self] in self?.task = suffixes[$0] }
    picker("Compute", ["All", "CPU + GPU", "CPU + ANE", "CPU"]) { [weak self] in self?.units = $0 }
    source.setTitle("Select a test image", for: .normal)
    source.showsMenuAsPrimaryAction = true
    source.menu = UIMenu(children: [
      UIAction(title: "Photo Library") { [weak self] _ in
        var config = PHPickerConfiguration()
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        self?.present(picker, animated: true)
      },
      UIAction(title: "Files") { [weak self] _ in
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image])
        picker.delegate = self
        self?.present(picker, animated: true)
      },
    ])
    run.configuration = .filled()
    run.configuration?.title = "Run 50 predictions"
    run.isEnabled = false
    run.addAction(UIAction { [weak self] _ in self?.measureImage() }, for: .touchUpInside)
    results.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
    results.backgroundColor = .secondarySystemGroupedBackground
    results.layer.cornerRadius = 12
    results.isEditable = false
    for item in [source, run, spinner, results] { stack.addArrangedSubview(item) }
  }
  private func picker(_ name: String, _ values: [String], action: @escaping (Int) -> Void) {
    let label = UILabel()
    label.text = name
    let button = UIButton(type: .system)
    button.showsMenuAsPrimaryAction = true
    button.changesSelectionAsPrimaryAction = true
    button.menu = UIMenu(
      options: .singleSelection,
      children: values.enumerated().map { i, title in
        UIAction(title: title, state: i == 0 ? .on : .off) { _ in action(i) }
      })
    let row = UIStackView(arrangedSubviews: [label, UIView(), button])
    row.heightAnchor.constraint(equalToConstant: 44).isActive = true
    stack.addArrangedSubview(row)
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
  {
    guard let url = urls.first else { return }
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    setImage((try? Data(contentsOf: url)).flatMap { UIImage(data: $0) })
  }
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider else { return }
    busy(true)
    provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
      DispatchQueue.main.async { self?.setImage(object as? UIImage) }
    }
  }
  private func setImage(_ value: UIImage?) {
    image = value
    source.setTitle(value == nil ? "Select a test image" : "Change image", for: .normal)
    if value == nil { results.text = "Couldn’t load image" }
    busy(false)
  }
  private func busy(_ running: Bool) {
    stack.isUserInteractionEnabled = !running
    run.isEnabled = !running && image != nil
    if running { spinner.startAnimating() } else { spinner.stopAnimating() }
  }
  private func measureImage() {
    guard let image else { return }
    busy(true)
    Task {
      defer { busy(false) }
      do {
        let result = try await Self.measure(task, units, image)
        results.text = result + "\n" + (results.text ?? "")
      } catch { results.text = String(describing: error) }
    }
  }
  nonisolated static func measure(_ suffix: String, _ index: Int, _ image: UIImage) async throws
    -> String
  {
    let unit: [MLComputeUnits] = [.all, .cpuAndGPU, .cpuAndNeuralEngine, .cpuOnly]
    let name = "LibreYOLO26n" + suffix
    guard let url = Bundle.main.url(forResource: name, withExtension: "mlmodelc")
    else { throw YOLO26Error.invalidModel }
    let predict: () async throws -> Void
    switch suffix {
    case "-poseSplit":
      let model = try YOLO26Pose(url: url, units: unit[index])
      predict = { _ = try await model.predict(image) }
    case "-cls":
      let model = try YOLO26Classification(url: url, units: unit[index])
      predict = { _ = try await model.predict(image) }
    case "-seg":
      let model = try YOLO26Segmentation(url: url, units: unit[index])
      predict = { _ = try await model.predict(image) }
    case "-obb":
      let model = try YOLO26OrientedDetection(url: url, units: unit[index])
      predict = { _ = try await model.predict(image) }
    default:
      let model = try YOLO26Detection(url: url, units: unit[index])
      predict = { _ = try await model.predict(image) }
    }
    var timings = [Double]()
    for i in 0..<56 {
      let start = CACurrentMediaTime()
      try await predict()
      if i >= 6 { timings.append((CACurrentMediaTime() - start) * 1000) }
    }
    timings.sort()
    return name + " " + ["all", "gpu", "ane", "cpu"][index]
      + String(format: " median %.2f ms p95 %.2f ms", (timings[24] + timings[25]) / 2, timings[47])
  }
}
