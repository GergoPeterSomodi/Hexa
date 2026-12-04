## The plain fields (docs/design/map/map-blend-spec.md 4.4 to 4.6 and 7; FieldLook and FieldScatter): the pinned digest of the north
## Italy recipes (the same map, the same fields, on every run), the neighbour rule and the repetition counts on a made-up plain, the
## fog rules F2 and F3 (an unknown hex leaks nothing), and the farm objects keep clear of rivers, roads and towns.
extends GutTest

const NORTH := "res://data/maps/north_italy.tres"
## The digest of every recipe of north Italy (seed of its id). A change of FieldLook's rule changes it: update it on purpose and
## say so in the notes (FieldLook.RULES).
const PINNED_DIGEST := "e33397aa139477a1781e2000e9de45e4019deac53fc931a654cd31edbc521be0"
const FARM := 0
const GRASS := 1
const WOODS := 2


func _plain(cols: int, rows: int, cover_id: int) -> MapData:
	var map := MapData.new()
	map.id = "fixture_plain_%d_%d" % [cols, cover_id]
	map.allocate(cols, rows)
	for i: int in map.hex_count():
		map.land[i] = 1
		map.cover[i] = cover_id
	return map


func _every_hex(map: MapData) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in map.hex_count():
		out.append(map.hex_of(i))
	return out


func _kind_at(map: MapData, seed_value: int, hex: Vector2i) -> int:
	return int(FieldLook.recipe(map, seed_value, hex)[FieldLook.R_KIND])


# ----- the rule and its digest -------------------------------------------------------------------------------------------


func test_hash_is_a_whole_number_in_range_and_stable() -> void:
	var a := FieldLook.hash_of(1480, 3, 7, 2)
	assert_eq(a, FieldLook.hash_of(1480, 3, 7, 2), "the same inputs give the same number")
	assert_true(a >= 0 and a <= 0xFFFFFFFF, "a 32-bit number")
	assert_ne(a, FieldLook.hash_of(1480, 3, 7, 3), "another slot is another number")


func test_neighbours_always_differ_in_class() -> void:
	var map := _plain(24, 14, FARM)
	var same: Array[String] = []
	for hex: Vector2i in _every_hex(map):
		for d: int in 6:
			var n := map.neighbour(hex, d)
			if map.has(n) and FieldLook.class_of(n) == FieldLook.class_of(hex):
				same.append("%s-%s" % [str(hex), str(n)])
	assert_eq(same, [] as Array[String], "the three classes touch each other only")


func test_pinned_digest_of_north_italy_recipes() -> void:
	var map := ResourceLoader.load(NORTH, "", ResourceLoader.CACHE_MODE_IGNORE) as MapData
	assert_not_null(map, "north Italy loads")
	var seed_value := FieldLook.seed_of(map.id)
	var digest := FieldLook.digest(map, seed_value, _every_hex(map))
	assert_eq(digest, PINNED_DIGEST, "the recipes of north Italy are the pinned ones (FieldLook.RULES %d)" % FieldLook.RULES)


# ----- which hexes have fields and the repetition counts (made-up plains) -------------------------------------------


func test_fields_only_on_plain_land() -> void:
	var map := _plain(6, 4, FARM)
	var seed_value := FieldLook.seed_of(map.id)
	var forest := map.index_of(Vector2i(1, 1))
	map.cover[forest] = WOODS
	var hill := map.index_of(Vector2i(2, 1))
	map.relief[hill] = 3
	var sea := map.index_of(Vector2i(3, 1))
	map.land[sea] = 0
	map.cover[sea] = MapData.COVER_SEA
	var town := map.index_of(Vector2i(4, 1))
	map.place_id[town] = 0
	var bad: Array[String] = []
	for hex: Vector2i in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)]:
		if FieldLook.has_fields(FieldLook.recipe(map, seed_value, hex)):
			bad.append(str(hex))
	assert_eq(bad, [] as Array[String], "woods, hills, sea and a town hex have no fields")
	assert_true(FieldLook.has_fields(FieldLook.recipe(map, seed_value, Vector2i(0, 0))), "a farm hex has fields")


func test_neighbours_of_one_plain_never_share_a_pattern_on_farmland() -> void:
	var map := _plain(30, 20, FARM)
	var seed_value := FieldLook.seed_of(map.id)
	var same := 0
	var pairs := 0
	var triple: Array[String] = []
	for hex: Vector2i in _every_hex(map):
		var k := _kind_at(map, seed_value, hex)
		var alike := 0
		for d: int in 6:
			var n := map.neighbour(hex, d)
			if not map.has(n):
				continue
			pairs += 1
			if _kind_at(map, seed_value, n) == k:
				same += 1
				alike += 1
		if alike >= 3:
			triple.append(str(hex))
	assert_eq(same, 0, "no two neighbouring farm hexes show the same pattern")
	assert_eq(triple, [] as Array[String], "no hex has three neighbours of its own pattern")
	assert_gt(pairs, 0, "the fixture has neighbours")


func test_grassland_shares_a_pattern_only_now_and_then() -> void:
	var map := _plain(30, 20, GRASS)
	var seed_value := FieldLook.seed_of(map.id)
	var same := 0
	var pairs := 0
	for hex: Vector2i in _every_hex(map):
		var k := _kind_at(map, seed_value, hex)
		if k < 0:
			continue
		for d: int in 6:
			var n := map.neighbour(hex, d)
			if not map.has(n) or _kind_at(map, seed_value, n) < 0:
				continue
			pairs += 1
			if _kind_at(map, seed_value, n) == k:
				same += 1
	assert_gt(pairs, 0, "grassland has fields")
	assert_lt(float(same) / float(maxi(pairs, 1)), 0.3, "a shared pattern on grassland is the exception (three pools of two: about one pair in four)")


func test_every_seven_by_seven_window_of_plains_holds_many_layouts() -> void:
	var map := _plain(30, 20, FARM)
	var seed_value := FieldLook.seed_of(map.id)
	var least := 999
	for row: int in range(3, 17):
		for col: int in range(3, 27):
			var layouts := {}
			for dy: int in range(-3, 4):
				for dx: int in range(-3, 4):
					var rec := FieldLook.recipe(map, seed_value, Vector2i(col + dx, row + dy))
					layouts[[rec[0], rec[1], rec[2], rec[3]]] = true
			least = mini(least, layouts.size())
	assert_gte(least, 16, "the fewest different layouts in any 7 x 7 window of plains (kind, turn, density, crop)")


# ----- fog (spec 7): an unknown hex leaks nothing, a known hex does not depend on one -------------------------------


func test_unknown_hexes_have_no_objects_and_known_ones_ignore_them() -> void:
	var map := _plain(20, 12, FARM)
	var seed_value := FieldLook.seed_of(map.id)
	var known := PackedByteArray()
	known.resize(map.hex_count())
	for i: int in map.hex_count():
		known[i] = 1 if (i % 5 != 0) else 0
	var before: Array[PackedInt32Array] = []
	for i: int in map.hex_count():
		before.append(FieldScatter.of_known_hex(map, seed_value, map.hex_of(i), known))
	# Change everything an unknown hex could tell: cover, relief, height, place.
	for i: int in map.hex_count():
		if known[i] == 0:
			map.cover[i] = WOODS if i % 2 == 0 else GRASS
			map.relief[i] = 4
			map.height_m[i] = 2400
			map.place_id[i] = 0
	var leaks: Array[String] = []
	for i: int in map.hex_count():
		var now := FieldScatter.of_known_hex(map, seed_value, map.hex_of(i), known)
		if known[i] == 0:
			if now.size() != 0:
				leaks.append("unknown %s has objects" % str(map.hex_of(i)))
		elif now != before[i]:
			leaks.append("known %s changed" % str(map.hex_of(i)))
	assert_eq(leaks, [] as Array[String], "nothing of an unknown hex shows, and a known hex is the same")


# ----- clear of rivers, roads and towns ----------------------------------------------------------------------------------


func test_objects_keep_clear_of_rivers_and_roads_on_their_own_edges() -> void:
	var map := _plain(24, 16, FARM)
	var seed_value := FieldLook.seed_of(map.id)
	for i: int in map.hex_count():
		var hex := map.hex_of(i)
		for d: int in 3:
			var e := map.edge_index(hex, d)
			if e >= 0 and FieldLook.hash_of(seed_value, hex.x, hex.y, 30 + d) % 3 == 0:
				map.river[e] = 2
			elif e >= 0 and FieldLook.hash_of(seed_value, hex.x, hex.y, 40 + d) % 4 == 0:
				map.road[e] = 2
		# A straight road along every row: the east edge carries it, so it runs through the hex middles (not along an edge).
		var east := map.edge_index(hex, 0)
		if east >= 0 and map.river[east] == 0:
			map.road[east] = 2
	var roads := 0
	for hex: Vector2i in _every_hex(map):
		for d: int in 6:
			if map.road_on(hex, d) != 0:
				roads += 1
	var near: Array[String] = []
	var placed := 0
	for hex: Vector2i in _every_hex(map):
		var rec := FieldLook.recipe(map, seed_value, hex)
		var objects := FieldScatter.of_hex(map, rec, hex)
		var k := 0
		while k + 2 < objects.size():
			placed += 1
			var p := Vector2(float(objects[k + 1]), float(objects[k + 2]))
			for d: int in 6:
				var pair := FieldLook.EDGE_CORNERS[d]
				var a := FieldLook.CORNERS[pair.x]
				var b := FieldLook.CORNERS[pair.y]
				if map.river_on(hex, d) != 0:
					var dist_river := FieldScatter._distance_to_segment(p, a, b)
					if dist_river < FieldScatter.CLEAR_PX:
						near.append("%s river dist %.1f" % [str(hex), dist_river])
				if map.road_on(hex, d) != 0:
					var dist_road := FieldScatter._distance_to_segment(p, Vector2.ZERO, (a + b) * 0.5)
					if dist_road < FieldScatter.CLEAR_PX:
						near.append("%s road dist %.1f" % [str(hex), dist_road])
			k += 3
	assert_gt(placed, 100, "the fixture places objects")
	assert_gt(roads, 100, "the fixture has roads through the hex middles")
	assert_eq(near, [] as Array[String], "no object stands on a river, or within the clearance of a road centreline (centre to edge midpoint)")


func test_no_object_stands_within_clearance_of_a_north_italy_road() -> void:
	var map := ResourceLoader.load(NORTH, "", ResourceLoader.CACHE_MODE_IGNORE) as MapData
	assert_not_null(map, "north Italy loads")
	var seed_value := FieldLook.seed_of(map.id)
	var roads := 0
	var placed := 0
	var near: Array[String] = []
	for hex: Vector2i in _every_hex(map):
		for d: int in 6:
			if map.road_on(hex, d) != 0:
				roads += 1
		var objects := FieldScatter.of_hex(map, FieldLook.recipe(map, seed_value, hex), hex)
		var k := 0
		while k + 2 < objects.size():
			placed += 1
			var p := Vector2(float(objects[k + 1]), float(objects[k + 2]))
			for d: int in 6:
				if map.road_on(hex, d) == 0:
					continue
				var pair := FieldLook.EDGE_CORNERS[d]
				var mid := (FieldLook.CORNERS[pair.x] + FieldLook.CORNERS[pair.y]) * 0.5
				var dist := FieldScatter._distance_to_segment(p, Vector2.ZERO, mid)
				if dist < FieldScatter.CLEAR_PX:
					near.append("%s dir %d dist %.1f" % [str(hex), d, dist])
			k += 3
	assert_gt(roads, 0, "north Italy has road edges")
	assert_gt(placed, 0, "north Italy has objects")
	assert_eq(near, [] as Array[String], "no object of north Italy stands within %.0f px of a road centreline" % FieldScatter.CLEAR_PX)


func test_objects_stay_inside_their_hex_and_apart_from_each_other() -> void:
	var map := _plain(24, 16, GRASS)
	var seed_value := FieldLook.seed_of(map.id)
	var bad: Array[String] = []
	for hex: Vector2i in _every_hex(map):
		var objects := FieldScatter.of_hex(map, FieldLook.recipe(map, seed_value, hex), hex)
		var k := 0
		var spots: Array[Vector2] = []
		while k + 2 < objects.size():
			var p := Vector2(float(objects[k + 1]), float(objects[k + 2]))
			if p.length() > 40.0:
				bad.append("%s far" % str(hex))
			for q: Vector2 in spots:
				if q.distance_to(p) < FieldScatter.SPOT_GAP_PX - 1.0:
					bad.append("%s crowded" % str(hex))
			spots.append(p)
			k += 3
	assert_eq(bad, [] as Array[String], "objects sit inside the hex and apart from each other")
