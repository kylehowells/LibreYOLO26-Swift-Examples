#if os(iOS)
  import UIKit
  import PhotosUI
  import UniformTypeIdentifiers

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
      window.rootViewController = VisionController()
      self.window = window
      window.makeKeyAndVisible()
    }
    func sceneDidDisconnect(_ scene: UIScene) {
      (window?.rootViewController as? VisionController)?.session.stop()
    }
  }

  final class VisionController: UIViewController, UIDocumentPickerDelegate,
    PHPickerViewControllerDelegate
  {
    let session = DemoSession()
    private let canvas = PreviewCanvas()
    private let counter = UILabel(), status = UILabel(), latency = UILabel(), dot = UILabel()
    private var configuredChoice: Choice?
    private let task = UIButton(type: .system), sizes = UISegmentedControl()
    private let sources = UIStackView(), stop = UIButton(type: .system)
    private let accent = UIColor(red: 0.31, green: 0.95, blue: 0.76, alpha: 1)
    private enum Input: String {
      case photo = "Photo"
      case metal = "Metal"
      case video = "Video"
      case camera = "Camera"
    }
    private var input = Input.photo

    override func viewDidLoad() {
      super.viewDidLoad()
      overrideUserInterfaceStyle = .dark
      view.backgroundColor = UIColor(red: 0.036, green: 0.055, blue: 0.079, alpha: 1)
      view.tintColor = accent
      let stack = UIStackView()
      stack.axis = .vertical
      stack.spacing = 14
      view.addSubview(stack)
      stack.translatesAutoresizingMaskIntoConstraints = false
      let guide = view.safeAreaLayoutGuide
      NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
        stack.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
        stack.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
        stack.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12),
      ])
      func row(_ items: [UIView], height: CGFloat) -> UIStackView {
        let row = UIStackView(arrangedSubviews: items)
        row.alignment = .center
        row.spacing = 10
        let constraint = row.heightAnchor.constraint(equalToConstant: height)
        constraint.priority = UILayoutPriority(999)
        constraint.isActive = true
        stack.addArrangedSubview(row)
        return row
      }
      let title = UILabel()
      title.text = "LibreYOLO26"
      title.font = .boldSystemFont(ofSize: 22)
      counter.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
      counter.textColor = .secondaryLabel
      _ = row(
        [UIImageView(image: UIImage(systemName: "viewfinder")), title, UIView(), counter],
        height: 28)
      func arrow(_ delta: Int) -> UIButton {
        let b = UIButton(
          type: .system,
          primaryAction: UIAction(
            image: UIImage(systemName: delta < 0 ? "chevron.left" : "chevron.right")
          ) { [weak self] _ in self?.session.step(delta) })
        b.accessibilityLabel = delta < 0 ? "Previous model" : "Next model"
        b.tintColor = .white
        b.widthAnchor.constraint(equalToConstant: 44).isActive = true
        b.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return b
      }
      task.showsMenuAsPrimaryAction = true
      task.heightAnchor.constraint(equalToConstant: 44).isActive = true
      let bar = row([arrow(-1), task, arrow(1)], height: 44)
      bar.backgroundColor = .white.withAlphaComponent(0.08)
      bar.layer.cornerRadius = 14
      sizes.addAction(
        UIAction { [weak self] _ in
          guard let self, session.sizes.indices.contains(sizes.selectedSegmentIndex) else { return }
          session.select(session.sizes[sizes.selectedSegmentIndex])
        }, for: .valueChanged)
      stack.addArrangedSubview(sizes)
      canvas.clipsToBounds = true
      canvas.layer.cornerRadius = 18
      canvas.contentMode = .redraw
      stack.addArrangedSubview(canvas)
      dot.text = "●"
      dot.font = .systemFont(ofSize: 10)
      status.font = .systemFont(ofSize: 15, weight: .medium)
      latency.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
      latency.textColor = accent
      _ = row([dot, status, UIView(), latency], height: 20)
      sources.spacing = 8
      sources.distribution = .fillEqually
      for (kind, icon) in [
        (Input.photo, "photo"), (.metal, "cube"), (.video, "film"), (.camera, "camera.fill"),
      ] {
        var style = UIButton.Configuration.filled()
        style.title = kind.rawValue
        style.image = UIImage(systemName: icon)
        style.imagePlacement = .top
        style.imagePadding = 5
        style.contentInsets = .zero
        style.titleTextAttributesTransformer = .init { a in
          var a = a
          a.font = .boldSystemFont(ofSize: 12)
          return a
        }
        style.baseBackgroundColor = kind == .camera ? accent : .white.withAlphaComponent(0.1)
        style.baseForegroundColor = kind == .camera ? .black : .white
        style.cornerStyle = .large
        let button = UIButton(configuration: style)
        if kind == .camera {
          button.addAction(
            UIAction { [weak self] _ in self?.session.start(nil) }, for: .touchUpInside)
        } else {
          button.menu = UIMenu(children: [
            UIAction(title: "Photo Library", image: UIImage(systemName: "photo.on.rectangle")) {
              [weak self] _ in self?.pick(kind, library: true)
            },
            UIAction(title: "Files", image: UIImage(systemName: "folder")) { [weak self] _ in
              self?.pick(kind, library: false)
            },
          ])
          button.showsMenuAsPrimaryAction = true
        }
        sources.addArrangedSubview(button)
      }
      stack.addArrangedSubview(sources)
      stop.configuration = .tinted()
      stop.configuration?.title = " Stop"
      stop.configuration?.image = UIImage(systemName: "stop.fill")
      stop.accessibilityLabel = "Stop"
      stop.tintColor = .systemRed
      stop.addAction(UIAction { [weak self] _ in self?.session.stop() }, for: .touchUpInside)
      stack.addArrangedSubview(stop)
      for item in [sources, stop] {
        let h = item.heightAnchor.constraint(equalToConstant: 62)
        h.priority = .defaultHigh
        h.isActive = true
      }
      func compact(_ small: Bool) {
        stack.spacing = small ? 4 : 14
        stack.arrangedSubviews.first?.isHidden = small
      }
      compact(traitCollection.verticalSizeClass == .compact)
      registerForTraitChanges([UITraitVerticalSizeClass.self]) {
        (controller: VisionController, _: UITraitCollection) in
        compact(controller.traitCollection.verticalSizeClass == .compact)
      }
      session.controlsChanged = { [weak self] in self?.controls() }
      session.frameChanged = { [weak self] in self?.display() }
      session.failure = { [weak self] in self?.error($0) }
      controls()
      display()
    }
    private func controls() {
      let current = session.selected
      counter.text = "\(session.choices.isEmpty ? 0 : session.index+1) / \(session.choices.count)"
      if configuredChoice != current {
        var config = UIButton.Configuration.plain()
        config.title = current.title
        config.image = UIImage(
          systemName: "chevron.down",
          withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
        config.imagePlacement = .trailing
        config.imagePadding = 8
        config.baseForegroundColor = .white
        task.configuration = config
        task.accessibilityLabel = current.title
        configuredChoice = current
        task.menu = UIMenu(
          children: session.tasks.map { choice in
            UIAction(title: choice.title, state: choice == current ? .on : .off) { [weak self] _ in
              self?.session.select(choice)
            }
          })
        sizes.removeAllSegments()
        for (index, choice) in session.sizes.enumerated() {
          sizes.insertSegment(
            withTitle: choice.size.rawValue.uppercased(), at: index, animated: false)
          if choice == current { sizes.selectedSegmentIndex = index }
        }
      }
      sources.isHidden = session.streaming
      sources.isUserInteractionEnabled = !session.choices.isEmpty
      stop.isHidden = !session.streaming
    }
    private func display() {
      let frame = session.preview
      canvas.preview = frame?.choice == session.selected ? frame : nil
      canvas.placeholder =
        session.choices.isEmpty
        ? "Add models to the Models folder"
        : session.streaming ? session.status : "Choose a photo, video or camera"
      canvas.setNeedsDisplay()
      dot.textColor = session.streaming ? accent : .secondaryLabel
      status.text = session.status
      latency.text = canvas.preview.map { String(format: "%.1f ms", $0.latency) }
    }
    private func pick(_ kind: Input, library: Bool) {
      input = kind
      if library {
        var config = PHPickerConfiguration()
        config.filter = kind == .video ? .videos : .images
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
      } else {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [
          kind == .video ? .movie : .image
        ])
        picker.delegate = self
        present(picker, animated: true)
      }
    }
    func documentPicker(
      _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
    ) {
      if let url = urls.first { session.start(url, movie: input == .video, metal: input == .metal) }
    }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
      picker.dismiss(animated: true)
      guard let provider = results.first?.itemProvider else { return }
      let kind = input
      sources.isUserInteractionEnabled = false
      status.text = "Loading from Photos…"
      session.importAsset(provider, movie: kind == .video, metal: kind == .metal) { [weak self] in
        self?.sources.isUserInteractionEnabled = true
      }
    }
    private func error(_ message: String) {
      let alert = UIAlertController(
        title: "Couldn’t process input", message: message, preferredStyle: .alert)
      alert.addAction(UIAlertAction(title: "OK", style: .default))
      present(alert, animated: true)
    }
  }
#endif
