import CoreML
import LibreYOLO26
import PhotosUI
import SwiftUI

@main
struct DeviceBench: App {
  @State private var photo: PhotosPickerItem?
  @State private var results = ""
  @State private var running = false
  @State private var units = 0
  @State private var task = ""
  let suffixes = ["", "-cls", "-obj365", "-poseSplit", "-seg", "-obb"]
  var body: some Scene {
    WindowGroup {
      Form {
        Picker("Nano task", selection: $task) {
          ForEach(suffixes, id: \.self) { Text($0.isEmpty ? "Detection" : String($0.dropFirst())) }
        }
        Picker("Compute", selection: $units) {
          Text("All").tag(0)
          Text("CPU + GPU").tag(1)
          Text("CPU + ANE").tag(2)
          Text("CPU").tag(3)
        }
        PhotosPicker(
          photo == nil ? "Select a test image" : "Change image", selection: $photo,
          matching: .images)
        Button("Run 50 predictions") {
          guard let photo else { return }
          running = true
          Task { [task, units] in
            do {
              guard let data = try await photo.loadTransferable(type: Data.self),
                let image = UIImage(data: data)
              else { throw YOLO26Error.invalidImage }
              let result = try await DeviceBench.measure(task, units, image)
              results = result + "\n" + results
            } catch { results = String(describing: error) }
            running = false
          }
        }.disabled(running || photo == nil)
        if running { ProgressView() }
        Text(results).textSelection(.enabled).monospaced()
      }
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
