---
type: "Project"
title: "Computer Vision Tuner UI"
description: "Interactive calibration and diagnostic application for real-time camera inspection, background capture, threshold tuning, and washer detection analysis."
timestamp: "2026-11-18T01:17:36Z"
tags: ["cv-tuner", "matlab-app", "ui", "calibration", "washer-sorting", "inspection"]
---

# Computer Vision Tuner UI

## Overview

The Computer Vision Tuner (`cv_tuner.m`) is a standalone MATLAB graphical tool for interactive inspection, calibration, and parameter optimization of the ECE 4950 automated gameboard vision system. It replaces legacy debugging scripts (`app_old.m` and `Cameratest.m`) with a unified three-panel interface supporting live webcam feeds, real-time background subtraction, detection overlays, and detailed object property inspections.

The tuner directly exercises the [Washer Object Detection Pipeline](../methods/washer_object_detection.md) implemented in `image_processing.m`.

---

## Architecture & Layout

The UI uses a modular three-panel display architecture:

```
+---------------------------------------------------------------------------------------------------------+
|                                    Computer Vision Tuner - ECE 4950                                     |
+------------------------------------+------------------------------------+-------------------------------+
|  1. LIVE STREAM (ax_live)          |  2. BACKGROUND IMAGE (ax_bg)       |  3. PROCESSED DETECTIONS      |
|  - Continuous webcam feed          |  - Reference background frame      |     (ax_cv)                   |
|  - Green radial reference + slot notches     |  - Updated on "Capture Background" |  - Alpha-blended masks        |
|  - Origin alignment marker (O)     |                                    |  - Clickable centroid markers |
|  - Real-time video timer (~20 Hz)  |                                    |  - Color-matched annotations  |
+------------------------------------+------------------------------------+-------------------------------+
|  INTERACTIVE CONTROLS              |  CALIBRATION INSPECTOR             |  TUNING PARAMETERS            |
|  - [Capture Background]            |  - Selected Object Dropdown/Table  |  - JSON pipeline settings        |
|  - [Read Image]                    |  - Centroid (X, Y) Coordinates     |  - Editable canonical RGB  |
|  - [Pause / Resume Stream]         |  - Area (px²) & Bounding Box       |  - Min / Max Object Area      |
|  - [Move Motor]                    |  - Raw RGB Mean & Swatch Preview   |  - Color Distance Threshold   |
|                                    |  - Quantized Color & Swatch        |  - IoU Deduplication Thresh   |
|                                    |  - Relative Angle θ (degrees)      |                               |
+------------------------------------+------------------------------------+-------------------------------+
```

### 1. Live Video Stream (`ax_live`)
- Connects to the overhead camera (auto-detecting `'Brio 100'`, default system webcam, or falling back to a synthetic board generator).
- Runs an asynchronous MATLAB `timer` (`vidTimer`) updating at ~20 frames per second.
- Overlays a configured radial reference (`g--`) starting at `(cx, cy)` and labeled slot notches for board alignment.

### 2. Background Frame (`ax_bg`)
- Displays the stored baseline empty-board image from `gameState.images.image_background`.
- Updated on demand by clicking the **"Capture Background"** button.

### 3. Processed Detections Display (`ax_cv`)
- Displays the current snapshot overlaid with semi-transparent, color-matched alpha masks rendered directly from each object's `PixelIdxList`.
- Overlays clickable centroid markers (`ko` circles) labeled with object indices.
- Clicking a centroid marker or colored mask in `ax_cv` automatically selects the object in the inspector.

---

## Calibration Inspector & Metrics

The inspector panel provides detailed metrics for whichever washer candidate is selected:

| Metric | Description | Purpose |
| --- | --- | --- |
| **Object Index** | Candidate identifier | Maps UI selection to internal data struct. |
| **Centroid (X, Y)** | Sub-pixel coordinates | Target position for mechanical pickup arm. |
| **Area** | Total pixel count ($px^2$) | Used for size gating (filtering dirt vs. washers). |
| **Bounding Box** | $[X, Y, W, H]$ extent | Region coordinates for IoU overlap computation. |
| **Raw RGB Mean** | Mean $[R, G, B]$ across mask | Unquantized camera sensor color reading. |
| **Quantized Color** | Matched color name & RGB | Classified color (`Red`, `Green`, `Blue`, `Yellow`, etc.). |
| **Quantization Score** | $L_1$ color distance ($\Delta E$) | Distance to closest reference color; flags ambiguous colors. |
| **Angle ($\theta$)** | Orientation relative to reference axis | Commanded angle in degrees for the motor positioner. |
| **Filter Status** | Pass / Fail evaluation | Evaluates area and color thresholds against criteria. |

Color swatches provide visual confirmation comparing the sensor's raw mean RGB color against the quantized discrete reference color.

---

## Interactive Tuning Workflow

1. **Camera Setup & Alignment:**
   - Observe the live video panel.
   - Adjust physical board position until the board center coincides with the origin marker and the reference axis aligns with physical board markings.
2. **Capture Clean Background:**
   - Clear the board of all washers.
   - Click **"Capture Background"**. The reference background is stored in `gameState` and rendered in `ax_bg`.
3. **Place Washers & Run Detection:**
   - Place washers on the board.
   - Click **"Read Image"**. The system executes the [Washer Object Detection Pipeline](../methods/washer_object_detection.md) via `image_processing.get_objects_from_image`.
   - Alpha-blended masks and centroid markers appear on `ax_cv`.
4. **Inspect & Fine-Tune Thresholds:**
   - Click any washer mask to inspect its area, raw color, and $L_1$ distance.
   - Set `diff_threshold` and `smooth_width` in the JSON before launching the tuner.
   - Adjust `Area Min` and `Area Max` to eliminate stray dust or board edge artifacts.
   - Adjust `IoU Threshold` to suppress any duplicate overlapping candidate boxes.
5. **Motor Verification (Optional):**
   - Supply an existing live controller as the optional third argument, then capture a real background and run a fresh real **Read Image**. **Move Motor** accepts only qualified finite-angle selections; synthetic/fallback observations never authorize motion.

---

## Configuration and saving

Launch cv_tuner('synthetic', 'configs/app/config_simulation.json') to load a configuration, or pass a camera name, object, or [] as the first argument. The area limits, color distance and IoU thresholds and canonical RGB references initialize from ConfigManager. Select **Colors / Save** in the tuner to open the separate RGB editor and save window. Edit RGB channels as integers from 0 to 255; the next **Read Image** uses the revised colors. Other CV pipeline settings come from the loaded configuration.

**Save Config** writes the current thresholds and colors while retaining other configuration fields. With an omitted or empty second argument, the tuner loads application defaults while preserving the default file unchanged. The first save creates a uniquely named JSON in configs/app/; later saves in that session update the new file. A new implicit session creates another file on its first save. An explicit configuration path updates that configuration in place. Invalid RGB edits are rejected and save errors appear in the panel.

---

## Hardware Abstraction & Synthetic Mode

A supplied webcam or camera object uses `snapshot(camera)`. A scalar camera struct such as `struct('snapshot', @readCamera)` uses a zero-argument callback. Both paths run once per acquisition at startup, on live ticks, and during **Capture Background** and **Read Image**. The tuner keeps the numeric class and pixels of each valid real, finite, nonempty RGB frame.

A failed startup acquisition emits `cv_tuner:CameraDrop` and shows a 480-by-640 synthetic background for inspection. The tuner keeps retrying the same camera in live mode. A recovered frame must match the startup image size to preserve the image center and reference geometry. Restart with a working camera to recalibrate at a different size. The placeholder supports inspection only. After recovery, capture a real background and run a fresh real **Read Image** before using **Move Motor**.

For offline development and headless testing without physical hardware:
- `cv_tuner('synthetic')` (or `cv_tuner('mock')`) initializes a simulated gameboard generator (`generate_synthetic_board`) rendering simulated washers with noise, lighting gradients, and board boundaries.
- Graceful hardware detection automatically catches missing webcam hardware and falls back to synthetic mode without UI crash.
- Clean lifecycle hooks ensure the video timer is stopped and deleted when the window is closed (`on_close`).

---

## Cross References

- Operator Interface: [Washer Sorting Operator Interface](./operator_ui.md)
- Method: [Washer Object Detection Pipeline](../methods/washer_object_detection.md)
- Source Implementation: `cv_tuner.m`
- Supporting Pipeline: `image_processing.m`
- State Container: `GameState.m`

## Radial reference and slot calibration

The live panel shares `BoardAlignmentOverlay` with the [operator interface](./operator_ui.md): a fixed image-center origin, green radial reference, and translucent tangential slot notches with outer slot number / relative-angle labels. There is no drag interaction in the tuner. **Ref (deg)** initializes from `board_geometry.reference_axis_deg` and normalizes numeric edits into [0,360). It updates the reference points and cached detection angles immediately, including the inspector. Motor authorization is invalidated until a fresh real Read Image after calibration.

**Colors / Save → Save Config** persists the reference angle while retaining unrelated JSON fields, including app deployment controls. The operator-only `app_ui.enable_background_capture` and `app_ui.enable_reference_drag` options do not restrict the separate calibration tuner. A reference points in image direction `[cosd(ref), -sind(ref)]`, and relative slot angle `a` is drawn in direction `a-ref`, matching the [CV angle calculation](../methods/washer_object_detection.md).

## Motor authorization and observation provenance

`cv_tuner(cam_input, config_path, board_controller)` accepts an explicit existing live [BoardController](../hardware/actuator_control.md). Initialization never constructs a controller or chooses the active singleton, and existing two-argument use remains an inspection/calibration workflow. Read and background acquisitions carry independent real-versus-fallback provenance. A valid real background and fresh successful real detection are required; a timer frame cannot authorize cached detections. Acquisition/detection failures, background replacement, calibration edits, and motor attempts invalidate authorization. The disabled button and its callback apply the same checks, including selection bounds, current qualification, and a finite scalar angle. The status explains why motor action is unavailable.

Accepted alignment delegates `rotate_board(-angle)` to the supplied controller, preserving relative correction sign, fractional unwrapped absolute targets, readiness checks before and after the configured settling wait, and issued-write failure bookkeeping. A failed settling check is reported as failure. These are software safeguards verified with injected transports and mock camera objects; they are not a physical calibration measurement.

Read and background capture are unavailable while the tuner command settles. Commands issued by the explicit controller's owning app invalidate an earlier tuner detection; run Read Image again. Successful motion keeps the real empty-board reference while consuming the detection.
