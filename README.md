# ECE 4950

## Ideas
- Show angle positions on ui (like unit circle)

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
- **Right Panel (`BOARD CONTROL`)**:
  - Live camera stream (or synthetic turntable) with reference alignment overlay, `READ BOARD` button, and `SOLVE BOARD` button.
  - While the board is being solved, `SOLVE BOARD` greys out and switches text to `SOLVING...` for visual feedback.
  - Circular linked list state representations and step-by-step solver progress are printed directly to the MATLAB terminal.

### Circular Linked List Representations
- Managed in `GameState.m` via `to_circular_linked_list` and `update_linked_lists`.
- Bidirectional cyclic links (`next`, `prev`) wrapping cyclically between slot 1 and slot 6.
- Arrow-chain generation (`ll.chain` and `ll.get_chain_from(ref, mode)`), matching the algorithm's relative reference representations (e.g. `black->red->blue->green->empty->yellow`).

### Running the Interface & Tests
```matlab
% Launch Operator Interface (auto-detects webcam, falls back to synthetic)
[fig, gs] = app();
[fig, gs] = app('synthetic'); % Explicit synthetic turntable mode

% Run automated test suites
test_ui_and_linked_list;           % Unit and integration tests for Issue #3
test_washer_algorithm;             % Solver regression tests
runtests('test_image_processing'); % Computer vision tests
```
