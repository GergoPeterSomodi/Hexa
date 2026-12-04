## The farm objects of a plain hex (spec 4.1, 4.4): a haystack, a shed, a well or a path stub, placed by a seeded scatter over the
## hex's six candidate spots. Pure: the same recipe and map give the same list. The objects keep clear of the rivers on the hex's
## own edges (a river runs along its edge) and of the roads through the hex (a road runs from the hex's middle to each of its edge
## midpoints; a spot too near one is dropped) and of a town's hex
## (a town hex has no recipe at all). Known facts only: the hex's own edges and cover, never a neighbour's (spec 7, F3).
class_name FieldScatter
extends RefCounted

const HAYSTACK := 0
const SHED := 1
const WELL := 2
const PATH := 3
const KINDS := 4
## A spot is dropped when it is nearer than this to a river or road edge, or to another object (map px).
const CLEAR_PX := 20.0
const SPOT_GAP_PX := 22.0
## The six candidate spots of a hex, in map px from its centre (a jitter of up to 6 px is added from the seed).
const SPOTS: Array[Vector2] = [
	Vector2(-24.0, -16.0), Vector2(20.0, -18.0), Vector2(-4.0, -2.0), Vector2(24.0, 10.0), Vector2(-22.0, 12.0), Vector2(4.0, 20.0),
]


## The same for a hex the viewer knows (`known` is MapModes.discovered_bytes): an unknown hex has no objects at all (spec F2).
static func of_known_hex(map: MapData, seed_value: int, hex: Vector2i, known: PackedByteArray) -> PackedInt32Array:
	var i := map.index_of(hex)
	if i < 0 or i >= known.size() or known[i] == 0:
		return PackedInt32Array()
	return of_hex(map, FieldLook.recipe(map, seed_value, hex), hex)


## The objects of one hex as triples (kind, x, y) in map px from the hex centre (whole numbers), [] for no fields.
static func of_hex(map: MapData, rec: PackedInt32Array, hex: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not FieldLook.has_fields(rec):
		return out
	var seed_value := int(rec[FieldLook.R_SEED])
	var farm := map.cover[map.index_of(hex)] == 0
	var h := FieldLook.hash_of(seed_value, hex.x, hex.y, 7)
	# Farmland: one or two objects (two in a third of the hexes); grassland: none in half the hexes.
	var want := 0
	if farm:
		want = 2 if h % 3 == 0 else 1
	else:
		want = 1 if h % 2 == 0 else 0
	if want == 0:
		return out
	var blocked := _blocked_segments(map, hex)
	var start := int(FieldLook.hash_of(seed_value, hex.x, hex.y, 8) % SPOTS.size())
	var placed: Array[Vector2] = []
	for k: int in SPOTS.size():
		if placed.size() >= want:
			break
		var slot := (start + k) % SPOTS.size()
		var jitter := FieldLook.hash_of(seed_value, hex.x, hex.y, 10 + slot)
		var p := SPOTS[slot] + Vector2(float(jitter % 13) - 6.0, float((jitter >> 8) % 13) - 6.0)
		p = Vector2(roundf(p.x), roundf(p.y))  # the whole-number spot is the one kept, so the clearance holds for it
		if _too_near_line(p, blocked):
			continue
		var clash := false
		for q: Vector2 in placed:
			if q.distance_to(p) < SPOT_GAP_PX:
				clash = true
		if clash:
			continue
		placed.append(p)
		var kind := int(FieldLook.hash_of(seed_value, hex.x, hex.y, 20 + slot) % KINDS)
		if kind == PATH and not farm:
			kind = WELL
		out.append(kind)
		out.append(roundi(p.x))
		out.append(roundi(p.y))
	return out


## The segments that carry a river or a road of the hex, in map px from the centre: a river runs along its edge (the corner
## segment); a road runs from the centre to the midpoint of its edge (EdgeLines.road_line draws roads through the hex middles).
static func _blocked_segments(map: MapData, hex: Vector2i) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for d: int in 6:
		var pair := FieldLook.EDGE_CORNERS[d]
		var a := FieldLook.CORNERS[pair.x]
		var b := FieldLook.CORNERS[pair.y]
		if map.river_on(hex, d) != 0:
			out.append(PackedVector2Array([a, b]))
		if map.road_on(hex, d) != 0:
			out.append(PackedVector2Array([Vector2.ZERO, (a + b) * 0.5]))
	return out


static func _too_near_line(p: Vector2, segments: Array[PackedVector2Array]) -> bool:
	for seg: PackedVector2Array in segments:
		if _distance_to_segment(p, seg[0], seg[1]) < CLEAR_PX:
			return true
	return false


static func _distance_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)
