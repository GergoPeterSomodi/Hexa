## The map art's objects (docs/notes/map-system-step1-2026-12-04.md, MapScatter): deterministic, density follows the cover
## and has no hex border in it, no object in a built hex's centre or on a river or road edge, and the crest peaks form
## a chain along every crest edge.
extends GutTest

const NORTH_ITALY := "res://data/maps/north_italy.tres"

var _map: MapData = null
var _state: MapState = null
var _objects := PackedFloat32Array()
var _crest := PackedFloat32Array()


func before_all() -> void:
	_map = load(NORTH_ITALY) as MapData
	_state = Game.new_game(_map, 1480).state
	_objects = MapScatter.objects(_map, _state)
	_crest = MapScatter.crest_peaks(_map, _state)


func _n() -> int:
	return floori(float(_objects.size()) / MapScatter.STRIDE)


func _crest_count() -> int:
	return floori(float(_crest.size()) / MapScatter.STRIDE)


func _count_of(kinds: Array) -> int:
	var n := 0
	for k: int in _n():
		if kinds.has(int(_objects[k * MapScatter.STRIDE + 2])):
			n += 1
	return n


func test_objects_are_deterministic() -> void:
	var again := MapScatter.objects(_map, _state)
	assert_eq(again.size(), _objects.size(), "the same number of objects on a second pass")
	assert_true(again == _objects, "the same objects, value for value")


func test_the_map_has_trees_hills_and_peaks() -> void:
	assert_gt(_count_of([MapScatter.KIND_BROAD, MapScatter.KIND_CONIFER, MapScatter.KIND_OLIVE,
		MapScatter.KIND_CYPRESS]), 0, "trees are scattered")
	assert_gt(_count_of([MapScatter.KIND_HILL]), 0, "hills are scattered")
	assert_gt(_count_of([MapScatter.KIND_PEAK_GREEN, MapScatter.KIND_PEAK_ROCK, MapScatter.KIND_PEAK_SNOW]), 0,
		"the crests have peaks")


func test_every_object_has_a_known_kind_and_a_sane_size() -> void:
	var bad := 0
	for k: int in _n():
		var o := k * MapScatter.STRIDE
		var kind := int(_objects[o + 2])
		var variant := int(_objects[o + 3])
		var size := _objects[o + 4]
		if kind < 0 or kind > MapScatter.KIND_PEAK_SNOW or variant < 0 or variant >= MapScatter.VARIANTS:
			bad += 1
		if size < 0.5 or size > 2.0:
			bad += 1
	assert_eq(bad, 0, "every object has a kind, a variant and a size in range")


func test_objects_stay_on_the_map() -> void:
	var outside := 0
	# the box of the hex centres and their half hexes, with the spread of a peak off its crest line
	var margin := MapScatter.PEAK_SPREAD + 1.0
	var width := float(_map.cols * MapTiles.CELL.x) + MapTiles.CELL.x * 0.5
	var height := float(_map.rows) * MapTiles.ROW + MapTiles.CELL.y
	for k: int in _n():
		var o := k * MapScatter.STRIDE
		var p := Vector2(_objects[o], _objects[o + 1])
		if p.x < -margin or p.y < -margin or p.x > width + margin or p.y > height + margin:
			outside += 1
	assert_eq(outside, 0, "no object lies outside the map's box")


func test_woods_are_denser_than_farmland() -> void:
	var woods := 0
	var farm := 0
	var woods_hexes := 0
	var farm_hexes := 0
	for i: int in _map.hex_count():
		var cover := MapTiles.cover_name(_map.cover[i])
		if _map.land[i] == 0:
			continue
		if cover == "woods":
			woods_hexes += 1
		elif cover == "farmland":
			farm_hexes += 1
	for k: int in _n():
		var o := k * MapScatter.STRIDE
		var kind := int(_objects[o + 2])
		if kind > MapScatter.KIND_CYPRESS:
			continue
		var hex := MapScatter.hex_near(_map, Vector2(_objects[o], _objects[o + 1]))
		var cover := MapTiles.cover_name(_map.cover[_map.index_of(hex)])
		if cover == "woods":
			woods += 1
		elif cover == "farmland":
			farm += 1
	assert_gt(woods_hexes, 0, "the north Italy map has woods")
	assert_gt(farm_hexes, 0, "the north Italy map has farmland")
	assert_gt(float(woods) / woods_hexes, float(farm) / farm_hexes, "trees per woods hex beat trees per farmland hex")


func test_the_density_has_no_hex_border() -> void:
	var field := MapScatter.tree_field(_map)
	var worst := 0.0
	for i: int in _map.hex_count():
		var hex := _map.hex_of(i)
		var n := _map.neighbour(hex, 0)
		if not _map.has(n) or field[i] == field[_map.index_of(n)]:
			continue
		var a := MapTiles.cell_centre(hex)
		var b := MapTiles.cell_centre(n)
		var previous := MapScatter.density_at(_map, field, a)
		for s: int in range(1, 105):
			var p := a.lerp(b, float(s) / 104.0)
			var now := MapScatter.density_at(_map, field, p)
			worst = maxf(worst, absf(now - previous))
			previous = now
	assert_lt(worst, 0.05, "the density changes by less than 0.05 per pixel across every border (no step)")


func test_no_object_in_a_built_hex_centre_or_on_a_river_or_road() -> void:
	var clashes := 0
	for k: int in _n():
		var o := k * MapScatter.STRIDE
		var kind := int(_objects[o + 2])
		if kind > MapScatter.KIND_HILL:
			continue
		var p := Vector2(_objects[o], _objects[o + 1])
		var home := MapScatter.hex_near(_map, p)
		if home.x < 0 or MapScatter.blocked(_map, _state, p):
			clashes += 1
	assert_eq(clashes, 0, "a tree or hill is never blocked by the rule (the scatter already left them out)")


func test_the_exclusions_block_a_point_on_a_river_edge() -> void:
	var river_hex := Vector2i(-1, -1)
	var river_dir := -1
	for i: int in _map.hex_count():
		var hex := _map.hex_of(i)
		for d: int in 6:
			if _map.land[i] == 1 and _map.river_on(hex, d) > 0 and _map.is_land(_map.neighbour(hex, d)):
				river_hex = hex
				river_dir = d
				break
		if river_dir >= 0:
			break
	assert_gte(river_dir, 0, "north Italy has a river between two land hexes")
	if river_dir < 0:
		return
	var c := MapTiles.cell_centre(river_hex)
	var ends := MapScatter.edge_ends(MapTiles.cell_centre(_map.neighbour(river_hex, river_dir)) - c)
	var mid := c + (ends[0] + ends[1]) * 0.5
	assert_true(MapScatter.blocked(_map, _state, mid), "a point on a river edge is blocked")


func test_edge_ends_sit_on_the_shared_edge() -> void:
	for offset: Vector2 in [Vector2(104, 0), Vector2(-104, 0), Vector2(52, -76.5), Vector2(-52, -76.5),
			Vector2(52, 76.5), Vector2(-52, 76.5)]:
		var ends := MapScatter.edge_ends(offset)
		assert_eq(ends.size(), 2, "two corners for %s" % offset)
		assert_lt(((ends[0] + ends[1]) * 0.5).distance_to(offset * 0.5), 0.01, "the edge's middle is half the offset")


func test_every_crest_edge_has_a_peak_near_its_middle() -> void:
	var missing := 0
	var edges := 0
	for i: int in _map.hex_count():
		if _map.land[i] == 0:
			continue
		var hex := _map.hex_of(i)
		for d: int in MapData.OWNED_EDGES:
			var e := _map.edge_index(hex, d)
			if _map.crest[e] != 1:
				continue
			var other := _map.neighbour(hex, d)
			if not _map.is_land(other):
				continue
			edges += 1
			var c := MapTiles.cell_centre(hex)
			var ends := MapScatter.edge_ends(MapTiles.cell_centre(other) - c)
			var mid := c + (ends[0] + ends[1]) * 0.5
			if MapCells.piece_of(_map, _state, hex).is_empty() and MapCells.piece_of(_map, _state, other).is_empty():
				if _nearest_peak(mid) > MapScatter.PEAK_STEP * 0.75 + MapScatter.PEAK_SPREAD:
					missing += 1
	assert_gt(edges, 0, "north Italy has a crest edge between two land hexes")
	assert_eq(missing, 0, "each unbuilt crest edge of %d has a peak at its middle (the chain has no gap)" % edges)


func test_crest_peaks_stay_on_their_crest_line() -> void:
	var far := 0
	for k: int in _crest_count():
		var o := k * MapScatter.STRIDE
		var p := Vector2(_crest[o], _crest[o + 1])
		if _distance_to_crest(p) > MapScatter.PEAK_SPREAD + 1.0:
			far += 1
	assert_eq(far, 0, "every peak sits within the spread of a crest edge")


## The nearest peak to a point (map px); a large number when there is none.
func _nearest_peak(p: Vector2) -> float:
	var best := INF
	for k: int in _crest_count():
		var o := k * MapScatter.STRIDE
		best = minf(best, p.distance_to(Vector2(_crest[o], _crest[o + 1])))
	return best


## The distance from a point to the nearest crest edge segment of the map.
func _distance_to_crest(p: Vector2) -> float:
	var best := INF
	for i: int in _map.hex_count():
		var hex := _map.hex_of(i)
		for d: int in MapData.OWNED_EDGES:
			if _map.crest[_map.edge_index(hex, d)] != 1:
				continue
			var c := MapTiles.cell_centre(hex)
			var ends := MapScatter.edge_ends(MapTiles.cell_centre(_map.neighbour(hex, d)) - c)
			best = minf(best, _segment(p, c + ends[0], c + ends[1]))
	return best


func _segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)
