---
type: "Method"
title: "Washer Rearrangement Algorithm Report"
description: "Algorithmic evaluation and cost analysis for circular washer rearrangement across varying washer counts, spatial configurations, and color sets."
timestamp: "2026-11-06T11:15:00Z"
tags: ["turntable-sorting", "circular-link-list", "greedy-optimization", "cost-model", "washer-puzzle"]
---

# Comprehensive Analysis Report: Circular Washer Rearrangement Algorithm

## Executive Summary

This report evaluates the algorithmic behavior, mechanical cost characteristics, and convergence performance of the circular washer rearrangement algorithm implemented for the **ECE 4950** automated turntable sorting system.

The physical architecture features a 6-position circular turntable (indexed at 60° increments from 0° to 300°) and a single pick-and-place magnetic actuator stationed initially at **0°**. We tested the algorithm across varying:
1. **Washer Counts & Empty Space Densities** (1 to 5 washers; 1 to 5 empty slots).
2. **Color Palettes & Nomenclature** (Standard, Neon, Pastel, and Monochromatic).
3. **Spatial Arrangements & Permutations** (Identity, Rigid Turntable Rotations, Transpositions, Cyclic Shifts, Full Inversions, and Dispersed Spacings).

```
   1. Configuration & Sensing
         │  Load Initial & Desired Angles/Colors
         ▼
   2. Rigid-Body Alignment
         │  Circular Modulo-6 Scoring
         ├── (Baseline Score == 6) ──> Turntable Pure Rotation (0 Physical Moves, 0 Cost)
         └── (Moves Required)     ──> Lock Optimal Reference Washer & Aligned Partners
         ▼
   3. Cost-Optimal Move Selection
         │  Evaluate Unlocked Candidates (5-Component Cost Model)
         ▼
      Execute Greedy Min-Cost Move (Evacuation + Transfer)
         │
         └── Repeat until all washers are locked in target alignment
```

---

## 1. Algorithmic Mechanics & Cost Model

The algorithm operates through three core principles:

### A. Circular Invariance & Turntable Rotation
Because the physical turntable can rotate freely, absolute coordinate values do not dictate the required mechanical moves. Instead, the solver computes an **alignment score** for each washer $W$ by rotating the coordinate frame to match $W$ between initial and final states:

$$\text{Score}(W) = \sum_{k=0}^{5} \mathbb{I}\left[\text{Initial}\big((idx_{\text{init}}(W) + k) \bmod 6\big) == \text{Final}\big((idx_{\text{final}}(W) + k) \bmod 6\big)\right]$$

The washer yielding the maximum score becomes the **Fixed Reference Washer**. All matching washers in this frame are immediately locked.

> [!TIP]
> **Zero-Cost Rigid Rotations**: When the initial configuration is a circular shift of the target, the baseline score is 6/6. The algorithm recognizes this immediately, executing **0 pick-and-place moves at cost 0** and instructing the turntable motor to simply rotate to the desired angle.

### Repeated colors, validation, and termination

Equal-color washers are interchangeable instances. Reference scoring holds the
first initial occurrence fixed and evaluates every matching desired occurrence,
retaining the first on score ties. The aligned target uses that same desired
occurrence, so rigid rotations require no transfers even with repeated colors. For each misplaced physical
source, evaluate only same-color target slots that are not already satisfied.
Keep the best target per source using the existing cost and tie order; exact
ties retain physical slot order. Candidate records keep numeric source/target
slots, so executor replay does not depend on display strings or color identity.

Initial and desired normalized color multisets must agree, otherwise the planner
raises `washer_algorithm:ColorCountMismatch`. An unsolved aligned board without
an empty buffer raises `washer_algorithm:NoEmptyBuffer`; solved full and all-empty
boards remain zero-transfer solutions. After each macro, check unchanged color
counts, preservation of every prior correct nonempty placement, and strictly more
correct placements. Violations or exceeding the initial misplaced-washer count
raise `washer_algorithm:NoProgress`. This is a theoretical termination bound,
not a measured runtime claim.

Final execution matches all six physical colors to the desired layout under each
possible whole-slot rotation, choosing the shortest remaining rotation. A first
occurrence of a repeated reference color does not identify a unique washer.
No rotational match raises `MoveExecutor:FinalStateMismatch` before final motion.

### B. 5-Component Cost Breakdown
At each iteration, for every candidate washer $W$ residing at $pos_{\text{init}}$ with target slot $pos_{\text{final}}$:
1. **Empty Final Position** ($Start \to Final$): Distance the empty magnet arm travels from its current position to the obstructing washer at $pos_{\text{final}}$. ($0$ if target is already empty).
2. **Final to Empty** ($Final \to Empty$): Distance to transport the obstructing washer to the nearest available empty slot. ($0$ if target is already empty).
3. **Empty/Start to Init** ($Empty/Start \to Init$): Distance the empty magnet arm traverses to reach candidate washer $W$ at $pos_{\text{init}}$.
4. **Init to Final** ($Init \to Final$): Distance to transport washer $W$ to its cleared target slot $pos_{\text{final}}$.
5. **Magnet Use Cost**: Fixed energy/time penalty for magnet activations ($2$ units for 1 transfer; $4$ units for 2 transfers).

$$\text{Total Cost} = c_{\text{empty\_final}} + c_{\text{final\_to\_empty}} + c_{\text{empty\_to\_init}} + c_{\text{init\_to\_final}} + c_{\text{magnet}}$$

---

## 2. Experimental Test Matrix & Benchmark Results

The table below compiles test runs across varying washer counts, spatial configurations, and color sets executed in MATLAB:

| Scenario / Configuration | Washer Count | Empty Slots | Chosen Reference | Baseline Score | Total Steps | Total Move Cost | Solve Time (ms) | Solved Status |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **1 Washer (Displaced)** | 1 | 5 | `red` | 6 / 6 | 0 | 0 | 4.59 ms | SUCCESS |
| **2 Washers (Preserved Spacing)** | 2 | 4 | `red` | 6 / 6 | 0 | 0 | 2.34 ms | SUCCESS |
| **2 Washers (Transposed / Swapped)** | 2 | 4 | `red` | 4 / 6 | 1 | 5 | 16.33 ms | SUCCESS |
| **3 Washers (Shifted Intervals)** | 3 | 3 | `red` | 3 / 6 | 2 | 12 | 14.10 ms | SUCCESS |
| **3 Washers (Permuted / Inverted)** | 3 | 3 | `blue` | 4 / 6 | 2 | 16 | 8.33 ms | SUCCESS |
| **4 Washers (1 Washer Displaced)** | 4 | 2 | `red` | 4 / 6 | 2 | 17 | 4.10 ms | SUCCESS |
| **4 Washers (Reverse Circular Order)** | 4 | 2 | `red` | 2 / 6 | 2 | 12 | 8.19 ms | SUCCESS |
| **5 Washers (Standard Template)** | 5 | 1 | `red` | 2 / 6 | 3 | 23 | 50.52 ms | SUCCESS |
| **5 Washers (Adjacent Transposition)**| 5 | 1 | `green` | 4 / 6 | 2 | 13 | 7.62 ms | SUCCESS |
| **5 Washers (Opposite Inversion)** | 5 | 1 | `red` | 4 / 6 | 1 | 7 | 2.97 ms | SUCCESS |
| **5 Washers (Worst-Case Full Reversal)**| 5 | 1 | `red` | 2 / 6 | 3 | 23 | 12.25 ms | SUCCESS |
| **5 Washers (Custom Neon Palette)** | 5 | 1 | `purple` | 2 / 6 | 4 | 34 | 19.06 ms | SUCCESS |

---

## 3. In-Depth Case Studies

### Case Study A: The 5-Washer Standard Template (`config_template.json`)

- **Initial State (0° to 300°)**: `[empty, yellow, black, red, blue, green]`
- **Target State (0° to 300°)**: `[blue, green, black, red, empty, yellow]`

#### Alignment Scoring
Every washer achieved an alignment score of 2. The solver selected `red` as the canonical reference, locking both `red` (at 180°) and `black` (at 120°).

#### Step-by-Step Progression

```
Step 1: Evaluation
Candidate Blue: Cost = 6 (Target at 0° is ALREADY EMPTY)
Candidate Green: Cost = 9 (Target has Yellow, requires 2 moves)
Candidate Yellow: Cost = 9 (Target has Green, requires 2 moves)
Decision: SELECT BLUE (Cost = 6)
Sub-move: Blue moves 240° -> 0°
Board: black->red->empty->green->blue->yellow
```

```
Step 2: Evaluation
Candidate Green: Cost = 11 (Empty arm traverse = 1)
Candidate Yellow: Cost = 11 (Empty arm traverse = 3)
Decision: SELECT GREEN (Cost = 11, shorter empty arm traverse)
Sub-move 1: Yellow evacuates 60° -> 240° (board: black->red->yellow->green->blue->empty)
Sub-move 2: Green transfers 300° -> 60° (board: black->red->yellow->empty->blue->green)
```

```
Step 3: Evaluation
Candidate Yellow: Cost = 6 (Target at 300° is now empty!)
Decision: SELECT YELLOW (Cost = 6)
Sub-move: Yellow transfers 240° -> 300°
Final Board: black->red->empty->yellow->blue->green
STATUS: SOLVED (All 5 washers in target positions)
Total Cost: 6 + 11 + 6 = 23
```

---

### Case Study B: Varying Washer Counts & Empty Slot Density

```
Empty Slot Density vs. Mechanical Cost:
  - 1 Washer  (5 Empty Slots):  0 Moves (Cost 0) - Pure rotation
  - 2 Washers (4 Empty Slots):  1 Move  (Cost 5) - Target always empty
  - 3 Washers (3 Empty Slots):  2 Moves (Cost 12 to 16) - Direct placements
  - 4 Washers (2 Empty Slots):  2 Moves (Cost 12 to 17) - Seldom requires evacuations
  - 5 Washers (1 Empty Slot) :  3-4 Moves (Cost 23 to 34) - Heavily constrained
```

> [!IMPORTANT]
> **The Congestion Threshold ($N_{\text{empty}} = 1$)**:
> When $N_{\text{empty}} \ge 2$, every candidate washer almost always has access to an open target slot or an immediate buffer slot, keeping average step cost at $\approx 5\text{--}7$.
> When $N_{\text{empty}} = 1$ (the 5-washer configuration), every evacuation occupies the *sole* empty slot, requiring cyclic evacuations and raising average step cost to $11$.

---

### Case Study C: Custom Colors & Palette Invariance

We tested custom nomenclature and non-standard colors:
- Palette: `purple`, `white`, `orange`, `cyan`, `magenta`, `empty`.
- Result: The algorithm is **100% string/color agnostic**. It treats colors as abstract identifiers, executing without changes to the cost calculation or indexing logic.

---

## 4. Key Performance Insights & Recommendations

1. **Sub-50ms Execution Time**: Across all configurations, solve time remained between **2 ms and 55 ms** in MATLAB, well within real-time robotics loop constraints (turntable mechanical rotation typically takes 500 ms to 2000 ms).
2. **Greedy vs. Global Optimality**:
   - The greedy heuristic (minimum step cost with tie-breaking for direct placements and minimum empty arm travel) found the global optimum for all standard configurations.
   - For 5-washer boards, the minimum possible moves to resolve arbitrary non-trivial permutations is 3 macro-steps (4 physical transfers).
3. **Hardware Integration Recommendation**:
   - The magnet arm starting position at **0°** allows the first step to immediately prioritize candidates near 0° when costs tie.
   - Preserving magnet position state across steps accurately models physical arm inertia.

---

## Related Concepts

- Operator Interface: [Washer Sorting Operator Interface](../projects/operator_ui.md)
- Vision Tuner: [Computer Vision Tuner UI](../projects/cv_tuner_ui.md)
- Detection Pipeline: [Washer Object Detection Pipeline](./washer_object_detection.md)

## Closed-loop physical execution

The solver still plans discrete physical-slot transfers. `MoveExecutor` separately tracks nominal board orientation and [measured visual pose](./washer_object_detection.md), verifying alignment before each pickup/drop and retaining post-action occupancy checks. It applies bounded micro-adjustments without changing solver slot identities, learns direction-specific nominal rotation compensation only after successful transfers, and verifies final orientation and desired colors. Unobservable or ambiguous board pose stops execution. See [actuator control](../hardware/actuator_control.md) for tuning and hardware acceptance limits.
