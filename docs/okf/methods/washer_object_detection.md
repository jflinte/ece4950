---
type: "Method"
title: "Washer Object Detection Pipeline"
description: "Computer vision pipeline for detecting, segmenting, extracting geometric properties, quantizing colors, and deduplicating washer candidates on the game board."
timestamp: "2026-11-13T20:00:00Z"
tags: ["computer-vision", "object-detection", "washer-sorting", "morphological-filtering", "color-quantization", "iou-nms"]
---

# Washer Object Detection Pipeline

## Overview

The washer object detection pipeline in `image_processing.m` is responsible for locating, segmenting, and characterizing colored washers on the ECE 4950 automated gameboard. It extracts geometric coordinates, bounding boxes, pixel masks, color identities, and relative orientation angles for mechanical manipulation.

The pipeline interfaces directly with [Computer Vision Tuner UI](../projects/cv_tuner_ui.md) for live calibration and parameter inspection, as well as the main system controller (`app.m`) and `GameState.m`.

---

## Processing Pipeline Stages

```
   Raw Video Frame + Background Reference
                      │
                      ▼
        [1. Dimension Verification]
                      │
                      ▼
       [2. Background Subtraction] (imabsdiff + any(diff > T, 3))
                      │
                      ▼
       [3. Morphological Filtering] (strel('disk', 10) open)
                      │
                      ▼
     [4. Targeted Property Extraction] (regionprops: Area, Centroid, BBox, PixelIdxList)
                      │
                      ▼
         [5. RGB Color Quantization] (L1 Distance against GameState Colors)
                      │
                      ▼
         [6. Signed Angle Calculation] (atan2d from Board Origin)
                      │
                      ▼
       [7. IoU-Based Deduplication] (NMS Overlap Suppression)
                      │
                      ▼
           Final Validated Object List
```

---

## Algorithmic Details

### 1. Dimension Verification
Before processing, the current frame and reference background are validated across all three dimensions (height, width, depth):
```matlab
[height, width, depth] = size(image);
[height_b, width_b, depth_b] = size(image_background);
if (height ~= height_b || width ~= width_b || depth ~= depth_b)
    error("Image must match background image dimensions");
end
```
This prevents dimension mismatch crashes during matrix subtraction.

### 2. Background Subtraction
Use an empty-board reference with the same camera position and lighting as the current frame. The [Operator Interface](../projects/operator_ui.md#background-capture-workflow) provides **CAPTURE BACKGROUND** to refresh this reference during the session: remove physical washers before capture, then replace them before **READ BOARD**. In synthetic mode, capture renders the empty board without moving simulated washers. A failed explicit capture keeps the previous reference.

Background subtraction isolates foreground elements using absolute channel difference:
$$\Delta(x, y, c) = |I_{\text{bg}}(x, y, c) - I(x, y, c)|$$
A multi-channel threshold converts difference magnitudes into a boolean foreground mask:
$$M(x, y) = \bigvee_{c \in \{R,G,B\}} \left( \Delta(x, y, c) > T_{\text{diff}} \right)$$
Implemented in MATLAB via:
```matlab
image_background_sub = imabsdiff(image_background, image);
image_binary = any(image_background_sub > diff_threshold, 3);
```

### 3. Morphological Filtering
To eliminate camera sensor noise and specular reflections while smoothing washer boundaries, morphological opening (erosion followed by dilation) is applied. A single disk structuring element is reused for computational efficiency:
```matlab
SE = strel('disk', smooth_width); % default radius = 10
image_erosion = imerode(image_binary, SE);
image_dilation = imdilate(image_erosion, SE);
```

### 4. Targeted Connected Component Property Extraction
Instead of computing all regional properties via `regionprops(..., 'all')` (which computes expensive unused features such as convex hulls and Euler numbers), the pipeline requests only necessary fields:
```matlab
stats = regionprops(image_binary, 'Area', 'Centroid', 'BoundingBox', 'PixelIdxList');
```
For each detected blob, mean RGB values are computed by linear indexing over the red, green, and blue planes:
```matlab
num_pixels = size(image, 1) * size(image, 2);
mean_r = mean(double(image(object.pixel_idx)));
mean_g = mean(double(image(object.pixel_idx + num_pixels)));
mean_b = mean(double(image(object.pixel_idx + 2 * num_pixels)));
object.rgb_mean = [mean_r, mean_g, mean_b];
```

### 5. Color Quantization via $L_1$ Norm
Detected washers are matched against the calibrated set of gameboard colors (`Red`, `Green`, `Blue`, `Yellow`, `Black`, `White`). Floating-point casting prevents `uint8` subtraction underflow:
$$d(c, c_k) = \sum_{j \in \{R,G,B\}} |c_j - c_{k,j}|$$
$$k^* = \arg\min_k d(c, c_k)$$
```matlab
color_row = reshape(double(color), 1, []);
subtracted_colors = abs(double(available_colors) - color_row);
sum_rows = sum(subtracted_colors, 2);
[min_val, min_idx] = min(sum_rows);
color_quantized = available_colors(min_idx, :);
```

### 6. Signed Angle Calculation
The angular orientation of each washer relative to the system reference axis (passing through the board origin and a reference alignment marker) is calculated using the 2D cross determinant and dot product:
$$v_1 = L_1 - R, \quad v_2 = L_2 - R$$
$$\text{det} = v_{1,x} v_{2,y} - v_{1,y} v_{2,x}, \quad \text{dot} = v_{1} \cdot v_{2}$$
$$\theta = \text{atan2d}(\text{det}, \text{dot})$$
```matlab
angle = image_processing.calculate_angle(leaf_1, root, leaf_2);
```
This produces a signed angle in degrees $[-180^\circ, 180^\circ]$ for pose estimation. The executor derives relative motor corrections from the measured residual; the camera angle is not an absolute motor target.

### 7. IoU-Based Non-Maximum Suppression (NMS)
To prevent duplicate detections of fragmented or overlapping washer segments, an Intersection over Union (IoU) suppression step is enforced:
1. `calculate_iou(obj1, obj2)` computes the maximum of bounding-box IoU and pixel-mask IoU:
   $$\text{IoU}_{\text{bbox}} = \frac{\text{Area}(B_1 \cap B_2)}{\text{Area}(B_1 \cup B_2)}$$
   $$\text{IoU}_{\text{pixel}} = \frac{|P_1 \cap P_2|}{|P_1 \cup P_2|}$$
2. `deduplicate_objects(objects, iou_threshold)` sorts objects descending by area and suppresses overlapping candidate regions exceeding `iou_threshold` (default 0.25):
```matlab
objects = image_processing.deduplicate_objects(objects, iou_threshold);
```

---

## Cross References

- Project: [Computer Vision Tuner UI](../projects/cv_tuner_ui.md) — Interactive UI tool for live stream tuning and visual inspection of detection masks.
- Implementation: `image_processing.m`
- Unit Tests: `test_image_processing.m`

## Closed-loop pose verification

The [transfer executor](./washer_rearrangement_algorithm.md) uses raw qualified washer angles to measure a shared rotation from the expected physical-slot layout. Expected slot k has angle `(k-1)*60 + nominal_offset_deg`. Each residual is the shortest signed difference between the observed and expected angles. Matching requires a complete one-to-one color/angle association. The circular mean of the residuals estimates the board rotation. Standard tracking checks the mean absolute angular deviation from that estimate against `fit_tolerance_deg`, which defaults to `tolerance_deg` when omitted. Missing expected washers, extra qualified objects, ambiguous assignments, invalid angles, or a failed fit invalidate the pose.

Before planned moves, including a solution with zero transfers, the executor acquires and normalizes the initial pose with nominal rotation zero. Only this first measurement enables `initial_acquisition` in `VisionSystem.measure_alignment` / `estimate_alignment`; the optional flag defaults to false. Acquisition requires each matched washer's wrapped residual strictly inside (-30, 30) degrees, preserving READ BOARD's nearest-slot prior while admitting common +25 and -25 degree offsets. Exact +/-30-degree boundaries are rejected. This prior assumes the layout still corresponds to the last READ BOARD result and cannot identify arbitrary changed occupancy.

Standard association uses the configured 20-degree limit. An association failure immediately after a nominal turn can trigger a complete shared-offset fit. The fit must identify one coherent color-matched assignment across all possible orientations before recovery checks that every matched difference is strictly inside ±30°. This rejects rotationally symmetric layouts that could identify the wrong physical slots. Fresh correction frames may continue recovery while the estimated residual magnitude decreases. Once standard association succeeds, the phase uses only standard checks.

For a valid standard match, descent and final alignment use the mean of the absolute residuals against the nominal slots, compared with the active `tolerance_deg`. A shifted centroid from a qualified partial washer can have a larger individual error while the frame still passes. Empty drop-off positions are inferred from the other visible washers. A single uniquely associated visible washer can establish pose.

If expected washers are missing during execution, vision can check up to `execution_retries.vision_rechecks` additional fresh frames, with a default of three. Alignment rechecks a detection set with fewer washers whose colors fit the expected layout. Occupancy and final layout recheck empty slots where the expected layout has a washer. After pickup, the empty source is the expected observation. Drop-off verification checks that the transferred washer appears at the destination.

The simulator renders image-clockwise angle as slot angle minus reference-axis angle plus fractional rotation, so positive rotation increases detected angle at any calibrated reference axis. Equivalent reference angles across 0/360 preserve slot identities. Camera/reference calibration and wrapped residuals remain independent of the unwrapped absolute Simulink `Constant1` commanded target, which accumulates fractional relative rotations without rounding or resetting to the reference.

These are software acceptance rules, not measured detection accuracy. Physical acceptance remains outstanding for +/-25-degree acquisition, reference changes across 0/360, motor/CV direction agreement, settling, and pickup/drop placement. Bench calibration must also establish lighting, thresholds, reference axis, and angular repeatability; see [actuator calibration](../hardware/actuator_control.md).
