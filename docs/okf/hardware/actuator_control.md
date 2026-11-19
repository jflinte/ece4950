---
type: Hardware
title: "Actuator Hardware Control"
description: "Simulink interfaces, arm calibration, and settling configuration for the board motor, servo arm, and electromagnet."
timestamp: "2026-11-18T01:18:23Z"
tags: ["arduino", "simulink", "motor-control", "electromagnet"]
resource: "../../../SpringMotorModel_1_.slx"
---

# Actuator Hardware Control

The [operator interface](../projects/operator_ui.md) executes [washer transfers](../methods/washer_rearrangement_algorithm.md) through `BoardController`. External MATLAB functions delegate to an explicit or active controller. Simulation changes virtual washer state; live actuation uses the Arduino Mega 2560 Simulink model `SpringMotorModel_1_`.

## Signal contract

| Actuator | Model signal | Physical output | Command semantics |
| --- | --- | --- | --- |
| Board motor | `Constant1` | Existing motor driver and encoder wiring | Absolute target in degrees |
| Magnetic arm | `Constant2` | Standard Servo Write, pin 9 | Absolute angle, 0–180 degrees |
| Electromagnet | `MagnetCommand` | Digital Output, pin 11 | 1 = HIGH/on; 0 = LOW/off |

The public `rotate_board(delta_deg)` API accepts relative motion because the executor plans relative rotations. Before a live command, read the current absolute target from Constant1 and add the delta. For example, a 120-degree target followed by +60 and -30 requests produces targets of 180 and 150 degrees. Do not wrap the hardware target at 360 degrees or replace it with the simulation's wrapped orientation. This is commanded position, not a measurement of encoder position.

Preserve fractional deltas: 359.5 degrees plus 1.25 becomes 360.75 degrees, and -359.5 minus 1.25 becomes -360.75 degrees. Camera reference calibration, including changes across 0/360, does not overwrite or reset `Constant1`. The saved model's board setpoint path and selector must continue to route this absolute target to the motor controller; wiring checks alone do not confirm motor/CV sign on the mechanism.

`move_arm('up')` and `move_arm('down')` use `arm_thresholds.up_deg` and `arm_thresholds.down_deg`, defaulting to 10 and 98 degrees. Numeric input is an absolute servo angle; omitted input defaults up. Numeric commands equal to the configured endpoints have the same simulation pickup behavior as named commands. Intermediate angles do not count as down. Endpoints must be distinct finite scalar angles within 0–180 degrees.

## Saved startup demands

The saved constants explicitly command board `Constant1=0` degrees, arm `Constant2=10` degrees (up), and `MagnetCommand=0` (off). Selector zero routes the board constant through input 3 of `Switch`; selector one selects the manual dashboard input. These are software demands, not measured physical pose or homing. Workspace assignments in `InitFcn` do not override literal block values.

`scripts/update_hardware_model.m` reapplies all three startup values and sets `Magnet Digital Output` to pin 11, including when the blocks already exist. It uses supported Simulink APIs while stopped and disconnected and saves without building or deploying. Existing output connections and other pin assignments are preserved. `test_hardware_model_startup` checks explicit archive values and selector routing, and `test_hardware_model_magnet_pin` independently checks pin 11 and the `MagnetCommand` wire. Both tests read the saved archive without loading the model. Controller integration tests check the matching neutral state and nonzero target accumulation.

## Connection and timing

Rebuild and deploy the updated model before live operation. It must be loaded, running, and connected in external mode; camera readiness does not prove actuator readiness. Check readiness before each write and after settling. A failed command aborts the sequence; a successful parameter write followed by a lost connection cannot undo motion already issued.

Compilation requires the Arduino Simulink support package and the existing custom `Encoder_arduino` System object on the MATLAB path. The custom class is absent from this checkout; model loading and saved-wiring checks are possible here, but diagram update and host compilation fail until that dependency is supplied. The saved model has no live `PreLoadFcn`: loading it does not start the app, create a controller, or initialize a camera. Load, build, deploy, run, and connect the model before explicitly starting `app('configs/app/config_main.json')`. `test_hardware_model_loading` first rejects any nonempty saved preload before attempting a guarded cold load, and verifies stopped/disconnected state, no operator UI or camera initialization, the existing active controller, and unchanged model bytes after close without saving. The one-time offline repair helper `scripts/remove_hardware_model_preload.py` removes only the exact former callback element and verifies all archive members with SHA-256 before replacement; it never loads the model.

The live app opts into an absolute zero target during controller initialization. It raises and settles the arm first, writes `Constant1=0` through the live readiness and settling checks, then captures the initial background. An actuator error stops the sequence before capture. The startup target uses the controller's current encoder reference. Standalone controller construction defaults to initial arm positioning only. A newly initialized simulation starts at zero with randomized washers.

The operator arm toggle uses `move_arm` and the same endpoint calibration and settling interval as solver commands. The last successful command determines the next requested endpoint. The app disables the toggle during a solve. See [operator UI settings](../projects/operator_ui.md#reference-calibration-and-deployment) for the arm toggle and alignment vector flags.

Configure `hardware_timing.rotate_board_ms` and `hardware_timing.move_arm_ms` independently in the application JSON or ConfigManager. Both initially default to 300 ms and accept finite nonnegative scalar values. Zero disables that wait. These are live settling intervals, independent of `simulation_timing`.

Board and arm calls block for their configured interval after writing, including initial up positioning. Sequential execution therefore waits for board motion before lowering the arm, for lowering before switching the magnet, and for raising before rotating again. The delays are a minimum scheduling contract, not closed-loop confirmation that motion completed.

## Verification and calibration

Automated command tests use injected backends and timing functions and must not energize physical hardware. Model verification checks the servo startup value, pin 11 wiring, and model compilation where supported. Simulation regressions exercise washer pickup/drop sequencing.

Bench verification remains necessary: confirm external-mode connectivity, board direction and angle accuracy, the up/down mechanical endpoints, and pin 11 HIGH/LOW behavior. Calibrate board and arm delays over the required travel range before normal use. The 300 ms defaults are provisional software defaults, not measured settling results.

With the board controller running at a nonzero target, confirm on the bench that opening the app raises the arm before requesting zero and that the board settles before the initial background frame is captured.

## Adaptive rotation alignment

`MoveExecutor` first acquires and normalizes board pose with the arm raised and nominal rotation zero, before any planned transfer or final rotation, including zero-transfer solutions. The initial measurement alone permits each matching washer's wrapped residual strictly inside (-30, 30) degrees. The [vision pipeline](../methods/washer_object_detection.md) requires unique, complete color/angle matching and common-offset consistency within tolerance. Execution stops before nominal movement or descent if rechecks leave landmarks missing, or if landmarks are extra, ambiguous, or inconsistent.

After initial acquisition, standard association uses the configured 20-degree limit. A failed association after a nominal rotation can use shared-offset recovery when the full color-matched layout identifies one coherent orientation within the half-slot bound. Corrections oppose the estimated rotation and use a fresh settled frame after each command. Descent requires a valid standard association and an average absolute difference across the matched washer angles within the active `tolerance_deg`. Failed drop alignment preserves the held washer and raised arm.

When post-pickup vision confirms the washer remains at the source, the executor can make up to `execution_retries.pickup_retries` additional attempts, with a default of two. It checks alignment again, turns off the magnet with the arm raised, and repeats the pickup. Missing-detection rechecks capture fresh frames and issue no actuator commands. Exhaustion stops execution. See the [vision recheck rules](../methods/washer_object_detection.md#closed-loop-pose-verification).

The shipped hardware JSON uses an alignment tolerance of 4 degrees and allows four corrections. Simulation uses 2 degrees and allows three corrections. Both use a 20-degree association limit and a 10-degree cap per correction. The optional `fit_tolerance_deg` controls the average angular spread around the fitted rotation and falls back to the active alignment tolerance. The learning rate is 0.2 and the compensation bound is 10 degrees. Direction-specific biases load from the active configuration. Learning subtracts the pre-move residual from the first post-move residual, preventing initial board offset from being learned as motor error. Corrective commands do not train the nominal bias.

Only a transfer passing its post-drop check commits learned values. Hardware saves re-read the latest JSON and replace only the two learned biases; simulation/in-memory configurations do not automatically persist them. Reset both biases to zero after mechanical or reference calibration changes. Persistence failures warn and preserve the previous file.

Physical bench acceptance remains outstanding. Verify initial acquisition at +25 and -25 degrees, motor/CV sign, settling, correction convergence, reference changes across 0/360, actual pickup/drop tolerance, repeated-move improvement in both directions, and calibration reload. At the default correction bounds an ideal +25-degree offset needs -10, -10, then -5 degree corrections. Automated simulation results and saved-model wiring checks do not establish physical accuracy. No Simulink signal contract changes are required.

## Cooperative execution cancellation

`MoveExecutor.request_cancel()` is idempotent and sticky. Closing the [operator UI](../projects/operator_ui.md) requests it before camera/timer/figure teardown. Checks surround actuator calls and captures, correction iterations, frame callbacks, bias persistence, and success reporting. A command already issued retains the existing `BoardController` completion contract: finish its settling wait, readiness check, command-log entry, and commanded-state bookkeeping before the executor raises `MoveExecutor:Cancelled`. No next ordinary command starts. Cancellation cannot undo an issued target or interrupt the physical motion already requested.

Recovery preserves the current commanded arm and magnet state, including a lowered arm or energized magnet holding a washer. No automatic drop, retract, final rotation, or park is issued. The operator must inspect and manually recover the mechanism; opening a new UI does not measure physical pose. This is application cancellation rather than an emergency stop. A cancelled transfer commits no candidate rotation biases. Previously completed transfers retain their calibration commits. Hardware-free boundary tests and an injected live-command wait verify software sequencing; they do not establish physical stopping behavior.

## CV tuner alignment

The [CV tuner](../projects/cv_tuner_ui.md) accepts an existing live controller only through its optional third argument and delegates alignment to `rotate_board(-angle)`. It does not construct a controller or consult the active singleton. Synthetic/fallback images, failed/stale observations, unqualified selections, and nonfinite angles cannot authorize requests. Each motor attempt consumes the current detection. Successful motion requires a fresh real Read Image and can reuse the real empty-board reference. Camera/background or command failures require a real background recapture and fresh detection. The shared controller retains responsibility for live readiness, absolute target accumulation, settling, and failure logs.
