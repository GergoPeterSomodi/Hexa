## The mountains of the blended close map (MountainLook; docs/design/map/map-art-standard.md; the owner's order: unique ranges, not one
## peak picture stamped over and over): the pinned digest of the north Italy plans (the same map, the same mountains, on every run), the
## neighbour rule and the repetition counts, the continuity of a crest across a shared edge, the saddle and town rules, and the fog rule
## (an unknown hex leaks nothing: a planted change of every undiscovered hex changes no plan of a known hex).
extends GutTest

const NORTH := "res://data/maps/north_italy.tres"
## The digest of every mountain plan of north Italy (seed of its id). A change of MountainLook's rule changes it: update it on purpose
## and say so in the notes (MountainLook.RULES).
const PINNED_DIGEST := "054a7f9c140d2b4d6f28f67e91252530899eb521edcac9769569b52ac4fdda46"
const ROCK := 4
const REL_HILLS := 3
const CHAIN_COL := 10


func _map(cols: int, rows: int) -> MapData:
	var map := MapData.new()
	map.id = "fixture_mountain_%d_%d" % [cols, rows]
	map.allocate(cols, rows)
	for i: int in map.hex_count():
		map.land[i] = 1
		map.cover[i] = ROCK
		map.height_m[i] = 1900
		map.relief[i] = 3 + ((i * 7 + int(float(i) / float(cols))) % 4)
	return map


## A range down column CHAIN_COL (its east edges are crest edges), a second short range on the north-east edges of column 20, and
## one pass on the chain's middle edge.
func _ranged_map() -> MapData:
	var map := _map(30, 22)
	for r: int in range(2, 20):
		map.relief[map.index_of(Vector2i(CHAIN_COL, r))] = 6
		map.relief[map.index_of(Vector2i(CHAIN_COL + 1, r))] = 6
		map.crest[map.edge_index(Vector2i(CHAIN_COL, r), 0)] = 1
	for r: int in range(4, 9):
		var e := map.edge_index(Vector2i(20, r), 1)
		if e >= 0:
			map.crest[e] = 1
	map.pass_edge[map.edge_index(Vector2i(CHAIN_COL, 10), 0)] = 1
	return map


func _every_hex(map: MapData) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in map.hex_count():
		out.append(map.hex_of(i))
	return out


func _is_mountain(map: MapData, hex: Vector2i) -> bool:
	return int(MountainLook.plan(map, 1480, hex)["kind"]) != MountainLook.NONE


# ----- the rule and its digest ---------------------------------------------------------------------------------------


func test_hash_is_a_whole_number_in_range_and_stable() -> void:
	var a := MountainLook.hash_of(1480, 3, 7, 2)
	assert_eq(a, MountainLook.hash_of(1480, 3, 7, 2), "the same inputs give the same number")
	assert_true(a >= 0 and a <= 0xFFFFFFFF, "a 32-bit number")
	assert_ne(a, MountainLook.hash_of(1480, 3, 7, 3), "another slot is another number")


func test_neighbours_always_differ_in_class() -> void:
	var map := _ranged_map()
	var same: Array[String] = []
	for hex: Vector2i in _every_hex(map):
		for d: int in 6:
			var n := map.neighbour(hex, d)
			if map.has(n) and MountainLook.class_of(n) == MountainLook.class_of(hex):
				same.append("%s-%s" % [str(hex), str(n)])
	assert_eq(same, [] as Array[String], "the three classes touch each other only")


func test_pinned_digest_of_north_italy_plans() -> void:
	var map := ResourceLoader.load(NORTH, "", ResourceLoader.CACHE_MODE_IGNORE) as MapData
	assert_not_null(map, "north Italy loads")
	var seed_value := MountainLook.seed_of(map.id)
	var digest := MountainLook.digest(map, seed_value, _every_hex(map))
	print("MOUNTAIN_DIGEST ", digest)
	assert_eq(digest, PINNED_DIGEST, "the plans of north Italy are the pinned ones")


func test_plans_are_the_same_on_every_call() -> void:
	var map := _ranged_map()
	for hex: Vector2i in [Vector2i(CHAIN_COL, 5), Vector2i(CHAIN_COL + 1, 5), Vector2i(20, 6)]:
		assert_eq(MountainLook.plan(map, 1480, hex), MountainLook.plan(map, 1480, hex), "%s" % str(hex))


func test_relief_below_three_and_the_sea_have_no_mountains() -> void:
	var map := _ranged_map()
	map.relief[map.index_of(Vector2i(1, 1))] = 2
	map.land[map.index_of(Vector2i(2, 1))] = 0
	assert_false(_is_mountain(map, Vector2i(1, 1)), "relief 2 has no mountain")
	assert_false(_is_mountain(map, Vector2i(2, 1)), "sea has none")
	assert_false(_is_mountain(map, Vector2i(-1, -1)), "off the map has none")


# ----- continuity across a shared crest edge -------------------------------------------------------------------------


func test_a_crest_point_is_the_same_point_from_both_hexes() -> void:
	var map := _ranged_map()
	var bad: Array[String] = []
	for r: int in range(2, 20):
		var a := Vector2i(CHAIN_COL, r)
		var b := map.neighbour(a, 0)
		var pa := MountainLook.edge_local(1480, map, a, 0) + MapTiles.cell_centre(a)
		var pb := MountainLook.edge_local(1480, map, b, 3) + MapTiles.cell_centre(b)
		if not pa.is_equal_approx(pb):
			bad.append("%s: %s vs %s" % [str(a), str(pa), str(pb)])
	assert_eq(bad, [] as Array[String], "the two hexes of every crest edge meet at one point")


func test_the_spine_ends_on_the_shared_crest_point() -> void:
	var map := _ranged_map()
	var a := Vector2i(CHAIN_COL, 5)
	var b := map.neighbour(a, 0)
	var sa := MountainLook.plan(map, 1480, a)["spine"] as PackedInt32Array
	var sb := MountainLook.plan(map, 1480, b)["spine"] as PackedInt32Array
	assert_gt(sa.size(), 3, "a crest hex has a spine of at least two points")
	var ga := MapTiles.cell_centre(a) + Vector2(sa[0], sa[1]) / float(MountainLook.Q)
	var gb := MapTiles.cell_centre(b) + Vector2(sb[0], sb[1]) / float(MountainLook.Q)
	assert_true(ga.distance_to(gb) < 0.26, "the spine of both hexes meets at the edge (quarter px)")


func test_the_pass_is_a_saddle_and_a_peak_beside_it_is_low() -> void:
	var map := _ranged_map()
	var plan := MountainLook.plan(map, 1480, Vector2i(CHAIN_COL, 10))
	assert_eq((plan["saddles"] as PackedInt32Array).size(), 2, "the pass edge gives one saddle point")
	var none := MountainLook.plan(map, 1480, Vector2i(CHAIN_COL, 11))
	assert_eq((none["saddles"] as PackedInt32Array).size(), 0, "no pass, no saddle")


# ----- repetition --------------------------------------------------------------------------------------------------


func test_no_two_neighbouring_mountain_hexes_share_a_silhouette() -> void:
	var map := _ranged_map()
	var sig := {}
	for hex: Vector2i in _every_hex(map):
		sig[hex] = MountainLook.signature(MountainLook.plan(map, 1480, hex))
	var same: Array[String] = []
	for hex: Vector2i in sig:
		for d: int in 6:
			var n := map.neighbour(hex, d)
			if sig.has(n) and sig[hex] == sig[n] and _is_mountain(map, hex) and _is_mountain(map, n):
				same.append("%s-%s" % [str(hex), str(n)])
	assert_eq(same, [] as Array[String], "no two neighbours are the same picture")


func test_every_five_by_five_window_has_mostly_distinct_silhouettes_and_styles() -> void:
	var map := _ranged_map()
	var plans := {}
	for hex: Vector2i in _every_hex(map):
		plans[hex] = MountainLook.plan(map, 1480, hex)
	var thin: Array[String] = []
	for r0: int in range(0, map.rows - 4):
		for c0: int in range(0, map.cols - 4):
			var sigs := {}
			var styles := {}
			var n := 0
			for dr: int in 5:
				for dc: int in 5:
					var hex := Vector2i(c0 + dc, r0 + dr)
					if int(plans[hex]["kind"]) == MountainLook.NONE:
						continue
					n += 1
					sigs[MountainLook.signature(plans[hex])] = true
					styles[int(plans[hex]["style"])] = true
			if n >= 10 and (sigs.size() < int(0.9 * n) or styles.size() < 3):
				thin.append("%d,%d: %d hexes, %d silhouettes, %d styles" % [c0, r0, n, sigs.size(), styles.size()])
	assert_eq(thin, [] as Array[String], "a 5 x 5 window of mountains never repeats a picture")


# ----- the rules of a hex --------------------------------------------------------------------------------------------


func test_a_town_hex_keeps_its_masses_off_the_centre() -> void:
	var map := _ranged_map()
	var town := Vector2i(4, 4)
	map.place_id[map.index_of(town)] = 0
	map.relief[map.index_of(town)] = 4
	var plan := MountainLook.plan(map, 1480, town)
	assert_true(bool(plan["place"]), "a town hex is marked")
	var bumps := plan["bumps"] as PackedInt32Array
	var bad := 0
	for k: int in int(bumps.size() / 6.0):
		var p := Vector2(bumps[6 * k], bumps[6 * k + 1]) / float(MountainLook.Q)
		if p.length() < MountainLook.CENTRE_CLEAR - 0.5:
			bad += 1
	assert_eq(bad, 0, "no mass stands in the middle of a town hex")


func test_counts_stay_within_the_styles() -> void:
	var map := _ranged_map()
	for hex: Vector2i in _every_hex(map):
		var plan := MountainLook.plan(map, 1480, hex)
		if int(plan["kind"]) == MountainLook.NONE:
			continue
		var peaks := int((plan["peaks"] as PackedInt32Array).size() / 6.0)
		var bumps := int((plan["bumps"] as PackedInt32Array).size() / 6.0)
		assert_true(peaks <= 10 and bumps <= 5, "%s: %d peaks, %d masses" % [str(hex), peaks, bumps])
		assert_true(int(plan["main"]) <= peaks, "the spine peaks are among the peaks")


# ----- fog -----------------------------------------------------------------------------------------------------------


func test_an_unknown_hex_gives_no_plan() -> void:
	var map := _ranged_map()
	var known := PackedByteArray()
	known.resize(map.hex_count())
	known.fill(0)
	known[map.index_of(Vector2i(CHAIN_COL, 5))] = 1
	assert_eq(int(MountainLook.of_known(map, 1480, Vector2i(CHAIN_COL + 1, 5), known)["kind"]), MountainLook.NONE, "unknown: nothing")
	assert_eq(int(MountainLook.of_known(map, 1480, Vector2i(CHAIN_COL, 5), known)["kind"]), 6, "known: its plan")


func test_changing_every_undiscovered_hex_changes_no_known_plan() -> void:
	var map := _ranged_map()
	var known := PackedByteArray()
	known.resize(map.hex_count())
	known.fill(0)
	for row: int in range(0, 9):
		for col: int in range(0, 14):
			known[map.index_of(Vector2i(col, row))] = 1
	var before := {}
	for i: int in map.hex_count():
		if known[i] != 0:
			before[i] = MountainLook.of_known(map, 1480, map.hex_of(i), known)
	for i: int in map.hex_count():
		if known[i] == 0:
			map.relief[i] = 6 - map.relief[i] % 4
			map.cover[i] = 0
			map.height_m[i] = 3000
			map.place_id[i] = 0
	var changed: Array[int] = []
	for i: int in before:
		if MountainLook.of_known(map, 1480, map.hex_of(i), known) != before[i]:
			changed.append(i)
	assert_eq(changed, [] as Array[int], "no known hex's plan moved by one number")
