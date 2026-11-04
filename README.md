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

ticket 2:
- Create UI stub based on `example_ui.png`
- ?


Algorithm
- Tenants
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