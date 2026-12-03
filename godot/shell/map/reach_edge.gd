## The dotted edge of the selected army's reach (z 85: over the reach fill and the route, under the hex highlight (86) and the
## tokens (88)). Only the hex sides between a reach hex and a hex outside it are drawn, as a row of round dots in a dark green ink
## over a lighter dot, so it reads on green land, forest and sea. This season's area gets the full dots, the next season's area
## (the paler fill) smaller, fainter ones. Both maps show it: the reach fill under it is the same tile layer in the tile view and
## on the drawn map. The sides are built when the reach changes (set_areas, clear); a zoom change only lays the dots again, as the
## dots keep their size on the screen. Display only: it reads no game, the caller gives the hexes and the map's neighbour rule.
class_name ReachEdge
extends Node2D

const LAYER_Z := 85
## Dot width and the gap between two dots, in screen px at zoom 1; the light dot under the dark one is wider.
const DOT_PX := 2.5
const UNDER_PX := 4.5
const GAP_PX := 5.0
## The next season's edge: the share of the dot sizes and of the ink's alpha.
const NEXT_SIZE := 0.7
const NEXT_ALPHA := 0.6
const PX_MAX := 3.0
const PX_MIN := 0.5

const STANDARD: Dictionary[String, Color] = {
	"MAP_REACH_EDGE": Tokens.MAP_REACH_EDGE, "MAP_REACH_EDGE_UNDER": Tokens.MAP_REACH_EDGE_UNDER,
}

var _view: TileMapView = null
var _season := PackedVector2Array()  # pairs of points (map px): the two ends of each edge side
var _next := PackedVector2Array()
var _zoom := 1.0
var _high_contrast := false


func _init() -> void:
	z_index = LAYER_Z
	name = &"ReachEdge"


func setup(view: TileMapView) -> void:
	_view = view


## Builds the sides around the two areas (arrays of hexes; `map` gives the neighbours) and draws them.
func set_areas(season_cells: Array, next_cells: Array, map: MapData) -> void:
	_season = _sides(season_cells, map)
	_next = _sides(next_cells, map)
	queue_redraw()


func clear() -> void:
	if _season.is_empty() and _next.is_empty():
		return
	_season = PackedVector2Array()
	_next = PackedVector2Array()
	queue_redraw()


## How many edge sides this season's (or, with `next`, the next season's) area has.
func side_count(next: bool = false) -> int:
	return (_next if next else _season).size() >> 1


func set_zoom(zoom: float) -> void:
	if zoom > 0.0 and not is_equal_approx(zoom, _zoom):
		_zoom = zoom
		queue_redraw()


func set_high_contrast(on: bool) -> void:
	if on != _high_contrast:
		_high_contrast = on
		queue_redraw()


func colour(key: String) -> Color:
	return Tokens.HIGH_CONTRAST[key] if _high_contrast else STANDARD[key]


## The sides (point pairs, map px) between a hex of `cells` and a hex outside them.
func _sides(cells: Array, map: MapData) -> PackedVector2Array:
	var out := PackedVector2Array()
	if _view == null or map == null:
		return out
	var inside: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		inside[cell] = true
	for cell: Vector2i in cells:
		var centre := _view.centre_of(cell)
		for d: int in 6:
			if inside.has(map.neighbour(cell, d)):
				continue
			var pair := HexGrid.EDGE_CORNERS[d]
			out.append(centre + BorderLines.HEX_CORNERS[pair.x])
			out.append(centre + BorderLines.HEX_CORNERS[pair.y])
	return out


func _draw() -> void:
	var px := clampf(1.0 / maxf(_zoom, 0.01), PX_MIN, PX_MAX)
	var ink := colour("MAP_REACH_EDGE")
	var under := colour("MAP_REACH_EDGE_UNDER")
	_dots(_next, Color(ink, ink.a * NEXT_ALPHA), Color(under, under.a * NEXT_ALPHA), px, NEXT_SIZE)
	_dots(_season, ink, under, px, 1.0)


## A row of dots along each side, spread evenly so both corners of a side carry one half gap.
func _dots(sides: PackedVector2Array, ink: Color, under: Color, px: float, size: float) -> void:
	var step := (DOT_PX + GAP_PX) * px
	for i: int in range(0, sides.size(), 2):
		var from := sides[i]
		var to := sides[i + 1]
		var count := maxi(1, roundi(from.distance_to(to) / step))
		for n: int in count:
			var at := from.lerp(to, (float(n) + 0.5) / float(count))
			draw_circle(at, UNDER_PX * 0.5 * px * size, under)
			draw_circle(at, DOT_PX * 0.5 * px * size, ink)
