## A fleeing army may not wade a large river (issue 498, point 2, owner decision 2026-11-28;
## docs/architecture/m7-build-spec.md 4.6, the end). North Italy by Geneva: the river between (2, 4) and its neighbours (3, 4),
## (2, 5) and (1, 5), and between (2, 3) and (3, 4), has no crossing there, so those edges take a march a season to wade. Where
## a case asks it, every other land hex is given to a country at peace, which closes it, so the wade is the only way out.
extends GutTest

const SWI := &"SWI"
const SAV := &"SAV"
const NEUTRAL := &"FRA"
const GENEVA := Vector2i(1, 4)
const LAUSANNE := Vector2i(2, 4)
const SION := Vector2i(3, 4)
const NORTH := Vector2i(2, 3)
const BEYOND_NORTH := Vector2i(3, 3)
const SOUTH := Vector2i(1, 5)
const MARSH_SIDE := Vector2i(2, 5)

var _g: Game


func before_each() -> void:
	Movement.clear_test_hostility()
	_g = WarFixture.game()
	Occupation.setup(_g)
	for army: Army in _g.armies.duplicate():
		Armies.remove(_g, army)
	WarFixture.at_war(_g, SWI, SAV)


func _cost(from: Vector2i, to: Vector2i, winter: bool = false) -> int:
	var i := _g.map.index_of(from)
	return StepCosts.of(_g.map, _g.defs).cost(i, Movement.direction(_g.map, i, _g.map.index_of(to)), winter)


## Gives every land hex to the country at peace but the hexes of `open`, which are unowned.
func _only(open: Array[Vector2i]) -> void:
	for i: int in _g.map.hex_count():
		if _g.map.land[i] == 1:
			_g.state.owner[i] = 0 if open.has(_g.map.hex_of(i)) else ArmyFixture.id_of(_g, NEUTRAL)
	_g.state.garrison.fill(0)


func _path(armies: Array[Army], hex: Vector2i, own_only: bool = false) -> Array[Vector2i]:
	return Battles.retreat_path(_g, armies[0].tag, armies, hex, own_only)


func _hexes(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(list)
	return out


func _swiss(hex: Vector2i, count: int = 1) -> Array[Army]:
	var out: Array[Army] = []
	for _k: int in count:
		out.append(WarFixture.army_at(_g, SWI, hex, 1))
	return out


## The ground the cases stand on: the same wade in summer and winter, and the two ways around it.
func test_the_river_east_of_lausanne_has_no_crossing() -> void:
	var wades: Array[int] = []
	for winter: bool in [false, true]:
		for edge: Array in [[LAUSANNE, SION], [SION, LAUSANNE], [NORTH, SION], [LAUSANNE, SOUTH], [LAUSANNE, MARSH_SIDE]]:
			wades.append(_cost(edge[0], edge[1], winter))
	var want: Array[int] = []
	want.resize(10)
	want.fill(StepCosts.WADE)
	assert_eq(wades, want)


func test_a_march_still_wades_it() -> void:
	var army := _swiss(SION)[0]
	var verdict: Dictionary = _g.check("march", {"army": army.id, "goal": LAUSANNE, "tag": SWI})
	assert_true(bool(verdict["ok"]), str(verdict.get("reason", "")))


func test_no_wade_on_the_first_step() -> void:
	_only([LAUSANNE, SION])
	var armies := _swiss(LAUSANNE)
	assert_eq(_path(armies, LAUSANNE), _hexes([]))
	assert_false(Battles.can_retreat(_g, SWI, LAUSANNE))


func test_no_wade_in_winter_either() -> void:
	while not Calendar.is_winter(_g.turn):
		_g.turn += 1
	_only([LAUSANNE, SION])
	assert_eq(_path(_swiss(LAUSANNE), LAUSANNE), _hexes([]))


func test_an_army_trapped_at_home_still_does_not_wade() -> void:
	_only([LAUSANNE, SION])
	for hex: Vector2i in [LAUSANNE, SION]:
		_g.state.owner[_g.map.index_of(hex)] = ArmyFixture.id_of(_g, SWI)
	var path := _path(_swiss(LAUSANNE), LAUSANNE)
	var walked: Array[Vector2i] = [LAUSANNE]
	walked.append_array(path)
	var wades := 0
	for k: int in path.size():
		wades += 1 if _cost(walked[k], walked[k + 1]) == StepCosts.WADE else 0
	assert_eq([wades, path.size() == 1 and path[0] == SION], [0, false], str(path))


func test_no_wade_from_the_other_bank_either() -> void:
	_only([LAUSANNE, SION])
	assert_eq(_path(_swiss(SION), SION), _hexes([]))


func test_no_wade_on_a_later_step() -> void:
	_only([GENEVA, LAUSANNE, SION])
	_g.state.owner[_g.map.index_of(SION)] = ArmyFixture.id_of(_g, SWI)  # its own land: the best spot, were it reached
	var armies := _swiss(GENEVA)
	var path := _path(armies, GENEVA)
	assert_false(path.has(SION), "not over the river after the first step: %s" % str(path))
	assert_eq(path, _hexes([LAUSANNE]), "the near bank is as far as it goes")


func test_the_way_around_the_river_is_taken() -> void:
	_only([GENEVA, LAUSANNE, NORTH, BEYOND_NORTH, SION])
	_g.state.owner[_g.map.index_of(SION)] = ArmyFixture.id_of(_g, SWI)
	assert_eq(_path(_swiss(GENEVA), GENEVA, true), _hexes([LAUSANNE, NORTH, BEYOND_NORTH, SION]))


func test_several_armies_find_no_way_over_the_river() -> void:
	_only([LAUSANNE, SION])
	assert_eq(_path(_swiss(LAUSANNE, 3), LAUSANNE), _hexes([]))


## A crossing on a river a march would otherwise wade (a ford, a bridge or a ferry), and a smaller river or a stream, stay open:
## one edge of each of these kinds the map holds, each the only way out of its hex.
func test_crossings_and_smaller_waters_are_still_crossed() -> void:
	var edges := _one_edge_of_each_water()
	var stopped: Array[String] = []
	for kind: String in edges:
		var from: Vector2i = edges[kind][0]
		var to: Vector2i = edges[kind][1]
		_only([from, to])
		var armies := _swiss(from)
		if _path(armies, from) != _hexes([to]):
			stopped.append("%s %s to %s" % [kind, str(from), str(to)])
		Armies.remove(_g, armies[0])
	var large := 0
	for kind: String in edges:
		large += 1 if kind.begins_with("large") else 0
	assert_gt(large, 0, "the map has a crossing on a large river: %s" % str(edges.keys()))
	assert_eq(stopped, [] as Array[String])


## {kind: [from, to]}: "large <crossing>" for a river of the wade class or wider with a crossing, "water <class>" for a stream
## or a smaller river with none; only steps a retreat may walk by the map (not blocked, closed or a wade).
func _one_edge_of_each_water() -> Dictionary:
	var out := {}
	var map := _g.map
	for i: int in map.hex_count():
		if map.land[i] != 1:
			continue
		for d: int in 6:
			var to := map.neighbour(map.hex_of(i), d)
			if not map.is_land(to):
				continue
			var cost := StepCosts.of(map, _g.defs).cost(i, d, Calendar.is_winter(_g.turn))
			if cost == StepCosts.BLOCKED or cost == StepCosts.CLOSED or cost == StepCosts.WADE:
				continue
			var e := StepCosts.edge_slot(i, d, map.index_of(to))
			var river := int(map.river[e])
			var crossing := int(map.crossing[e])
			var kind := ""
			if river >= _g.defs.river_wade_class and river < 4 and crossing >= 1 and crossing <= 4:
				kind = "large %d" % crossing
			elif river > 0 and (river < _g.defs.river_wade_class or river == 4) and crossing == 0:
				kind = "water %d" % river
			if kind != "" and not out.has(kind):
				out[kind] = [map.hex_of(i), to]
	return out


func test_withdraw_holds_when_its_own_land_lies_only_over_the_river() -> void:
	_only([LAUSANNE])
	_g.state.owner[_g.map.index_of(SION)] = ArmyFixture.id_of(_g, SWI)
	var input := _input_of_a_withdrawing_defender()
	assert_eq(str(input["stance"]["def"]), "hold")
	assert_false(bool(input["can_retreat"]["def"]))


func test_withdraw_stands_when_a_way_around_leads_to_its_own_land() -> void:
	_only([LAUSANNE, NORTH, BEYOND_NORTH])
	_g.state.owner[_g.map.index_of(SION)] = ArmyFixture.id_of(_g, SWI)
	var input := _input_of_a_withdrawing_defender()
	assert_eq(str(input["stance"]["def"]), "withdraw")
	assert_true(bool(input["can_retreat"]["def"]))


## A Swiss army on Withdraw at Lausanne, attacked from Geneva.
func _input_of_a_withdrawing_defender() -> Dictionary:
	Armies.set_standing(_g, _swiss(LAUSANNE)[0], Army.STANDING_WITHDRAW)
	var attacker := WarFixture.army_at(_g, SAV, GENEVA, 4)
	assert_true(Battles.engage(_g, attacker, LAUSANNE, 1, -1))
	return Battles.input_of(_g, _g.battles[0])


## One weak Swiss company stands on Lausanne and storms Geneva (issue 497): it is beaten. Returns the record.
func _storm_geneva() -> BattleRecord:
	var army := _swiss(LAUSANNE)[0]
	army.units[0].men = 40
	Armies.set_order(_g, army, Army.ORDER_STORM, GENEVA, PackedInt32Array())
	assert_true(Battles.engage(_g, army, GENEVA, 1, -1))
	Battles.season(_g)
	return _g.battle_records[0]


func _retreat_walks() -> Array:
	var out: Array = []
	for e: Dictionary in _g.events:
		if str(e.get("kind", "")) == "unit_moved" and StringName(str(e.get("why", ""))) == &"retreat":
			out.append(e["path"])
	return out


func test_the_swiss_beaten_at_geneva_flee_without_wading() -> void:
	var rec := _storm_geneva()
	assert_eq(str(rec.end["how"]), "broke")
	assert_eq(_retreat_walks(), [_hexes([GENEVA, SOUTH, MARSH_SIDE])], "not by Lausanne and over the river to Sion")


func test_a_beaten_side_with_only_the_river_surrenders() -> void:
	_only([LAUSANNE, SION])
	var defender := _swiss(LAUSANNE)[0]
	var id := defender.id
	var attacker := WarFixture.army_at(_g, SAV, GENEVA, 6)
	assert_true(Battles.engage(_g, attacker, LAUSANNE, 1, -1))
	Battles.season(_g)
	assert_eq(str(_g.battle_records[0].end["how"]), "surrendered")
	assert_null(Armies.by_id(_g, id))
