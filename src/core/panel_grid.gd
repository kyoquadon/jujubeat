class_name PanelGrid
extends RefCounted
## The 4x4 panel layout shared by every input device and every chart.
## Panels are numbered 0..15, left to right, top to bottom:
##    0  1  2  3
##    4  5  6  7
##    8  9 10 11
##   12 13 14 15

const SIZE := 4
const COUNT := SIZE * SIZE

## Default keyboard layout. The hardware controller will send these same keys
## as a USB keyboard, so the game never needs to know which device is in use.
const DEFAULT_KEYS: Array[int] = [
	KEY_1, KEY_2, KEY_3, KEY_4,
	KEY_Q, KEY_W, KEY_E, KEY_R,
	KEY_A, KEY_S, KEY_D, KEY_F,
	KEY_Z, KEY_X, KEY_C, KEY_V,
]


static func index_of(row: int, col: int) -> int:
	if row < 0 or row >= SIZE or col < 0 or col >= SIZE:
		return -1
	return row * SIZE + col


static func row_of(index: int) -> int:
	return index / SIZE


static func col_of(index: int) -> int:
	return index % SIZE


## Maps a point inside a square board of side `board_size` (origin top-left)
## to a panel index, or -1 if the point falls outside the board or in a gap.
static func panel_at(point: Vector2, board_size: float, gap: float = 0.0) -> int:
	if board_size <= 0.0:
		return -1
	if point.x < 0.0 or point.y < 0.0 or point.x >= board_size or point.y >= board_size:
		return -1
	var cell := board_size / SIZE
	var col := int(point.x / cell)
	var row := int(point.y / cell)
	var local := Vector2(point.x - col * cell, point.y - row * cell)
	var half_gap := gap * 0.5
	if local.x < half_gap or local.y < half_gap or local.x > cell - half_gap or local.y > cell - half_gap:
		return -1
	return index_of(row, col)


static func panel_for_key(keycode: int, keys: Array[int] = DEFAULT_KEYS) -> int:
	return keys.find(keycode)
