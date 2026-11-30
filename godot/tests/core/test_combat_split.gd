@warning_ignore_start("integer_division")
## The identity of the fight (docs/architecture/battle-board-build-plan.md BB1, spec R1): with default orders, 500 varied
## battles on a frozen copy of the numbers give the frames, the end and the luck state recorded from the unsplit code, and
## so do the starting pairs of the bands. P: one extra luck draw a day. Never record the digests again to make this pass.
extends GutTest


## The seeds whose digest differs from the recorded one when each input is first changed by `change` (the input, in place)
## and each state by `plant` (the state, before its first day).
func _differing_with(change: Callable, plant: Callable) -> Array[int]:
	var war := CombatSplitFixture.war()
	var out: Array[int] = []
	for seed_value: int in range(1, CombatSplitFixture.SEEDS + 1):
		var rng := Rng.new()
		rng.seed_with(seed_value)
		var input := CombatSplitFixture.input(war, seed_value)
		change.call(input)
		var st := Combat.begin(war, input, rng)
		plant.call(st)
		var frames: Array = []
		while not st.is_over():
			frames.append(Combat.play_day(st, [{}, {}]))
		var fought := {"frames": frames, "end": Combat.finish(st)}
		if CombatSplitFixture.digest(fought, rng.get_state()) != CombatSplitDigests.BY_SEED[seed_value - 1]:
			out.append(seed_value)
	return out


## BB19: a front of 3 named in the input is the front of an input that names none.
func test_a_named_width_of_three_is_the_same_battle() -> void:
	var differing := _differing_with(func(input: Dictionary) -> void: input["width"] = 3,
			func(_st: CombatState) -> void: pass)
	assert_eq(differing, [] as Array[int])


## P (BB19): a width rule that moves a battle on 3 lanes is caught: the right lane before the left (the fill and the aim).
func test_another_lane_order_is_caught() -> void:
	var differing := _differing_with(func(_input: Dictionary) -> void: pass,
			func(st: CombatState) -> void: st.lane_order = PackedInt32Array([1, 2, 0]))
	assert_gt(differing.size(), CombatSplitFixture.SEEDS / 4, "battles moved: %d" % differing.size())


## The seeds whose digest differs from the recorded one, fought with a new stream of `stream` each.
func _differing(stream: GDScript) -> Array[int]:
	var war := CombatSplitFixture.war()
	var out: Array[int] = []
	for seed_value: int in range(1, CombatSplitFixture.SEEDS + 1):
		var rng: Rng = stream.new()
		if CombatSplitFixture.fight_digest(war, seed_value, rng) != CombatSplitDigests.BY_SEED[seed_value - 1]:
			out.append(seed_value)
	return out


func test_the_500_battles_are_those_recorded_from_the_unsplit_code() -> void:
	assert_eq(CombatSplitDigests.BY_SEED.size(), CombatSplitFixture.SEEDS, "one digest a seed")
	var differing := _differing(Rng)
	assert_eq(differing.size(), 0, "battles that differ from the recorded ones; the first seeds: %s" % [differing.slice(0, 10)])


## P: a fight that draws once more a day differs in every battle (the luck state after it moves at the least).
func test_one_extra_draw_a_day_is_caught() -> void:
	assert_eq(_differing(CombatSplitFixture.ExtraDrawRng).size(), CombatSplitFixture.SEEDS, "every battle differs")


## R1: fight is begin, play_day with the default orders until the battle is over, and finish.
func test_fight_is_begin_play_day_and_finish() -> void:
	var war := CombatSplitFixture.war()
	var differing: Array[int] = []
	for seed_value: int in range(1, CombatSplitFixture.SEEDS + 1):
		var rng := Rng.new()
		rng.seed_with(seed_value)
		var st := Combat.begin(war, CombatSplitFixture.input(war, seed_value), rng)
		var frames: Array = []
		while not st.is_over():
			frames.append(Combat.play_day(st, [{}, {}]))
		var out := {"frames": frames, "end": Combat.finish(st)}
		if CombatSplitFixture.digest(out, rng.get_state()) != CombatSplitDigests.BY_SEED[seed_value - 1] \
				or not st.orders_played.is_empty():
			differing.append(seed_value)
	assert_eq(differing, [] as Array[int])


## P: the digest reads the order of a frame's keys.
func test_a_frame_key_in_another_order_is_caught() -> void:
	var war := CombatSplitFixture.war()
	var rng := Rng.new()
	rng.seed_with(1)
	var out := Combat.fight(war, CombatSplitFixture.input(war, 1), rng)
	assert_eq(CombatSplitFixture.digest(out, rng.get_state()), CombatSplitDigests.BY_SEED[0])
	var first: Dictionary = out["frames"][0]
	var day: Variant = first["day"]
	first.erase("day")
	first["day"] = day
	assert_ne(CombatSplitFixture.digest(out, rng.get_state()), CombatSplitDigests.BY_SEED[0])


## Seeds 1 to 500 of each starting pair of the bands, on farmland and in woods.
func test_the_band_pairs_are_those_recorded_from_the_unsplit_code() -> void:
	var war := CombatSplitFixture.war()
	var at := 0
	for pair: Array in CombatSplitFixture.BAND_PAIRS:
		for woods: bool in [false, true]:
			assert_eq(CombatSplitFixture.band_digest(war, pair[0], pair[1], woods), CombatSplitDigests.BANDS[at],
					"%d v %d, woods %s" % [pair[0], pair[1], woods])
			at += 1
	assert_eq(CombatSplitDigests.BANDS.size(), at)


## The 500 battles are varied: every ground, an assault, and every way a battle ends.
func test_the_battles_cover_the_cases() -> void:
	var war := CombatSplitFixture.war()
	var seen: Dictionary = {}
	for seed_value: int in range(1, CombatSplitFixture.SEEDS + 1):
		var input := CombatSplitFixture.input(war, seed_value)
		assert_eq(CombatInput.validate(war, input), [] as Array[String], "seed %d: a valid input" % seed_value)
		var rng := Rng.new()
		rng.seed_with(seed_value)
		var end: Dictionary = Combat.fight(war, input, rng)["end"]
		var ground: Dictionary = input["ground"]
		var cases: Array[String] = ["%s/%s" % [end["how"], end["cause"]]]
		for flag: String in ["assault", "river", "crossing", "uphill"]:
			if bool(input[flag]):
				cases.append(flag)
		for flag: String in ["rough", "narrow"]:
			if bool(ground[flag]):
				cases.append(flag)
		if not bool(ground["rough"]):
			cases.append("open")
		if end["how"] == "withdraw" and end["cause"] == "stance":
			cases.append("attacker left" if int(end["winner"]) == 1 else "defender left")
		for side: String in ["att", "def"]:
			if input["stance"][side] == "withdraw" and not bool(input["can_retreat"][side]):
				cases.append("withdraw with no retreat")
		for c: String in cases:
			seen[c] = int(seen.get(c, 0)) + 1
	for wanted: String in ["broke/morale", "broke/centre", "broke/lanes", "wiped/wiped", "withdraw/stance",
			"withdraw/timer", "assault", "river", "crossing", "uphill", "rough", "narrow", "open", "attacker left",
			"defender left", "withdraw with no retreat"]:
		assert_gt(int(seen.get(wanted, 0)), 3, "battles with: %s" % wanted)
