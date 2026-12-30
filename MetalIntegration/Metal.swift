import LibreYOLO26
import MetalKit

func detectTexture(_ image: CGImage, using model: YOLO26Detection) async throws -> [Detection] {
  guard let device = MTLCreateSystemDefaultDevice() else { throw YOLO26Error.unsupportedTexture }
  let loader = MTKTextureLoader(device: device)
  let texture = try await loader.newTexture(
    cgImage: image,
    options: [.origin: MTKTextureLoader.Origin.topLeft, .SRGB: false])
  return try await model.predict(texture)
}
