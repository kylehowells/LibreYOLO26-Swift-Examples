import AVFoundation
import CoreImage
import LibreYOLO26
import Metal
import QuartzCore
import UniformTypeIdentifiers

struct Choice: Hashable {
  let task: ModelTask
  let size: ModelSize
  var title: String {
    switch task {
    case .detection: return "Detection"
    case .objects365: return "Objects365"
    case .pose: return "Pose"
    case .segmentation: return "Segmentation"
    case .classification: return "Classification"
    case .orientedDetection: return "Oriented boxes"
    }
  }
  var name: String {
    let stem = "LibreYOLO26" + size.rawValue
    return stem + (task == .detection ? "" : task == .pose ? "-poseSplit" : "-" + task.rawValue)
  }
  static func installed(in bundle: Bundle = .main) -> [Choice] {
    ModelSize.allCases.flatMap { size in
      ModelTask.allCases.map { Choice(task: $0, size: size) }.filter {
        bundle.url(forResource: $0.name, withExtension: "mlmodelc") != nil
          && ($0.task != .pose
            || bundle.url(
              forResource: "LibreYOLO26" + size.rawValue + "-keypoints", withExtension: "mlmodelc")
              != nil)
      }
    }
  }
}

enum Overlay {
  case boxes([Detection])
  case masks([(Segmentation, CGImage?)])
  case poses([Pose])
  case oriented([OrientedDetection])
  case ranking([Classification])

  var summary: String {
    switch self {
    case .boxes(let values): return "\(values.count) objects"
    case .masks(let values): return "\(values.count) masks"
    case .poses(let values): return "\(values.count) poses"
    case .oriented(let values): return "\(values.count) boxes"
    case .ranking: return "Top 5"
    }
  }
}

struct Preview {
  let image: CGImage
  let overlay: Overlay
  let latency: Double
  let choice: Choice
}

// One serial owner for synchronous predictions. Release the old graphs before
// loading the next size, even during rapid changes on a live stream.
actor Pipeline {
  let context = CIContext(options: [.cacheIntermediates: false])
  private lazy var metalInput = MetalInput()
  // Keep only the selected Metal still while the user switches tasks or sizes.
  private var metalStill: (source: CIImage, texture: MTLTexture, preview: CGImage)?
  private var active: Choice?
  private var predict: ((CIImage, MTLTexture?) throws -> Overlay)?

  private func load(_ choice: Choice, bundle: Bundle) throws -> (CIImage, MTLTexture?) throws ->
    Overlay
  {
    guard let url = bundle.url(forResource: choice.name, withExtension: "mlmodelc") else {
      throw CocoaError(.fileNoSuchFile)
    }
    switch choice.task {
    case .detection, .objects365:
      let model = try YOLO26Detection(url: url)
      return { image, texture in
        .boxes(try texture.map { try model.predict($0) } ?? model.predict(image))
      }
    case .segmentation:
      let model = try YOLO26Segmentation(url: url)
      return { image, texture in
        let objects =
          try texture.map { try model.predict($0, limit: 40) } ?? model.predict(image, limit: 40)
        return .masks(objects.map { ($0, try? $0.mask.makeCGImage()) })
      }
    case .pose:
      let model = try YOLO26Pose(url: url)
      return { image, texture in
        .poses(try texture.map { try model.predict($0) } ?? model.predict(image))
      }
    case .orientedDetection:
      let model = try YOLO26OrientedDetection(url: url)
      return { image, texture in
        .oriented(try texture.map { try model.predict($0) } ?? model.predict(image))
      }
    case .classification:
      let model = try YOLO26Classification(url: url)
      return { image, texture in
        .ranking(try texture.map { try model.predict($0) } ?? model.predict(image))
      }
    }
  }

  func run(_ source: CIImage, choice: Choice, metal: Bool = false, bundle: Bundle = .main) throws
    -> Preview
  {
    try Task.checkCancellation()
    if active != choice {
      active = nil
      predict = nil
      predict = try load(choice, bundle: bundle)
      active = choice
    }
    try Task.checkCancellation()
    return try autoreleasepool {
      guard let predict else { throw YOLO26Error.invalidModel }
      let image: CGImage
      let texture: MTLTexture?
      if metal, let cached = metalStill, cached.source === source {
        image = cached.preview
        texture = cached.texture
      } else {
        metalStill = nil
        guard let preview = context.createCGImage(source, from: source.extent) else {
          throw YOLO26Error.invalidImage
        }
        image = preview
        if metal {
          guard let metalInput else { throw YOLO26Error.unsupportedTexture }
          let input = try metalInput.texture(from: source)
          metalStill = (source, input, preview)
          texture = input
        } else {
          texture = nil
        }
      }
      let start = CACurrentMediaTime()
      let results = try predict(source, texture)
      return Preview(
        image: image, overlay: results, latency: (CACurrentMediaTime() - start) * 1000,
        choice: choice)
    }
  }
}

@MainActor
final class DemoSession {
  let choices = Choice.installed()
  private(set) var selected: Choice
  private(set) var streaming = false
  private(set) var preview: Preview?
  private(set) var status = "Choose a source" { didSet { frameChanged?() } }
  var controlsChanged: (() -> Void)?
  var frameChanged: (() -> Void)?
  var failure: ((String) -> Void)?
  private let pipeline = Pipeline()
  private var still: CIImage?
  private var metal = false
  private var work: Task<Void, Never>?
  var index: Int { choices.firstIndex(of: selected) ?? 0 }
  var tasks: [Choice] { choices.filter { $0.size == selected.size } }
  var sizes: [Choice] { choices.filter { $0.task == selected.task } }
  init() {
    selected = choices.first ?? Choice(task: .detection, size: .nano)
  }
  func stop() { work?.cancel() }
  func step(_ delta: Int) {
    guard !choices.isEmpty else { return }
    select(choices[(index + delta + choices.count) % choices.count])
  }
  func select(_ choice: Choice) {
    guard choice != selected else { return }
    selected = choice
    controlsChanged?()
    if streaming {
      status = "Switching model…"
    } else if let still {
      render(still)
    } else {
      preview = nil
      status = "Choose a source"
    }
  }
  private func show(_ image: CIImage, texture: Bool = false) async throws {
    let prediction = try await pipeline.run(image, choice: selected, metal: texture)
    try Task.checkCancellation()
    guard prediction.choice == selected else { return }
    preview = prediction
    status = prediction.overlay.summary
  }
  private func render(_ image: CIImage) {
    work?.cancel()
    status = "Processing…"
    work = Task {
      do { try await show(image, texture: metal) } catch is CancellationError {} catch {
        failure?(error.localizedDescription)
        status = "Failed"
      }
    }
  }
  func start(_ url: URL?, movie: Bool = false, metal: Bool = false, temporary: Bool = false) {
    if let url, !movie {
      defer { if temporary { try? FileManager.default.removeItem(at: url) } }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      guard let data = try? Data(contentsOf: url),
        let image = CIImage(data: data, options: [.applyOrientationProperty: true])
      else {
        failure?(YOLO26Error.invalidImage.localizedDescription)
        return
      }
      self.metal = metal
      still = image
      preview = nil
      render(image)
      return
    }
    work?.cancel()
    still = nil
    preview = nil
    streaming = true
    controlsChanged?()
    status = url == nil ? "Starting camera…" : "Opening video…"
    work = Task {
      let camera = url == nil ? Camera() : nil
      do {
        if let camera {
          for try await frame in try await camera.frames() { try await show(frame) }
        } else if let url {
          defer { if temporary { try? FileManager.default.removeItem(at: url) } }
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          try await processMovie(url) { frame in try await show(frame) }
        }
      } catch is CancellationError {} catch { failure?(error.localizedDescription) }
      await camera?.stop()
      streaming = false
      controlsChanged?()
      status = "Stopped"
    }
  }
  func importAsset(
    _ provider: NSItemProvider, movie: Bool, metal: Bool, completion: @escaping () -> Void
  ) {
    let type: UTType = movie ? .movie : .image
    provider.loadFileRepresentation(forTypeIdentifier: type.identifier) {
      [weak self] url, problem in
      // The provider removes its file when this callback returns.
      let copy = Result<URL, Error> {
        guard let url else { throw problem ?? CocoaError(.fileReadUnknown) }
        let local = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
          .appendingPathExtension(url.pathExtension)
        try FileManager.default.copyItem(at: url, to: local)
        return local
      }
      DispatchQueue.main.async {
        guard let self else {
          if let url = try? copy.get() { try? FileManager.default.removeItem(at: url) }
          return
        }
        completion()
        self.frameChanged?()
        do { self.start(try copy.get(), movie: movie, metal: metal, temporary: true) } catch {
          self.failure?(error.localizedDescription)
        }
      }
    }
  }
}
