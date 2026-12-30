# LibreYOLO26 Swift examples

Try the [Swift package](https://github.com/kylehowells/LibreYOLO26-Swift) on photos, camera frames, video files and Metal textures. The demo uses UIKit on iOS 17+ and AppKit on macOS 14+. Xcode bundles the models you put in `Models/` so inference runs offline.

[Run the demo](#run-the-demo) · [Benchmark an iOS device](#devicebench) · [Compare all 30 models](Benchmarks/Results/Comparison.md)

## Run the demo

1. Clone this repository and create a `Models` folder at its root.
2. Download the complete [nano detector](https://huggingface.co/iky1e/LibreYOLO26n/tree/main) into `Models/LibreYOLO26n.mlpackage`. Keep the package directory intact.
3. Open `VisionExamples.xcodeproj`. Xcode resolves the Swift package automatically. Choose **VisionExamples_macOS** or **VisionExamples_iOS** and press Run. Select a signing team for a device.

For additional tasks and sizes, put the corresponding packages from the [model collection](https://huggingface.co/collections/iky1e/libreyolo26-6b351f58cccaaff2a3aeb7e7) in the same folder and rebuild. Pose requires both the pose and keypoint packages for the selected size.

Use the arrows to cycle through installed models, or pick a task and size directly while the camera or video is running. **Photo**, **Metal** and **Video** each offer **Photo Library** and **Files**.

With the Hugging Face CLI you can do the setup in Terminal.

```bash
git clone https://github.com/kylehowells/LibreYOLO26-Swift-Examples.git
cd LibreYOLO26-Swift-Examples
hf download iky1e/LibreYOLO26n --include "*.mlpackage/*" --local-dir Models
open VisionExamples.xcodeproj
```

| Action | What to try |
|---|---|
| [Photo](ImageInference/) | Open a photo. The app applies its orientation and draws the selected model’s results in the preview. |
| [Metal](MetalIntegration/) | Choose a photo to pass a readable top-left Metal texture to the selected model. |
| [Video](VideoProcessing/) | Open a movie. The app applies its track transform and processes frames in order at inference speed, without audio. |
| [Camera](LiveCamera/) | Grant access and hold an iPhone in portrait. A serial queue drops late frames. Stop waits for in-flight prediction before enabling the next action. |

See the [six task examples](https://github.com/kylehowells/LibreYOLO26-Swift#six-tasks) for using the different result types. If you only want to run the demo, you can stop here.

## DeviceBench

To measure all six tasks on iOS, add the other [nano models](https://huggingface.co/collections/iky1e/libreyolo26-6b351f58cccaaff2a3aeb7e7) to the same `Models/` folder. Pose needs both the primary and keypoint packages. Run these commands from the repository root to download all seven packages.

```bash
for suffix in '' -obj365 -seg -pose -obb -cls; do
  hf download "iky1e/LibreYOLO26n$suffix" --include "*.mlpackage/*" --local-dir Models
done
open DeviceBench/DeviceBench.xcodeproj
```

Choose a signing team and device. Pick a photo, task and compute configuration, then tap **Run 50 predictions**. The app measures async inference after six warmups. Use the same photo for comparisons.

## Benchmarks

[Conversion and benchmarking tools](https://github.com/kylehowells/LibreYOLO26-Swift-Tools) include the Python reference, Core ML converter and report generator.

[Swift and Python measurements](Benchmarks/Results/Comparison.md) · [Full CSV](Benchmarks/Results/Comparison.csv)

The report covers all 30 models on Apple silicon, including warm latency, startup, memory, 1080p frame processing and labeled validation subsets. The Mac benchmark uses synchronous predictions. DeviceBench measures the async API on your device.

## License and attribution

Copyright © 2026 Kyle Howells. Original code is available under your choice of [Apache 2.0](LICENSE-APACHE) or [MIT](LICENSE-MIT). See [LICENSE](LICENSE). The models come from the Apache 2.0 [LibreYOLO26](https://github.com/LibreYOLO/libreyolo26) project by Xuban Ceccon. The upstream Python code and model weights retain their license. See [NOTICE](NOTICE) for acknowledgements.
