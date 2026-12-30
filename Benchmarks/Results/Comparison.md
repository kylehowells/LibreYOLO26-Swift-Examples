# LibreYOLO26 on Apple M4 · Swift and Python

Across 30 models, the median ratio of Python latency to Swift latency was **4.03×**. The Swift benchmarks use the synchronous prediction API. The Core ML packages total 1307.6 MB including five landmark decoders. [Download the measurements](Comparison.csv) for secondary scores, output matching, timings and process memory.

## End-to-end comparison

Lower latency is better. Speedup is median Python time divided by median Swift time. All timings exclude file decode and model loading. Scores are AP50–95 in points (box, mask, OKS keypoint or rotated box as applicable), except ImageNet top-1 accuracy in percent. Δ is Swift minus Python using unrounded values. Compare sizes within each task only.

| Task | Size | MB | PyTorch ms | Core ML ms | Speedup | 1080p FPS | Python score | Swift score | Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Detection | n | 7.0 | 14.64 | 2.62 | 5.60× | 283.1 | 48.37 | 48.61 | +0.247 |
| Detection | s | 18.7 | 23.59 | 6.30 | 3.74× | 137.8 | 59.29 | 59.91 | +0.616 |
| Detection | m | 25.0 | 28.02 | 7.22 | 3.88× | 129.9 | 57.17 | 57.53 | +0.367 |
| Detection | l | 63.1 | 52.58 | 15.15 | 3.47× | 69.2 | 60.66 | 60.83 | +0.176 |
| Detection | xl | 110.8 | 90.45 | 21.31 | 4.24× | 46.3 | 61.74 | 61.80 | +0.063 |
| Objects365 | n | 7.2 | 20.71 | 3.87 | 5.35× | 208.8 | 23.70 | 23.57 | -0.129 |
| Objects365 | s | 18.9 | 24.78 | 7.91 | 3.13× | 116.5 | 31.57 | 31.66 | +0.095 |
| Objects365 | m | 25.4 | 29.37 | 8.92 | 3.29× | 103.4 | 36.12 | 35.88 | -0.239 |
| Objects365 | l | 63.7 | 54.34 | 14.80 | 3.67× | 64.6 | 38.53 | 37.83 | -0.696 |
| Objects365 | xl | 111.5 | 92.20 | 22.94 | 4.02× | 42.7 | 42.34 | 42.79 | +0.444 |
| Segmentation | n | 7.5 | 21.33 | 3.33 | 6.41× | 199.5 | 43.22 | 43.33 | +0.102 |
| Segmentation | s | 19.8 | 33.58 | 8.20 | 4.10× | 98.6 | 49.81 | 49.78 | -0.032 |
| Segmentation | m | 27.2 | 41.49 | 9.57 | 4.34× | 89.6 | 51.15 | 51.17 | +0.025 |
| Segmentation | l | 66.7 | 68.17 | 16.88 | 4.04× | 54.8 | 52.14 | 51.92 | -0.217 |
| Segmentation | xl | 115.4 | 109.33 | 25.20 | 4.34× | 38.1 | 53.74 | 53.70 | -0.038 |
| Pose | n | 9.0 | 22.08 | 4.40 | 5.02× | 269.7 | 54.91 | 54.90 | -0.014 |
| Pose | s | 23.8 | 32.88 | 8.24 | 3.99× | 127.3 | 64.63 | 65.02 | +0.387 |
| Pose | m | 33.7 | 39.55 | 9.41 | 4.20× | 111.1 | 69.18 | 68.84 | -0.339 |
| Pose | l | 72.9 | 63.96 | 16.12 | 3.97× | 65.1 | 73.10 | 72.97 | -0.130 |
| Pose | xl | 120.5 | 100.04 | 23.11 | 4.33× | 44.3 | 73.89 | 74.17 | +0.277 |
| Oriented boxes | n | 7.4 | 26.12 | 9.32 | 2.80× | 102.7 | 33.42 | 33.33 | -0.095 |
| Oriented boxes | s | 19.4 | 60.09 | 22.07 | 2.72× | 44.5 | 36.83 | 36.92 | +0.084 |
| Oriented boxes | m | 25.9 | 69.76 | 24.84 | 2.81× | 39.9 | 34.63 | 34.41 | -0.219 |
| Oriented boxes | l | 64.7 | 130.73 | 38.67 | 3.38× | 26.0 | 38.75 | 38.67 | -0.081 |
| Oriented boxes | xl | 112.6 | 221.09 | 57.99 | 3.81× | 17.8 | 39.31 | 38.77 | -0.535 |
| Classification | n | 5.8 | 3.09 | 0.53 | 5.78× | 1416.4 | 69.40 | 69.60 | +0.200 |
| Classification | s | 6.5 | 3.44 | 0.88 | 3.91× | 884.2 | 71.00 | 71.10 | +0.100 |
| Classification | m | 15.2 | 5.27 | 1.09 | 4.86× | 719.5 | 77.00 | 76.90 | -0.100 |
| Classification | l | 31.3 | 6.08 | 1.26 | 4.82× | 581.1 | 77.70 | 77.80 | +0.100 |
| Classification | xl | 70.9 | 10.56 | 2.47 | 4.28× | 372.1 | 81.20 | 81.30 | +0.100 |

## Startup, frame latency and memory

Swift times in milliseconds. Load starts after package compilation. First includes lazy initialization. Forward uses a separately loaded Core ML graph with a pre-scaled input. Its timing and process RSS are diagnostic only. Forward excludes postprocessing, including the second graph for pose. Full includes all graphs. RSS is peak resident memory for the entire Swift process, including validation, source files decoded into memory and the frame test. It does not measure the net model allocation.

| Task | Size | Load | First | Forward | Full p95 | 1080p median | 1080p p95 | RSS MiB | Thermal |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Detection | n | 712.6 | 13.8 | 1.92 | 2.76 | 3.42 | 4.75 | 71 | nominal |
| Detection | s | 889.7 | 13.7 | 5.78 | 6.57 | 7.05 | 8.25 | 172 | nominal |
| Detection | m | 1031.8 | 16.9 | 6.66 | 7.37 | 7.61 | 8.14 | 180 | nominal |
| Detection | l | 1265.5 | 25.9 | 12.91 | 15.45 | 14.30 | 15.26 | 285 | nominal |
| Detection | xl | 1814.1 | 30.2 | 20.60 | 22.26 | 21.49 | 22.21 | 338 | nominal |
| Objects365 | n | 700.8 | 11.0 | 2.36 | 4.09 | 4.77 | 5.24 | 88 | nominal |
| Objects365 | s | 949.7 | 18.1 | 6.14 | 8.45 | 8.46 | 9.30 | 181 | nominal |
| Objects365 | m | 1035.5 | 18.2 | 7.13 | 9.54 | 9.72 | 10.06 | 190 | nominal |
| Objects365 | l | 1378.8 | 25.9 | 14.15 | 14.98 | 15.25 | 16.54 | 306 | nominal |
| Objects365 | xl | 2247.1 | 35.4 | 20.68 | 23.71 | 23.29 | 24.35 | 353 | nominal |
| Segmentation | n | 869.4 | 9.0 | 2.51 | 3.58 | 4.75 | 6.53 | 172 | nominal |
| Segmentation | s | 1129.3 | 20.0 | 7.21 | 8.44 | 9.87 | 12.05 | 192 | nominal |
| Segmentation | m | 1250.4 | 16.8 | 8.32 | 9.75 | 11.10 | 12.44 | 228 | nominal |
| Segmentation | l | 1535.7 | 28.8 | 15.55 | 17.17 | 18.11 | 19.42 | 294 | nominal |
| Segmentation | xl | 2505.3 | 37.2 | 24.00 | 25.72 | 26.22 | 27.46 | 347 | nominal |
| Pose | n | 848.3 | 14.7 | 1.87 | 5.25 | 3.67 | 4.50 | 83 | nominal |
| Pose | s | 1166.5 | 15.7 | 5.55 | 8.64 | 7.94 | 9.19 | 184 | nominal |
| Pose | m | 1280.6 | 19.0 | 7.04 | 9.75 | 8.98 | 10.38 | 192 | nominal |
| Pose | l | 1558.0 | 28.5 | 12.82 | 17.48 | 15.43 | 16.89 | 300 | nominal |
| Pose | xl | 2089.3 | 35.9 | 20.01 | 24.51 | 22.68 | 24.41 | 344 | nominal |
| Oriented boxes | n | 1066.6 | 22.3 | 7.74 | 10.07 | 9.74 | 10.41 | 486 | nominal |
| Oriented boxes | s | 1437.1 | 44.6 | 20.62 | 24.35 | 22.40 | 23.86 | 741 | nominal |
| Oriented boxes | m | 1425.1 | 51.1 | 22.41 | 25.98 | 25.25 | 26.86 | 609 | nominal |
| Oriented boxes | l | 2214.4 | 65.8 | 36.04 | 42.23 | 38.31 | 40.72 | 717 | nominal |
| Oriented boxes | xl | 2377.8 | 93.0 | 55.02 | 61.71 | 55.83 | 58.05 | 762 | nominal |
| Classification | n | 216.5 | 5.8 | 0.26 | 0.56 | 0.70 | 0.74 | 41 | nominal |
| Classification | s | 235.6 | 6.6 | 0.59 | 0.94 | 1.13 | 1.16 | 54 | nominal |
| Classification | m | 368.2 | 8.2 | 0.77 | 1.41 | 1.38 | 1.47 | 64 | nominal |
| Classification | l | 513.9 | 9.9 | 1.01 | 1.37 | 1.80 | 1.89 | 91 | nominal |
| Classification | xl | 996.1 | 13.4 | 1.95 | 2.55 | 2.69 | 2.76 | 166 | nominal |

## Protocol

- Apple M4 (Mac16,10), 16 GB unified memory, macOS 15.7.7.
- Xcode 26.2, Apple Swift version 6.2.3 (swiftlang-6.2.3.3.21 clang-1700.6.3.2). Release build with Core ML FP16 and automatic compute selection.
- Python 3.11.13, torch 2.7.0, torchvision 0.22.0, numpy 2.2.6, coremltools 9.0, opencv-python-headless 5.1.0.95, pycocotools 2.0.11. The [upstream checkpoint graph](https://github.com/LibreYOLO/libreyolo26/tree/47873d71d1b95d3c06532a5bb1ac725984bb1e7c) runs fused FP32 on MPS with synchronization per prediction. Outputs return to CPU for postprocessing. Both implementations use a common single-label scoring policy. The ratios compare deployment pipelines with different numerical precision and hardware scheduling.
- Each model was measured separately. For single-image measurements both backends used batch one, six warmups and 30 measured calls per loop, on the same decoded sample (manifest entry four for pose and one otherwise). The 1080p test used eight warmups and 100 timed Swift calls cycling eight pre-rendered BGRA buffers. FPS is 1000 divided by mean processing time in ms. It excludes camera input, codec work, screen rendering and queueing. End thermal readings are point samples. No phone, battery or extended thermal measurements were made.
- Detection, segmentation and pose use the same 100 COCO val2017 images. Objects365 uses 100 samples from validation part 020 of the 384-square mirror. DOTA uses 24 untiled validation images, minimum-area box fits, excluding difficulty 2. Classification uses 1,000 ImageNet validation images spanning 635 labels. These subsets support paired comparisons. The 100 COCO images include 69 non-crowd classes, 19 with only one or two instances. DOTA includes one swimming pool and one helicopter. Changes to a few detections can move a class average markedly. Treat differences as subset results rather than full-dataset rankings.
- Both backends use a 0.05 confidence floor for AP and up to 300 post-NMS results. The floor limits recall. Timing uses 0.25. The two independent preprocessing paths use centered letterboxing or a classification center crop. Inputs are 640 square, 1024 for DOTA and 224 for classification. Split pose retains the 300-candidate shortlist and computes keypoints after NMS in batches of eight. Python decodes before NMS.
- The CSV includes top-5 classification accuracy or AP50. Detection agreement uses greedy same-class one-to-one matching at 0.5 IoU with confidence at least 0.25. Mean IoU, confidence differences and joint errors describe matches only. Unmatched predictions still enter the labeled metrics. The classification agreement column is the proportion with matching top-1 predictions.
