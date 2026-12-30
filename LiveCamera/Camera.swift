import AVFoundation
import CoreImage
import LibreYOLO26

// Session setup, delegate callbacks, continuation access and teardown all run on queue.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
  typealias Frames = AsyncThrowingStream<CIImage, Error>
  private let queue = DispatchQueue(label: "example.camera")
  private let session = AVCaptureSession()
  private var continuation: Frames.Continuation?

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
          if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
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

  /// Drain pending frame callbacks before restarting capture.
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
    continuation.yield(CIImage(cvPixelBuffer: buffer))
  }
}
