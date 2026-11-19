---
type: "Log"
title: "Research Change Log"
description: "Chronological research bundle changes."
timestamp: "2026-10-29T17:28:03Z"
---

# Research Change Log

- 2026-10-29T17:28:03Z: Initialize OKF bundle for ECE 4950

- 2026-11-04T23:02:13Z: Added washer_object_detection method and cv_tuner_ui project concepts for Issue #1

- 2026-11-06T11:21:00Z: Added washer rearrangement algorithm analysis report (docs/okf/methods/washer_rearrangement_algorithm.md)

- 2026-11-07T02:00:58Z: Add Washer Sorting Operator Interface (app.m) and GameState circular linked list representations for Issue #3

- 2026-11-07T02:13:06Z: Add Washer Sorting Operator Interface (app.m) and GameState circular linked list representations for Issue #3

- 2026-11-09T15:00:00Z: Simplify operator UI (app.m) with BOARD CONFIGURATION / BOARD CONTROL headers, dynamic Select Washer dropdown, deterministic autofill, and terminal solver output for Issue #3

- 2026-11-10T23:25:00Z: Updated operator_ui.md with Issue #5 modular OOP backend, JSON config, 0-degree piece movement, CV verification, and simulation mode

- 2026-11-12T20:55:37Z: Document CV tuner configuration and calibration saving

- 2026-11-12T21:11:27Z: Move CV tuner color editor and save control to a popup

- 2026-11-13T17:45:34Z: Documented actuator control, absolute model targets, pin 11 magnet output, and configurable live settling delays (issue #9)

- 2026-11-13T19:40:02Z: Documented operator background capture workflow, session reference synchronization, synthetic behavior, and solve guard (Issue #11).

- 2026-11-16T14:03:32Z: Documented radial alignment overlays, calibration interactions, and deployment UI flags for issue #13

- 2026-11-16T17:18:29Z: Document closed-loop board alignment and adaptive rotation tuning

- 2026-11-17T13:44:47Z: Document initial board pose acquisition and reference/Simulink verification

- 2026-11-17T18:36:27Z: Issue #22: removed live model preload; documented explicit app launch after target readiness and guarded hardware-free cold-load verification.

- 2026-11-17T18:38:38Z: Documented sticky solve cancellation on operator window closure, issued-command completion, retained arm/magnet state, and manual recovery (#24).

- 2026-11-17T18:39:00Z: Document duplicate-color placement invariants and full-layout executor final rotation (#25)

- 2026-11-17T21:37:25Z: Issue #30: distinguish deliberate backend simulation fixtures from shipped deployment calibration and constructor defaults.

- 2026-11-17T21:52:23Z: Issue #28: preserve singleton detected-object normalization alongside existing detection arrays and board representations.

- 2026-11-17T21:53:43Z: Documented fail-closed CV tuner motor authorization and explicit existing live controller contract (#23).

- 2026-11-17T21:57:25Z: Clarified tuner motion consumes detections while retaining successful real background; failures require recapture (#23).

- 2026-11-17T22:05:32Z: Recorded tuner acquisition epochs, fixed-resolution provenance, and shared-controller observation invalidation (#23).

- 2026-11-17T23:30:17Z: Issue #29: preserve numeric two-column board angles in either column order, reject malformed numeric angles explicitly, and retain empty numeric color cells beside explicit angles and existing nearest-slot/vector/UI contracts.

- 2026-11-17T23:32:03Z: Issue #20: saved explicit neutral board zero, arm ten, and magnet-off startup demands; normalize existing constants and add archive-only startup/controller regressions. Verified software contract only; physical bench acceptance and Encoder_arduino dependency remain outstanding.

- 2026-11-17T23:35:04Z: Issue #26: documented implicit and empty-argument tuner saves preserving shared defaults, unique per-session files, and explicit-path updates.

- 2026-11-18T01:18:12Z: Document tuner struct camera startup acquisition

- 2026-11-18T01:18:23Z: Issue #21 corrected the saved magnet output to digital pin 11, normalized existing outputs, and added independent archive and isolated helper regressions.

- 2026-11-18T21:59:10Z: Issue #42 documented arm-first startup zeroing, operator arm and alignment display settings, and board-read and solve diagnostics.

- 2026-11-18T22:41:07Z: Issue #44 documented shared-offset recovery and configured average absolute alignment tolerance.

- 2026-11-18T23:13:12Z: Document solve feedback and automatic board reread for issue #46

- 2026-11-18T23:41:57Z: Document configurable washer pickup retries and vision rechecks for issue #48
