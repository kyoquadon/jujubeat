class_name ChartNote
extends RefCounted
## One note of a chart. A hold note has `length` > 0 beats and a tail position.

var panel := 0          ## 0..15, see PanelGrid
var beat := 0.0         ## head position in beats
var length := 0.0       ## hold length in beats, 0 for a tap
var tail_pos := -1      ## memon `p` (0..5) for holds, -1 for taps
var time := 0.0         ## head time in seconds on the audio timeline
var end_time := 0.0     ## tail time in seconds (equals `time` for taps)
var index := -1         ## position in Chart.notes (time order)


func is_hold() -> bool:
	return length > 0.0


## Panel where a hold's tail starts, or -1 for a tap.
func tail_panel() -> int:
	return tail_panel_for(panel, tail_pos) if is_hold() else -1


## memon 1.0.0 `p`: 0..2 are the other three cells of the note's row, left to
## right; 3..5 are the other three cells of its column, top to bottom (S13).
static func tail_panel_for(p_panel: int, pos: int) -> int:
	if pos < 0 or pos > 5 or p_panel < 0 or p_panel >= PanelGrid.COUNT:
		return -1
	var row := PanelGrid.row_of(p_panel)
	var col := PanelGrid.col_of(p_panel)
	var others: Array[int] = []
	for k in PanelGrid.SIZE:
		if pos < 3 and k != col:
			others.append(PanelGrid.index_of(row, k))
		elif pos >= 3 and k != row:
			others.append(PanelGrid.index_of(k, col))
	return others[pos % 3]
