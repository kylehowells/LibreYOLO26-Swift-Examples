import CoreImage
import LibreYOLO26
import Metal

/// The demo simulates an upstream Metal effect with a user-selected photo.
/// A real effect can pass its finished, top-left texture directly to predict.
struct MetalInput {
  private let device: MTLDevice
  private let context: CIContext

  init?() {
    guard let device = MTLCreateSystemDefaultDevice() else { return nil }
    self.device = device
    // Match the library's CIImage preprocessing, including wide-gamut photos.
    context = CIContext(
      mtlDevice: device,
      options: [
        .workingColorSpace: NSNull(), .cacheIntermediates: false,
      ])
  }

  func texture(from source: CIImage) throws -> MTLTexture {
    let extent = source.extent.integral
    guard !extent.isEmpty, extent.width <= 16384, extent.height <= 16384 else {
      throw YOLO26Error.unsupportedTexture
    }
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .bgra8Unorm, width: Int(extent.width), height: Int(extent.height),
      mipmapped: false)
    descriptor.storageMode = .private
    descriptor.usage = [.shaderRead, .shaderWrite, .renderTarget]
    guard let texture = device.makeTexture(descriptor: descriptor) else {
      throw YOLO26Error.unsupportedTexture
    }

    // Match the top-left texture convention used by model.predict.
    let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: nil)
    destination.isFlipped = true
    destination.colorSpace = nil
    let task = try context.startTask(toRender: source, from: extent, to: destination, at: .zero)
    try task.waitUntilCompleted()
    return texture
  }
}
