---
type: Hardware
title: "Actuator Hardware Control"
description: "Simulink interfaces, arm calibration, and settling configuration for the board motor, servo arm, and electromagnet."
timestamp: "2026-11-13T00:00:00Z"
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

`move_arm('up')` and `move_arm('down')` use `arm_thresholds.up_deg` and `arm_thresholds.down_deg`, defaulting to 10 and 98 degrees. Numeric input is an absolute servo angle; omitted input defaults up. Numeric commands equal to the configured endpoints have the same simulation pickup behavior as named commands. Intermediate angles do not count as down. Endpoints must be distinct finite scalar angles within 0–180 degrees.

## Connection and timing

Rebuild and deploy the updated model before live operation. It must be loaded, running, and connected in external mode; camera readiness does not prove actuator readiness. Check readiness before each write and after settling. A failed command aborts the sequence; a successful parameter write followed by a lost connection cannot undo motion already issued.

Compilation requires the Arduino Simulink support package and the existing custom `Encoder_arduino` System object on the MATLAB path. The custom class is absent from this checkout; model loading and saved-wiring checks are possible here, but diagram update and host compilation fail until that dependency is supplied. The model retains its existing `PreLoadFcn` (`app`); loading it opens the default simulation UI.

Configure `hardware_timing.rotate_board_ms` and `hardware_timing.move_arm_ms` independently in the application JSON or ConfigManager. Both initially default to 300 ms and accept finite nonnegative scalar values. Zero disables that wait. These are live settling intervals, independent of `simulation_timing`.

Board and arm calls block for their configured interval after writing, including initial up positioning. Sequential execution therefore waits for board motion before lowering the arm, for lowering before switching the magnet, and for raising before rotating again. The delays are a minimum scheduling contract, not closed-loop confirmation that motion completed.

## Verification and calibration

Automated command tests use injected backends and timing functions and must not energize physical hardware. Model verification checks the servo startup value, pin 11 wiring, and model compilation where supported. Simulation regressions exercise washer pickup/drop sequencing.

Bench verification remains necessary: confirm external-mode connectivity, board direction and angle accuracy, the up/down mechanical endpoints, and pin 11 HIGH/LOW behavior. Calibrate board and arm delays over the required travel range before normal use. The 300 ms defaults are provisional software defaults, not measured settling results.

## Adaptive rotation alignment

`MoveExecutor` adds visual feedback after the existing settling interval and before each arm descent. The [vision pipeline](../methods/washer_object_detection.md) estimates signed board-pose error from visible washers. Corrections oppose the measured residual, are individually bounded, and stop after the configured retry limit. Missing or conflicting evidence aborts instead of lowering the arm. Failed drop alignment preserves the held washer and raised arm; recovery requires inspection.

Application JSON `rotation_alignment` defaults are provisional: tolerance 2 degrees, association limit 20 degrees, at most 3 corrections of at most 10 degrees, learning rate 0.2, and compensation bound 10 degrees. Direction-specific positive/negative biases begin at zero. Nominal slot orientation, measured residual, and unwrapped actuator targets remain distinct. Learning subtracts the pre-move residual from the first post-move residual, preventing initial board offset from being learned as motor error. Corrective commands do not train the nominal bias.

Only a transfer passing its post-drop check commits learned values. Hardware saves re-read the latest JSON and replace only the two learned biases; simulation/in-memory configurations do not automatically persist them. Reset both biases to zero after mechanical or reference calibration changes. Persistence failures warn and preserve the previous file.

Bench verification must confirm motor/CV sign, settling, correction convergence, actual pickup/drop tolerance, repeated-move improvement in both directions, and calibration reload. Automated simulation results do not establish physical accuracy. No Simulink signal contract changes are required.
