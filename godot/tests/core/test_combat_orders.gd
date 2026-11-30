## The orders of a battle's day (docs/architecture/battle-board-build-spec.md R2, R5, R6, R7): the normal form, every
## refusal in words, Withdraw leaving at the end of the round it is ordered in (rounds 2, 3 and 7, either side), a break
## going first, and the record that keeps the orders and replays them. The long battle is two slow companies a side, which
## is not decided before the last day.
extends GutTest


## A company that hits little and is hit little: its battle reaches the last day.
func _slow(key: int, side: int, morale: int = 1000) -> Dictionary:
	return CombatFixture.company(key, side, "infantry", 500, 1, 20, 0, 0, morale)


func _long(war: WarDef, retreat_att: bool = true, retreat_def: bool = true) -> Dictionary:
	var input := CombatFixture.input_of(war, [_slow(1, 0), _slow(2, 0), _slow(3, 1), _slow(4, 1)])
	input["can_retreat"] = {"att": retreat_att, "def": retreat_def}
	return input


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.seed_with(seed_value)
	return rng


## The state after `days` days of default orders.
func _at(war: WarDef, input: Dictionary, days: int, rng: Rng = null) -> CombatState:
	var st := Combat.begin(war, input, rng if rng != null else _rng(1))
	for i: int in days:
		Combat.play_day(st, [{}, {}])
	return st


## A battle fought through the split with orders {day: [attacker's, defender's]}, kept as a record.
func _record(war: WarDef, input: Dictionary, given: Dictionary, seed_value: int = 5) -> BattleRecord:
	var rng := _rng(seed_value)
	var rec := BattleRecord.new()
	rec.id = 1
	rec.turn = 1
	rec.hex = Vector2i(7, 9)
	rec.name = "Battle of Test, 1480"
	rec.year = 1480
	rec.attacker = &"SAV"
	rec.defender = &"MLO"
	rec.input = input.duplicate(true)
	rec.luck_before = rng.get_state()
	var st := Combat.begin(war, input, rng)
	while not st.is_over():
		rec.frames.append(Combat.play_day(st, given.get(st.day + 1, [{}, {}])))
	rec.end = Combat.finish(st)
	rec.orders.assign(st.orders_played)
	return rec


const WITHDRAW := {"stance": "withdraw"}


func test_the_long_battle_lasts_to_the_last_day() -> void:
	var war := CombatFixture.war()
	var out := Combat.fight(war, _long(war), _rng(1))
	assert_eq(int(out["end"]["days"]), war.battle_days)
	assert_eq(str(out["end"]["cause"]), "timer")


## R2: equal orders have one normal form; the default's is {}.
func test_normal_form() -> void:
	assert_eq(CombatOrders.normal({}), {})
	for empty: Variant in [null, "", &"", [], {}]:
		assert_eq(CombatOrders.normal({"stance": empty}), {}, "an empty part is dropped: %s" % [empty])
	var a := CombatOrders.normal({&"stance": &"withdraw", "later": null})
	var b := CombatOrders.normal({"stance": "withdraw"})
	assert_eq(var_to_bytes(a), var_to_bytes(b), "P: equal orders, equal bytes")
	assert_eq(typeof(a["stance"]), TYPE_STRING)
	var one := CombatOrders.normal({"b": 1, "a": 2})
	var two := CombatOrders.normal({"a": 2, "b": 1})
	assert_eq(var_to_bytes(one), var_to_bytes(two), "P: the keys are sorted")


func test_check_allows_the_default_and_a_withdrawal_from_round_two() -> void:
	var war := CombatFixture.war()
	var st := _at(war, _long(war), 0)
	assert_eq(CombatOrders.check(st, 0, {}), {"ok": true, "reason": ""})
	st = _at(war, _long(war), 1)
	for side: int in 2:
		assert_eq(CombatOrders.check(st, side, WITHDRAW), {"ok": true, "reason": ""}, "side %d at round 2" % side)


## P: each refusal, once, in its words.
func test_each_refusal_names_itself() -> void:
	var war := CombatFixture.war()
	var dawn_two := _at(war, _long(war), 1)
	for orders: Dictionary in [{"stance": "attack"}, {"stance": "hold"}, {"stance": 3}, {"fill": [1]},
			{"stance": "withdraw", "target": 1}]:
		assert_eq(CombatOrders.check(dawn_two, 0, orders), {"ok": false, "reason": "not in this version"}, str(orders))
	var dawn_one := _at(war, _long(war), 0)
	assert_eq(CombatOrders.check(dawn_one, 1, WITHDRAW),
			{"ok": false, "reason": "you can withdraw from the second round"})
	var cornered := _at(war, _long(war, true, false), 1)
	assert_eq(CombatOrders.check(cornered, 1, WITHDRAW), {"ok": false, "reason": "no hex to fall back to"})
	assert_true(bool(CombatOrders.check(cornered, 0, WITHDRAW)["ok"]), "the other side still has its retreat")
	assert_eq(CombatOrders.check(dawn_two, 2, WITHDRAW), {"ok": false, "reason": "no such side"})
	var over := _at(war, _long(war), war.battle_days)
	assert_eq(CombatOrders.check(over, 0, WITHDRAW), {"ok": false, "reason": "the battle is over"})
	war.withdraw_day = 3
	assert_eq(CombatOrders.check(_at(war, _long(war), 1), 0, WITHDRAW),
			{"ok": false, "reason": "you can withdraw from round 3"}, "the words follow the war's number")


## A refused order is as if not given: the same frame, the same luck, nothing noted.
func test_a_refused_order_changes_nothing() -> void:
	var war := CombatFixture.war()
	var cases: Array = [[0, _long(war), [WITHDRAW, WITHDRAW]], [1, _long(war, false, false), [WITHDRAW, WITHDRAW]],
			[1, _long(war), [{"stance": "hold"}, {"stance": "attack"}]]]
	for c: Array in cases:
		var plain_rng := _rng(9)
		var ordered_rng := _rng(9)
		var plain := _at(war, c[1], c[0], plain_rng)
		var ordered := _at(war, c[1], c[0], ordered_rng)
		assert_eq(Combat.play_day(ordered, c[2]), Combat.play_day(plain, [{}, {}]), str(c[2]))
		assert_eq(ordered_rng.get_state(), plain_rng.get_state())
		assert_eq(ordered.stance, plain.stance)
		assert_eq(ordered.orders_played, [] as Array[Dictionary])


## R5, P: a Withdraw ordered at the dawn of round 2, 3 or 7 leaves at the end of that round, either side.
func test_withdraw_leaves_at_the_end_of_the_round_it_is_ordered_in() -> void:
	var war := CombatFixture.war()
	for day: int in [2, 3, 7]:
		for side: int in 2:
			var given: Array = [{}, {}]
			given[side] = WITHDRAW
			var rec := _record(war, _long(war), {day: given})
			var said := "round %d, side %d" % [day, side]
			assert_eq(int(rec.end["days"]), day, said)
			assert_eq(str(rec.end["how"]), "withdraw", said)
			assert_eq(str(rec.end["cause"]), "stance", said)
			assert_eq(int(rec.end["winner"]), 1 - side, said)
			assert_eq(int(rec.frames[day - 1]["withdrew"]), side + 1, said)
			assert_eq(rec.orders, [{"day": day, "side": side, "orders": WITHDRAW}] as Array[Dictionary], said)


## R5: the round is fought on the withdraw stance's numbers, and the price is the side's (the attacker pays more).
func test_the_round_is_fought_on_the_withdraw_stance() -> void:
	var war := CombatFixture.war()
	for side: int in 2:
		var st := _at(war, _long(war), 2, CombatFixture.FlatRng.new())
		var given: Array = [{}, {}]
		given[side] = WITHDRAW
		Combat.play_day(st, given)
		assert_eq(st.stance[side], "withdraw")
		assert_eq(st.stance[1 - side], "attack" if side == 1 else "hold", "the other side keeps its stance")
		for key: int in st.live_keys(side):
			assert_eq(int(st.fighter(key)["morale"]), war.withdraw_morale)


## Both sides on one dawn: one leaves, the one with the lower front morale (the attacker on a tie).
func test_both_sides_withdrawing_send_the_lower_front_away() -> void:
	var war := CombatFixture.war()
	var input := _long(war)
	input["fighters"] = [_slow(1, 0), _slow(2, 1, 500)]
	var rec := _record(war, input, {3: [WITHDRAW, WITHDRAW]})
	assert_eq(int(rec.frames[2]["withdrew"]), 2, "the defender, whose front is lower")
	assert_eq(rec.orders.size(), 2)
	assert_eq([rec.orders[0]["side"], rec.orders[1]["side"]], [0, 1], "the attacker's first")


## A break in the round of the order goes first.
func test_a_break_goes_before_the_withdrawal() -> void:
	var war := CombatFixture.war()
	var input := _long(war)
	input["fighters"] = [_slow(1, 0), _slow(2, 1, 160)]
	var plain := Combat.fight(war, input, _rng(2))
	assert_eq([str(plain["end"]["how"]), int(plain["end"]["days"])], ["broke", 2], "the fixture breaks on day 2")
	var rec := _record(war, input, {2: [{}, WITHDRAW]}, 2)
	assert_eq([str(rec.end["how"]), int(rec.end["days"])], ["broke", 2])
	assert_eq(int(rec.frames[1]["withdrew"]), 0)
	assert_eq(rec.orders.size(), 1, "the order was given and is kept")


## R5, P: a standing Withdraw leaves on day 2 as before, and is no order of the record.
func test_a_standing_withdraw_leaves_on_day_two() -> void:
	var war := CombatFixture.war()
	var input := _long(war)
	input["stance"] = {"att": "attack", "def": "withdraw"}
	var rec := _record(war, input, {})
	assert_eq([int(rec.end["days"]), str(rec.end["cause"])], [2, "stance"])
	assert_eq(rec.orders, [] as Array[Dictionary])
	assert_eq(rec.frames, Combat.fight(war, input, _rng(5))["frames"] as Array)


func test_no_day_is_fought_after_the_end() -> void:
	var war := CombatFixture.war()
	var rng := _rng(3)
	var st := _at(war, _long(war), 1, rng)
	Combat.play_day(st, [{}, WITHDRAW])
	assert_true(st.is_over())
	var luck := rng.get_state()
	var end := Combat.finish(st)
	assert_eq(Combat.play_day(st, [WITHDRAW, {}]), {})
	assert_eq(rng.get_state(), luck, "nothing drawn")
	assert_eq(Combat.finish(st), end)
	assert_eq(st.day, 2)


# --- the record (R7) -------------------------------------------------------------------------------------------------


## P: a replay that drops a day's withdrawal differs.
func test_a_record_with_orders_replays_equal() -> void:
	var war := CombatFixture.war()
	for given: Dictionary in [{3: [{}, WITHDRAW]}, {2: [WITHDRAW, {}]}, {7: [WITHDRAW, WITHDRAW]}]:
		var rec := _record(war, _long(war), given)
		var again := Combat.replay(war, rec)
		assert_eq(again["frames"], rec.frames as Array, str(given))
		assert_eq(again["end"], rec.end)
		var traced := Combat.replay_traced(war, rec)
		assert_eq(traced["frames"], rec.frames as Array)
		assert_eq(traced["end"], rec.end)
		assert_eq((traced["dawns"] as Array).size(), rec.frames.size())
		rec.orders.clear()
		assert_ne(Combat.replay(war, rec)["frames"], rec.frames as Array, "P: without the orders")


func test_orders_survive_a_save() -> void:
	var war := CombatFixture.war()
	var rec := _record(war, _long(war), {3: [WITHDRAW, WITHDRAW]})
	var saved := rec.to_dict()
	assert_true(saved.has("orders"))
	var read: Dictionary = JSON.parse_string(JSON.stringify(saved))
	var back := BattleRecord.from_dict(read)
	assert_not_null(back, BattleRecord.refusal)
	assert_eq(back.orders, rec.orders)
	assert_eq(back.digest(), rec.digest())
	assert_eq(var_to_bytes(back.to_dict()), var_to_bytes(saved))
	assert_eq(Combat.replay(war, back)["frames"], rec.frames as Array)
	var other := BattleRecord.from_dict(saved)
	other.orders.clear()
	assert_ne(other.digest(), rec.digest(), "the digest reads the orders")


## A record with no orders writes no key, so a save from before the key reads, writes and digests the same.
func test_a_record_without_orders_has_no_key_and_old_records_load() -> void:
	var war := CombatFixture.war()
	var rec := CombatFixture.record_of(war, _long(war), 4)
	var saved := rec.to_dict()
	assert_false(saved.has("orders"))
	var back := BattleRecord.from_dict(saved)
	assert_not_null(back, BattleRecord.refusal)
	assert_eq(back.orders, [] as Array[Dictionary])
	assert_eq(back.digest(), rec.digest())
	saved["orders"] = []
	assert_not_null(BattleRecord.from_dict(saved), "an empty list reads as none")


func test_damaged_orders_are_refused() -> void:
	var war := CombatFixture.war()
	var saved := _record(war, _long(war), {3: [WITHDRAW, WITHDRAW]}).to_dict()
	var good := {"day": 2, "side": 0, "orders": {"stance": "withdraw"}}
	saved["orders"] = [good]
	assert_not_null(BattleRecord.from_dict(saved), BattleRecord.refusal)
	var bad: Array = [null, {}, "x", 3, [null], ["x"], [{}], [{"day": 2, "side": 0}]]
	for change: Array in [["day", 0], ["day", 4], ["day", 1.5], ["day", "2"], ["side", 2], ["side", -1],
			["side", null], ["orders", {}], ["orders", []], ["orders", {"stance": "hold"}], ["orders", {"stance": 1}],
			["orders", {"stance": "withdraw", "more": 1}], ["orders", {"fill": "withdraw"}], ["extra", 1]]:
		var entry := good.duplicate(true)
		entry[change[0]] = change[1]
		bad.append([entry])
	bad.append([good, good])
	bad.append([{"day": 3, "side": 0, "orders": WITHDRAW}, {"day": 2, "side": 0, "orders": WITHDRAW}])
	bad.append([{"day": 2, "side": 1, "orders": WITHDRAW}, {"day": 2, "side": 0, "orders": WITHDRAW}])
	for value: Variant in bad:
		saved["orders"] = value
		assert_null(BattleRecord.from_dict(saved), "refused: %s" % [value])
		assert_ne(BattleRecord.refusal, "", "with a reason: %s" % [value])
