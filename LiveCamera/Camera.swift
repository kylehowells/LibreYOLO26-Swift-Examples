import AVFoundation
import CoreImage
import LibreYOLO26

// Session setup, delegate callbacks, continuation access and teardown all run on queue.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
  typealias Frames = AsyncThrowingStream<Preview, Error>
  private let queue = DispatchQueue(label: "example.camera")
  private let session = AVCaptureSession()
  private let model: YOLO26Detection
  private let context = CIContext()
  private var continuation: Frames.Continuation?

  init(detector: YOLO26Detection) { model = detector }

  func frames() async throws -> Frames {
    guard await AVCaptureDevice.requestAccess(for: .video) else {
      throw CocoaError(.fileReadNoPermission)
    }
    try Task.checkCancellation()
    return Frames(bufferingPolicy: .bufferingNewest(1)) { stream in
      queue.async { [self] in
        do {
          guard let device = AVCaptureDevice.default(for: .video) else {
            throw YOLO26Error.invalidImage
          }
          let input = try AVCaptureDeviceInput(device: device)
          let output = AVCaptureVideoDataOutput()
          output.alwaysDiscardsLateVideoFrames = true
          output.setSampleBufferDelegate(self, queue: queue)
          guard session.canAddInput(input) else { throw YOLO26Error.invalidImage }
          session.addInput(input)
          guard session.canAddOutput(output) else { throw YOLO26Error.invalidImage }
          session.addOutput(output)
          #if os(iOS)
            if let connection = output.connection(with: .video),
              connection.isVideoRotationAngleSupported(90)
            {
              connection.videoRotationAngle = 90
            }
          #endif
          continuation = stream
          session.startRunning()
          if !session.isRunning { stream.finish(throwing: AVError(.sessionNotRunning)) }
        } catch { stream.finish(throwing: error) }
      }
    }
  }

  /// Drain any synchronous prediction before the caller reuses the detector.
  func stop() async {
    await withCheckedContinuation { done in
      queue.async { [self] in
        continuation?.finish()
        continuation = nil
        for case let output as AVCaptureVideoDataOutput in session.outputs {
          output.setSampleBufferDelegate(nil, queue: nil)
        }
        if session.isRunning { session.stopRunning() }
        done.resume()
      }
    }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let continuation, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    do {
      let detections = try model.predict(buffer)
      let image = CIImage(cvPixelBuffer: buffer)
      if let cg = context.createCGImage(image, from: image.extent) {
        continuation.yield(Preview(image: cg, results: detections))
      }
    } catch { continuation.finish(throwing: error) }
  }
}
