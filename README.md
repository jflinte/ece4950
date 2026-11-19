# ECE 4950

## Ideas
- Algorithm improvements
    - Software is faster than hardware, so go through exhaustive number of permutations to reach approximate optimum solution. A 100, 200, or even 700 ms delay is insignificant compared to the time required for washer movement (I would guess)
    - A washer has to be at postion 0 degrees to be moved, so the starting position should favor washers already near 0

## CV tuner configuration

Run cv_tuner('synthetic', 'configs/app/config_simulation.json') to calibrate using a specific JSON file; replace 'synthetic' with a camera object or name, or use [] for automatic camera selection. Edit the area, color-distance and IoU thresholds in the tuner. Select **Colors / Save** to open the RGB editor, then select **Save Config** in that window. Saving updates that file and retains its other configuration fields. Run cv_tuner('synthetic') without a config path to start from application defaults and create a new uniquely named JSON in configs/app/ on first save. Edited colors are used on the next **Read Image**.

A scalar camera struct such as `struct('snapshot', @readCamera)` can also be passed as the first argument. Its callback takes no arguments and returns a real, finite, nonempty numeric RGB image. The tuner calls it once at startup and once per later acquisition.

If the first snapshot fails, `cv_tuner:CameraDrop` reports that the tuner is showing a 480-by-640 synthetic placeholder for inspection. The tuner keeps retrying the supplied camera. If it recovers at that size, use **Capture Background** on a real empty board and run a fresh **Read Image** before moving the motor. Restart the tuner with a working camera to calibrate for a different resolution.

## Architecture
- Initialize
    - UI
    - gamestate
    - camera
- Read state
	- Identify all washers, including colors and exact angle positions
	- Automatically fill tables values with this data (6 total positions, 5 total washers)
- Set up new state
	- For each washer position, select where new washer will put
- Move to new position
    - Start tracking time
	- Use algorithm to determine optimal path position
	- Follow algorithm, (move to correct position, drop magnet, pick up magnet, move to new position, drop magnet)
	- Verify new position

Gamestate:
- Current positions (colored washer and its given position)
- Final positions (colored washer and its given position)

## Algorithm

Equal-color washers are interchangeable. The planner preserves correct nonempty
placements and considers only mismatched targets of the selected color. Initial
and desired color counts must match; an unsolved board needs an empty buffer.
Every macro adds a correct placement, bounded by the initially misplaced washer
count. Final turntable orientation matches the complete desired color layout,
including configurations with repeated reference colors.

- tenants
    - Once a washer is in its final position, it should not be moved and need not be considered in calculating cost
- cost
    - cost to move from starting position to final position (if full)
    - cost to move from final position to nearest empty position (need to find optimum when there are multiple empty positions)
    - cost to move from empty position to initial position
    - cost to move from initial position to final position
- definitions
    - costs
        - number of positions between two positions (circular, so distance is min(|i-j|, 6 - |i-j|))
        - fixed cost for whenever magnet is activated
    - starting position is the reference point
    - final position is the user defined position for a particular washer
    - initial position is starting position for a particular washer
    - empty position is a space not occupied by a washer
- notes
    - Notice that entire board rotates, meaning that we are only concerned about the relative position of all of the washers
    - Because of this, we can treat the washers as a circular link list
- flow
    - For each washer, score how many subsequent washers match the final washer position
        - Starting at a washer, check whether the subsequent washer matches the subsequent washer of the final position washer. If a washer matches, add 1 to score
        - Repeat for all washer positions (including empty washers)
        - Baseline is current

**EXAMPLE**

initial position: red->blue->green->empty->yellow->black
final position: yellow->blue->green->black->red->empty

scores:
- red = 2
- blue = 2
- green = 2
- empty = 2
- yellow = 1
- black = 2

use red as fixed reference point, assume magnet is at empty location: 
1. `black->red->blue->green->empty->yellow`
2. `black->red->empty->green->blue->yellow`
3. `black->red->yellow->green->blue->empty`
4. `black->red->yellow->empty->blue->green`
5. `black->red->empty->yellow->blue->green`


## Table for Step 1
| Washer | Empty Final Position (Start → Final) | Final to Empty | Empty/Start to Init | Init to Final | Magnet Use Cost | Total Cost | Notes |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **Black** | — | — | — | — | — | **—** | Already in final position |
| **Red** | — | — | — | — | — | **—** | Fixed reference (already in final position) |
| **Blue** | 0 | 0 | 2 | 2 | 2 | **6** | Final pos (idx 4) is already `empty`; move idx 2 → 4 |
| **Green** | 1 | 1 | 1 | 2 | 4 | **9** | Final pos (idx 5) has `yellow`; move `yellow` 5 → 4, then `green` 3 → 5 |
| **Yellow** | 1 | 1 | 1 | 2 | 4 | **9** | Final pos (idx 3) has `green`; move `green` 3 → 4, then `yellow` 5 → 3 |

## Operator Interface (`app.m`) & State Container (`GameState.m`)

The operator UI (`app.m`) implements a simplified two-panel layout based on `example_ui.png`:
- **Left Panel (`BOARD CONFIGURATION`)**:
  - **Left Column (`POS`)**: Fixed radial stop angles (`0°`, `60°`, `120°`, `180°`, `240°`, `300°`).
  - **Middle Column (`CURRENT CONFIG`)**: Current detected washer colors (`red`, `green`, `blue`, `yellow`, `black`, `empty`), populated from the camera or synthetic turntable via `READ BOARD`.
  - **Right Column (`NEW CONFIG`)**: Initially displays `"Select Washer"` in each row. Hovering over or clicking a cell presents a dynamically allocated dropdown of remaining available colors (determined from the original colors in `CURRENT CONFIG`, defaulting to `red`, `green`, `blue`, `yellow`, `black`, `empty`, minus colors already used in `NEW CONFIG`). When the remaining unassigned slots become deterministic (e.g., 1 remaining color for the last slot, or 2 identical colors for the last 2 slots), the remaining entries autofill automatically.
  - The area below the configuration table shows a green confirmation after verified execution or scrollable red diagnostics for solve errors. After each completed attempt, the app rereads the board and refreshes `CURRENT CONFIG` from the observed layout. If the reread fails, `CURRENT CONFIG` shows `Not Read` and the reread error appears alongside any solve error. Select **READ BOARD** again before retrying.
- **Right Panel (`BOARD CONTROL`)**:
  - Live camera stream (or synthetic turntable) with reference and washer overlays, **CAPTURE BACKGROUND**, **READ BOARD**, **SOLVE BOARD**, and an optional **Lower Arm** or **Raise Arm** button.
  - While the board is being solved, `SOLVE BOARD` greys out and switches text to `SOLVING...` for visual feedback.
  - Circular linked list state representations and step-by-step solver progress are printed directly to the MATLAB terminal.

### Capturing a background

For a physical board, remove all washers, select **CAPTURE BACKGROUND**, check the visible success status, replace the washers, then select **READ BOARD**. Recapture after changing the lighting or camera position. The captured empty-board image becomes the reference for subsequent board reads and is kept only for the current application session. A capture failure displays an error status and preserves the previous reference.

In synthetic mode, **CAPTURE BACKGROUND** renders an empty board without changing the simulated washer positions or the current/desired configurations. Capture is unavailable while a solve is running and becomes available again when the solve ends.

### Circular Linked List Representations
- Managed in `GameState.m` via `to_circular_linked_list` and `update_linked_lists`.
- Bidirectional cyclic links (`next`, `prev`) wrapping cyclically between slot 1 and slot 6.
- Arrow-chain generation (`ll.chain` and `ll.get_chain_from(ref, mode)`), matching the algorithm's relative reference representations (e.g. `black->red->blue->green->empty->yellow`).

### Running the Interface & Tests
```matlab
% Launch Operator Interface (reads configs/app/config_simulation.json by default)
[fig, gs] = app();
[fig, gs] = app('config_main.json');                   % Live hardware video stream config (configs/app/config_main.json)
[fig, gs] = app('configs/app/config_simulation.json'); % Explicit simulation JSON config path
[fig, gs] = app('config_simulation.json');             % Also resolves from configs/app/ automatically
[fig, gs] = app('synthetic');                          % Explicit synthetic turntable mode

% Run solver with washer algorithm config files (in configs/washer_algorithm/)
res = washer_algorithm('configs/washer_algorithm/config_template.json', 'HIGH');

% Run automated test suites
test_modular_backend;              % Backend integration with explicit in-memory simulation calibration
test_ui_and_linked_list;           % Unit and integration tests for Issue #3
test_washer_algorithm;             % Solver regression tests
runtests('test_image_processing'); % Computer vision tests
```

## Backend of Application

The backend uses a modular, object-oriented architecture:
- **`configs/app/config_simulation.json` & `ConfigManager.m`**: JSON configuration schema and loader storing execution mode (`simulation` vs. live hardware), deployment-calibrated canonical washer RGB quantization values, washer qualification bounds (`area_min`, `area_max`, `color_threshold`, `max_washers: 5`), CV pipeline parameters, simulation actuation timings (`rotate_board_ms: 300`, `move_arm_ms: 300`, `activate_magnet_ms: 10`), and synthetic board geometry.
- **`configs/washer_algorithm/` (`config_template.json`, `config_template2.json`)**: Washer rearrangement algorithm board configuration files.
- **`GameState.m`**: Single source of truth for washer colors, board state, and circular linked list representations.
- **`BoardController.m` (`rotate_board.m`, `activate_magnet.m`, `move_arm.m`)**: Hardware control interface and simulation turntable engine.
- **`VisionSystem.m`**: CV board reader, washer qualification filter, and post-pickup/post-drop verification engine.
- **`MoveExecutor.m`**: Translates solver steps into physical `0°` turntable rotations, magnet/arm actuation, and step-by-step CV verification.

### Gamestate
The application should initialize the UI, Gamestate, and camera. 

The gamestate should contain the list of possible washer colors. All colors will refer to this list (such as for available quantization colors). By default, the current position will show not read.

When read state is pressed, the computer vision system will read the values and detect them all. If more than 6 washers are detected, an error should be thrown. The washers and their input positions should be automatically filled to the current position table (i.e. angle positions have washer colors filled in). Print warning to terminal if there are objects that don't qualify as washers that are detected. Only overlay detected washers onto stream. 

When Solve board is pressed, first verify that all of the new positions have been filled out. If they haven't, alert the user. If they have been, then use the algorithm to determine the board solution. The [Moving Pieces](#moving-pieces) dictates how to move the pieces. Once board is in new position, update the current state, and reset new state to default values in table

Print to terminal total solve time

### Moving Pieces
The algorithm determines which pieces on the board need to be moved, and in which order. 

The algorithm is run. It determines how to quickly move all of the points into their correct relative order.

To pick up or drop a washer, it needs to be at position 0 degrees. Therefore, for the next washer that needs to be moved, it needs to be rotated (the physical board actually rotates) to 0 degrees. Then a function needs to be called that picks it up. The position to where it then rotates is then moved to pos 0 degrees. A function that drops the washer is called. This cycle then repeats, using the algorithm's output to determine which washer needs to be rotated into position zero next.

The external functions `rotate_board`, `activate_magnet`, and `move_arm` delegate to `BoardController`. Simulation updates the virtual board; live control writes the running, connected Simulink model. Calls without a controller or active instance print diagnostics.

### Live actuator setup

Build and deploy the updated `SpringMotorModel_1_.slx` to the Arduino Mega 2560, then run and connect it in external mode before starting live control. Camera availability alone does not establish an actuator connection. Host parameter edits to a stopped or disconnected model do not command hardware; live commands reject those states.

The model requires the Arduino Simulink support package and the custom `Encoder_arduino` System object on the MATLAB path. That custom class is not included in this checkout; obtain the existing encoder implementation before compiling or deploying. Loading the saved model does not launch the app or initialize a camera or controller; its live `PreLoadFcn` has been removed. Load, build, deploy, run, and connect the model first, then explicitly launch `app('configs/app/config_main.json')` for live operation. Run `test_hardware_model_loading` for the controlled cold-load regression; it never builds, connects, or commands hardware.

| Command | Model target | Meaning |
| --- | --- | --- |
| `rotate_board(delta_deg)` | `Constant1` | Relative board rotation converted to an absolute commanded target |
| `move_arm('up')`, `move_arm('down')` | `Constant2` | Configured absolute servo angles; defaults 10 and 98 degrees |
| `move_arm(angle_deg)` | `Constant2` | Absolute servo angle from 0 to 180 degrees |
| `move_arm()` | `Constant2` | Default up position |
| `activate_magnet('on')` / `'off'` | `MagnetCommand` | Arduino digital pin 11 HIGH / LOW |

The saved board startup demand is `Constant1=0` degrees, the arm startup demand is `Constant2=10` degrees (up), and the magnet startup demand is `MagnetCommand=0` (off). These are software demands. Use `test_hardware_model_startup` to verify the values and selector routing, and `test_hardware_model_magnet_pin` to verify pin 11 and the `MagnetCommand` wire. Both tests read the saved archive directly. While the model is stopped and disconnected, `scripts/update_hardware_model.m` reapplies these values and enforces pin 11 on existing magnet outputs.

When the live app opens, it raises the arm, requests an absolute 0° board target using `Constant1`, waits for settling, and then captures the initial background. Startup stops before capture if an actuator command fails. The target uses the controller's current encoder reference. Simulation starts at 0° with randomized washer placement.

Board targets accumulate without wrapping: if `Constant1` is 120 degrees, requests of +60 and -30 write 180 and 150 degrees. The solver continues to use relative rotations. The servo remains on pin 9; the new magnet signal requires rebuilding and deploying the model.

Fractional corrections also accumulate without rounding or wrapping: a target of 359.5 degrees plus 1.25 becomes 360.75 degrees. The camera reference and wrapped vision angles do not reset this absolute commanded target, including when reference calibration crosses 0/360 degrees.

Application JSON files and `ConfigManager` expose:

```json
"arm_thresholds": { "up_deg": 10, "down_deg": 98 },
"hardware_timing": { "rotate_board_ms": 300, "move_arm_ms": 300 }
```

Arm endpoints must be distinct angles within 0–180 degrees. Hardware delays are independently configurable nonnegative milliseconds, separate from `simulation_timing`; zero disables a delay. Board and arm commands block after writing so the next operation waits for settling, including initial arm positioning. The initial 300 ms delays are provisional and require calibration on the actual mechanism; elapsed time does not measure target completion. Live failures stop the command sequence and report context.

See [Actuator Hardware Control](docs/okf/hardware/actuator_control.md) for the interface and bench verification checklist.

The executor verifies washer occupancy after pickup and drop-off. If the washer is confirmed at the source after a pickup, the executor verifies alignment again and retries. If vision misses an expected washer during a solve, it checks a fresh frame before deciding whether to continue. Configure these limits independently in the app JSON under `execution_retries`. The defaults are `pickup_retries: 2` and `vision_rechecks: 3`. Each value counts additional attempts at the current check, and setting it to `0` disables the corresponding retries.

Exhausted retries stop the solve and identify the phase, expected state, and retry count. The MATLAB terminal reports available observed and expected washer colors, layouts, counts, and alignment limits. Angles are reported in degrees, with a signed wrapped difference where a match is known. Unavailable angles or associations are marked explicitly.

### Testing
Because the physical board is currently not connected, replace the video stream and functions that adjust board with simulation (configured via `config_simulation.json`). The simulation has an empty board for the background image and places the default washers (`red`, `black`, `yellow`, `green`, `blue`, `empty`) in random configuration. Moving the board, as stated in [Moving Pieces](#moving-pieces), updates the simulation dynamically.


### Reference alignment and deployment settings

Both UIs draw a green radial reference and translucent slot notches labeled with slot number and relative angle. The origin stays at the image center. In `app`, drag the green line or its endpoint to adjust `board_geometry.reference_axis_deg`; the MATLAB terminal prints the new angle. Dragging updates calibration for this session and invalidates CURRENT CONFIG, so select **READ BOARD** again before solving. Target selections remain intact. Calibration is unavailable during a solve.

In `cv_tuner`, edit **Ref (deg)** to adjust the same reference without dragging. Cached detection angles and the inspector update immediately. Use **Colors / Save → Save Config** to persist the angle. Angles use x-right/y-down image coordinates: the reference endpoint is `[cx+r*cosd(ref), cy-r*sind(ref)]`, and slot `a` lies in direction `a-ref`.

Each `app_ui` option can be set independently in a deployment configuration.

```json
"app_ui": {
  "enable_background_capture": false,
  "enable_reference_drag": false,
  "enable_arm_toggle": false,
  "enable_alignment_vector": false
}
```

All four fields accept JSON booleans and are enabled in both supplied app configs. If omitted, capture and reference drag default to `true`, and the arm toggle and alignment vector default to `false`. Disabling capture hides the manual capture button. Disabling drag keeps the reference visible and fixed. The separate tuner retains its calibration controls and preserves deployment settings when saving. Background images are session-only.

The arm button requests the opposite endpoint from the last successful manual or solver arm command. It offers **Raise Arm** from an intermediate servo angle, keeps its label after a failed manual command, and is unavailable during a solve. Raise the arm before selecting **SOLVE BOARD**.

The alignment vector is a faint arrow from the qualified washer nearest 0° to its nearest point on the displayed reference segment. It uses the detections from the latest board read or alignment check, updates as the reference is dragged, and clears with the detection overlays when the background changes.

### Closed-loop board alignment

Before any planned rotation or transfer, `MoveExecutor` acquires and normalizes the initial board pose with the arm raised, including solutions with zero transfers. Initial acquisition permits each matched washer's wrapped angular residual strictly inside (-30, 30) degrees. Every expected washer must have exactly one color/angle match, every detection must be used, and all residuals must agree on a common offset within the configured tolerance. If a washer is missing, the executor rechecks fresh frames up to the configured limit. Persistent misses, extra washers, exact half-slot boundaries, ambiguous matches, and inconsistent geometry stop execution. This supports a common +25 or -25 degree offset accepted by READ BOARD's nearest-slot snap; it cannot recover arbitrary layout changes since the last read.

Before each pickup and drop-off, the executor captures a fresh settled frame and compares raw washer angles with the expected physical slots. The first preflight measurement uses the startup acquisition window. Later frames use standard association with the configured 20-degree limit. If association fails just after a nominal turn, the executor can recover from a unique, complete color-matched layout with a consistent shared offset and all matched differences strictly below 30 degrees in magnitude. Recovery can continue while the offset decreases and standard association remains unavailable. Empty drop-off slots are inferred from the remaining visible washers. A failed drop-alignment check leaves the arm raised and the washer held by the magnet.

Descent and final alignment require a valid standard match and an average absolute angular difference within `rotation_alignment.tolerance_deg`. The shipped hardware config uses 4 degrees and the simulation config uses 2 degrees. A qualified partial-washer centroid can exceed that limit individually while the average still passes. The vision fit separately checks the average absolute deviation around the shared rotation. Optional `fit_tolerance_deg` overrides that spread limit and defaults to the active `tolerance_deg` when omitted. The signed circular mean determines the correction direction and size, capped by `max_correction_deg` and limited to `max_corrections` commands. The default cap and budget are 10 degrees and three commands. An ideal +25-degree offset takes -10, -10, and -5 degree corrections, each followed by a fresh settled capture.

The executor learns separate additive `positive_bias_deg` and `negative_bias_deg` values from measured errors across nominal moves, excluding the starting residual and corrective commands. Successful transfers commit learned values; hardware configurations persist only those biases, preserving other JSON settings. Simulation and in-memory configurations do not automatically write calibration files. Reset both bias fields to zero to clear learning; recalibrate after camera/reference-axis or mechanical changes. Save failures produce a warning and leave the existing file intact.

Physical bench acceptance remains outstanding. Check motor and vision direction agreement, settling and capture timing, startup and in-motion offsets at +25 and -25 degrees, reference changes across 0/360, and physical pickup/drop alignment with a qualified partial-washer detection. Verify bounded convergence, repeated-move improvement in both directions, and calibration reload after restart. Drop alignment needs at least one visible landmark while a washer is held. Simulation renders fractional orientation relative to the configured reference axis and supports cumulative micro-adjustments.

### Closing during a solve

Closing the operator window requests sticky cancellation before timer, camera, and figure teardown. The executor checks at command, capture, alignment correction, callback, calibration-save, and completion boundaries. A command already issued finishes its settling and controller bookkeeping; the next command does not start. Closing during the initial UI yield also prevents execution. Cancellation is reported separately from solver failure and produces no successful execution report.

This is application cancellation, not an emergency stop. The last commanded arm and magnet state is retained: the arm can remain down and a held magnet can remain energized. There is no automatic drop, retract, or park. Inspect the mechanism and perform manual recovery before reopening the application; reopening alone does not establish physical position. A cancelled executor cannot be reused. Hardware-free regressions are in `test_execution_cancellation.m` and `test_app_cancellation.m`.

### Tuner motor authorization

Motor alignment requires an explicitly supplied existing live controller: `cv_tuner(cam_obj, config_path, board_controller)`. The two-argument calibration workflow remains available. The tuner never creates a controller or selects another session's controller. Synthetic images and camera fallbacks are inspection-only. **Move Motor** requires a successful real background capture, a fresh real **Read Image**, a qualified selected object with a finite angle, and a live controller. Camera/read/stream failures, background replacement, tuning or color/reference edits, and motor attempts invalidate the cached authorization; follow the displayed status. Successful motion needs a fresh **Read Image**; camera/background or command failures need background recapture and a fresh read. Accepted requests use `BoardController.rotate_board(-angle)` with the shared readiness checks, absolute target accumulation, and configured settling wait.
