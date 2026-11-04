# Issue #1: Build computer vision tuner UI and improve object detection in image_processing.m

## GitHub Issue

- **Issue:** #1
- **URL:** https://github.com/jflinte/ece4950/issues/1

## Description

### Motivation
Debugging and calibrating the computer vision pipeline requires a dedicated interactive tuner tool (building on `app_old.m`) to inspect live camera feeds, background subtraction, and individual detected object properties in real time. Additionally, the core computer vision library (`image_processing.m`) needs deduplication, performance improvements, and bug fixes to reliably detect washers on the game board.

### Proposed Approach
- Create a standalone CV Tuner application (modeled after `app_old.m`) with panels for the background image, current processed image with detection overlays, and live video stream with a reference alignment overlay.
- Add interactive controls to capture/update the background image, run the object detection workflow on a frame, and select individual detected objects (points/masks) to inspect their area, mean RGB color, quantized color match, and `(x, y)` centroid coordinates.
- Update `image_processing.m` to filter out duplicate/overlapping detections using an Intersection over Union (IoU) check, optimize image processing efficiency, and resolve existing bugs in property calculation and thresholding.

### Acceptance Criteria
- [x] Tuner UI displays the captured background image, the live video stream with a reference point/axis overlay, and the current frame overlaid with detected object centroids and color-matched masks.
- [x] "Capture Background" button captures a new frame from the webcam and updates the stored background image and display.
- [x] "Read Image" button executes the `image_processing` workflow, refreshes the displayed detections, and allows selecting a detected object (point/mask) to inspect its area, raw RGB mean, quantized color, `(x, y)` coordinates, and tuning metrics.
- [x] `image_processing.m` eliminates duplicate object detections by enforcing a low IoU score threshold between candidate regions.
- [x] `image_processing.m` runs with improved execution efficiency and resolves existing detection bugs.

<!-- Add your working notes here -->

## Implementation Plan

### Execution Mode & Preferences
- **Subagent Execution:** Use subagents (`Model: "flash"`) to execute the implementation tasks after plan review/approval.

### Approach & Acceptance Criteria Mapping
1. **Refactor & Fix `image_processing.m` (AC 4 & 5)**
   - **Dimension Validation Fix:** Change `if (height ~= height_b && width ~= width_b)` to `if (height ~= height_b || width ~= width_b || depth ~= depth_b)` so mismatched height, width, or channel count are caught properly.
   - **Morphological Operation Efficiency:** Construct `SE = strel(morph_shape, smooth_width)` once and use `imopen(image_binary, SE)` (or reuse `SE` for erosion + dilation) while still recording `image_erosion` and `image_dilation` in `images` for backward compatibility and debugging.
   - **Regionprops Optimization:** Replace `regionprops(image_binary, 'all')` (which computes dozens of expensive unused metrics like `ConvexHull`, `Extrema`, `EulerNumber`, etc.) with targeted properties: `regionprops(image_binary, 'Area', 'Centroid', 'BoundingBox', 'PixelIdxList', 'SubarrayIdx', 'Image')`.
   - **Mask & Bounding Box Retention:** In `calculate_properties(STATS, image)`, include `BoundingBox` and `PixelIdxList` on each returned `object` struct so downstream callers (IoU deduplication and UI mask overlays) have direct access to region geometry and pixel masks.
   - **IoU Deduplication (`filter_duplicate_objects` / `calculate_iou`):**
     - Add static helper methods `calculate_iou(obj1, obj2)` (using bounding box intersection-over-union `bboxOverlapRatio` or direct `[x, y, w, h]` intersection/union calculation, with pixel-mask IoU fallback/refinement) and `deduplicate_objects(objects, iou_threshold)`.
     - When two candidate objects exceed `iou_threshold` (default e.g. `0.3`), retain the larger-area (or higher-confidence) object and discard the duplicate.
     - Integrate deduplication directly into `get_objects_from_image(image_background, image, iou_threshold)` (with default `iou_threshold = 0.3` when omitted).

2. **Build Standalone Computer Vision Tuner UI (`cv_tuner.m`) (AC 1, 2, & 3)**
   - Create `cv_tuner.m` (modeled after `app_old.m`) as a standalone interactive CV debugging and calibration tool:
     - **Three Visual Panels (`uiaxes`):**
       1. **Live Video Stream:** Continuous webcam feed (`vidTimer`) with the horizontal reference axis/point alignment overlay (`g--` line and reference origin marker). Includes graceful fallback/mock frame support if a physical `'Brio 100'` webcam is not attached during testing.
       2. **Background Image:** Displays the currently stored background frame (`gameState.images.image_background`).
       3. **Processed / Current Image with Detections Overlay:** Displays the captured frame overlaid with semi-transparent color-matched object masks (colored by each object's quantized RGB color) and clickable/selectable centroid markers.
     - **Interactive Controls:**
       - **"Capture Background" Button:** Captures a fresh frame from the webcam (or active source), updates `gameState.images.image_background`, and refreshes the Background Image panel.
       - **"Read Image" Button:** Captures a frame, runs `image_processing.get_objects_from_image`, quantizes each object's color against `gameState.available_colors`, renders the color-matched masks and centroid markers on the Processed Image panel, and populates/refreshes the detected objects selector list/table.
       - **Object Selection & Inspector Panel:** Allows selecting any detected object (via clicking its centroid/mask on the axes or selecting it from the refreshed object list/dropdown) to inspect:
         - Object Index
         - Area (`px²`)
         - Centroid `(x, y)` coordinates
         - Raw Mean RGB (`[R, G, B]`)
         - Quantized Color Match (Name + `[R, G, B]` + swatch preview)
         - Color Distance / Quantization Score (`min_val`) and Angle relative to reference axis.
       - **Tuning Parameters Controls (optional live adjustments):** Spinners/sliders or fields for binary diff threshold, morphological `smooth_width`, area min/max, color threshold, and IoU threshold for live tuning feedback.

3. **Verification & Documentation**
   - Write a verification test script (`test_image_processing.m` or batch verification) to test `image_processing` methods on synthetic test images (verifying dimension checks, color quantization, angle calculation, mask extraction, and IoU duplicate elimination) and verify `cv_tuner.m` syntax and UI initialization via MATLAB MCP / CLI.
   - Update `docs/okf/` if appropriate and validate with `okf_manager.py`.

### Ordered Tasks (for Flash 3.8 Subagents)
1. **Task 1 (Subagent - `flash`):** Refactor and enhance `image_processing.m` (fix dimension check bug, optimize `regionprops` and `strel`, add `BoundingBox` and `PixelIdxList` to `calculate_properties`, implement `calculate_iou` and `deduplicate_objects` with low IoU threshold in `get_objects_from_image`).
2. **Task 2 (Subagent - `flash`):** Create `cv_tuner.m` implementing the 3-panel CV Tuner UI (Background, Current + Mask/Centroid Overlays, Live Stream + Reference Axis), "Capture Background" button, "Read Image" button, and interactive object selection (click point/mask or list) with full tuning metrics inspector.
3. **Task 3 (Subagent - `flash`):** Verify `image_processing.m` and `cv_tuner.m` using MATLAB check/test scripts, update documentation if needed, and report results.

### Assumptions & Risks
- **GitNexus Index:** `node .gitnexus/run.cjs impact` reported no indexed repo; text search confirmed `image_processing` is only called in `app_old.m`. All existing method signatures (`process_image`, `calculate_properties`, `quantize_object_color`, `get_objects_from_image`, `calculate_angle`) will remain backward-compatible using optional arguments (`varargin` / `arguments` defaults).
- **Hardware Availability:** When running automated verification without the physical `'Brio 100'` camera connected, `cv_tuner.m` should handle missing camera hardware gracefully (e.g., falling back to a synthetic frame or warning without crashing the UI initialization).

