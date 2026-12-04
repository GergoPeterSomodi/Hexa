@warning_ignore_start("integer_division")
## Battle plans on (battle-upgrade-plan.md 3.3, 3.10, 7; step 4): every pair of plans resolves as the cycle says, Hold the line
## with plans on is today's fight once the two commander draws of each round are taken out, the computer's pick is the same
## for the same record and replays, and the cards, the states and the reveal sentence read as the window needs them.
extends GutTest

var NAMES := PackedStringArray(["Savoy", "Milan"])


func _rng(seed_value: int) -> Rng:
	var rng := Rng.new()
	rng.seed_with(seed_value)
	return rng


## A fight with plans, both sides with every kind of company, the plans asked for round 1 resolved, dice fixed.
func _state(attack: String, defence: String, armies: Array = []) -> CombatState:
	var war := CombatFixture.war()
	var all: Array = armies
	if all.is_empty():
		all = [CombatFixture.knights(0, 0), CombatFixture.pikemen(1, 0), CombatFixture.crossbowmen(2, 0),
			CombatFixture.knights(3, 1), CombatFixture.pikemen(4, 1), CombatFixture.crossbowmen(5, 1)]
	var input := CombatFixture.input_of(war, all)
	input["plans"] = true
	input["commanded"] = {"att": false, "def": false}
	var st := Combat.begin(war, input, CombatFixture.FlatRng.new())
	st.day = 1
	st.plan_asked = PackedStringArray([attack, defence])
	CombatPlans.resolve_day(st)
	return st


# --- resolution -----------------------------------------------------------------------------------------------------------


## Every pair of the four plans: the winner is the one that beats the other, Hold the line never wins, and the card's reveal
## names the same winner.
func test_every_pair_of_plans_resolves_as_the_cycle() -> void:
	for a: String in BattlePlanDef.ALL:
		for b: String in BattlePlanDef.ALL:
			var st := _state(a, b)
			var want := 0 if BattlePlanDef.beats(a, b) else (1 if BattlePlanDef.beats(b, a) else -1)
			assert_eq(st.plan_winner, want, "%s against %s" % [a, b])
			assert_eq(st.plan, PackedStringArray([a, b]), "%s against %s: both plans stand" % [a, b])
			assert_eq(BattlePlans.reveal(PackedStringArray([a, b]), NAMES)["winner"], want)


## Each plan beats exactly one other and loses to exactly one (Hold the line neither).
func test_each_plan_beats_one_and_loses_to_one() -> void:
	for plan: String in [BattlePlanDef.STAND, BattlePlanDef.CHARGE, BattlePlanDef.BOMBARD]:
		assert_ne(BattlePlanDef.beats_of(plan), "", plan)
		assert_ne(BattlePlanDef.loses_to(plan), "", plan)
		assert_eq(BattlePlanDef.loses_to(BattlePlanDef.beats_of(plan)), plan, "the cycle closes at %s" % plan)
	assert_eq(BattlePlanDef.beats_of(BattlePlanDef.HOLD), "")
	assert_eq(BattlePlanDef.loses_to(BattlePlanDef.HOLD), "")


# --- Hold the line is today's fight ---------------------------------------------------------------------------------------


## With plans on, both sides on Hold the line and no commander, the fight is today's fight: its frames and end equal the fight
## with plans off whose stream takes the two commander draws of each round before the dice, as resolve_day does.
func test_hold_the_line_with_plans_on_is_todays_fight_past_the_two_draws() -> void:
	var war := CombatSplitFixture.war()
	for seed_value: int in range(1, 41):
		var on_input := CombatSplitFixture.input(war, seed_value)
		on_input["plans"] = true
		on_input["commanded"] = {"att": false, "def": false}
		var rng_on := _rng(seed_value)
		var on := Combat.begin(war, on_input, rng_on)
		var frames_on: Array = []
		while not on.is_over():
			frames_on.append(Combat.play_day(on, [{}, {}]))
		var rng_off := _rng(seed_value)
		var off := Combat.begin(war, CombatSplitFixture.input(war, seed_value), rng_off)
		var frames_off: Array = []
		while not off.is_over():
			rng_off.randi_range(0, CombatPlans.ROLL - 1)
			rng_off.randi_range(0, CombatPlans.ROLL - 1)
			frames_off.append(Combat.play_day(off, [{}, {}]))
		assert_eq(BattleRecord.plain(frames_on), BattleRecord.plain(frames_off), "seed %d: the frames" % seed_value)
		assert_eq(BattleRecord.plain(Combat.finish(on)), BattleRecord.plain(Combat.finish(off)), "seed %d: the end" % seed_value)


# --- the computer's pick ---------------------------------------------------------------------------------------------------


## A battle with both sides commanded is fought the same way from the same luck, and its record replays it: the picks are the
## record's, whatever the order of the world's other draws.
func test_the_computer_pick_is_the_same_for_the_same_luck_and_replays() -> void:
	var war := CombatFixture.war()
	var input := CombatFixture.input_of(war, [CombatFixture.knights(0, 0), CombatFixture.pikemen(1, 0),
		CombatFixture.crossbowmen(2, 0), CombatFixture.knights(3, 1), CombatFixture.pikemen(4, 1), CombatFixture.crossbowmen(5, 1)])
	input["plans"] = true
	input["commanded"] = {"att": true, "def": true}
	var mixed := 0
	for seed_value: int in range(1, 13):
		var first := Combat.fight(war, input, _rng(seed_value))
		var second := Combat.fight(war, input, _rng(seed_value))
		assert_eq(first["orders"], second["orders"], "seed %d: the same picks" % seed_value)
		assert_eq(BattleRecord.plain(first["frames"]), BattleRecord.plain(second["frames"]))
		var plans_seen: Dictionary = {}
		for entry: Dictionary in first["orders"]:
			plans_seen[str((entry["orders"] as Dictionary)[BattleRecord.ORDER_PLAN])] = true
		mixed += plans_seen.size()
	assert_gt(mixed, 12, "the computer's sides use more than one plan across the seeds")


## The pick reads the state before the round only: the same state and roll always give the same plan.
func test_the_pick_is_a_function_of_the_state_and_the_roll() -> void:
	var st := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	for roll: int in [0, 137, 500, 812, 999]:
		assert_eq(CombatCommander.pick(st, 0, roll), CombatCommander.pick(st, 0, roll))


# --- cards -----------------------------------------------------------------------------------------------------------------


## A side of foot has no horse and no shot: Charge and Bombard are greyed with the reason; Stand firm and Hold are normal.
func test_cards_grey_the_plans_a_foot_side_cannot_use() -> void:
	var foot: Array = [CombatFixture.pikemen(0, 0), CombatFixture.pikemen(1, 1)]
	var st := _state("", "", foot)
	var cards := BattlePlans.cards(CombatFixture.war(), st, 0, "")
	assert_eq(cards.size(), 4)
	assert_eq([int(cards[0]["key"]), int(cards[3]["key"])], [1, 4], "keys 1 to 4 in the order of ALL")
	assert_eq(cards[2]["state"], BattlePlans.GREYED)
	assert_eq(cards[2]["reason"], BattlePlanDef.NO_HORSE)
	assert_eq(cards[3]["state"], BattlePlans.GREYED)
	assert_eq(cards[3]["reason"], BattlePlanDef.NO_SHOOTER)
	assert_eq(cards[1]["state"], BattlePlans.NORMAL)
	assert_eq(cards[0]["state"], BattlePlans.CHOSEN, "the last plan (Hold the line) stands")


## The chosen card is the pick when the side can use it, else the last plan; a pick it cannot use is not fought.
func test_the_chosen_card_is_the_pick_else_the_last_plan() -> void:
	var war := CombatFixture.war()
	var st := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	assert_eq(BattlePlans.fought_plan(st, 0, BattlePlanDef.STAND), BattlePlanDef.STAND)
	assert_eq(BattlePlans.fought_plan(st, 0, ""), BattlePlanDef.HOLD)
	var chosen := BattlePlans.cards(war, st, 0, BattlePlanDef.CHARGE)
	assert_eq(chosen[2]["state"], BattlePlans.CHOSEN)
	assert_eq(chosen[0]["state"], BattlePlans.NORMAL)
	var foot: Array = [CombatFixture.pikemen(0, 0), CombatFixture.pikemen(1, 1)]
	var no_horse := _state("", "", foot)
	assert_eq(BattlePlans.fought_plan(no_horse, 0, BattlePlanDef.CHARGE), BattlePlanDef.HOLD)
	assert_eq(BattlePlans.cards(war, no_horse, 0, BattlePlanDef.CHARGE)[0]["state"], BattlePlans.CHOSEN)


## The card's two lines and its maths carry the war's numbers: Stand firm helps 20 % less loss, Charge 25 % more, Bombard 40 %.
func test_the_card_words_and_maths_carry_the_numbers() -> void:
	var war := CombatFixture.war()
	var st := _state(BattlePlanDef.HOLD, BattlePlanDef.HOLD)
	var stand := BattlePlans.card(war, st, 0, BattlePlanDef.STAND, "")
	assert_eq(stand["line"], "Beats Charge. Loses to Bombard.")
	assert_true(str(stand["maths"]).contains("20 %"), str(stand["maths"]))
	assert_true(str(BattlePlans.card(war, st, 0, BattlePlanDef.CHARGE, "")["maths"]).contains("25 %"))
	assert_true(str(BattlePlans.card(war, st, 0, BattlePlanDef.BOMBARD, "")["maths"]).contains("40 %"))
	assert_eq(BattlePlans.card(war, st, 0, BattlePlanDef.HOLD, "")["line"], "Beats nothing. Loses to nothing.")
	assert_null(stand["picture"], "the art slot is empty until a picture is dropped in")


# --- the reveal -----------------------------------------------------------------------------------------------------------


## The reveal sentence of a round: "X beat Y's Z", with the winner's plan first, and the two ways no plan wins.
func test_the_reveal_names_the_winner_and_the_beaten_plan() -> void:
	var stand_over_charge := BattlePlans.reveal(PackedStringArray([BattlePlanDef.CHARGE, BattlePlanDef.STAND]), NAMES)
	assert_eq(stand_over_charge["text"], "Stand firm beat Savoy's Charge.")
	assert_eq(stand_over_charge["winner"], 1)
	var charge_over_bombard := BattlePlans.reveal(PackedStringArray([BattlePlanDef.CHARGE, BattlePlanDef.BOMBARD]), NAMES)
	assert_eq(charge_over_bombard["text"], "Charge beat Milan's Bombard.", "the defender's plan is beaten here")
	assert_eq(BattlePlans.reveal(PackedStringArray([BattlePlanDef.HOLD, BattlePlanDef.HOLD]), NAMES)["text"],
			"Savoy and Milan both held the line.")
	assert_eq(BattlePlans.reveal(PackedStringArray([BattlePlanDef.STAND, BattlePlanDef.STAND]), NAMES)["text"],
			BattlePlans.NEITHER)
	assert_eq(BattlePlans.reveal(PackedStringArray(["", BattlePlanDef.HOLD]), NAMES), {}, "a side with no plan: no reveal")


## A record keeps both sides' plan of every round, and plans_of_day reads them back; a day not fought reads two empty plans.
func test_plans_of_day_read_the_record() -> void:
	var war := CombatFixture.war()
	var input := CombatFixture.input_of(war, [CombatFixture.knights(0, 0), CombatFixture.pikemen(1, 0),
		CombatFixture.knights(3, 1), CombatFixture.pikemen(4, 1)])
	input["plans"] = true
	input["commanded"] = {"att": true, "def": true}
	var record := CombatFixture.record_of(war, input, 21)
	var first := BattlePlans.plans_of_day(record, 1)
	assert_false(first[0].is_empty())
	assert_false(first[1].is_empty())
	assert_eq(BattlePlans.plans_of_day(record, 99), PackedStringArray(["", ""]))
	var saved := CombatFixture.record_of(war, CombatFixture.input_of(war, [CombatFixture.pikemen(0, 0), CombatFixture.pikemen(1, 1)]), 4)
	assert_eq(BattlePlans.plans_of_day(saved, 1), PackedStringArray(["", ""]), "a fight with plans off has no plans")
