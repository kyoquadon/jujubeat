class_name TileGrid
extends Control
## A square 4x4 grid of NeonTiles, laid out like the play board so menus feel
## like the cabinet. Tiles are numbered 0..15 like panels. Pressing a panel
## key (the player's key map) presses the matching tile, so a USB controller
## can drive the menus too.

signal tile_pressed(index: int)

var gap := 8.0
var tiles: Array[NeonTile] = []
var key_map: PanelKeyMap


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in PanelGrid.COUNT:
		var t := NeonTile.new()
		t.wave_phase = (PanelGrid.row_of(i) + PanelGrid.col_of(i)) * 0.55
		t.pressed.connect(func(): tile_pressed.emit(i))
		add_child(t)
		tiles.append(t)
	resized.connect(_layout)
	_layout()


func tile(i: int) -> NeonTile:
	return tiles[i]


## Plays the entrance on every tile in a diagonal wave from the top-left,
## the way the cabinet's panels light up in sequence.
func cascade() -> void:
	for i in tiles.size():
		tiles[i].appear((PanelGrid.row_of(i) + PanelGrid.col_of(i)) * 0.045)


## Clears every tile back to blank.
func clear() -> void:
	for t in tiles:
		t.title = ""
		t.subtitle = ""
		t.badge = ""
		t.icon = null
		t.accent = Neon.CYAN
		t.selected = false
		t.disabled = false
		t.blank = true


## Sets a tile in one call. Any field left out is cleared.
func set_tile(i: int, title: String, subtitle := "", badge := "", icon_tex: Texture2D = null,
		accent := Neon.CYAN) -> NeonTile:
	var t := tiles[i]
	t.blank = false
	t.disabled = false
	t.selected = false
	t.title = title
	t.subtitle = subtitle
	t.badge = badge
	t.icon = icon_tex
	t.accent = accent
	return t


func _layout() -> void:
	var side := minf(size.x, size.y)
	var cell := side / PanelGrid.SIZE
	var origin := (size - Vector2(side, side)) * 0.5
	for i in tiles.size():
		var t := tiles[i]
		t.position = origin + Vector2(PanelGrid.col_of(i), PanelGrid.row_of(i)) * cell + Vector2(gap, gap) * 0.5
		t.size = Vector2(cell - gap, cell - gap)


func _unhandled_key_input(event: InputEvent) -> void:
	if key_map == null or not is_visible_in_tree():
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	var panel := key_map.panel_for(k.physical_keycode)
	if panel == -1:
		panel = key_map.panel_for(k.keycode)
	if panel != -1:
		tiles[panel].activate()
		get_viewport().set_input_as_handled()
