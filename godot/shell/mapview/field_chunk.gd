## One block of the plain fields: a chunk of CHUNK_COLS x CHUNK_ROWS hexes drawn by FieldDraw in map px. Its _draw runs only when
## FieldLayer asks for a redraw (a hex of the chunk was discovered), so the engine keeps the drawn commands and nothing is
## redone per frame. A hex the viewer does not know is not drawn (fog: nothing for an unknown hex, spec F2).
class_name FieldChunk
extends Node2D

var map: MapData = null
var seed_value := 0
## The viewer's discovered bytes, one a hex (the layer's array; replaced, never edited).
var known := PackedByteArray()
var col0 := 0
var row0 := 0
var cols := 0
var rows := 0


func setup(p_map: MapData, p_seed: int, p_col0: int, p_row0: int, p_cols: int, p_rows: int) -> void:
	map = p_map
	seed_value = p_seed
	col0 = p_col0
	row0 = p_row0
	cols = p_cols
	rows = p_rows


func _draw() -> void:
	if map == null:
		return
	for row: int in range(row0, mini(row0 + rows, map.rows)):
		for col: int in range(col0, mini(col0 + cols, map.cols)):
			var hex := Vector2i(col, row)
			var i := map.index_of(hex)
			if i < 0 or i >= known.size() or known[i] == 0:
				continue
			var rec := FieldLook.recipe(map, seed_value, hex)
			if not FieldLook.has_fields(rec):
				continue
			FieldDraw.draw_hex(self, rec, FieldScatter.of_hex(map, rec, hex), MapTiles.cell_centre(hex))
