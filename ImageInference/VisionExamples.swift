import AVFoundation
import LibreYOLO26
import SwiftUI
import UniformTypeIdentifiers

@main
struct VisionExamples: App {
  var body: some Scene {
    WindowGroup { DetectorView() }
  }
}

struct Preview {
  let image: CGImage
  let results: [Detection]
}

struct DetectorView: View {
  @State private var detector: YOLO26Detection?
  @State private var preview: Preview?
  @State private var message = "Loading nano detector…"
  @State private var isChoosing = false
  @State private var useMetal = false
  @State private var movie = false
  @State private var work: Task<Void, Never>?
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("LibreYOLO26").font(.largeTitle.bold())
      Text(message).font(.callout).foregroundStyle(.secondary)
      ZStack {
        Color.black
        if let preview {
          let image = preview.image
          Image(decorative: image, scale: 1)
            .resizable().aspectRatio(contentMode: .fit)
            .overlay {
              Canvas { context, size in
                let scale = min(
                  size.width / CGFloat(image.width), size.height / CGFloat(image.height))
                let origin = CGPoint(
                  x: (size.width - CGFloat(image.width) * scale) / 2,
                  y: (size.height - CGFloat(image.height) * scale) / 2)
                for object in preview.results {
                  let rect = object.boundingBox.rect.applying(
                    CGAffineTransform(
                      a: scale, b: 0, c: 0, d: scale, tx: origin.x, ty: origin.y))
                  context.stroke(Path(rect), with: .color(.mint), lineWidth: 2)
                  context.draw(
                    Text(object.label).font(.caption.bold()).foregroundColor(.white),
                    at: rect.origin, anchor: .topLeading)
                }
              }
            }
        } else {
          Image(systemName: "viewfinder").font(.largeTitle).foregroundStyle(.mint)
        }
      }.clipShape(RoundedRectangle(cornerRadius: 14))
      if busy {
        Button("Stop") { stop() }
      } else {
        HStack {
          Button("Image") { choose(video: false, metal: false) }
          Button("Metal") { choose(video: false, metal: true) }
          Button("Video") { choose(video: true, metal: false) }
          Button("Camera") { capture() }
        }.disabled(detector == nil).buttonStyle(.bordered)
      }
    }
    .padding()
    .task {
      do {
        guard let url = Bundle.main.url(forResource: "LibreYOLO26n", withExtension: "mlmodelc")
        else { throw CocoaError(.fileNoSuchFile) }
        detector = try await Task.detached { try YOLO26Detection(url: url) }.value
        message = "Choose a photo, process a Metal texture or detect objects in video."
      } catch { message = error.localizedDescription }
    }
    .onDisappear { stop() }
    .fileImporter(isPresented: $isChoosing, allowedContentTypes: movie ? [.movie] : [.image]) {
      result in
      do { process(try result.get()) } catch { message = error.localizedDescription }
    }
  }

  private func choose(video: Bool, metal: Bool) {
    movie = video
    useMetal = metal
    isChoosing = true
  }

  private func display(_ next: Preview) {
    preview = next
    message = "\(next.results.count) detections"
  }

  private func stop() {
    work?.cancel()
  }

  private func capture() {
    guard !busy, let detector else { return }
    busy = true
    message = "Starting camera…"
    work = Task { @MainActor in
      let session = Camera(detector: detector)
      do {
        for try await frame in try await session.frames() {
          try Task.checkCancellation()
          display(frame)
        }
        message = "Stopped"
      } catch is CancellationError {
        message = "Stopped"
      } catch {
        message = error.localizedDescription
      }
      // The next action may use this same detector synchronously.
      await session.stop()
      busy = false
    }
  }

  private func process(_ url: URL) {
    guard !busy, let detector else { return }
    busy = true
    message = "Processing…"
    work = Task { @MainActor in
      defer { busy = false }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      do {
        if movie {
          try await processMovie(url, using: detector) { frame in display(frame) }
        } else {
          display(try await processImage(url, using: detector, metal: useMetal))
        }
      } catch is CancellationError { message = "Stopped" } catch {
        message = error.localizedDescription
      }
    }
  }
}

func processImage(_ url: URL, using model: YOLO26Detection, metal: Bool) async throws -> Preview {
  guard let source = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
    let image = CIContext().createCGImage(source, from: source.extent)
  else {
    throw YOLO26Error.invalidImage
  }
  let results =
    metal ? try await detectTexture(image, using: model) : try await model.predict(image)
  return Preview(image: image, results: results)
}
