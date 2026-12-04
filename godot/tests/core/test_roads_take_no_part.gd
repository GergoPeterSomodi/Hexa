extends GutTest
## Roads take no part in the rules (the owner's decision, 2026-12-04). The road data stays: the map keeps its roads and they
## are drawn as before (EdgeLines). What the tests pin here: road data changes no improvement reach (facts, pieces), and
## the drawn road lines come from the road array alone.

const SEEDS := [1, 2, 3]


func _place(level: int) -> Dictionary:
	return ImproveFixture.place(level)


func test_road_data_changes_no_improvement_reach() -> void:
	# The same block with a road and a track on every hex gives the same facts and the same pieces.
	var with_roads := ImproveFixture.block(9, 3, {"road": true, "track": true}, {Vector2i(4, 1): {"place": _place(4)}})
	var without := ImproveFixture.block(9, 3, {}, {Vector2i(4, 1): {"place": _place(4)}})
	for s: int in SEEDS:
		var a := WorldImprove.build(with_roads, s)
		var b := WorldImprove.build(without, s)
		for i: int in with_roads.hex_count():
			var hex := with_roads.hex_of(i)
			assert_eq(a.facts_at(hex), b.facts_at(hex), "facts of %s (seed %d)" % [hex, s])
			assert_eq(a.piece_at(hex), b.piece_at(hex), "piece of %s (seed %d)" % [hex, s])


func test_road_data_changes_no_facts_of_a_hex() -> void:
	var with_roads := ImproveFixture.map_of(4, 2, {Vector2i(1, 0): {"road": true}, Vector2i(2, 0): {"track": true}})
	var without := ImproveFixture.map_of(4, 2, {Vector2i(1, 0): {}, Vector2i(2, 0): {}})
	for hex: Vector2i in [Vector2i(1, 0), Vector2i(2, 0)]:
		assert_eq(Improve.facts_of(with_roads, hex), Improve.facts_of(without, hex), "facts of %s" % [hex])


func test_drawn_road_lines_come_from_the_road_array() -> void:
	# The road of quality 2 on the east edge of (1, 0) is drawn (a road line, 2.5 px wide); with the array zeroed nothing is.
	var drawn := ImproveFixture.map_of(4, 2, {Vector2i(1, 0): {"road": true}, Vector2i(2, 0): {"road": true}})
	var lines := EdgeLines.for_chunk(drawn, null, Vector2i(0, 0))
	var roads := 0
	for line: Dictionary in lines:
		if str(line["kind"]) == "road":
			roads += 1
			assert_eq(float(line["width"]), EdgeLines.ROAD_WIDTH[2], "a quality 2 road is drawn at its width")
	assert_gt(roads, 0, "the road is drawn")
	var bare := ImproveFixture.map_of(4, 2, {Vector2i(1, 0): {}, Vector2i(2, 0): {}})
	for line: Dictionary in EdgeLines.for_chunk(bare, null, Vector2i(0, 0)):
		assert_ne(str(line["kind"]), "road", "no road is drawn with no road data")
