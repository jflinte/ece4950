---
type: "Project"
title: "Washer Sorting Operator Interface"
description: "Interactive operator UI and modular OOP backend for real-time washer detection, JSON configuration management, 0° piece movement, step-by-step CV verification, and simulation."
timestamp: "2026-11-16T14:10:20Z"
tags: ["operator-ui", "matlab-app", "circular-linked-list", "game-state", "washer-sorting", "turntable", "modular-backend", "simulation"]
---

# Washer Sorting Operator Interface (`app.m`)

## Overview

The Washer Sorting Operator Interface (`app.m`) is the primary interactive graphical control environment for the **ECE 4950** automated turntable washer sorting system. Modeled after `example_ui.png`, it coordinates live computer vision hardware, real-time board state extraction, operator target configuration, circular linked list data transformations, and the greedy cost-optimal solver ([Washer Rearrangement Algorithm](../methods/washer_rearrangement_algorithm.md)).

It complements the lower-level diagnostic tool ([Computer Vision Tuner UI](./cv_tuner_ui.md)) by providing high-level operational workflows for board sensing, target specification, and automated execution.

---

## Architecture & Layout

The interface implements a simplified two-pane layout matching `example_ui.png`:

```
+---------------------------------------------------------------------------------------------------+
|                            Washer Sorting Operator Interface (app.m)                              |
+--------------------------------------------------+------------------------------------------------+
|  LEFT PANE: BOARD CONFIGURATION                  |  RIGHT PANE: BOARD CONTROL                     |
|                                                  |                                                |
|  +--------+----------------+------------------+  |  +------------------------------------------+  |
|  | POS    | CURRENT CONFIG | NEW CONFIG       |  |  | Live Video Feed / Synthetic Turntable    |  |
|  +--------+----------------+------------------+  |  |  - Radial reference + labeled slot notches     |  |
|  | 0°     | empty          | Select Washer  v |  |  |  - Origin reference marker (red)         |  |
|  | 60°    | yellow         | Select Washer  v |  |  |  - Detected washer centroids & labels    |  |
|  | 120°   | black          | Select Washer  v |  |  +------------------------------------------+  |
|  | 180°   | red            | Select Washer  v |  |  [          CAPTURE BACKGROUND              ]  |
|  | 240°   | blue           | Select Washer  v |  |  Capture instructions / success / failure     |
|  | 300°   | green          | Select Washer  v |  |  [               READ BOARD                 ]  |
|  +--------+----------------+------------------+  |  [         SOLVE BOARD / SOLVING...         ]  |
+--------------------------------------------------+------------------------------------------------+
```

### 1. Board Configuration Table (`BOARD CONFIGURATION`)
- Displays the 6 discrete turntable positions (`0°`, `60°`, `120°`, `180°`, `240°`, `300°`) without redundant sub-headers.
- **`POS` (Column 1)**: Fixed position labels corresponding to discrete radial stops.
- **`CURRENT CONFIG` (Column 2)**: Detected washer color names (`red`, `green`, `blue`, `yellow`, `black`, `empty`), since the `POS` column already specifies the slot angle.
- **`NEW CONFIG` (Column 3)**:
  - Initially displays `"Select Washer"` in all 6 slots.
  - Provides a dynamically allocated dropdown list (`ColumnFormat{3}`) showing only available colors, determined from the original board colors (defaulting to `red`, `green`, `blue`, `yellow`, `black`, and one `empty` space) minus colors already used in `NEW CONFIG`.
  - Automatically autofills remaining unassigned slots whenever the remaining available colors are deterministic (e.g., 1 remaining color for the last slot, or 2 of the same color type for the last 2 slots).

### 2. Board Control & Vision Integration (`BOARD CONTROL`)
- Displays the live camera feed directly inside `BOARD CONTROL` via an asynchronous 10 Hz timer (`vidTimer`), without a redundant `"VIDEO STREAM"` header.
- The live preview can display a synthetic 6-slot turntable when the hardware webcam is unavailable. **READ BOARD** in live mode requires a camera frame and reports capture failures. Simulation uses synthetic frames throughout.
- Overlays the mechanical horizontal reference alignment axis and center origin.
- Provides `CAPTURE BACKGROUND` and a visible instruction/status label. A successful capture synchronizes `BoardController.background_frame` and `GameState.images.image_background`, so subsequent `READ BOARD` operations use the same new reference. Capture failure preserves both previous references and reports the failure in the status label.
- Live startup raises the arm and requests an absolute 0° board target before the initial capture. A failed actuator command stops startup before capture. Simulation starts at 0° with randomized washer placement. See [Actuator Hardware Control](../hardware/actuator_control.md).
- When `READ BOARD` is pressed, invokes `image_processing.get_objects_from_image`, quantizes washer colors, calculates angular offsets, maps 5 detected washers and 1 empty slot to the 6 canonical stops in `CURRENT`, and resets `NEW CONFIG` to `"Select Washer"`.

#### Background capture workflow

1. Remove all washers from the physical board.
2. Select **CAPTURE BACKGROUND** and check the visible success status. If capture fails, correct the reported problem and retry; the previous reference remains in use.
3. Replace the washers, then select **READ BOARD**.

Recapture after changing the lighting or camera position. The background is stored in memory for the current application session; it is not saved to disk. Capture changes neither the current nor desired configuration. In synthetic mode, capture renders an empty board while preserving the simulated washer positions. The button is disabled during a solve, and direct capture requests are also rejected until the solve ends, including after validation returns or errors.

### 3. Terminal Output & Solver Integration
- Circular linked list state representations (`Initial LL` and `Final LL`) and solver step traces are printed directly to the MATLAB terminal (`fprintf`).
- Failed board reads, alignment checks, pickup/drop verification, and final layout verification report the operation and available observed and expected state. The terminal includes colors, counts, relevant move steps and limits, observed and expected angles in degrees, and signed wrapped differences for matched angles. Missing measurements or associations are marked unavailable.
- When pickup retries or vision rechecks are exhausted, the error distinguishes a washer still at the pickup slot from a washer that remained undetected and reports the retry count. Set `execution_retries.pickup_retries` and `execution_retries.vision_rechecks` independently in the active app JSON. They default to two and three additional attempts, respectively.
- When `SOLVE BOARD` is pressed, the button immediately greys out (`BackgroundColor = [0.6, 0.6, 0.6]`), disables (`Enable = 'off'`), and changes text to `"SOLVING..."` while `washer_algorithm(cfg, 'HIGH')` executes, then restores automatically upon completion.
- Below the configuration table, green text confirms verified execution and a scrollable red text area shows diagnostic paragraphs. The solve controls stay locked while the app captures and reads a fresh board frame at the end of a successful, incomplete, or failed attempt. A successful reread fills `CURRENT CONFIG` with the detected slots. A failed reread marks those slots `Not Read` and adds its diagnostic below any solve error. A successful solve clears `NEW CONFIG`. A failed solve keeps the target selections for diagnosis or retry.

---

## State Model: `GameState.m`

`GameState.m` serves as the centralized data model, preserving backwards compatibility with legacy tools while adding circular linked list representations:

### Properties
- `current_configuration`: Cell array of current washer colors (or `(color, angle)` pairs).
- `desired_configuration`: Cell array of target washer colors (or `(color, angle)` pairs).
- `default_color_pool`: Default 6-slot color multiset `{'red', 'green', 'blue', 'yellow', 'black', 'empty'}`.
- `initial_linked_list`: Circular linked list struct representing the initial state.
- `final_linked_list`: Circular linked list struct representing the target state.
- `solve_result`: Output structure returned by `washer_algorithm`.

### Core Static and Instance Methods
- `GameState.get_available_colors(current_colors, new_colors, active_row)`: Dynamically computes remaining available colors for the `NEW CONFIG` dropdown based on `current_colors` (defaulting to `default_color_pool`) minus colors already assigned in `new_colors`.
- `GameState.format_pair(color, angle)`: Normalizes and formats inputs into canonical `'(color, angle)'` strings (e.g., `'(green, 300)'`, `'(empty, 240)'`).
- `GameState.parse_pair(val, default_angle)`: Robust parser supporting `'(color, angle)'`, plain color names, `'Select Washer'`, detected object structs (`.color_name`, `.angle`), and fallback defaults.
- `GameState.to_circular_linked_list(config, angles, col_idx)`: Builds a circular linked list struct from cell arrays, `containers.Map`, JSON structs, or 3-column UI tables:
  - `ll.nodes`: Struct array with bidirectional cyclic links (`nodes(i).next`, `nodes(i).prev`) wrapping between slot 1 and slot 6.
  - `ll.chain`: Formatted arrow string (e.g. `empty->yellow->black->red->blue->green`).
  - `ll.get_chain_from(ref, mode)`: Returns arrow chains starting from any reference washer in either `'direct'` or `'relative'` modes (matching README / solver conventions).
- `to_algorithm_config()`: Exports `current_configuration` and `desired_configuration` as `struct('initial_position', ..., 'final_position', ...)`.

---

## Verification & Testing

The operator interface, modular OOP backend, and linked list representations are verified by automated test suites:

- **`test_modular_backend.m` (Issue #5)**:
  - Test 1: JSON configuration loader (`ConfigManager`), shipped-file mode/loading checks, and an explicit in-memory simulation fixture with canonical RGB triplets (`red: [160, 50, 35]`, `green: [100, 150, 140]`, `blue: [30, 50, 110]`, `yellow: [190, 160, 80]`, `black: [15, 15, 15]`), washer qualification parameters, and simulation timing options (`rotate_board_ms: 300`, `move_arm_ms: 300`, `activate_magnet_ms: 10`).
  - Test 2: `GameState` single source of truth for washer colors and `"Not Read"` startup state.
  - Test 3: Simulation mode random washer initialization, terminal warnings on non-qualifying blobs (`BoardController`, `VisionSystem`), and valid washer overlay filtering.
  - Test 4: Error thrown (`VisionSystem:TooManyWashers`) when `>= 6` washers are detected.
  - Test 5: `SOLVE BOARD` validation, `0°` piece movement (`MoveExecutor`, `rotate_board`, `activate_magnet`, `move_arm`), post-pickup and post-drop CV verification, total solve time reporting, `CURRENT CONFIG` update, and `NEW CONFIG` reset.
  - Test 6: CV verification failure error (`VisionSystem:VerificationFailed`) and execution stop on mismatch.
- **`test_ui_and_linked_list.m` (Issue #3)**:
  - Test 1: Pair formatting and parsing (`format_pair`, `parse_pair`).
  - Test 2: Circular linked list generation, cyclic wrapping (`next`/`prev`), and arrow chains.
  - Test 3: UI layout, component existence (`uitable`, `ax_video`, `btn_read`, `btn_solve`).
  - Test 4: Interactive board reading, 5 washer + 1 empty slot detection, target editing.
  - Test 5: End-to-end template loading and `washer_algorithm` solving (3 steps, cost 23).
- **`test_washer_algorithm.m`**: Regression suite for greedy solver mechanics.
- **`test_image_processing.m`**: Computer vision pipeline validation.

---

The backend suite passes the same complete in-memory fixture to `app(cfg)`, so GameState, VisionSystem, MoveExecutor, and synthetic rendering share its colors, geometry, qualification thresholds, alignment, and timing. These RGB values are test inputs, not deployment calibration. `test_hardware_config` checks defaults using `ConfigManager(struct())`; shipped JSON actuator values are checked for valid schema/ranges and preserved loading against the raw file. Calibration changes therefore need not match constructor defaults or integration fixture values.

## Related Concepts

- [Washer Rearrangement Algorithm](../methods/washer_rearrangement_algorithm.md)
- [Washer Object Detection Pipeline](../methods/washer_object_detection.md)
- [Computer Vision Tuner UI](./cv_tuner_ui.md)

## Reference calibration and deployment

`BoardAlignmentOverlay` renders the configured reference as a green radius from the fixed image center, with semi-transparent tangential slot notches and outer labels showing slot number and relative angle. Dragging the line or endpoint updates the in-memory `board_geometry.reference_axis_deg` and prints the angle. A change resets CURRENT CONFIG to Not Read and clears the washer markers and labels. Desired selections remain available. Select READ BOARD again before solving. Dragging is unavailable during a solve.

The `app_ui` fields accept independent JSON booleans. `enable_background_capture` and `enable_reference_drag` default to true when omitted. `enable_arm_toggle` and `enable_alignment_vector` default to false when omitted. Both shipped app configs enable all four. Disabling capture hides the manual capture button and prompt. Disabling drag keeps the reference visible and fixed. App angle edits and captured images are session-only.

With `enable_arm_toggle`, the button requests the opposite endpoint from the last successful arm command, including solver commands. An intermediate angle offers **Raise Arm**. A failed manual command preserves the label. The toggle is unavailable during a solve or while a manual arm command is pending. **SOLVE BOARD** requires the last successful arm command to have reached the up endpoint.

With `enable_alignment_vector`, the app draws a faint arrow from the qualified washer centroid nearest 0° to the nearest point on the displayed reference segment. The arrow uses detections from the board-read or alignment frame, follows the dragged reference, and clears with the detection overlays when the background changes.

The [CV tuner](./cv_tuner_ui.md) provides numeric angle editing and explicit saving. Reference direction is `[cosd(ref), -sind(ref)]`; configured relative slot `a` is drawn in image direction `a-ref`, consistent with [washer object detection](../methods/washer_object_detection.md).

## Window closure and manual recovery

Closing the window requests cancellation before resources are removed. The request remains set for that executor, including when closure occurs in the initial solve `drawnow`. Subsequent ordinary actuator commands and captures are prevented; an already-issued command finishes its normal settling and state/log bookkeeping. Alignment frames also refresh the UI, allowing close callbacks during correction. Cancellation is checked outside the UI callback exception handler, so a callback error cannot hide it. Cancelled execution does not publish a success report or update the closed table.

The recovery policy preserves the last commanded arm and magnet state. It does not drop a washer, raise the arm, rotate home, or park automatically. The arm may remain down; an energized magnet remains energized. This application-level cancellation is not an emergency stop. Inspect and manually recover the mechanism before reopening the UI. See [actuator control](../hardware/actuator_control.md) for command completion limits. `test_app_cancellation` exercises closure during initial yield, alignment, pickup, and drop using synthetic hardware.
