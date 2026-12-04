@warning_ignore_start("integer_division")
## The battle plans of step 3 (docs/design/battle-upgrade-plan.md 3.3, 7), switched OFF in the game: with the test-only switch on,
## each plan's help and each beats pair on fixture armies, a plan the side cannot use is refused in words, the commander cannot
## peek at the other side's pick, the commander mixes (no plan above about 60 %), the round's luck is drawn in one place, the
## record keeps both sides' plans and replays them, a format-9 save migrates, and a planted change to a Hold-the-line fight is
## caught by the digest. Every fight without plans is the fight of Hold the line (test_combat_split pins it).
extends GutTest

const PIKE_SHOCK := 80


func before_each() -> void:
	CombatPlans.switched_on = false


func after_each() -> void:
	CombatPlans.switched_on = false


## Both sides have every kind: horse, pikes and crossbowmen, so every plan is usable for each side.
func _armies() -> Array:
	return [CombatFixture.knights(0, 0), CombatFixture.pikemen(1, 0), CombatFixture.crossbowmen(2, 0),
		CombatFixture.knights(3, 1), CombatFixture.pikemen(4, 1), CombatFixture.crossbowmen(5, 1)]


## A fight's state with plans on, the round 1 plans asked for (`attack_plan`, `defence_plan`, "" for none) resolved, and the
## dice fixed at 3 and 3 so a hit can be worked out by hand. Commanded: no side (each plan is the one asked for or Hold).
func _state(attack_plan: String, defence_plan: String, armies: Array = []) -> CombatState:
	var war := CombatFixture.war()
	var input := CombatFixture.input_of(war, armies if not armies.is_empty() else _armies())
	input["plans"] = true
	input["commanded"] = {"att": false, "def": false}
	var st := Combat.begin(war, input, CombatFixture.FlatRng.new())
	st.day = 1
	st.plan_asked = PackedStringArray([attack_plan, defence_plan])
	CombatPlans.resolve_day(st)
	st.rolls = PackedInt32Array([3, 3])
	return st


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.seed_with(seed_value)
	return rng


# --- off by default -------------------------------------------------------------------------------------------------------


func test_plans_are_off_by_default_and_a_plan_order_is_refused_as_before() -> void:
	assert_false(CombatPlans.switched_on, "the game ships with plans off")
	assert_false(CombatPlans.enabled())
	var war := CombatFixture.war()
	var st := Combat.begin(war, CombatFixture.input_of(war, _armies()), _rng(3))
	assert_false(st.plans_on)
	assert_eq(CombatOrders.check(st, 0, {CombatOrders.PLAN: BattlePlanDef.CHARGE})["reason"], CombatOrders.NOT_YET)
	var out := Combat.fight(war, CombatFixture.input_of(war, _armies()), _rng(3))
	assert_eq((out["orders"] as Array).size(), 0, "no plan is kept when plans are off")


# --- the help of each plan ------------------------------------------------------------------------------------------------


## Charge: the horse strikes 25 % harder, so a knight's hit on a pike company is 1.25 times the hit of Hold the line.
func test_charge_helps_the_horse() -> void:
	var with_plan := _state(BattlePlanDef.CHARGE, BattlePlanDef.HOLD)
	var plain := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	with_plan.phase = CombatHit.PHASE_SHOCK
	plain.phase = CombatHit.PHASE_SHOCK
	assert_eq(CombatPlans.hit_named(with_plan, 0, with_plan.fighter(0)), [{"kind": &"plan_charge", "permille": 1250}] as Array[Dictionary])
	# The hit's integer steps floor, so the ratio is the plan's 1.25 to within a fraction of a percent (2 in 100 is slack).
	assert_almost_eq(float(CombatHit.hit(with_plan, 0, 4, PIKE_SHOCK, 1000)) / float(CombatHit.hit(plain, 0, 4, PIKE_SHOCK, 1000)),
			1.25, 0.02)


## Charge also helps a flank strike of any company.
func test_charge_helps_a_flank_strike() -> void:
	var st := _state(BattlePlanDef.CHARGE, BattlePlanDef.HOLD)
	st.phase = CombatHit.PHASE_FLANK
	assert_eq(CombatPlans.hit_permille(st, 0, st.fighter(1)), 1250, "a pike company's flank strike")


## Bombard: the company that shoots hits 40 % harder, a horse company's hit is not helped.
func test_bombard_helps_the_company_that_shoots() -> void:
	var with_plan := _state(BattlePlanDef.HOLD, BattlePlanDef.BOMBARD)
	var plain := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	with_plan.phase = CombatHit.PHASE_FIRE
	plain.phase = CombatHit.PHASE_FIRE
	assert_eq(CombatPlans.hit_permille(with_plan, 1, with_plan.fighter(5)), 1400, "a crossbow company")
	assert_eq(CombatPlans.hit_permille(with_plan, 1, with_plan.fighter(3)), 1000, "a horse company is not helped")
	assert_almost_eq(float(CombatHit.hit(with_plan, 5, 1, 250, 1000)) / float(CombatHit.hit(plain, 5, 1, 250, 1000)), 1.4, 0.03)


## Stand firm: the front takes 20 % fewer hits hand to hand (shock and flank), and not in the fire phase.
func test_stand_firm_protects_the_front_hand_to_hand() -> void:
	var with_plan := _state(BattlePlanDef.HOLD, BattlePlanDef.STAND)
	var plain := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	with_plan.phase = CombatHit.PHASE_SHOCK
	plain.phase = CombatHit.PHASE_SHOCK
	assert_eq(CombatPlans.taken_named(with_plan, 1), [{"kind": &"plan_stand", "permille": 800}] as Array[Dictionary])
	assert_almost_eq(float(CombatHit.hit(with_plan, 0, 4, PIKE_SHOCK, 1000)) / float(CombatHit.hit(plain, 0, 4, PIKE_SHOCK, 1000)),
			0.8, 0.02)
	with_plan.phase = CombatHit.PHASE_FIRE
	assert_eq(CombatPlans.taken_named(with_plan, 1), [] as Array[Dictionary], "no help in the fire phase")


## Hold the line adds nothing to any hit, and a plan with no help (Stand firm's striking) adds nothing to its own hits.
func test_hold_the_line_adds_nothing() -> void:
	var st := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	st.phase = CombatHit.PHASE_SHOCK
	assert_eq(CombatPlans.hit_permille(st, 0, st.fighter(0)), 1000)
	assert_eq(CombatPlans.taken_permille(st, 1), 1000)
	assert_eq(CombatPlans.hit_named(st, 0, st.fighter(0)), [] as Array[Dictionary])


# --- the beats pairs ------------------------------------------------------------------------------------------------------


## Each pair of the cycle: the winner's hits are 25 % harder (the beats bonus), and the beaten side loses its help.
func test_each_beats_pair_gives_the_winner_the_bonus_and_takes_the_loser_help() -> void:
	var pairs: Array = [[BattlePlanDef.STAND, BattlePlanDef.CHARGE, 0], [BattlePlanDef.CHARGE, BattlePlanDef.BOMBARD, 0],
		[BattlePlanDef.BOMBARD, BattlePlanDef.STAND, 0]]
	for pair: Array in pairs:
		var st := _state(str(pair[0]), str(pair[1]))
		assert_eq(st.plan_winner, 0, "%s beats %s" % [pair[0], pair[1]])
		st.phase = CombatHit.PHASE_SHOCK
		var win_hit: Array = CombatPlans.hit_named(st, 0, st.fighter(0))
		assert_true(win_hit.has({"kind": &"beats", "permille": 1250}), "%s: the winner's bonus" % pair[0])
		var lost_hit: Array = CombatPlans.hit_named(st, 1, st.fighter(3))
		assert_false(lost_hit.has({"kind": &"beats", "permille": 1250}))
		assert_eq(CombatPlans.taken_named(st, 1), [] as Array[Dictionary], "the loser's Stand firm help is lost")
	var charge_over_bombard := _state(BattlePlanDef.CHARGE, BattlePlanDef.BOMBARD)
	charge_over_bombard.phase = CombatHit.PHASE_SHOCK
	assert_eq(CombatPlans.hit_permille(charge_over_bombard, 0, charge_over_bombard.fighter(0)), 1562,
			"a knight of a winning Charge: the bonus and the horse help, 1,250 x 1,250")
	var bombard_loses := _state(BattlePlanDef.BOMBARD, BattlePlanDef.BOMBARD)
	assert_eq(bombard_loses.plan_winner, -1, "the same plan beats nothing")


## Hold the line is in no pair: it neither beats nor is beaten.
func test_hold_the_line_is_in_no_pair() -> void:
	for other: String in BattlePlanDef.ALL:
		assert_eq(_state(BattlePlanDef.HOLD, other).plan_winner, -1, "hold against %s" % other)
		assert_eq(_state(other, BattlePlanDef.HOLD).plan_winner, -1, "%s against hold" % other)
	assert_false(BattlePlanDef.beats(BattlePlanDef.HOLD, BattlePlanDef.STAND))
	assert_false(BattlePlanDef.beats(BattlePlanDef.STAND, BattlePlanDef.HOLD))


# --- what a side cannot use -----------------------------------------------------------------------------------------------


func test_a_plan_the_side_cannot_use_is_refused_in_words() -> void:
	var foot: Array = [CombatFixture.pikemen(0, 0), CombatFixture.pikemen(1, 1)]
	var st := _state("", "", foot)
	var charge := CombatOrders.check(st, 0, {CombatOrders.PLAN: BattlePlanDef.CHARGE})
	assert_false(bool(charge["ok"]))
	assert_eq(charge["reason"], BattlePlanDef.NO_HORSE)
	var bombard := CombatOrders.check(st, 0, {CombatOrders.PLAN: BattlePlanDef.BOMBARD})
	assert_eq(bombard["reason"], BattlePlanDef.NO_SHOOTER)
	assert_true(bool(CombatOrders.check(st, 0, {CombatOrders.PLAN: BattlePlanDef.STAND})["ok"]), "Stand firm needs nothing")
	assert_false(bool(CombatOrders.check(st, 0, {CombatOrders.PLAN: "siege"})["ok"]), "a plan that is not a plan")


## A last plan that the side can no longer use (its horse is gone) is Hold the line for the round.
func test_a_plan_no_longer_usable_falls_back_to_hold() -> void:
	var st := _state(BattlePlanDef.CHARGE, BattlePlanDef.HOLD)
	assert_eq(st.plan[0], BattlePlanDef.CHARGE)
	st.fighter(0)["men"] = 0
	st.day = 2
	CombatPlans.resolve_day(st)
	assert_eq(st.plan[0], BattlePlanDef.HOLD)


# --- the commander --------------------------------------------------------------------------------------------------------


## The commander's pick for a side cannot see the other side's pick of the same round: with the other side asking for a
## different plan, the commanded side's plan is the same for every luck seed.
func test_the_commander_cannot_peek_at_the_other_side() -> void:
	for seed_value: int in range(1, 51):
		var war := CombatFixture.war()
		var input := CombatFixture.input_of(war, _armies())
		input["plans"] = true
		input["commanded"] = {"att": true, "def": false}
		var first := Combat.begin(war, input, _rng(seed_value))
		var second := Combat.begin(war, input, _rng(seed_value))
		first.day = 1
		second.day = 1
		first.plan_asked = PackedStringArray(["", BattlePlanDef.CHARGE])
		second.plan_asked = PackedStringArray(["", BattlePlanDef.STAND])
		CombatPlans.resolve_day(first)
		CombatPlans.resolve_day(second)
		assert_eq(first.plan[0], second.plan[0], "seed %d: the commanded side's pick" % seed_value)
	assert_eq(_state(BattlePlanDef.HOLD, BattlePlanDef.CHARGE).plan[1], BattlePlanDef.CHARGE)


## The commander mixes: over every roll, no plan of a mixed army is more than 600 permille, against every plan the other side
## had last round, and a foot-only army never picks Charge or Bombard.
func test_the_commander_mixes_and_never_picks_a_plan_it_cannot_use() -> void:
	var sides: Array = [_armies(), [CombatFixture.pikemen(0, 0), CombatFixture.pikemen(1, 1), CombatFixture.crossbowmen(2, 1)]]
	for armies: Array in sides:
		for enemy_last: String in BattlePlanDef.ALL:
			var st := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD, armies)
			st.plan[1] = enemy_last
			var counts: Dictionary = {}
			for roll: int in CombatPlans.ROLL:
				var pick := CombatCommander.pick(st, 0, roll)
				counts[pick] = int(counts.get(pick, 0)) + 1
			for plan: Variant in counts:
				assert_lte(int(counts[plan]), 600, "%s picked %d of 1000 against %s" % [plan, counts[plan], enemy_last])
			if armies.size() == 3:
				assert_false(counts.has(BattlePlanDef.CHARGE), "a foot army has no horse")
				assert_false(counts.has(BattlePlanDef.BOMBARD), "a foot army shoots with none")


## Both sides' luck for a round is two draws from the world's stream, made before the dice: a stream that reads the record
## draws alike.
func test_a_round_draws_twice_from_the_stream_before_the_dice() -> void:
	var expected := _rng(9)
	expected.randi_range(0, CombatPlans.ROLL - 1)
	expected.randi_range(0, CombatPlans.ROLL - 1)
	var st := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	var rng := _rng(9)
	st.rng = rng
	CombatPlans.resolve_day(st)
	assert_eq(rng.get_state(), expected.get_state())


# --- the record and the replay --------------------------------------------------------------------------------------------


## A fight with plans keeps both sides' plan of every round in its record; the record survives its saved form, and a replay
## of it gives the same frames and end.
func test_the_record_keeps_both_plans_per_round_and_replays() -> void:
	var war := CombatFixture.war()
	var input := CombatFixture.input_of(war, _armies())
	input["plans"] = true
	input["commanded"] = {"att": true, "def": true}
	var record := CombatFixture.record_of(war, input, 21)
	assert_gt(record.frames.size(), 0)
	for entry: Dictionary in record.orders:
		assert_true((entry["orders"] as Dictionary).has(BattleRecord.ORDER_PLAN))
	assert_eq(record.orders.size(), 2 * record.frames.size(), "both sides, every round")
	var again := BattleRecord.from_dict(record.to_dict())
	assert_not_null(again)
	assert_eq(again.digest(), record.digest())
	var replayed := Combat.replay(war, again)
	assert_eq(BattleRecord.plain(replayed["frames"]), BattleRecord.plain(record.frames))
	assert_eq(BattleRecord.plain(replayed["end"]), BattleRecord.plain(record.end))


## A record's plan must be a plan of this version: an unknown one is refused.
func test_a_record_with_an_unknown_plan_is_refused() -> void:
	var war := CombatFixture.war()
	var input := CombatFixture.input_of(war, _armies())
	input["plans"] = true
	input["commanded"] = {"att": true, "def": true}
	var saved := CombatFixture.record_of(war, input, 21).to_dict()
	(saved["orders"] as Array)[0]["orders"] = {"plan": "siege"}
	assert_null(BattleRecord.from_dict(saved))


## A format-9 record (no plans in its orders) reads as a fight of Hold the line: its frames are unchanged.
func test_a_record_without_plans_still_reads() -> void:
	var war := CombatFixture.war()
	var input := CombatFixture.input_of(war, _armies())
	var saved := CombatFixture.record_of(war, input, 21).to_dict()
	saved.erase("orders")
	var old := BattleRecord.from_dict(saved)
	assert_not_null(old)
	assert_eq(old.orders.size(), 0)


# --- the save format ------------------------------------------------------------------------------------------------------


## Format 10 is the battle plans; a format-9 body is migrated to it with nothing else changed.
func test_a_format_nine_body_is_migrated_to_ten() -> void:
	assert_eq(SaveFile.FORMAT, 10)
	assert_eq(SaveFile.OLDEST_FORMAT, 9)
	var body := {"format": 9, "war": {"battles": []}, "turn": 4}
	var out := SaveFile._upgrade(body)
	assert_eq(out["format"], 10)
	assert_eq(out["war"], {"battles": []})
	assert_eq(out["turn"], 4)
	var newer := SaveFile._upgrade({"format": 10})
	assert_eq(newer["format"], 10)


# --- the digest guard -----------------------------------------------------------------------------------------------------


## A planted change to a Hold-the-line fight is caught: with the defender's stance moved to Attack in each fight (the
## fight's own inputs unchanged), most of the 500 recorded digests move.
func test_a_planted_change_to_a_hold_the_line_fight_is_caught() -> void:
	var war := CombatSplitFixture.war()
	var differing: int = 0
	for seed_value: int in range(1, CombatSplitFixture.SEEDS + 1):
		var rng := _rng(seed_value)
		var input := CombatSplitFixture.input(war, seed_value)
		var st := Combat.begin(war, input, rng)
		st.stance[1] = "attack"
		var frames: Array = []
		while not st.is_over():
			frames.append(Combat.play_day(st, [{}, {}]))
		var fought := {"frames": frames, "end": Combat.finish(st)}
		if CombatSplitFixture.digest(fought, rng.get_state()) != CombatSplitDigests.BY_SEED[seed_value - 1]:
			differing += 1
	assert_gt(differing, CombatSplitFixture.SEEDS / 4, "fights moved: %d" % differing)
