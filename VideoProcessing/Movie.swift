import AVFoundation
import CoreImage
import LibreYOLO26

// Read each frame in order, at inference speed. Awaiting the display callback
// keeps memory bounded even when the UI is slower than the model.
func processMovie(
  _ url: URL, using model: YOLO26Detection,
  display: @MainActor (Preview) -> Void
) async throws {
  let asset = AVURLAsset(url: url)
  guard let track = try await asset.loadTracks(withMediaType: .video).first else {
    throw YOLO26Error.invalidImage
  }
  let transform = try await track.load(.preferredTransform)
  let reader = try AVAssetReader(asset: asset)
  let output = AVAssetReaderTrackOutput(
    track: track,
    outputSettings: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ])
  guard reader.canAdd(output) else { throw YOLO26Error.invalidImage }
  reader.add(output)
  guard reader.startReading() else { throw reader.error ?? YOLO26Error.invalidImage }
  defer { reader.cancelReading() }
  let context = CIContext()
  while let sample = output.copyNextSampleBuffer() {
    try Task.checkCancellation()
    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
    let source = CIImage(cvPixelBuffer: buffer)
    // Translate the track's top-left coordinates into Core Image's y-up system.
    let flip = CGAffineTransform(scaleX: 1, y: -1)
    let frame = source.transformed(by: flip.concatenating(transform).concatenating(flip))
    let detections = try await model.predict(frame)
    guard let cg = context.createCGImage(frame, from: frame.extent) else { continue }
    await display(Preview(image: cg, results: detections))
  }
  if let error = reader.error { throw error }
}
