## Draws the mountains of one hex from its MountainLook plan (docs/design/map/map-art-standard.md sections 3 to 5). A spine is one
## continuous range: its peaks' silhouettes join into one skyline (the upper envelope of the peaks), the valleys between them are filled
## by the range's body, and the crest line runs along the skyline. Two tones with a hint of gradient, one light from the upper left, the
## shade on the lower right; snowcaps follow the crest; hill masses off the crest are domes; scree at the foot; one contact shadow to the
## lower right. Ink is the common INK: the crest line 1.5 px, a mass's outline 1.0 px, scree and small marks 0.5 px. Vector drawing in
## map px, crisp at any zoom (the standard's 2x texel rule is for painted sprites; a code-drawn picture has no texels).
class_name MountainDraw
extends RefCounted

const INK := Color(52.0 / 255.0, 44.0 / 255.0, 46.0 / 255.0)
const SHADOW := Color(30.0 / 255.0, 50.0 / 255.0, 30.0 / 255.0, 46.0 / 255.0)
const SNOW_LIT := Color(242.0 / 255.0, 245.0 / 255.0, 250.0 / 255.0)
const SNOW_SHADE := Color(204.0 / 255.0, 212.0 / 255.0, 230.0 / 255.0)
const CREST_WIDTH := 1.5
const MASS_WIDTH := 1.0
const SMALL_WIDTH := 0.5
## The skyline is sampled every this many map px across a range.
const STEP := 2.0
## A valley between two peaks dips to this share of the mean peak height under the spine.
const SADDLE_DIP := 0.14
## The range's body goes this far under the spine (map px), so the foot of the range meets the ground.
const BODY_FOOT := 3.0
## The snowline lies this share of the mean height under the spine's own line.
const SNOW_CAP := 0.42
## Only the peaks this tall (map px) take a snowcap.
const SNOW_MIN_H := 22.0


## The lit and the shade colour of a ramp (MapTiles' palette in the standard, section 5).
static func ramp_colours(ramp: int) -> Array[Color]:
	match ramp:
		MountainLook.RAMP_ROCK:
			return [_rgb(172, 162, 138), _rgb(122, 114, 100)]
		MountainLook.RAMP_HIGH:
			return [_rgb(182, 168, 150), _rgb(124, 112, 100)]
	return [_rgb(132, 166, 86), _rgb(92, 128, 70)]


## Draws one hex's mountains on `canvas` with its centre at `centre` (map px). An empty plan draws nothing.
static func draw_hex(canvas: CanvasItem, plan: Dictionary, centre: Vector2) -> void:
	if int(plan["kind"]) == MountainLook.NONE:
		return
	var colours := ramp_colours(int(plan["ramp"]))
	var masses := _masses(plan["peaks"] as PackedInt32Array, centre)
	var bumps := _masses(plan["bumps"] as PackedInt32Array, centre)
	var spine := _points(plan["spine"] as PackedInt32Array, centre)
	var scree := _points(plan["scree"] as PackedInt32Array, centre)
	for m: Dictionary in masses + bumps:
		_shadow(canvas, m)
	for p: Vector2 in scree:
		canvas.draw_line(p - Vector2(2.0, 0.0), p + Vector2(2.0, 0.0), INK, SMALL_WIDTH, true)
		canvas.draw_circle(p + Vector2(0.0, -1.0), 1.2, colours[0])
	bumps.sort_custom(_by_base_y)
	for m: Dictionary in bumps:
		_dome(canvas, m, colours)
	if int(plan["main"]) > 0 and spine.size() >= 2:
		_range(canvas, masses, spine, colours, bool(plan["snow"]))


static func _rgb(r: int, g: int, b: int) -> Color:
	return Color(float(r) / 255.0, float(g) / 255.0, float(b) / 255.0)


static func _by_base_y(a: Dictionary, b: Dictionary) -> bool:
	return (a["base"] as Vector2).y < (b["base"] as Vector2).y


## The masses of a plan's int list (six a mass), each as a Dictionary: base, w, h, lean, notch, order, apex.
static func _masses(list: PackedInt32Array, centre: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k: int in int(list.size() / 6.0):
		var at := k * 6
		var base := centre + Vector2(float(list[at]), float(list[at + 1])) / float(MountainLook.Q)
		var w := float(list[at + 2]) / float(MountainLook.Q)
		var h := float(list[at + 3]) / float(MountainLook.Q)
		var lean := float(list[at + 4]) / float(MountainLook.Q)
		var notch := list[at + 5]
		out.append({"base": base, "w": w, "h": h, "lean": lean, "notch": notch, "order": k,
			"apex": base + Vector2(lean, -h)})
	return out


static func _points(list: PackedInt32Array, centre: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k: int in int(list.size() / 2.0):
		out.append(centre + Vector2(float(list[2 * k]), float(list[2 * k + 1])) / float(MountainLook.Q))
	return out


## A soft shadow to the lower right of a mass: one light (MapTiles.LIGHT_DIR), one shade, never a second.
static func _shadow(canvas: CanvasItem, m: Dictionary) -> void:
	var base := m["base"] as Vector2
	var w := float(m["w"])
	var pts := PackedVector2Array()
	for k: int in 12:
		var a := TAU * float(k) / 12.0
		pts.append(base + Vector2(6.0 + cos(a) * w * 0.9, 2.0 + sin(a) * 3.0))
	canvas.draw_colored_polygon(pts, SHADOW)


## A dome: a hill mass, lit on the left, shade on the right, outlined in ink.
static func _dome(canvas: CanvasItem, m: Dictionary, colours: Array[Color]) -> void:
	var base := m["base"] as Vector2
	var w := float(m["w"])
	var h := float(m["h"])
	var pts := PackedVector2Array()
	for k: int in 9:
		var u := -1.0 + 2.0 * float(k) / 8.0
		var y := -h * sqrt(maxf(0.0, 1.0 - u * u))
		pts.append(base + Vector2(u * w + float(m["lean"]) * (1.0 - absf(u)) * 0.5, y + 2.0 * (1.0 - absf(u))))
	pts.append(base + Vector2(w, 2.0))
	pts.append(base + Vector2(-w, 2.0))
	_fill(canvas, pts, base, w, colours)
	_outline(canvas, pts, MASS_WIDTH)


## The skyline of one range: its masses' silhouettes joined along the spine, filled as one body, with snowcaps on the high peaks
## and the crest line on top. The spurs (the masses after the spine's own) fill the body the same way.
static func _range(canvas: CanvasItem, masses: Array[Dictionary], spine: PackedVector2Array, colours: Array[Color], snow: bool) -> void:
	var x0 := INF
	var x1 := -INF
	var mean_h := 0.0
	var chains: Array[PackedVector2Array] = []
	for m: Dictionary in masses:
		var base := m["base"] as Vector2
		var w := float(m["w"])
		chains.append(_chain(m))
		x0 = minf(x0, base.x - w)
		x1 = maxf(x1, base.x + w)
		mean_h += float(m["h"]) / float(masses.size())
	var n := int(ceilf((x1 - x0) / STEP)) + 1
	var env := PackedFloat32Array()
	env.resize(n)
	env.fill(INF)
	for c: PackedVector2Array in chains:
		for k: int in c.size() - 1:
			_sweep(env, x0, c[k], c[k + 1])
	var first := _first_finite(env)
	if first < 0:
		return
	var last := n - 1
	while env[last] == INF:
		last -= 1
	_saddles(env, first, last, mean_h, x0, spine)
	# The body: the skyline down to the foot of the range, from the first peak's foot to the last one's.
	var body := PackedVector2Array()
	for i: int in range(first, last + 1):
		body.append(Vector2(x0 + float(i) * STEP, env[i]))
	for i: int in range(last, first - 1, -1):
		var x := x0 + float(i) * STEP
		body.append(Vector2(x, _spine_y(spine, x) + BODY_FOOT))
	body = _simple(body)
	_fill(canvas, body, Vector2((x0 + x1) * 0.5, 0.0), (x1 - x0) * 0.5, colours)
	# The peaks, left to right: each a silhouette in the same two tones, its snowcap on top, its upper outline in ink.
	masses.sort_custom(_by_base_x)
	for m: Dictionary in masses:
		var base := m["base"] as Vector2
		var w := float(m["w"])
		var sil := _chain(m)
		sil.append(base + Vector2(w, 3.0))
		sil.append(base + Vector2(-w, 3.0))
		var outline := _simple(sil)
		_fill(canvas, outline, base, w, colours)
		if snow and float(m["h"]) > SNOW_MIN_H:
			var apex := m["apex"] as Vector2
			var cap := _clip_above(outline, apex.y + SNOW_CAP * float(m["h"]))
			var snow_cols: Array[Color] = [SNOW_LIT, SNOW_SHADE]
			_fill(canvas, cap, apex, w, snow_cols)
		canvas.draw_polyline(_chain(m), INK, MASS_WIDTH, true)
	# The crest: the skyline itself, one unbroken line from the first peak to the last.
	var crest := PackedVector2Array()
	for i: int in range(first, last + 1):
		crest.append(Vector2(x0 + float(i) * STEP, env[i]))
	canvas.draw_polyline(crest, INK, CREST_WIDTH, true)


static func _first_finite(env: PackedFloat32Array) -> int:
	for i: int in env.size():
		if env[i] < INF:
			return i
	return -1


## Fills the skyline between two peaks with a saddle: a line from one peak's shoulder to the next, dipping in the middle (never
## under the spine), so the crest of a range is one line and not a row of separate peaks.
static func _saddles(env: PackedFloat32Array, first: int, last: int, mean_h: float, x0: float, spine: PackedVector2Array) -> void:
	var a := first
	for i: int in range(first + 1, last + 1):
		if env[i] < INF:
			if i - a > 1:
				for k: int in range(a + 1, i):
					var t := float(k - a) / float(i - a)
					var line := lerpf(env[a], env[i], t) + SADDLE_DIP * mean_h * sin(PI * t)
					env[k] = minf(line, _spine_y(spine, x0 + float(k) * STEP))
			a = i


static func _by_base_x(a: Dictionary, b: Dictionary) -> bool:
	return (a["base"] as Vector2).x < (b["base"] as Vector2).x


## The upper outline of a mass, from its left foot over the apex to its right foot (map px).
static func _chain(m: Dictionary) -> PackedVector2Array:
	var base := m["base"] as Vector2
	var w := float(m["w"])
	var h := float(m["h"])
	var notch := int(m["notch"])
	var j := (float(notch % 256) / 255.0 - 0.5) * 0.24 * w
	var j2 := (float((notch >> 3) % 32) / 31.0 - 0.5) * 0.2 * h
	var j3 := (float((notch >> 5) % 32) / 31.0 - 0.5) * 0.16 * h
	return PackedVector2Array([
		base + Vector2(-w, 0.0),
		base + Vector2(-w * 0.8, -h * 0.18 + j2),
		base + Vector2(-w * 0.55 + j, -h * 0.42),
		base + Vector2(float(m["lean"]), -h),
		base + Vector2(w * 0.3 - j * 0.5, -h * 0.62),
		base + Vector2(w * 0.62, -h * 0.2),
		base + Vector2(w * 0.86, -h * 0.08 + j3),
		base + Vector2(w, 0.0),
	])


## Keeps the part of a simple polygon above the line y = `line_y` (Sutherland-Hodgman against one half plane).
static func _clip_above(pts: PackedVector2Array, line_y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for k: int in n:
		var a := pts[k]
		var b := pts[(k + 1) % n]
		var a_in := a.y <= line_y
		var b_in := b.y <= line_y
		if a_in:
			out.append(a)
		if a_in != b_in:
			var t := (line_y - a.y) / (b.y - a.y)
			out.append(a.lerp(b, t))
	return out


## Lowers the skyline samples `env` (x from x0 in STEP steps) to the segment a-b where it covers them (the highest point wins).
static func _sweep(env: PackedFloat32Array, x0: float, a: Vector2, b: Vector2) -> void:
	var lo := minf(a.x, b.x)
	var hi := maxf(a.x, b.x)
	if hi - lo < 0.001:
		return
	var i0 := maxi(0, ceili((lo - x0) / STEP))
	var i1 := mini(env.size() - 1, floori((hi - x0) / STEP))
	for i: int in range(i0, i1 + 1):
		var x := x0 + float(i) * STEP
		var y := lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
		env[i] = minf(env[i], y)


## The height of the spine at x (the nearest of its points when no segment covers x).
static func _spine_y(spine: PackedVector2Array, x: float) -> float:
	var best := spine[0].y
	var best_d := INF
	for k: int in range(1, spine.size()):
		var a := spine[k - 1]
		var b := spine[k]
		var lo := minf(a.x, b.x)
		var hi := maxf(a.x, b.x)
		if x >= lo and x <= hi and hi - lo > 0.001:
			return lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
		for p: Vector2 in [a, b]:
			var d := absf(p.x - x)
			if d < best_d:
				best_d = d
				best = p.y
	return best


## One fill with a hint of gradient: lit on the left of `axis`, shade on the right (`w` is the half width it is spread over).
static func _fill(canvas: CanvasItem, pts: PackedVector2Array, axis: Vector2, w: float, colours: Array[Color]) -> void:
	if pts.size() < 3:
		return
	var cols := PackedColorArray()
	for p: Vector2 in pts:
		cols.append(colours[0].lerp(colours[1], _shade_t(p.x, axis.x, w)))
	canvas.draw_polygon(pts, cols)


static func _outline(canvas: CanvasItem, pts: PackedVector2Array, width: float) -> void:
	if pts.size() < 3:
		return
	var ring := pts.duplicate()
	ring.append(pts[0])
	canvas.draw_polyline(ring, INK, width, true)


## The gradient of a vertex: 0 on the lit side, 1 on the shade side of a mass whose apex is at `axis_x`.
static func _shade_t(x: float, axis_x: float, w: float) -> float:
	return smoothstep(axis_x - w * 0.25, axis_x + w * 0.35, x)


## The outline as a simple polygon: the points as they are when no two edges cross, else their convex hull (Godot's triangulation
## refuses an outline that crosses itself, and a tall spine or a sharp corner can make one).
static func _simple(pts: PackedVector2Array) -> PackedVector2Array:
	var n := pts.size()
	for a: int in n:
		for b: int in range(a + 2, n):
			if a == 0 and b == n - 1:
				continue
			if _crosses(pts[a], pts[(a + 1) % n], pts[b], pts[(b + 1) % n]):
				return _hull(pts)
	return pts


static func _orient(p: Vector2, q: Vector2, r: Vector2) -> float:
	return (q - p).x * (r - p).y - (q - p).y * (r - p).x


static func _crosses(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var d1 := _orient(a, b, c)
	var d2 := _orient(a, b, d)
	var d3 := _orient(c, d, a)
	var d4 := _orient(c, d, b)
	return d1 * d2 < 0.0 and d3 * d4 < 0.0


## The convex hull (monotone chain); the points as they are when fewer than five would remain.
static func _hull(pts: PackedVector2Array) -> PackedVector2Array:
	var sorted: Array[Vector2] = []
	for p: Vector2 in pts:
		sorted.append(p)
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var lower: Array[Vector2] = []
	for p: Vector2 in sorted:
		while lower.size() >= 2 and _orient(lower[lower.size() - 2], lower[lower.size() - 1], p) <= 0.0:
			lower.pop_back()
		lower.append(p)
	var upper: Array[Vector2] = []
	for k: int in range(sorted.size() - 1, -1, -1):
		var p := sorted[k]
		while upper.size() >= 2 and _orient(upper[upper.size() - 2], upper[upper.size() - 1], p) <= 0.0:
			upper.pop_back()
		upper.append(p)
	if lower.size() + upper.size() < 5:
		return pts
	lower.pop_back()
	upper.pop_back()
	lower.append_array(upper)
	return PackedVector2Array(lower)
