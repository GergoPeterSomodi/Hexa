## The highlight of a hex on the map: the selected hex and the order cursor of a selected army, drawn as a code-made hexagon (a soft
## gold fill, an optional glow, a warm brown ink line under a gold line) at z 86, so it stands under the army tokens (88), the war
## marks (89), the badges and the points bars, never over them. The colours are Tokens' MAP_HEX_* and MAP_SELECT (high contrast
## has its own set); the lines keep their on-screen width through the camera's zoom. Display only: MapScene sets the selected hex
## and MapArmies the cursor; nothing here reads the game.
class_name HexHighlight
extends Node2D

const LAYER_Z := 86
const NO_HEX := Vector2i(-9999, -9999)
## Line widths in screen px at the camera's zoom: the ink under the gold line, and the glow rings of the cursor.
const EDGE_PX := 5.0
const LINE_PX := 2.4
const THIN_EDGE_PX := 4.0
const THIN_LINE_PX := 1.8
const GLOW_PX: Array[float] = [15.0, 9.5]
## How far in from the hex's corners the line runs (a share of the hex's size), so a ring never sits on the shared edge.
const INSET := 0.94
## The most and least map px a screen px is (a far zoom thickens the lines up to this, a close one thins them down to this).
const PX_MAX := 3.0
const PX_MIN := 0.5

const STANDARD: Dictionary[String, Color] = {
	"MAP_HEX_EDGE": Tokens.MAP_HEX_EDGE, "MAP_HEX_GLOW": Tokens.MAP_HEX_GLOW, "MAP_HEX_FILL": Tokens.MAP_HEX_FILL,
	"MAP_SELECT": Tokens.MAP_SELECT,
}

var _view: TileMapView = null
var _selected := NO_HEX
var _cursor := NO_HEX
var _zoom := 1.0
var _high_contrast := false


func _init() -> void:
	z_index = LAYER_Z
	name = &"HexHighlight"


## Takes the tile view whose centres place the hexagons.
func setup(view: TileMapView) -> void:
	_view = view


## The selected hex (NO_HEX: none).
func set_selected(hex: Vector2i) -> void:
	if hex != _selected:
		_selected = hex
		queue_redraw()


## The army's order cursor (NO_HEX: none); it is drawn over the selected hex's highlight when both are on one hex.
func set_cursor(hex: Vector2i) -> void:
	if hex != _cursor:
		_cursor = hex
		queue_redraw()


func selected_hex() -> Vector2i:
	return _selected


func cursor_hex() -> Vector2i:
	return _cursor


## The camera's zoom: the lines keep their width on the screen.
func set_zoom(zoom: float) -> void:
	if not is_equal_approx(zoom, _zoom):
		_zoom = zoom
		queue_redraw()


## The high-contrast set of colours (accessibility/high_contrast) instead of the standard one.
func set_high_contrast(on: bool) -> void:
	if on != _high_contrast:
		_high_contrast = on
		queue_redraw()


## One colour of the set in use (MAP_HEX_EDGE, MAP_HEX_GLOW, MAP_HEX_FILL or MAP_SELECT).
func colour(key: String) -> Color:
	return Tokens.HIGH_CONTRAST[key] if _high_contrast else STANDARD[key]


func _draw() -> void:
	if _view == null:
		return
	if _selected != NO_HEX:
		_draw_hex(_selected, false)
	if _cursor != NO_HEX:
		_draw_hex(_cursor, true)


## One hexagon: the fill, the glow rings of a cursor, the ink line, the gold line.
func _draw_hex(hex: Vector2i, cursor: bool) -> void:
	var px := clampf(1.0 / maxf(_zoom, 0.01), PX_MIN, PX_MAX)
	var centre := _view.centre_of(hex)
	var ring := PackedVector2Array()
	for corner: Vector2 in BorderLines.HEX_CORNERS:
		ring.append(centre + corner * INSET)
	ring.append(ring[0])
	draw_colored_polygon(ring.slice(0, 6), colour("MAP_HEX_FILL"))
	if cursor:
		for width: float in GLOW_PX:
			draw_polyline(ring, colour("MAP_HEX_GLOW"), width * px, true)
	draw_polyline(ring, colour("MAP_HEX_EDGE"), (EDGE_PX if cursor else THIN_EDGE_PX) * px, true)
	draw_polyline(ring, colour("MAP_SELECT"), (LINE_PX if cursor else THIN_LINE_PX) * px, true)
