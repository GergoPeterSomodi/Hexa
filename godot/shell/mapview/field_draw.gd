## Draws the plain fields of one hex (docs/design/map/map-blend-spec.md 4.4; the owner's order of 2026-12-04: the plain fields, made
## in the engine so they match the blend and the objects). The recipe (FieldLook) says the pattern, turn, density and crop; the
## farm objects come from FieldScatter. Every mark is a flat colour from one palette, a thin line in the map's one INK (the common
## ink of docs/design/map/map-art-standard.md 3), and the common contact shade to the south-east (the light is from the north-west). Called from FieldChunk._draw only,
## so a chunk is drawn once and kept by the engine until its hexes change: no work per frame.
class_name FieldDraw
extends RefCounted

## The one crop palette, by FieldLook crop number: wheat, straw, green crop, dark green, ploughed, fallow.
const PALETTE: Array[Color] = [
	Color8(200, 176, 104), Color8(214, 198, 142), Color8(152, 176, 98),
	Color8(122, 150, 86), Color8(160, 132, 100), Color8(184, 160, 116),
]
const INK := Color8(52, 44, 46)
const HEDGE := Color8(88, 116, 58)
const FENCE := Color8(120, 96, 66)
const FURROW := Color8(140, 116, 88, 110)
const SHADE := Color8(30, 50, 30, 46)
const TIMBER := Color8(168, 120, 84)
const ROOF := Color8(120, 80, 60)
const STONE := Color8(150, 146, 134)
const WATER := Color8(64, 80, 92)
## A plot area is this share of the hex, moved and turned a little from seed: the blended ground shows round it, so no hex edge
## can be traced in a field (the owner's first test, 2026-12-04).
## Inside the hex's flat-side apothem (42 px on the diagonals): a plot never reaches a neighbour, even with its halo.
const REGION_PX := 34.0
const REGION_POINTS := 16
## A plot edge is softened by a paler halo this wide (map px): at most 1 px (map-art-standard 3), so the edge is crisp.
const HALO_PX := 1.0
const HALO_ALPHA := 0.3
## Plot edges and small marks: 0.5 map px, opaque INK (map-art-standard 3, small things).
const INK_PX := 0.5
const ELLIPSE_STEPS := 12


## One hex: its pattern, then its objects (triples from FieldScatter), with `centre` the hex's centre in map px.
static func draw_hex(on: CanvasItem, rec: PackedInt32Array, objects: PackedInt32Array, centre: Vector2) -> void:
	var inner := region_polygon(centre, rec)
	var kind := int(rec[FieldLook.R_KIND])
	match kind:
		FieldLook.KIND_STRIPS:
			_strips(on, centre, rec, inner, false)
		FieldLook.KIND_HEDGED_STRIPS:
			_strips(on, centre, rec, inner, true)
		FieldLook.KIND_PATCHWORK:
			_patchwork(on, centre, rec, inner)
		FieldLook.KIND_ORCHARD:
			_orchard(on, centre, rec, inner)
		FieldLook.KIND_HEDGED_MEADOW:
			_meadow(on, centre, rec, inner)
		FieldLook.KIND_FURROWS:
			_furrows(on, centre, rec, inner)
		FieldLook.KIND_FENCED_PASTURE:
			_pasture(on, centre, rec, inner)
		FieldLook.KIND_TERRACES:
			_terraces(on, centre, rec, inner)
		_:
			pass
	var k := 0
	while k + 2 < objects.size():
		_object(on, objects[k], centre + Vector2(float(objects[k + 1]), float(objects[k + 2])))
		k += 3


## The plot area of a hex: a lumpy blob near the middle (never a hex: a hex edge would show in the field), moved a few px and
## lumpier from the seed (map px). The blended ground shows all round it.
static func region_polygon(centre: Vector2, rec: PackedInt32Array) -> PackedVector2Array:
	var s := int(rec[FieldLook.R_SEED])
	var shift := Vector2(float(s % 5) - 2.0, float((s >> 4) % 5) - 2.0)
	var out := PackedVector2Array()
	for k: int in REGION_POINTS:
		var a := TAU * float(k) / float(REGION_POINTS) + float(s % 7) * 0.05
		var j := float((s >> ((k * 3) % 13)) & 7) / 7.0
		var r := REGION_PX * (0.9 + 0.14 * j)
		out.append(centre + shift + Vector2(cos(a) * r, sin(a) * r * 0.92))
	return out


## A point in the frame of a turned pattern: x along `dir`, y along `perp`, from the centre.
static func _at(centre: Vector2, dir: Vector2, perp: Vector2, x: float, y: float) -> Vector2:
	return centre + dir * x + perp * y


static func _frame(rec: PackedInt32Array) -> PackedVector2Array:
	var a := float(rec[FieldLook.R_TURN]) * PI / 6.0
	return PackedVector2Array([Vector2(cos(a), sin(a)), Vector2(-sin(a), cos(a))])


static func _seed_bits(rec: PackedInt32Array, shift: int) -> int:
	return (int(rec[FieldLook.R_SEED]) >> (shift % 12)) & 7


## A plot of `poly` in colour `colour`, clipped to the hex, with the ink line round each piece.
static func _plot(on: CanvasItem, poly: PackedVector2Array, inner: PackedVector2Array, colour: Color, ink := true) -> void:
	for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, inner):
		for grown: PackedVector2Array in Geometry2D.offset_polygon(piece, HALO_PX):
			on.draw_colored_polygon(grown, Color(colour.r, colour.g, colour.b, HALO_ALPHA))
		on.draw_colored_polygon(piece, colour)
	if ink:
		_edge_lines(on, poly, inner, INK, INK_PX)


## The plot's own edges inside the region, as open lines (the region's edge is never drawn).
static func _edge_pieces(poly: PackedVector2Array, inner: PackedVector2Array) -> Array[PackedVector2Array]:
	var closed := poly.duplicate()
	closed.append(poly[0])
	return Geometry2D.intersect_polyline_with_polygon(closed, inner)


static func _edge_lines(on: CanvasItem, poly: PackedVector2Array, inner: PackedVector2Array, colour: Color, width: float) -> void:
	for line: PackedVector2Array in _edge_pieces(poly, inner):
		on.draw_polyline(line, colour, width, true)


static func _outline(on: CanvasItem, piece: PackedVector2Array, colour: Color, width: float) -> void:
	var closed := piece.duplicate()
	closed.append(piece[0])
	on.draw_polyline(closed, colour, width, true)


static func _lighter(colour: Color) -> Color:
	return colour.lerp(Color.WHITE, 0.16)


## Long strips across the turn; `hedged` puts a hedge line between them instead of an ink edge.
static func _strips(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array, hedged: bool) -> void:
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var n := 4 + 2 * int(rec[FieldLook.R_DENSITY])
	var w := 112.0 / float(n)
	var crop := PALETTE[int(rec[FieldLook.R_CROP])]
	for i: int in n:
		var b0 := -56.0 + float(i) * w
		var b1 := b0 + w
		var start := -72.0 + float(_seed_bits(rec, i)) * 1.5
		var poly := PackedVector2Array([_at(centre, dir, perp, start, b0), _at(centre, dir, perp, 72.0, b0),
			_at(centre, dir, perp, 72.0, b1), _at(centre, dir, perp, start, b1)])
		var colour := crop if i % 2 == 0 else _lighter(crop)
		_plot(on, poly, inner, colour, not hedged)
	if hedged:
		for i: int in n + 1:
			var b := -56.0 + float(i) * w
			var line := PackedVector2Array([_at(centre, dir, perp, -72.0, b), _at(centre, dir, perp, 72.0, b)])
			for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line, inner):
				on.draw_polyline(piece, HEDGE, 1.4, true)


## A grid of small blocks in a few crops, staggered row to row, as on a patchwork of smallholdings.
static func _patchwork(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array) -> void:
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var rows := 2 + (int(rec[FieldLook.R_DENSITY]) >> 1)
	var crop := int(rec[FieldLook.R_CROP])
	var seed := int(rec[FieldLook.R_SEED])
	for r: int in rows:
		for c: int in 4:
			var x0 := -58.0 + float(c) * 29.0 + float((r % 2) * 14) - 14.0 + float(_seed_bits(rec, r * 4 + c)) * 0.6
			var y0 := -40.0 + float(r) * 27.0
			var colour := PALETTE[posmod(crop + (r * 4 + c) * 2 + (seed >> (c + r)) % 2, PALETTE.size())]
			var poly := PackedVector2Array([_at(centre, dir, perp, x0 + 1.5, y0 + 1.5), _at(centre, dir, perp, x0 + 27.0, y0 + 1.5),
				_at(centre, dir, perp, x0 + 27.0, y0 + 24.0), _at(centre, dir, perp, x0 + 1.5, y0 + 24.0)])
			_plot(on, poly, inner, colour)


## Tree rows over a green base: dark dots in rows, each with a light top-left highlight.
static func _orchard(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array) -> void:
	on.draw_colored_polygon(inner, Color(PALETTE[2].r, PALETTE[2].g, PALETTE[2].b, 0.35))
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var rows := 3 + int(rec[FieldLook.R_DENSITY])
	var seed := int(rec[FieldLook.R_SEED])
	for r: int in rows:
		var y := -46.0 + float(r) * (92.0 / float(rows - 1 if rows > 1 else 1))
		for k: int in 9:
			var x := -64.0 + float(k) * 16.0 + float((r % 2) * 8) + float((seed >> (r + k)) & 3) - 1.5
			var p := _at(centre, dir, perp, x, y)
			if not Geometry2D.is_point_in_polygon(p, inner):
				continue
			_ellipse(on, p + Vector2(1.6, 1.4), 4.6, 3.6, SHADE, false)
			_ellipse(on, p, 4.2, 4.0, PALETTE[3], true)
			on.draw_circle(p + Vector2(-1.3, -1.3), 1.3, _lighter(PALETTE[2]))


## Three or four plots, each with a hedge round it: the meadow look of the wetter land.
static func _meadow(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array) -> void:
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var seed := int(rec[FieldLook.R_SEED])
	var crop := PALETTE[int(rec[FieldLook.R_CROP])]
	var plots := [[-38.0, -30.0, 36.0, 24.0], [4.0, -28.0, 38.0, 30.0], [-30.0, 2.0, 40.0, 22.0], [8.0, 8.0, 32.0, 28.0]]
	for i: int in plots.size():
		var q: Array = plots[i]
		var j := float((seed >> (i * 3)) & 3) - 1.5
		var x0: float = q[0] + j
		var y0: float = q[1] + j
		var poly := PackedVector2Array([_at(centre, dir, perp, x0, y0), _at(centre, dir, perp, x0 + float(q[2]), y0),
			_at(centre, dir, perp, x0 + float(q[2]), y0 + float(q[3])), _at(centre, dir, perp, x0, y0 + float(q[3]))])
		var colour := crop if i % 2 == 0 else PALETTE[2]
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, inner):
			on.draw_colored_polygon(piece, colour)
		_edge_lines(on, poly, inner, HEDGE, 1.4)


## A ploughed field: dark furrows across the turn over the brown earth.
static func _furrows(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array) -> void:
	on.draw_colored_polygon(inner, PALETTE[4].lerp(Color.WHITE, 0.3))
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var spacing := 6.5 if int(rec[FieldLook.R_DENSITY]) == 0 else 5.0
	var k := -14
	while float(k) * spacing < 62.0:
		var b := float(k) * spacing
		var poly := PackedVector2Array([_at(centre, dir, perp, -72.0, b - 0.45), _at(centre, dir, perp, 72.0, b - 0.45),
			_at(centre, dir, perp, 72.0, b + 0.45), _at(centre, dir, perp, -72.0, b + 0.45)])
		_plot(on, poly, inner, FURROW, false)
		k += 1


## Two fenced pastures, the fence a line with posts along the plot edges.
static func _pasture(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array) -> void:
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var split := -4.0 + float(_seed_bits(rec, 2)) * 2.0
	var lanes := [[-72.0, split, PALETTE[2]], [split + 5.0, 72.0, PALETTE[3]]]
	for lane: Array in lanes:
		var a: float = lane[0]
		var b: float = lane[1]
		var poly := PackedVector2Array([_at(centre, dir, perp, -60.0, a + 2.0), _at(centre, dir, perp, 60.0, a + 2.0),
			_at(centre, dir, perp, 60.0, b - 2.0), _at(centre, dir, perp, -60.0, b - 2.0)])
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, inner):
			on.draw_colored_polygon(piece, lane[2])
		for line: PackedVector2Array in _edge_pieces(poly, inner):
			on.draw_polyline(line, FENCE, 1.4, true)
			_posts(on, line)


## Posts along an open fence line, about every 9 px.
static func _posts(on: CanvasItem, line: PackedVector2Array) -> void:
	for k: int in line.size() - 1:
		var a := line[k]
		var b := line[k + 1]
		var n := maxi(1, roundi(a.distance_to(b) / 9.0))
		for s: int in n:
			on.draw_circle(a.lerp(b, float(s) / float(n)), 1.1, FENCE)


## Terraces: bands that follow the ground in a long wave across the turn.
static func _terraces(on: CanvasItem, centre: Vector2, rec: PackedInt32Array, inner: PackedVector2Array) -> void:
	var fr := _frame(rec)
	var dir := fr[0]
	var perp := fr[1]
	var n := 3 + int(rec[FieldLook.R_DENSITY])
	var h := 100.0 / float(n)
	var phase := float(_seed_bits(rec, 1)) * 0.7
	var crop := PALETTE[int(rec[FieldLook.R_CROP])]
	for k: int in n:
		var y0 := -50.0 + float(k) * h
		var top := PackedVector2Array()
		var bottom := PackedVector2Array()
		for s: int in 15:
			var x := -70.0 + float(s) * 10.0
			var wave := 3.0 * sin(x * 0.09 + phase)
			top.append(_at(centre, dir, perp, x, y0 + wave))
			bottom.append(_at(centre, dir, perp, x, y0 + h + wave))
		bottom.reverse()
		var poly := top + bottom
		var colour := crop if k % 2 == 0 else _lighter(crop)
		_plot(on, poly, inner, colour, false)
		for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(top, inner):
			on.draw_polyline(piece, INK, INK_PX, true)


## A soft ellipse; `ink` adds the ink line round it.
static func _ellipse(on: CanvasItem, c: Vector2, rx: float, ry: float, colour: Color, ink: bool) -> void:
	var pts := PackedVector2Array()
	for s: int in ELLIPSE_STEPS:
		var t := TAU * float(s) / float(ELLIPSE_STEPS)
		pts.append(c + Vector2(cos(t) * rx, sin(t) * ry))
	on.draw_colored_polygon(pts, colour)
	if ink:
		_outline(on, pts, INK, INK_PX)


## One farm object at p: its contact shade first, then the piece.
static func _object(on: CanvasItem, kind: int, p: Vector2) -> void:
	_ellipse(on, p + Vector2(2.0, 1.5), 7.0, 3.2, SHADE, false)
	match kind:
		FieldScatter.HAYSTACK:
			_ellipse(on, p + Vector2(0.0, -1.0), 6.0, 4.6, PALETTE[1], true)
			_ellipse(on, p + Vector2(-1.5, -2.2), 2.6, 1.8, _lighter(PALETTE[1]), false)
		FieldScatter.SHED:
			var body := PackedVector2Array([p + Vector2(-4.5, -1.0), p + Vector2(4.5, -1.0), p + Vector2(4.5, 5.5), p + Vector2(-4.5, 5.5)])
			on.draw_colored_polygon(body, TIMBER)
			_outline(on, body, INK, INK_PX)
			var roof := PackedVector2Array([p + Vector2(-5.5, -1.0), p + Vector2(0.0, -7.0), p + Vector2(5.5, -1.0)])
			on.draw_colored_polygon(roof, ROOF)
			_outline(on, roof, INK, INK_PX)
		FieldScatter.WELL:
			_ellipse(on, p, 4.0, 3.0, STONE, true)
			_ellipse(on, p, 2.0, 1.4, WATER, false)
		_:
			on.draw_line(p + Vector2(-7.0, 3.0), p + Vector2(7.0, -3.0), FURROW, 4.2, true)
			on.draw_line(p + Vector2(-7.0, 3.0), p + Vector2(7.0, -3.0), PALETTE[5], 2.4, true)
