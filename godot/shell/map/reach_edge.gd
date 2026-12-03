## The dashed edge of the selected army's reach (z 85: over the reach fill and the route, under the hex highlight (86) and the
## tokens (88)). Only the hex sides between a reach hex and a hex outside it are drawn, as short dashes of a thin dark ink line, like a
## hand-drawn route on a parchment map, over a faint pale line so it still reads on forest. This season's area gets the full
## dashes, the next season's area (the paler fill) shorter, thinner, fainter ones; a side both share is drawn once. Both maps show
## it: the reach fill under it is the same tile layer in the tile view and on the drawn map. The sides are built when the reach
## changes (set_areas, clear); a zoom change only lays the dashes again, as they keep their size on the screen. Each side's dashes
## are spread evenly with half a gap at both ends, so the pattern runs on regularly round a corner. Display only: it reads no game,
## the caller gives the hexes and the map's neighbour rule.
class_name ReachEdge
extends Node2D

const LAYER_Z := 85
## Dash length, gap and ink width in screen px at zoom 1; the pale line under the ink is wider.
const DASH_PX := 6.0
const GAP_PX := 4.0
const INK_PX := 2.0
const UNDER_PX := 3.5
## How far in from the hex side (toward the hex centre) the dashes run, in screen px, so they never sit on a border line; the
## hex side is 44 map px from the centre.
const INSET_PX := 4.0
const APOTHEM := 44.2
## The next season's edge: the share of the sizes and of the alpha.
const NEXT_SIZE := 0.8
const NEXT_ALPHA := 0.75
const PX_MAX := 3.0
const PX_MIN := 0.5

const STANDARD: Dictionary[String, Color] = {
	"MAP_REACH_EDGE": Tokens.MAP_REACH_EDGE, "MAP_REACH_EDGE_UNDER": Tokens.MAP_REACH_EDGE_UNDER,
}

var _view: TileMapView = null
var _season := PackedVector2Array()  # three points (map px) a side: its two corners and its hex's centre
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
	var taken: Dictionary[Vector2i, bool] = {}
	for i: int in range(0, _season.size(), 3):
		taken[_key(_season[i], _season[i + 1])] = true
	_next = _sides(next_cells, map, taken)  # a side both areas share is drawn once, by this season's dashes
	queue_redraw()


func clear() -> void:
	if _season.is_empty() and _next.is_empty():
		return
	_season = PackedVector2Array()
	_next = PackedVector2Array()
	queue_redraw()


## How many edge sides this season's (or, with `next`, the next season's) area has.
func side_count(next: bool = false) -> int:
	return roundi(float((_next if next else _season).size()) / 3.0)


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
func _sides(cells: Array, map: MapData, skip: Dictionary[Vector2i, bool] = {}) -> PackedVector2Array:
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
			var from := centre + BorderLines.HEX_CORNERS[pair.x]
			var to := centre + BorderLines.HEX_CORNERS[pair.y]
			if skip.has(_key(from, to)):
				continue
			out.append(from)
			out.append(to)
			out.append(centre)
	return out


## Side `index` of this season's (or the next season's) edge as it is drawn at the current zoom: its two ends, moved in toward
## the hex's centre (for tests and tools).
func drawn_side(index: int, next: bool = false) -> PackedVector2Array:
	var sides := _next if next else _season
	return _inset(sides[index * 3], sides[index * 3 + 1], sides[index * 3 + 2], _px())


## The middle of a side in whole map px: the same side from either hex gives one key.
func _key(from: Vector2, to: Vector2) -> Vector2i:
	return Vector2i(((from + to) * 0.5).round())


## The two ends of a side moved toward the hex's centre by INSET_PX screen px: a shorter parallel segment, and the sides of one
## hex still meet at their corners.
func _inset(from: Vector2, to: Vector2, centre: Vector2, px: float) -> PackedVector2Array:
	var keep := maxf(0.0, 1.0 - INSET_PX * px / APOTHEM)
	return PackedVector2Array([centre.lerp(from, keep), centre.lerp(to, keep)])


func _px() -> float:
	return clampf(1.0 / maxf(_zoom, 0.01), PX_MIN, PX_MAX)


func _draw() -> void:
	var px := _px()
	var ink := colour("MAP_REACH_EDGE")
	var under := colour("MAP_REACH_EDGE_UNDER")
	_dashes(_next, Color(ink, ink.a * NEXT_ALPHA), Color(under, under.a * NEXT_ALPHA), px, NEXT_SIZE)
	_dashes(_season, ink, under, px, 1.0)


## The dashes along each side, spread evenly so each side starts and ends with half a gap.
func _dashes(sides: PackedVector2Array, ink: Color, under: Color, px: float, size: float) -> void:
	var step := (DASH_PX + GAP_PX) * px * size
	var dash := DASH_PX * px * size
	for i: int in range(0, sides.size(), 3):
		var inner := _inset(sides[i], sides[i + 1], sides[i + 2], px)
		var from := inner[0]
		var to := inner[1]
		var count := maxi(1, roundi(from.distance_to(to) / step))
		var slot := 1.0 / float(count)
		var half := minf(dash / from.distance_to(to), slot * 0.8) * 0.5
		for n: int in count:
			var mid := (float(n) + 0.5) * slot
			var a := from.lerp(to, mid - half)
			var b := from.lerp(to, mid + half)
			draw_line(a, b, under, UNDER_PX * px * size, true)
			draw_line(a, b, ink, INK_PX * px * size, true)
