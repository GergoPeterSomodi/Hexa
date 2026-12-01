## A beaten army may not retreat through a neutral country's land (issue 498, point 1, owner decision 2026-11-28), but one
## trapped on its own country's land may (owner decision 2026-11-29; docs/architecture/m7-build-spec.md 4.6, the end). North Italy, repainted: every land hex belongs to a neutral country, and
## the side's way out is planted around the hex H it fights on. T is two steps from H: through M (one short step, then T), or
## the long way H, A, B, T. Each case sets the owners of H, M, A, B and T and reads the walk, the battle input and the end.
extends GutTest

var _g: Game
var _a: StringName  ## the beaten side
var _b: StringName  ## the country at war with it
var _n: StringName  ## a country at peace with it
var _h: Vector2i
var _m: Vector2i
var _via: Vector2i  ## A
var _on: Vector2i  ## B
var _t: Vector2i


func before_each() -> void:
	Movement.clear_test_hostility()
	_g = WarFixture.game()
	Occupation.setup(_g)
	for army: Army in _g.armies.duplicate():
		Armies.remove(_g, army)
	_a = ArmyFixture.TAG
	_b = WarFixture.neighbour_of(_g, _a)
	var others: Array[StringName] = []
	for c: Country in _g.countries:
		if c.tag != _a and c.tag != _b:
			others.append(c.tag)
	_n = others[0]
	WarFixture.at_war(_g, _a, _b)
	assert_true(_find_ground(), "the map has plain ground for the two ways")
	_g.state.garrison.fill(0)
	_g.state.occupier.fill(0)
	for i: int in _g.map.hex_count():
		if _g.map.land[i] == 1:
			_g.state.owner[i] = ArmyFixture.id_of(_g, _n)


## Finds H and the five hexes of the two ways: all land, every step of both ways open to walk in the game's season.
func _find_ground() -> bool:
	var map := _g.map
	var steps := StepCosts.of(map, _g.defs)
	for i: int in map.hex_count():
		var h := map.hex_of(i)
		if not map.is_land(h) or _land_around(h) < 6:
			continue
		for d: int in 6:
			var side := (d + 1) % 6
			var m := map.neighbour(h, d)
			var t := map.neighbour(m, d)
			var a := map.neighbour(h, side)
			var b := map.neighbour(a, d)
			var ways: Array = [[h, m, d], [m, t, d], [h, a, side], [a, b, d]]
			var last := _direction(b, t)
			if last < 0:
				continue
			ways.append([b, t, last])
			var good := true
			for way: Array in ways:
				var from: Vector2i = way[0]
				var to: Vector2i = way[1]
				if not map.is_land(from) or not map.is_land(to):
					good = false
					break
				var cost := steps.cost(map.index_of(from), int(way[2]), Calendar.is_winter(_g.turn))
				if cost == StepCosts.BLOCKED or cost == StepCosts.CLOSED or cost == StepCosts.WADE:
					good = false
					break
			if good and ImproveRules.hex_distance(h, t) == 2:
				_h = h
				_m = m
				_via = a
				_on = b
				_t = t
				return true
	return false


## The land neighbours of a hex.
func _land_around(hex: Vector2i) -> int:
	var count := 0
	for d: int in 6:
		if _g.map.is_land(_g.map.neighbour(hex, d)):
			count += 1
	return count


func _direction(from: Vector2i, to: Vector2i) -> int:
	for d: int in 6:
		if _g.map.neighbour(from, d) == to:
			return d
	return -1


## Sets the owner of `hex` (&"" for unowned land).
func _own(hex: Vector2i, tag: StringName) -> void:
	_g.state.owner[_g.map.index_of(hex)] = ArmyFixture.id_of(_g, tag) if tag != &"" else 0


## `count` armies of one pikeman company of the beaten side on H.
func _beaten(count: int = 1) -> Array[Army]:
	var out: Array[Army] = []
	for _k: int in count:
		out.append(WarFixture.army_at(_g, _a, _h, 1))
	return out


func _path(armies: Array[Army], own_only: bool = false) -> Array[Vector2i]:
	return Battles.retreat_path(_g, _a, armies, _h, own_only)


func _hexes(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(list)
	return out


func test_a_retreat_goes_around_neutral_land() -> void:
	_own(_h, _a)
	_own(_via, &"")
	_own(_on, &"")
	_own(_t, _a)
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([_via, _on, _t]), "the long way, not through the neutral hex")
	assert_true(Battles.can_retreat(_g, _a, _h))


func test_the_short_way_is_taken_when_it_is_not_neutral() -> void:
	_own(_h, _a)
	_own(_m, &"")
	_own(_via, &"")
	_own(_on, &"")
	_own(_t, _a)
	assert_eq(_path(_beaten()), _hexes([_m, _t]))


func test_away_from_home_no_way_but_through_neutral_land_is_no_retreat() -> void:
	_own(_h, &"")
	_own(_t, _a)  # own land two steps away, neutral land all around H
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([]), "no walk")
	assert_eq(Battles.retreat_spot(_g, _a, armies, _h, false), Army.NO_HEX)
	assert_false(Battles.can_retreat(_g, _a, _h))
	assert_eq(_path(armies, true), _hexes([]), "a Withdraw neither")


func test_an_army_trapped_on_its_own_land_flees_through_neutral_land() -> void:
	_own(_h, _a)
	_own(_t, _a)
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([_m, _t]), "through the neutral hex to its own land")
	assert_eq(_path(armies, true), _hexes([_m, _t]), "a Withdraw too")
	assert_true(Battles.can_retreat(_g, _a, _h))


func test_an_army_trapped_at_home_never_stops_on_neutral_land() -> void:
	_own(_h, _a)  # nothing open anywhere
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([]))
	assert_false(Battles.can_retreat(_g, _a, _h))


func test_an_army_at_home_with_an_open_way_out_does_not_cross_neutral_land() -> void:
	_own(_h, _a)
	_own(_via, &"")
	_own(_t, _a)  # its own land lies two steps off through the neutral hex M; open land is one step off
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([_via]), "the open hex, not through M to home")
	assert_eq(_path(armies, true), _hexes([]), "and so it cannot Withdraw home")


func test_enemy_and_unowned_land_stay_passable() -> void:
	_own(_h, _a)
	_own(_via, _b)
	_own(_on, &"")
	_own(_t, _a)
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([_via, _on, _t]), "a broken side")
	assert_eq(_path(armies, true), _hexes([_via, _on, _t]), "a Withdraw, to its own land")


func test_the_owner_of_a_hex_decides_not_who_occupies_it() -> void:
	_own(_h, &"")
	_own(_t, _a)
	WarFixture.set_occupier(_g, _m, _b)  # neutral land held by the enemy: closed, as it is to a march
	assert_false(Movement.open_to(_g, _a, _m))
	assert_eq(_path(_beaten()), _hexes([]))


func test_several_armies_of_a_side_take_the_same_way_around() -> void:
	_own(_h, &"")
	_own(_via, &"")
	_own(_on, &"")
	_own(_t, _a)
	var armies := _beaten(3)
	assert_eq(_path(armies), _hexes([_via, _on, _t]))
	_own(_via, _n)
	assert_eq(_path(armies), _hexes([]), "and none of them goes through when that way closes")


## An army can stand on neutral land only through the developer's transfer: it gets no special way out.
func test_an_army_on_neutral_land_may_step_onto_open_land_beside_it() -> void:
	_own(_h, _n)
	_own(_via, _a)
	assert_eq(_path(_beaten()), _hexes([_via]))


func test_an_army_deep_in_neutral_land_has_no_retreat() -> void:
	_own(_h, _n)
	_own(_t, _a)  # its own land two steps away, through the country it stands in
	assert_eq(_path(_beaten()), _hexes([]))
	assert_false(Battles.can_retreat(_g, _a, _h))


func test_an_army_on_neutral_land_never_stops_on_it() -> void:
	_own(_h, _n)
	_own(_m, _n)
	var armies := _beaten()
	assert_eq(_path(armies), _hexes([]), "the neutral land it may leave is no retreat spot")
	assert_false(Battles.can_retreat(_g, _a, _h))


## The standing order Withdraw: the stance and the flags of the fight's input.
func _input_of_a_withdrawing_defender() -> Dictionary:
	var defender := _beaten()[0]
	Armies.set_standing(_g, defender, Army.STANDING_WITHDRAW)
	var attacker := WarFixture.army_at(_g, _b, _m, 4)
	assert_true(Battles.engage(_g, attacker, _h, 1, -1))
	return Battles.input_of(_g, _g.battles[0])


func test_withdraw_stands_for_an_army_trapped_at_home() -> void:
	_own(_h, _a)
	_own(_t, _a)
	var input := _input_of_a_withdrawing_defender()
	assert_eq(str(input["stance"]["def"]), "withdraw")
	assert_true(bool(input["can_retreat"]["def"]))


func test_withdraw_holds_when_its_own_land_lies_only_beyond_neutral_land() -> void:
	_own(_h, _a)
	_own(_via, &"")  # an open way out, so it is not trapped
	_own(_t, _a)
	var input := _input_of_a_withdrawing_defender()
	assert_eq(str(input["stance"]["def"]), "hold")
	assert_true(bool(input["can_retreat"]["def"]), "it may still flee when beaten")


func test_withdraw_stands_when_a_way_around_leads_to_its_own_land() -> void:
	_own(_h, _a)
	_own(_via, &"")
	_own(_on, _b)
	_own(_t, _a)
	var input := _input_of_a_withdrawing_defender()
	assert_eq(str(input["stance"]["def"]), "withdraw")
	assert_true(bool(input["can_retreat"]["def"]))


## A weak army on H against a strong one that comes from M: the phase fights it. Returns the record.
func _fight(defenders: Array[Army]) -> BattleRecord:
	for army: Army in defenders:
		army.units[0].men = 40
	var attacker := WarFixture.army_at(_g, _b, _m, 6)
	assert_true(Battles.engage(_g, attacker, _h, 1, -1))
	Battles.season(_g)
	return _g.battle_records[0]


func test_a_beaten_side_trapped_at_home_walks_through_neutral_land() -> void:
	_own(_h, _a)
	_own(_t, _a)
	var defenders := _beaten(2)
	var rec := _fight(defenders)
	assert_ne(str(rec.end["how"]), "surrendered")
	assert_eq((rec.end["retreat"] as Dictionary).values(), [_t, _t])


func test_a_beaten_side_away_from_home_with_only_a_neutral_way_out_surrenders() -> void:
	_own(_h, &"")
	_own(_t, _a)
	var defenders := _beaten(2)
	var ids := [defenders[0].id, defenders[1].id]
	var rec := _fight(defenders)
	assert_eq(str(rec.end["how"]), "surrendered")
	assert_eq((rec.end["surrendered"] as PackedInt32Array).size(), 2, "both armies' companies")
	assert_null(Armies.by_id(_g, ids[0]))
	assert_null(Armies.by_id(_g, ids[1]))


## BB4: an ordered Withdraw allowed on the trapped walk (the only way home, through neutral land) still goes home when a
## company lost in the fight makes room on another hex, so that the side is trapped no longer. P: that side surrendering.
func test_an_ordered_withdrawal_still_goes_home_when_a_loss_opens_another_way() -> void:
	_own(_h, _a)
	_own(_via, &"")
	_own(_t, _a)
	var war := _g.defs.war
	for field: String in ["morale_per_loss", "front_drain", "reserve_drain", "hunger_drain", "flank_morale", "centre_shock",
			"flee_morale"]:
		war.set(field, 0)
	WarFixture.army_at(_g, _a, _via, _g.defs.stack_limit - 1)  # room for one company there
	var defenders := _beaten(2)
	var attacker := WarFixture.army_at(_g, _b, _m, 2)
	assert_true(Battles.engage(_g, attacker, _h, 1, -1))
	assert_eq(_g.player, _a, "precondition: the side is the player's")
	assert_true(BattleLive.open(_g, _g.battles[0]))
	BattleLive.play_day(_g, {})
	# The company on a flank falls in the fight (the centre's holds the line).
	var st := _g.live_battle.state
	var centre: int = (st.lanes[1] as Array)[st.centre()]
	var survivor := defenders[0] if defenders[0].units[0].id == centre else defenders[1]
	var fallen := defenders[1] if survivor == defenders[0] else defenders[0]
	st.fighter(fallen.units[0].id)["men"] = 0
	var alone: Array[Army] = [survivor]
	assert_eq(_path(alone, true), _hexes([]), "premise: one company fits the open hex, and no walk from there leads home")
	var said := BattleLive.day_check(_g, {"hex": _h, "stance": "withdraw", "tag": _a})
	assert_true(bool(said["ok"]), str(said["reason"]))
	var out := BattleLive.play_day(_g, {"stance": "withdraw"})
	var rec := Battles.record(_g, int(out["record"]))
	assert_eq(str(rec.end["how"]), "withdrew")
	assert_eq(rec.end["retreat"], {survivor.id: _t}, "home, through the neutral hex")
	assert_eq(survivor.hex, _t)


func test_a_beaten_side_walks_the_way_around() -> void:
	_own(_h, _a)
	_own(_via, &"")
	_own(_on, &"")
	_own(_t, _a)
	var defenders := _beaten(2)
	var rec := _fight(defenders)
	var walked: Array = []
	for e: Dictionary in _g.events:
		if str(e.get("kind", "")) == "unit_moved" and StringName(str(e.get("why", ""))) == &"retreat":
			walked.append(e["path"])
	var want := _hexes([_h, _via, _on, _t])
	assert_eq(walked, [want, want], "both armies, around the neutral hex")
	assert_eq((rec.end["retreat"] as Dictionary).values(), [_t, _t])
