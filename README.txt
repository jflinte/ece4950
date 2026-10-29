initialization:
- uifigure (game)
- uifigure (debugging)
- gamestate
- camera

ui figure (game): 
- read state
	- Use computer vision to find all washers, their colors, and their angles
	- Automatically fill tables values with this data (6 total positions, 5 total washers)
- choose new positions
	- Use drop down table to select new washer positions (color and angle)? is this actually the way I want to go? Think about this more
- move to new position
	- Use algorithm to determine optimal path position
	- Follow algorithm, (move to correct position, drop magnet, pick up magnet, move to new position, drop magnet)
	- Verify new position
- Display total time


ui figure (debugging):
- displays camera stream, with horizontal line for lining up gameboard
- displays background image
- displays current image with overlaid object centroids