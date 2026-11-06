# ECE 4950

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

ticket 3:
- Create UI stub based on `example_ui.png`
- Layout
    - Far left: Possible washer positions
    - Middle: Current washer positions (populated from read)

Assumptions:
- There are no duplicate color washers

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
