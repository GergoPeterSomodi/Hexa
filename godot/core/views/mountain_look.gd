## The mountains of the blended close map (docs/design/map/map-art-standard.md sections 2 to 5; the owner's order of 2026-12-04:
## "a unique map instead of repeating the tiles" for mountains). A recipe for every mountain hex, worked out from the map's seed and
## the hex alone: the spine of a range (its crest, the line a range's crest edges make through the hex), the peaks standing on
## it (how many, how high, how wide, how they lean), the saddle where a pass crosses, the hill masses of a hex off the crest, and the
## scree at the foot of the spine. Pure: whole-number hashes only, no call to the game's luck, no save, no format change.
##
## Continuity (the crest of one hex meets its neighbour's): a crest edge has one point, chosen from the edge's two endpoints by a hash
## of the two hexes that share it, so both hexes read the same point (`edge_local`). Fog (spec 7, F2 and F3): a plan reads only its own
## hex and its own six edges, and the shell draws none for an unknown hex (`of_known`).
## Neighbours never share a silhouette style: the hex grid splits into three classes that touch only each other (class = (q - r) mod 3
## in axial coordinates), and each class draws from its own three styles.
##
## A plan is a Dictionary of whole numbers in quarter map px (Q = 4) from the hex centre, so the digest is exact on every machine:
##   kind (relief level), ramp (RAMP_*), snow (a snowcap on the spine), style (0 to 8), place (a town stands on the hex),
##   main (how many peaks stand on the spine: the first ones; the rest are spurs),
##   spine (xy pairs), saddles (xy pairs), peaks (6 a peak: base x, base y, half width, height, lean, notch seed),
##   bumps (6 a mass, the same fields), scree (xy pairs).
class_name MountainLook
extends RefCounted

## The rule version (spec 5.2): a change of the rule changes the pinned digest of the test, on purpose.
const RULES := 1
const NONE := -1
const Q := 4
const RAMP_GREEN := 0  # hills and green ridges (relief 3, 4 off the crest, 5 off the crest)
const RAMP_ROCK := 1  # rock ridges (relief 5 on the crest, 6 off it)
const RAMP_HIGH := 2  # high ridges (relief 6 on the crest, under a snowcap)
const STYLES := 9
const CLASSES := 3
## The hex's own geometry in map px around its centre (pointy-top, 104 x 102, as MapTiles.CELL): corner k lies between the
## edges of directions k+1 and k+2.
const CORNERS: Array[Vector2] = [
	Vector2(0.0, -51.0), Vector2(52.0, -25.5), Vector2(52.0, 25.5), Vector2(0.0, 51.0), Vector2(-52.0, 25.5), Vector2(-52.0, -25.5),
]
## The two corners of each edge, by direction (0 E ... 5 SE; HexGrid's numbers).
const EDGE_CORNERS: Array[Vector2i] = [Vector2i(1, 2), Vector2i(0, 1), Vector2i(5, 0), Vector2i(4, 5), Vector2i(3, 4), Vector2i(2, 3)]
## The styles of the three classes (a class draws from its own three).
const POOLS: Array[Array] = [[0, 1, 2], [3, 4, 5], [6, 7, 8]]
## Per style: peaks a spine (or masses a hex off the crest) at least and at most, the height and the width, in per mille of the base.
const STYLE_MIN: Array[int] = [2, 2, 2, 4, 1, 3, 2, 3, 2]
const STYLE_MAX: Array[int] = [3, 2, 2, 5, 2, 4, 3, 3, 3]
const STYLE_HEIGHT: Array[int] = [1150, 850, 1000, 600, 1350, 700, 950, 1000, 900]
const STYLE_WIDTH: Array[int] = [800, 1350, 950, 700, 900, 1000, 1100, 850, 1000]
## A spine peak nearer than this to a saddle is cut to half its height (map px).
const SADDLE_CLEAR := 16.0
## A town's hex keeps no mass nearer than this to its centre (the town stands there).
const CENTRE_CLEAR := 22.0
## The interior point of a spine lies within this of the hex centre (map px, x and y).
const INTERIOR_X := 10.0
const INTERIOR_Y := 7.0


## A whole number from the map id (FNV-1a, 32 bits): the seed of every mountain choice of the map.
static func seed_of(map_id: String) -> int:
	var h := 2166136261
	for i: int in map_id.length():
		h = ((h ^ map_id.unicode_at(i)) * 16777619) & 0xFFFFFFFF
	return h


## A stable hash of (seed, column, row, slot) in 0 .. 2^32 - 1. Whole numbers only.
static func hash_of(seed_value: int, col: int, row: int, slot: int) -> int:
	var h := (seed_value ^ (col * 73856093) ^ (row * 19349663) ^ (slot * 83492791)) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 73244475) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 73244475) & 0xFFFFFFFF
	return (h ^ (h >> 16)) & 0xFFFFFFFF


## The class of a hex (0, 1 or 2): neighbours always differ in class.
static func class_of(hex: Vector2i) -> int:
	var q := hex.x - ((hex.y - (hex.y & 1)) >> 1)
	return posmod(q - hex.y, CLASSES)


## The palette ramp of a hex's mountain: green for hills and green ridges, rock and high ridges as the relief says.
static func ramp_of(relief: int, on_crest: bool) -> int:
	match relief:
		3, 4:
			return RAMP_GREEN
		5:
			return RAMP_ROCK if on_crest else RAMP_GREEN
		6:
			return RAMP_HIGH if on_crest else RAMP_ROCK
	return NONE


## The directions of the hex's own crest edges, ascending (a crest edge belongs to the hex that shares it).
static func crest_dirs(map: MapData, hex: Vector2i) -> Array[int]:
	var out: Array[int] = []
	for d: int in 6:
		var e := map.edge_index(hex, d)
		if e >= 0 and e < map.crest.size() and map.crest[e] == 1:
			out.append(d)
	return out


## Whether the edge of a hex in a direction is a pass (a saddle of the range).
static func pass_on(map: MapData, hex: Vector2i, d: int) -> bool:
	var e := map.edge_index(hex, d)
	return e >= 0 and e < map.pass_edge.size() and map.pass_edge[e] == 1


## The point on a crest edge, in map px from the hex centre. Both hexes that share the edge compute the same global point: the
## endpoints are taken in one order, and the point's place along them comes from the two hexes' hash.
static func edge_local(seed_value: int, map: MapData, hex: Vector2i, d: int) -> Vector2:
	var nb := map.neighbour(hex, d)
	var lo := hex
	var hi := nb
	if nb.x < hex.x or (nb.x == hex.x and nb.y < hex.y):
		lo = nb
		hi = hex
	var c := MapTiles.cell_centre(hex)
	var pair := EDGE_CORNERS[d]
	var p0 := c + CORNERS[pair.x]
	var p1 := c + CORNERS[pair.y]
	if p1.x < p0.x or (p1.x == p0.x and p1.y < p0.y):
		var swap := p0
		p0 = p1
		p1 = swap
	var h := hash_of(seed_value, lo.x * 4096 + hi.x, lo.y * 4096 + hi.y, 97)
	var t := 0.3 + 0.4 * float(h % 1000) / 1000.0
	return p0.lerp(p1, t) - c


## The whole plan of one hex of the map (see the header). Empty of mountains (kind NONE) for any hex that is not a mountain hex.
static func plan(map: MapData, seed_value: int, hex: Vector2i) -> Dictionary:
	var out := _none()
	var i := map.index_of(hex)
	if i < 0 or i >= map.land.size() or map.land[i] != 1:
		return out
	var rel := int(map.relief[i])
	if rel < 3 or rel > 6:
		return out
	var dirs := crest_dirs(map, hex)
	var on_crest := rel >= 4 and not dirs.is_empty()
	var style := int(POOLS[class_of(hex)][hash_of(seed_value, hex.x, hex.y, 1) % 3])
	out["kind"] = rel
	out["ramp"] = ramp_of(rel, on_crest)
	out["snow"] = on_crest and rel == 6
	out["style"] = style
	out["place"] = int(map.place_id[i]) >= 0
	if on_crest:
		_spine_plan(out, map, seed_value, hex, dirs, style)
	else:
		_mass_plan(out, seed_value, hex, rel, style)
	return out


## The spine of a range through the hex: a polyline from one crest point to the next, through an interior point; peaks on it.
static func _spine_plan(out: Dictionary, map: MapData, seed_value: int, hex: Vector2i, dirs: Array[int], style: int) -> void:
	var ends: Array[Vector2] = []
	var saddles: Array[Vector2] = []
	for d: int in dirs:
		var p := edge_local(seed_value, map, hex, d)
		ends.append(p)
		if pass_on(map, hex, d):
			saddles.append(p)
	var interior := Vector2(
		(float(hash_of(seed_value, hex.x, hex.y, 2) % 21) - INTERIOR_X),
		(float(hash_of(seed_value, hex.x, hex.y, 3) % 15) - INTERIOR_Y))
	var pts: Array[Vector2] = [ends[0], interior]
	for k: int in range(1, ends.size()):
		pts.append(ends[k])
		if k < ends.size() - 1:
			pts.append(interior)
	var length := _length(pts)
	var n := STYLE_MIN[style] + int(hash_of(seed_value, hex.x, hex.y, 4) % (STYLE_MAX[style] - STYLE_MIN[style] + 1))
	n = mini(n, maxi(1, int(length / 22.0)))
	var peaks := PackedInt32Array()
	var spurs := PackedInt32Array()
	var hs := float(STYLE_HEIGHT[style]) / 1000.0
	var ws := float(STYLE_WIDTH[style]) / 1000.0
	for k: int in n:
		var jit := float(hash_of(seed_value, hex.x, hex.y, 10 + k) % 100) / 100.0 - 0.5
		var s := (float(k) + 0.5 + jit * 0.4) / float(n) * length
		var base := _walk(pts, s)
		var h := (30.0 + float(hash_of(seed_value, hex.x, hex.y, 20 + k) % 14)) * hs
		var w := (15.0 + float(hash_of(seed_value, hex.x, hex.y, 30 + k) % 8)) * ws
		var lean := (float(hash_of(seed_value, hex.x, hex.y, 40 + k) % 100) / 100.0 - 0.5) * 0.36 * h
		for sad: Vector2 in saddles:
			if base.distance_to(sad) < SADDLE_CLEAR:
				h *= 0.5
		var notch := int(hash_of(seed_value, hex.x, hex.y, 50 + k) & 0xFF)
		_push_mass(peaks, base, w, h, lean, notch)
		if style == 8:  # a spur: a small mass down the shade side of the peak
			_push_mass(spurs, base + Vector2(w * 0.55, 3.0), w * 0.5, h * 0.45, h * 0.2, notch ^ 0x5A)
	out["main"] = n
	out["spine"] = _xy(pts)
	out["saddles"] = _xy(saddles)
	out["peaks"] = _concat(peaks, spurs)
	var scree := PackedVector2Array()
	for m: int in 6:
		var s := (float(hash_of(seed_value, hex.x, hex.y, 60 + m) % 1000) / 1000.0) * length
		scree.append(_walk(pts, s) + Vector2(float(hash_of(seed_value, hex.x, hex.y, 70 + m) % 9) - 4.0, 8.0 + float(m % 3) * 2.0))
	out["scree"] = _xy_vec(scree)


## The masses of a hex off the crest: domes on a hill or a range's foot, 2 to 5 by style (one less on a town hex; a relief 3 hex
## shows hills only in two of three hexes, as the tiles did).
static func _mass_plan(out: Dictionary, seed_value: int, hex: Vector2i, rel: int, style: int) -> void:
	if rel == 3 and hash_of(seed_value, hex.x, hex.y, 3) % 3 == 0:
		return
	var n := STYLE_MIN[style] + int(hash_of(seed_value, hex.x, hex.y, 4) % (STYLE_MAX[style] - STYLE_MIN[style] + 1))
	if bool(out["place"]):
		n = maxi(1, n - 1)
	var scale := 0.6 if rel == 3 else (1.0 if rel == 4 else 1.2)
	var hs := float(STYLE_HEIGHT[style]) / 1000.0 * scale
	var ws := float(STYLE_WIDTH[style]) / 1000.0
	var bumps := PackedInt32Array()
	for k: int in n:
		var p := Vector2(
			(float(hash_of(seed_value, hex.x, hex.y, 10 + k) % 45) - 22.0),
			(float(hash_of(seed_value, hex.x, hex.y, 20 + k) % 33) - 16.0))
		if bool(out["place"]) and p.length() < CENTRE_CLEAR:
			p = p.normalized() * CENTRE_CLEAR if p.length() > 0.01 else Vector2(0.0, CENTRE_CLEAR)
		var w := (14.0 + float(hash_of(seed_value, hex.x, hex.y, 30 + k) % 11)) * ws
		var h := (9.0 + float(hash_of(seed_value, hex.x, hex.y, 40 + k) % 14)) * hs
		var lean := (float(hash_of(seed_value, hex.x, hex.y, 50 + k) % 100) / 100.0 - 0.5) * 0.3 * h
		_push_mass(bumps, p, w, h, lean, int(hash_of(seed_value, hex.x, hex.y, 60 + k) & 0xFF))
	out["bumps"] = bumps


## Six integers a mass, in quarter px: base x, base y, half width, height, lean, notch seed.
static func _push_mass(into: PackedInt32Array, base: Vector2, w: float, h: float, lean: float, notch: int) -> void:
	into.append(roundi(base.x * Q))
	into.append(roundi(base.y * Q))
	into.append(roundi(w * Q))
	into.append(roundi(h * Q))
	into.append(roundi(lean * Q))
	into.append(notch)


static func _length(pts: Array[Vector2]) -> float:
	var total := 0.0
	for k: int in range(1, pts.size()):
		total += pts[k - 1].distance_to(pts[k])
	return total


## The point at arc length s along the polyline (clamped to its ends).
static func _walk(pts: Array[Vector2], s: float) -> Vector2:
	var left := s
	for k: int in range(1, pts.size()):
		var seg := pts[k - 1].distance_to(pts[k])
		if left <= seg and seg > 0.0:
			return pts[k - 1].lerp(pts[k], left / seg)
		left -= seg
	return pts[pts.size() - 1]


static func _xy(pts: Array[Vector2]) -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: Vector2 in pts:
		out.append(roundi(p.x * Q))
		out.append(roundi(p.y * Q))
	return out


static func _xy_vec(pts: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for p: Vector2 in pts:
		out.append(roundi(p.x * Q))
		out.append(roundi(p.y * Q))
	return out


static func _concat(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	var out := a.duplicate()
	out.append_array(b)
	return out


## The plan of a hex the viewer knows, and an empty plan for one it does not (`known` is MapModes.discovered_bytes; spec F2).
static func of_known(map: MapData, seed_value: int, hex: Vector2i, known: PackedByteArray) -> Dictionary:
	var i := map.index_of(hex)
	if i < 0 or i >= known.size() or known[i] == 0:
		return _none()
	return plan(map, seed_value, hex)


## The plan of a hex with no mountain.
static func _none() -> Dictionary:
	return {"kind": NONE, "ramp": NONE, "snow": false, "style": 0, "place": false, "main": 0, "spine": PackedInt32Array(),
		"saddles": PackedInt32Array(), "peaks": PackedInt32Array(), "bumps": PackedInt32Array(), "scree": PackedInt32Array()}


## The silhouette signature of a plan: a digest of its numbers (equal plans give equal signatures; neighbours must differ).
static func signature(p: Dictionary) -> String:
	var acc := PackedInt32Array([int(p["kind"]), int(p["ramp"]), int(bool(p["snow"])), int(p["style"]), int(bool(p["place"]))])
	for key: String in ["spine", "saddles", "peaks", "bumps", "scree"]:
		var arr := p[key] as PackedInt32Array
		acc.append(arr.size())
		acc.append_array(arr)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(acc.to_byte_array())
	return ctx.finish().hex_encode()


## A digest of the plans of every hex in `hexes` (the pinned test value: the same map, the same mountains, on every run).
static func digest(map: MapData, seed_value: int, hexes: Array[Vector2i]) -> String:
	var acc := PackedInt32Array()
	for hex: Vector2i in hexes:
		var p := plan(map, seed_value, hex)
		acc.append(int(p["kind"]))
		acc.append(int(p["style"]))
		for key: String in ["spine", "saddles", "peaks", "bumps", "scree"]:
			var arr := p[key] as PackedInt32Array
			acc.append(arr.size())
			acc.append_array(arr)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(acc.to_byte_array())
	return ctx.finish().hex_encode()
