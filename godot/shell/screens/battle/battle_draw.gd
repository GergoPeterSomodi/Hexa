## Code drawing shared by the battle window's widgets: rounded boxes, dashed borders, and the type sign of an arm. A sign
## tells the families apart by shape alone (upright pikes, a crossbow, a horse's head, a gun on its wheel), on the country's
## colour, so no family is told by colour. Static; the caller gives every colour.
class_name BattleDraw
extends RefCounted

const CORNER_STEPS := 4
const CURVE_STEPS := 6
## A sign's drawing area in its own units: the mockup's viewBox (-2 -1 36 34).
const SIGN_ORIGIN := Vector2(-2.0, -1.0)
const SIGN_AREA := Vector2(36.0, 34.0)
const SIGN_RADIUS := 5.0
const DASH_PX := 5.0
## A sign's ground is darkened to at most this relative luminance, so the pale glyph reads on any country's colour.
const GROUND_MAX_LUMINANCE := 0.2


## The outline of a rectangle with round corners, clockwise from the top left.
static func rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var out := PackedVector2Array()
	if r <= 0.5:
		return PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0.0), rect.end,
			rect.position + Vector2(0.0, rect.size.y)])
	var centres: Array[Vector2] = [rect.position + Vector2(r, r), Vector2(rect.end.x - r, rect.position.y + r),
		rect.end - Vector2(r, r), Vector2(rect.position.x + r, rect.end.y - r)]
	for corner: int in 4:
		var from := PI + corner * PI * 0.5
		for step: int in CORNER_STEPS + 1:
			var angle := from + PI * 0.5 * step / CORNER_STEPS
			out.append(centres[corner] + Vector2(cos(angle), sin(angle)) * r)
	return out


## A filled round box with a border (no border for a width of 0 or less).
static func box(on: CanvasItem, rect: Rect2, radius: float, ground: Color, border: Color, width: float = 1.0) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var points := rounded(rect, radius)
	if ground.a > 0.0:
		on.draw_colored_polygon(points, ground)
	if width > 0.0 and border.a > 0.0:
		var line := rounded(rect.grow(-width * 0.5), radius)
		line.append(line[0])
		on.draw_polyline(line, border, width, true)


## A dashed border along a rectangle.
static func dashed(on: CanvasItem, rect: Rect2, colour: Color, width: float) -> void:
	var r := rect.grow(-width * 0.5)
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i: int in 4:
		on.draw_dashed_line(corners[i], corners[(i + 1) % 4], colour, width, DASH_PX, true, true)


## A country's colour as a sign's ground: the same hue, dark enough for the glyph.
static func ground_of(colour: Color) -> Color:
	var out := colour
	for step: int in 12:
		if Tokens.relative_luminance(out) <= GROUND_MAX_LUMINANCE:
			break
		out = out.darkened(0.12)
	return out


## The type sign of a family (BattleTiles.FAMILIES) in the square `rect`. `ground` is the country's colour; `inks` holds
## "glyph", "rim" and "ink" (the outline). An unknown family is drawn as foot.
static func sign_of(on: CanvasItem, rect: Rect2, family: StringName, ground: Color, inks: Dictionary) -> void:
	var glyph: Color = inks["glyph"]
	var edge: Color = inks["ink"]
	box(on, rect, SIGN_RADIUS, ground_of(ground), edge, 1.0)
	box(on, rect.grow(-1.0), SIGN_RADIUS - 1.0, Color.TRANSPARENT, inks["rim"] as Color, 1.0)
	var scale := minf(rect.size.x / SIGN_AREA.x, rect.size.y / SIGN_AREA.y)
	var offset := rect.position + (rect.size - SIGN_AREA * scale) * 0.5 - SIGN_ORIGIN * scale
	on.draw_set_transform(offset, 0.0, Vector2(scale, scale))
	match family:
		&"shot":
			_crossbow(on, glyph, edge)
		&"horse":
			_horse(on, glyph, edge)
		&"guns":
			_gun(on, glyph, edge)
		_:
			_pikes(on, glyph, edge)
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A line drawn twice: a dark edge under a pale core.
static func _doubled(on: CanvasItem, points: PackedVector2Array, width: float, glyph: Color, edge: Color) -> void:
	on.draw_polyline(points, edge, width + 2.6, true)
	for end: Vector2 in [points[0], points[points.size() - 1]]:
		on.draw_circle(end, (width + 2.6) * 0.5, edge)
	on.draw_polyline(points, glyph, width, true)


static func _filled(on: CanvasItem, points: PackedVector2Array, glyph: Color, edge: Color) -> void:
	on.draw_colored_polygon(points, glyph)
	var line := points.duplicate()
	line.append(points[0])
	on.draw_polyline(line, edge, 1.6, true)


static func _pikes(on: CanvasItem, glyph: Color, edge: Color) -> void:
	for shaft: Array in [[8.0, 11.0], [16.0, 9.0], [24.0, 11.0]]:
		_doubled(on, PackedVector2Array([Vector2(shaft[0], 29.0), Vector2(shaft[0], shaft[1])]), 2.4, glyph, edge)
	_filled(on, PackedVector2Array([Vector2(8, 3), Vector2(11.4, 11), Vector2(4.6, 11)]), glyph, edge)
	_filled(on, PackedVector2Array([Vector2(16, 1.5), Vector2(19.4, 9.5), Vector2(12.6, 9.5)]), glyph, edge)
	_filled(on, PackedVector2Array([Vector2(24, 3), Vector2(27.4, 11), Vector2(20.6, 11)]), glyph, edge)


static func _crossbow(on: CanvasItem, glyph: Color, edge: Color) -> void:
	var bow := PackedVector2Array()
	for step: int in CURVE_STEPS * 2 + 1:
		var t := float(step) / (CURVE_STEPS * 2)
		bow.append(Vector2(3, 19).lerp(Vector2(16, 2), t).lerp(Vector2(16, 2).lerp(Vector2(29, 19), t), t))
	_doubled(on, bow, 3.4, glyph, edge)
	_doubled(on, PackedVector2Array([Vector2(3, 19), Vector2(16, 23), Vector2(29, 19)]), 0.8, glyph, edge)
	_doubled(on, PackedVector2Array([Vector2(16, 9), Vector2(16, 30)]), 3.2, glyph, edge)
	_filled(on, PackedVector2Array([Vector2(16, 0.5), Vector2(20.5, 9), Vector2(11.5, 9)]), glyph, edge)


static func _horse(on: CanvasItem, glyph: Color, edge: Color) -> void:
	var points := PackedVector2Array([Vector2(9, 30), Vector2(9, 26)])
	_curve(points, Vector2(10, 22), Vector2(15, 21), Vector2(16.5, 17))
	_curve(points, Vector2(14, 19), Vector2(11, 18.5), Vector2(9.5, 21))
	_curve(points, Vector2(7, 23), Vector2(3.5, 20.5), Vector2(4.5, 17.5))
	points.append_array(PackedVector2Array([Vector2(11, 8), Vector2(12.5, 2), Vector2(16, 5.5)]))
	_curve(points, Vector2(24, 6), Vector2(28, 13), Vector2(26, 22))
	points.append(Vector2(25.5, 30))
	_filled(on, points, glyph, edge)
	on.draw_circle(Vector2(15, 11), 1.7, edge)


## Adds the cubic curve from the last point to `to`.
static func _curve(points: PackedVector2Array, a: Vector2, b: Vector2, to: Vector2) -> void:
	var from := points[points.size() - 1]
	for step: int in range(1, CURVE_STEPS + 1):
		points.append(from.bezier_interpolate(a, b, to, float(step) / CURVE_STEPS))


static func _gun(on: CanvasItem, glyph: Color, edge: Color) -> void:
	_filled(on, PackedVector2Array([Vector2(3.5, 13.5), Vector2(26, 3.5), Vector2(30.5, 13.5), Vector2(8, 23.5)]), glyph,
		edge)
	on.draw_circle(Vector2(14, 22), 8.0, glyph)
	on.draw_arc(Vector2(14, 22), 8.0, 0.0, TAU, 24, edge, 1.8, true)
	for spoke: Array in [[Vector2(14, 15), Vector2(14, 29)], [Vector2(7, 22), Vector2(21, 22)],
			[Vector2(9, 17), Vector2(19, 27)], [Vector2(19, 17), Vector2(9, 27)]]:
		on.draw_line(spoke[0], spoke[1], edge, 1.5, true)
	on.draw_circle(Vector2(14, 22), 2.2, edge)
