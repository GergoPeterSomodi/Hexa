## Halving an army and joining several (ArmyHalves, ArmyRegroup): the composition of both halves, the men, the refusals, the
## all-or-nothing join, split then join giving the army back, and the replay of the logged steps.
extends GutTest

var _g: Game
var _hex: Vector2i
var _tag: StringName = ArmyFixture.TAG
var _pike := 0
var _xbow := 0
var _knight := 0
var _bomb := 0


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	for i: int in _g.defs.units.size():
		match String(_g.defs.units[i].key):
			"pikemen":
				_pike = i
			"crossbowmen":
				_xbow = i
			"knights":
				_knight = i
			"bombards":
				_bomb = i


## An army on `hex` with `mix` ({kind: count}); `men` (optional) sets the men of its companies in id order.
func _army(mix: Dictionary, hex: Vector2i = _hex, men: Array = []) -> Army:
	var a := Armies.create(_g, _tag, hex, "Army of test")
	for kind: int in mix:
		Armies.add_units(_g, a, kind, int(mix[kind]), _g.turn - 1, hex)
	for i: int in mini(men.size(), a.units.size()):
		a.units[i].men = int(men[i])
	Armies.set_points(_g, a, Allowance.full(_g, a))
	return a


func _count(a: Army, kind: int, ids: PackedInt32Array = PackedInt32Array()) -> int:
	var n := 0
	for u: Unit in a.units:
		if u.kind == kind and (ids.is_empty() or ids.has(u.id)):
			n += 1
	return n


func _in(a: Army, kind: int, ids: PackedInt32Array) -> int:
	var n := 0
	for id: int in ids:
		var u := a.unit(id)
		if u != null and u.kind == kind:
			n += 1
	return n


func _kinds_of(a: Army) -> Dictionary:
	var out := {}
	for u: Unit in a.units:
		out[u.kind] = int(out.get(u.kind, 0)) + 1
	return out


func test_even_mix_halves_by_kind() -> void:
	var a := _army({_pike: 4, _xbow: 2, _knight: 2})
	var ids := ArmyHalves.half_of(_g, a.id)
	assert_eq(ids.size(), 4)
	assert_eq(_in(a, _pike, ids), 2)
	assert_eq(_in(a, _xbow, ids), 1)
	assert_eq(_in(a, _knight, ids), 1)


func test_five_pikes_and_a_knight() -> void:
	var a := _army({_pike: 5, _knight: 1})
	var ids := ArmyHalves.half_of(_g, a.id)
	assert_eq(ids.size(), 3)
	assert_eq(_in(a, _pike, ids), 2 + 1 - _in(a, _knight, ids), "three companies leave")
	# base: 2 pikes; one open place goes to the kind with most companies (pikes): 3 pikes, 0 knights
	assert_eq(_in(a, _pike, ids), 3)
	assert_eq(_in(a, _knight, ids), 0)


func test_three_odd_kinds() -> void:
	var a := _army({_pike: 3, _xbow: 3, _knight: 1})
	var ids := ArmyHalves.half_of(_g, a.id)
	assert_eq(ids.size(), 3)
	assert_eq(_in(a, _pike, ids), 2, "the first of the largest kinds takes the open place")
	assert_eq(_in(a, _xbow, ids), 1)
	assert_eq(_in(a, _knight, ids), 0)


func test_two_kinds_one_each() -> void:
	var a := _army({_pike: 1, _knight: 1})
	var ids := ArmyHalves.half_of(_g, a.id)
	assert_eq(ids.size(), 1)
	var rest := _army({_pike: 1, _xbow: 1})
	assert_eq(ArmyHalves.half_of(_g, rest.id).size(), 1)


func test_one_company_cannot_split() -> void:
	var a := _army({_pike: 1})
	assert_eq(ArmyHalves.half_of(_g, a.id).size(), 0)
	assert_eq(ArmyHalves.split_reason(_g, a.id, _tag), "a split needs two companies")
	assert_eq(ArmyHalves.half_of(_g, 9999).size(), 0)


func test_twelve_companies() -> void:
	var a := _army({_pike: 5, _xbow: 4, _knight: 2, _bomb: 1})
	var ids := ArmyHalves.half_of(_g, a.id)
	assert_eq(ids.size(), 6)
	assert_eq(_in(a, _pike, ids), 3, "pikes: 2 + the open place")
	assert_eq(_in(a, _xbow, ids), 2)
	assert_eq(_in(a, _knight, ids), 1)
	assert_eq(_in(a, _bomb, ids), 0)


func test_men_are_shared_out() -> void:
	var a := _army({_pike: 4}, _hex, [100, 90, 80, 70])
	var ids := ArmyHalves.half_of(_g, a.id)
	var gone := 0
	for id: int in ids:
		gone += a.unit(id).men
	assert_eq(ids.size(), 2)
	assert_eq(gone, 170, "the strong and the weak are shared: 90 + 80")
	assert_false(ids.has(a.units[0].id) and ids.has(a.units[1].id), "not both strongest")
	assert_false(ids.has(a.units[2].id) and ids.has(a.units[3].id), "not both weakest")


func test_deterministic_sorted_and_read_only() -> void:
	var a := _army({_pike: 3, _xbow: 3, _knight: 2}, _hex, [50, 90, 70, 60, 80, 100, 20, 30])
	var digest := _g.digest()
	var one := ArmyHalves.half_of(_g, a.id)
	var two := ArmyHalves.half_of(_g, a.id)
	assert_eq(one, two)
	var sorted := Array(one)
	sorted.sort()
	assert_eq(Array(one), sorted, "ids sorted")
	assert_eq(_g.digest(), digest, "read only")
	for id: int in one:
		assert_not_null(a.unit(id), "an id of the army")


func test_split_in_half_and_join_back() -> void:
	var a := _army({_pike: 4, _xbow: 2, _knight: 2})
	var before := a.units.map(func(u: Unit) -> int: return u.id)
	var verdict := ArmyRegroup.split_in_half(_g, _tag, a.id)
	assert_true(bool(verdict["ok"]), str(verdict["reason"]))
	var fresh := Armies.by_id(_g, int(verdict["army"]))
	assert_eq(fresh.units.size(), 4)
	assert_eq(a.units.size(), 4)
	assert_eq(_kinds_of(fresh), _kinds_of(a), "both halves hold the same kinds")
	var joined := ArmyRegroup.merge_all(_g, _tag, PackedInt32Array([a.id, fresh.id]))
	assert_true(bool(joined["ok"]), str(joined["reason"]))
	assert_eq(int(joined["army"]), a.id)
	var ids := a.units.map(func(u: Unit) -> int: return u.id)
	ids.sort()
	before.sort()
	assert_eq(ids, before, "the same companies are back")
	assert_null(Armies.by_id(_g, fresh.id))


func test_merge_plan_refusals() -> void:
	var a := _army({_pike: 2})
	var b := _army({_xbow: 1})
	var elsewhere := _army({_pike: 1}, _g.map.hex_of(0))
	var other := Armies.create(_g, ArmyFixture.other_tag(_g), _hex, "Foreign")
	Armies.add_units(_g, other, _pike, 1, _g.turn - 1, _hex)
	assert_eq(ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([a.id]))["reason"], "a join needs two armies")
	assert_eq(ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([a.id, 9999]))["reason"], "no army 9999")
	assert_eq(ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([a.id, a.id]))["reason"], "an army cannot join itself")
	assert_eq(ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([a.id, other.id]))["reason"], "not your army")
	assert_eq(ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([a.id, elsewhere.id]))["reason"],
		"the armies stand on different hexes")
	var plan := ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([b.id, a.id]))
	assert_true(bool(plan["ok"]))
	assert_eq(int(plan["into"]), b.id, "the first given is the main army")
	assert_eq(plan["armies"], PackedInt32Array([a.id]))
	assert_eq(int(plan["companies"]), 3)


func test_preview_follows_the_move_point_rule() -> void:
	var a := _army({_pike: 2})
	var b := _army({_knight: 1})
	Armies.set_points(_g, a, 1)
	var plan := ArmyRegroup.merge_plan(_g, _tag, PackedInt32Array([a.id, b.id]))
	var text := str(plan["text"])
	var guess := int(plan["left"])
	var result := ArmyRegroup.merge_all(_g, _tag, PackedInt32Array([a.id, b.id]))
	assert_true(bool(result["ok"]))
	assert_eq(a.points, guess, "the preview is what the joined army has")
	assert_eq(text, "3 companies, %d move point%s left" % [guess, "" if guess == 1 else "s"])


func test_merge_all_is_all_or_nothing() -> void:
	var a := _army({_pike: 2})
	var b := _army({_xbow: 1})
	var elsewhere := _army({_pike: 1}, _g.map.hex_of(0))
	var digest := _g.digest()
	var log_size := _g.action_log.size()
	var verdict := ArmyRegroup.merge_all(_g, _tag, PackedInt32Array([a.id, b.id, elsewhere.id]))
	assert_false(bool(verdict["ok"]))
	assert_eq(_g.digest(), digest, "nothing changed")
	assert_eq(_g.action_log.size(), log_size)


func test_three_armies_join_in_order_and_replay_alike() -> void:
	var start_log := _g.action_log.size()
	var a := _army({_pike: 4, _xbow: 2, _knight: 2})
	var b := _army({_pike: 1})
	var c := _army({_knight: 1})
	var split := ArmyRegroup.split_in_half(_g, _tag, a.id)
	assert_true(bool(split["ok"]))
	var joined := ArmyRegroup.merge_all(_g, _tag, PackedInt32Array([b.id, c.id, int(split["army"])]))
	assert_true(bool(joined["ok"]), str(joined["reason"]))
	assert_eq(_g.action_log.size() - start_log, 3, "a split and two joins, each a logged action")
	assert_eq(Armies.by_id(_g, b.id).units.size(), 6)


func test_replay_gives_the_same_digest() -> void:
	# Savoy at Turin, set up only through logged doors, so the replay can play the same game again
	var turin := Vector2i(5, 9)
	var g := EconomyFixture.game(&"SAV", false, true, EconomyFixture.SEED, false, false)
	var c := Countries.by_tag(g, &"SAV")
	g.dev_money(&"SAV", 1500 - c.treasury)
	var iron := g.defs.good_id(&"iron")
	g.dev_goods(&"SAV", iron, 20 - c.stock[iron])
	g.dev_people(turin, 10000)
	var first := ArmyFixture.raise_now(g, {"hex": turin, "kind": 0, "count": 4, "tag": &"SAV"})
	assert_true(bool(first.get("ok", false)), str(first.get("reason", "")))
	var army := int(first["army"])
	var split := ArmyRegroup.split_in_half(g, &"SAV", army)
	assert_true(bool(split["ok"]), str(split["reason"]))
	assert_eq(Armies.by_id(g, army).units.size(), 2)
	var joined := ArmyRegroup.merge_all(g, &"SAV", PackedInt32Array([army, int(split["army"])]))
	assert_true(bool(joined["ok"]), str(joined["reason"]))
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_eq(again.digest(), g.digest())
	assert_eq(Armies.by_id(again, army).units.size(), 4)
