## The map art's objects at the close zoom (docs/notes/map-system-step1-2026-12-04.md): trees and hills scattered
## continuously over the map, and the peaks along each crest edge. Pure: no nodes, no engine calls, no luck (whole-number
## hashes only). Objects are placed in map px, never per hex: a tree field is one density field that runs across hex
## borders, and a ridge is a chain of peaks that follows the crest edges. The shell (MapArtNextLayer) draws them.
## Off unless graphics/map_art_next is on (PilotPiecesLayer).
class_name MapScatter
extends RefCounted

## One object: x, y (map px), kind (KIND_*), variant (0 to 2), scale (1.0 = the standard size of its kind), tint (about 1).
const STRIDE := 6
const KIND_BROAD := 0
const KIND_CONIFER := 1
const KIND_OLIVE := 2
const KIND_CYPRESS := 3
const KIND_HILL := 4
const KIND_PEAK_GREEN := 5
const KIND_PEAK_ROCK := 6
const KIND_PEAK_SNOW := 7
const VARIANTS := 3
## Lattice cell of the scatter, map px (a hex is 104 wide): about 4 cells across a hex.
const SPACING := 22.0
## Spread of a point inside its cell, as a share of the cell (below 0.5: no two points of neighbour cells touch).
const JITTER := 0.35
## A hex's pull reaches this far from its centre (52 + the 26 px blend of the spec): the density is the pull-weighted
## mean of the hex and its neighbours, so it changes smoothly across borders.
const PULL_R := 78.0
const RIVER_GAP := 12.0  # about the half canopy of a tree: the canopy stops short of the water
const ROAD_GAP := 12.0
const BUILT_GAP := 52.0  # no tree or hill this near the centre of a built hex: about its half width (a town, a quay)
const PEAK_STEP := 24.0  # map px between two peaks of a crest edge
const PEAK_SPREAD := 4.0  # map px a peak may sit off the crest line
const SHORE_KEEP := 0.3
const HEIGHT_TOP := 1800.0  # above it no tree grows
const SALT_X := 101
const SALT_Y := 102
const SALT_KEEP := 103
const SALT_SPECIES := 104
const SALT_VARIANT := 105
const SALT_SCALE := 106
const SALT_TINT := 107
const SALT_PEAK_ALONG := 108
const SALT_PEAK_ACROSS := 109
const SALT_PEAK_SIZE := 110
const SALT_HILL := 111
const MODE_TREE := 0  # what the scatter places: a tree of its species
const MODE_HILL := 1
const MODE_PEAK := 2  # an interior peak of a range (the crest edges have their own chain, _peaks)
## Share of the cell a tree lattice point is kept, by cover (the density of a woodland hex is 0.9, of farmland a sparse
## row of hedgerow trees and groves).
const COVER_DENSITY: Dictionary = {"woods": 0.9, "farmland": 0.14, "grassland": 0.1, "marsh": 0.05, "rock": 0.04,
	"tundra": 0.03, "snow": 0.0, "sand": 0.0}
const HILL_DENSITY: Dictionary = {3: 0.45, 4: 0.55}  # relief level -> share of hill points kept (hills, not crest peaks)
## The interior peaks of a range (relief 5 and 6 away from a crest): kept share by relief level. Sparse: a peak is
## about 48 px wide, so a range reads as separate peaks with their foothills between them.
const PEAK_DENSITY: Dictionary = {5: 0.22, 6: 0.3}
const SNOW_LINE_M := 2000.0  # interior peaks of the top relief above it are snow (the crest peaks take snow from relief 6)


## Every object of the map: STRIDE floats each, the trees, then the hills, then the crest peaks.
static func objects(map: MapData, state: MapState) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var ctx := context(map, state)
	_scatter(map, state, _tree_field(map), MODE_TREE, out, ctx)
	_scatter(map, state, _hill_field(map), MODE_HILL, out, ctx)
	_scatter(map, state, _peak_field(map), MODE_PEAK, out, ctx)
	out.append_array(crest_peaks(map, state))
	return out


## The crest peaks alone (the chain along every crest edge), the same STRIDE layout.
static func crest_peaks(map: MapData, state: MapState) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	_peaks(map, state, out)
	return out


## The density of trees on each hex (0 for sea, snow and high ground).
static func tree_field(map: MapData) -> PackedFloat32Array:
	return _tree_field(map)


## The hex whose centre is nearest to a map px point (the Voronoi of the centres, which is the hex it lies in for the
## map's shape). Vector2i(-1, -1) when the point is off the map.
static func hex_near(map: MapData, p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	var r0 := int(round((p.y - float(MapTiles.CELL.y) * 0.5) / MapTiles.ROW))
	for r: int in range(r0 - 1, r0 + 2):
		var x0 := int(floor(p.x / float(MapTiles.CELL.x) - 0.5 - 0.5 * float(r & 1)))
		for x: int in range(x0, x0 + 2):
			var hex := Vector2i(x, r)
			if not map.has(hex):
				continue
			var d := p.distance_squared_to(MapTiles.cell_centre(hex))
			if d < best_d:
				best_d = d
				best = hex
	return best


## The two corners of a hex's edge, relative to the hex centre, for the neighbour at offset o (map px from the centre
## of the hex to the centre of its neighbour). Sides: E/W vertical, the others slant.
static func edge_ends(offset: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var sx := 1.0 if offset.x >= 0.0 else -1.0
	if absf(offset.y) < 1.0:
		out.append(Vector2(sx * 52.0, -25.5))
		out.append(Vector2(sx * 52.0, 25.5))
	elif offset.y < 0.0:
		out.append(Vector2(0.0, -51.0))
		out.append(Vector2(sx * 52.0, -25.5))
	else:
		out.append(Vector2(0.0, 51.0))
		out.append(Vector2(sx * 52.0, 25.5))
	return out


## The weight of a point at distance d from a hex centre: 0 beyond PULL_R, (1 - (d / R)^2)^2 inside.
static func pull(d: float) -> float:
	if d >= PULL_R:
		return 0.0
	var t := d / PULL_R
	return (1.0 - t * t) * (1.0 - t * t)


## The density at a map px point: the pull-weighted mean of a per-hex field over the point's hex and its neighbours.
static func density_at(map: MapData, field: PackedFloat32Array, p: Vector2) -> float:
	var home := hex_near(map, p)
	if home.x < 0:
		return 0.0
	var total := 0.0
	var weight := 0.0
	var hexes: Array[Vector2i] = [home]
	for d: int in 6:
		hexes.append(map.neighbour(home, d))
	for hex: Vector2i in hexes:
		var i := map.index_of(hex)
		if i < 0:
			continue
		var w := pull(p.distance_to(MapTiles.cell_centre(hex)))
		total += w * field[i]
		weight += w
	return total / weight if weight > 0.0 else 0.0


static func _tree_field(map: MapData) -> PackedFloat32Array:
	var field := PackedFloat32Array()
	field.resize(map.hex_count())
	for i: int in map.hex_count():
		field[i] = 0.0
		if map.land[i] == 0 or float(map.height_m[i]) > HEIGHT_TOP:
			continue
		field[i] = float(COVER_DENSITY.get(MapTiles.cover_name(map.cover[i]), 0.0))
	return field


static func _peak_field(map: MapData) -> PackedFloat32Array:
	var field := PackedFloat32Array()
	field.resize(map.hex_count())
	for i: int in map.hex_count():
		field[i] = 0.0
		if map.land[i] == 0:
			continue
		field[i] = float(PEAK_DENSITY.get(int(map.relief[i]), 0.0))
	return field


static func _hill_field(map: MapData) -> PackedFloat32Array:
	var field := PackedFloat32Array()
	field.resize(map.hex_count())
	for i: int in map.hex_count():
		field[i] = 0.0
		if map.land[i] == 0:
			continue
		field[i] = float(HILL_DENSITY.get(int(map.relief[i]), 0.0))
	return field


## The lattice scatter of one field: one candidate a cell, kept by the density, out of the exclusions. Trees take
## a species by height, climate-free: coast and low ground give olive or cypress, high ground conifers.
static func _scatter(map: MapData, state: MapState, field: PackedFloat32Array, mode: int,
		out: PackedFloat32Array, ctx: Dictionary) -> void:
	var width := float(map.cols * MapTiles.CELL.x)
	var height := float(map.rows) * MapTiles.ROW + MapTiles.CELL.y
	var nx := int(ceil(width / SPACING)) + 1
	var ny := int(ceil(height / SPACING)) + 1
	var shore: PackedFloat32Array = ctx["shore"]
	var salt := mode * 1009
	for gy: int in ny:
		for gx: int in nx:
			var jitter := Vector2(_h(gx + salt, gy, SALT_X) - 0.5, _h(gx + salt, gy, SALT_Y) - 0.5) * (2.0 * JITTER * SPACING)
			var p := (Vector2(gx, gy) + Vector2(0.5, 0.5)) * SPACING + jitter
			var hi := _home_index(map, p)
			if hi < 0:
				continue
			var density := _density_index(field, ctx, p, hi) * shore[hi]
			if density <= 0.0 or _h(gx + salt, gy, SALT_KEEP) >= density or _excluded_index(ctx, p, hi):
				continue
			var kind := _kind_of(map, hi, gx, gy, mode)
			out.append_array(PackedFloat32Array([p.x, p.y, kind, floor(_h(gx + salt, gy, SALT_VARIANT) * VARIANTS),
				lerpf(0.85, 1.15, _h(gx + salt, gy, SALT_SCALE)), lerpf(0.92, 1.06, _h(gx + salt, gy, SALT_TINT))]))


## The index of the hex nearest a point (-1 off the map): hex_near, as an index.
static func _home_index(map: MapData, p: Vector2) -> int:
	var home := hex_near(map, p)
	return map.index_of(home)


## density_at with the hex index known and the neighbours taken from the context.
static func _density_index(field: PackedFloat32Array, ctx: Dictionary, p: Vector2, hi: int) -> float:
	var nbr: PackedInt32Array = ctx["nbr"]
	var centre: PackedVector2Array = ctx["centre"]
	var total := 0.0
	var weight := 0.0
	var w := pull(p.distance_to(centre[hi]))
	total += w * field[hi]
	weight += w
	for d: int in 6:
		var j := nbr[hi * 6 + d]
		if j < 0:
			continue
		w = pull(p.distance_to(centre[j]))
		total += w * field[j]
		weight += w
	return total / weight if weight > 0.0 else 0.0


## The kind of a scatter object of mode MODE_* on land hex i: a tree species, a hill, or an interior peak (rock on the
## highest relief, green below it: the same pairing as the code tiles, MapTiles.relief).
static func _kind_of(map: MapData, i: int, gx: int, gy: int, mode: int) -> int:
	if mode == MODE_HILL:
		return KIND_HILL
	if mode == MODE_PEAK:
		if int(map.relief[i]) >= 6:
			return KIND_PEAK_SNOW if float(map.height_m[i]) >= SNOW_LINE_M else KIND_PEAK_ROCK
		return KIND_PEAK_GREEN
	return _species(map, i, gx, gy)


## The tree species of a land hex, by height and by the coast (a lattice cell of the hex's own, so a grove is one kind).
static func _species(map: MapData, i: int, gx: int, gy: int) -> int:
	var hex := map.hex_of(i)
	var height := float(map.height_m[i])
	var cover := MapTiles.cover_name(map.cover[i])
	var coast := false
	for d: int in 6:
		var n := map.neighbour(hex, d)
		if not map.has(n) or map.land[map.index_of(n)] == 0:
			coast = true
	if coast and height < 400.0:
		return KIND_OLIVE if cover == "farmland" or cover == "grassland" else KIND_CYPRESS
	if height > 1300.0 or cover == "rock" or cover == "snow":
		return KIND_CONIFER
	if height > 700.0 and _h(gx, gy, SALT_SPECIES) < 0.5:
		return KIND_CONIFER
	return KIND_BROAD


## Whether a point of the map is kept clear of objects: inside a built hex's centre, or on a river or road edge.
static func blocked(map: MapData, state: MapState, p: Vector2) -> bool:
	var ctx := context(map, state)
	var hi := _home_index(map, p)
	return hi < 0 or _excluded_index(ctx, p, hi)


## The per-map facts the scatter reads for every candidate, worked out once: which hexes are built, the river and road
## segments of every hex (5 floats a segment: the two ends and the gap), and the shore factor of every hex.
static func context(map: MapData, state: MapState) -> Dictionary:
	var built := PackedByteArray()
	var blockers: Array = []
	var shore := PackedFloat32Array()
	var nbr := PackedInt32Array()  # six neighbour indices a hex (-1 off the map)
	var centre := PackedVector2Array()
	for i: int in map.hex_count():
		var hex := map.hex_of(i)
		built.append(0 if MapCells.piece_of(map, state, hex).is_empty() else 1)
		var c := MapTiles.cell_centre(hex)
		centre.append(c)
		var segs := PackedFloat32Array()
		var sea := false
		for d: int in 6:
			var n := map.neighbour(hex, d)
			nbr.append(map.index_of(n))
			if not map.has(n) or map.land[map.index_of(n)] == 0:
				sea = true
			var e := map.edge_index(hex, d)
			if e < 0 or e >= map.river.size():
				continue
			var gap := 0.0
			if map.river[e] > 0:
				gap = RIVER_GAP
			elif map.road[e] >= 2:
				gap = ROAD_GAP
			if gap > 0.0:
				var ends := edge_ends(_offset(map, hex, d))
				segs.append_array(PackedFloat32Array([c.x + ends[0].x, c.y + ends[0].y, c.x + ends[1].x,
					c.y + ends[1].y, gap]))
		blockers.append(segs)
		shore.append(SHORE_KEEP if sea else 1.0)
	return {"built": built, "blockers": blockers, "shore": shore, "nbr": nbr, "centre": centre}


## A tree or hill is left out inside a built hex's centre, and on a river or road edge (with a small gap).
static func _excluded_index(ctx: Dictionary, p: Vector2, hi: int) -> bool:
	var built: PackedByteArray = ctx["built"]
	var blockers: Array = ctx["blockers"]
	var nbr: PackedInt32Array = ctx["nbr"]
	var centre: PackedVector2Array = ctx["centre"]
	for k: int in 7:
		var i := hi if k == 0 else nbr[hi * 6 + k - 1]
		if i < 0:
			continue
		var c := centre[i]
		if p.distance_to(c) > 60.0 + RIVER_GAP:
			continue
		if built[i] == 1 and p.distance_to(c) < BUILT_GAP:
			return true
		var segs: PackedFloat32Array = blockers[i]
		for m: int in floori(float(segs.size()) / 5.0):
			var o := m * 5
			if _segment_distance(p, Vector2(segs[o], segs[o + 1]), Vector2(segs[o + 2], segs[o + 3])) < segs[o + 4]:
				return true
	return false


## The map px offset from a hex's centre to its neighbour in direction d.
static func _offset(map: MapData, hex: Vector2i, d: int) -> Vector2:
	return MapTiles.cell_centre(map.neighbour(hex, d)) - MapTiles.cell_centre(hex)


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## The peaks: along every crest edge between two land hexes, peaks every PEAK_STEP map px, a little off the line. A
## peak takes its height from the two hexes (a smooth line from one to the other), its kind from the higher relief.
static func _peaks(map: MapData, state: MapState, out: PackedFloat32Array) -> void:
	for i: int in map.hex_count():
		if map.land[i] == 0:
			continue
		var hex := map.hex_of(i)
		for d: int in MapData.OWNED_EDGES:
			var e := map.edge_index(hex, d)
			if e < 0 or e >= map.crest.size() or map.crest[e] != 1:
				continue
			var other := map.neighbour(hex, d)
			var j := map.index_of(other)
			if j < 0 or map.land[j] == 0:
				continue
			_crest_peaks(map, state, hex, i, other, j, d, out)


static func _crest_peaks(map: MapData, state: MapState, hex: Vector2i, i: int, other: Vector2i, j: int, d: int,
		out: PackedFloat32Array) -> void:
	var c := MapTiles.cell_centre(hex)
	var ends := edge_ends(_offset(map, hex, d))
	var a := c + ends[0]
	var b := c + ends[1]
	var built := not MapCells.piece_of(map, state, hex).is_empty() or not MapCells.piece_of(map, state, other).is_empty()
	if built:
		return
	var n := maxi(1, int(round(a.distance_to(b) / PEAK_STEP)))
	var level := maxi(int(map.relief[i]), int(map.relief[j]))
	var kind := KIND_PEAK_GREEN
	if level >= 6:
		kind = KIND_PEAK_SNOW
	elif level == 5:
		kind = KIND_PEAK_ROCK
	var key := Vector2i(hex.x * 3 + d, hex.y)
	for k: int in n:
		var t := (float(k) + 0.5) / float(n)
		var salt := k * 7
		var along := (_h(key.x, key.y, SALT_PEAK_ALONG + salt) - 0.5) * 0.4 / float(n)
		var across := (_h(key.x, key.y, SALT_PEAK_ACROSS + salt) - 0.5) * 2.0 * PEAK_SPREAD
		var p := a.lerp(b, clampf(t + along, 0.0, 1.0))
		var normal := (b - a).orthogonal().normalized()
		p += normal * across
		var height := lerpf(float(map.height_m[i]), float(map.height_m[j]), t)
		var size := lerpf(0.85, 1.5, clampf((height - 400.0) / 2000.0, 0.0, 1.0))
		size *= lerpf(0.9, 1.1, _h(key.x, key.y, SALT_PEAK_SIZE + salt))
		out.append_array(PackedFloat32Array([p.x, p.y, kind, floor(_h(key.x, key.y, SALT_VARIANT + salt) * VARIANTS),
			size, lerpf(0.93, 1.05, _h(key.x, key.y, SALT_TINT + salt))]))


## A whole-number hash of three ints, in [0, 1). Deterministic on every machine.
static func _h(a: int, b: int, c: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(posmod(h, 1000000)) / 1000000.0
