@warning_ignore_start("integer_division")
## A battle on a wider front from the game to the window (docs/architecture/battle-board-build-spec.md 1.5, W1 and W6; plan
## BB19): the width Battles.input_of gives a live battle, a fought battle of seven lanes that replays from its record, saves
## and loads, the battle window's model of it, and records from before the width (3 lanes). Planted faults (P): a width
## named for a small battle; a record whose lanes and width disagree; a saved record replayed on another width.
extends GutTest

const GEN := ArmyFixture.TAG
const SAV := &"SAV"
## A luck seed whose fight of twelve companies a side fills every lane and strikes from the side (the tests check both).
const SEED := 1476

var _g: Game
var _hex: Vector2i
var _dirs: Array[String] = []


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)


func after_each() -> void:
	for dir: String in _dirs:
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()


## Twelve companies a side, seven lanes, fought with the game's own war and kept as last season's battle.
func _seven(per_side: Array = BattleSample.TWELVE, witnesses: PackedStringArray = PackedStringArray()) -> BattleRecord:
	var input := BattleSample.front_input(_g, per_side, per_side)
	assert_eq(int(input["width"]), 7, "precondition: W2 gives seven lanes")
	return BattleSample.fought(_g, input, _hex, GEN, SAV, SEED, witnesses)


func _view(r: BattleRecord, day: int = -1, viewer: StringName = GEN) -> Dictionary:
	return BattleWindowView.of(_g, viewer, r.id, day)


## The record through its saved form as JSON text, or null when it is refused.
func _read(saved: Dictionary) -> BattleRecord:
	return BattleRecord.from_dict(JSON.parse_string(JSON.stringify(saved)) as Dictionary)


# --- the fight and its record ------------------------------------------------------------------------------------------


func test_a_battle_of_seven_lanes_is_fought_on_all_of_them() -> void:
	var r := _seven()
	assert_eq(CombatInput.validate(_g.defs.war, r.input, _g.defs.units.size()), [] as Array[String])
	var used := {}
	for frame: Dictionary in r.frames:
		for side: int in 2:
			var line: PackedInt32Array = frame["lanes"][side]
			assert_eq(line.size(), 7, "day %d" % frame["day"])
			var keys := {}
			for lane: int in 7:
				if line[lane] == CombatState.EMPTY:
					continue
				assert_false(keys.has(line[lane]), "day %d: a company stands in one lane" % frame["day"])
				keys[line[lane]] = true
				used[[side, lane]] = true
	assert_eq(used.size(), 14, "every lane of both sides held a company")
	assert_eq(r.frames.size(), int(r.end["days"]))
	assert_between(r.frames.size(), 2, _g.defs.war.battle_days)


## Many armies and grounds on 5 and 7 lanes keep the fight's laws: no man made, a company in one lane at most.
func test_wide_battles_of_many_kinds_end_and_keep_their_men() -> void:
	var war := CombatFixture.war()
	war.width_max = 7
	var ways := {}
	for seed_value: int in range(1, 81):
		var pick := Rng.new()
		pick.seed_with(seed_value * 31)
		var counts := [pick.randi_range(5, 14), pick.randi_range(5, 14)]
		var kinds: Array = [[], []]
		for side: int in 2:
			for i: int in int(counts[side]):
				(kinds[side] as Array).append(BattleSample.TWELVE[pick.randi_range(0, 11)])
		var input := BattleSample.input_of(_g, kinds[0], kinds[1])
		input["ground"] = Combat.make_ground(war, 0, seed_value % 3 == 0, false, 0, "open")
		input["can_retreat"] = {"att": seed_value % 2 == 0, "def": seed_value % 5 == 0}
		var width := CombatInput.front_width(war, counts[0], counts[1], input["ground"] as Dictionary, false)
		if width != 3:
			input["width"] = width
		var men := 0
		for f: Dictionary in input["fighters"]:
			men += int(f["men"])
		var rng := Rng.new()
		rng.seed_with(seed_value)
		var out := Combat.fight(war, input, rng)
		var end: Dictionary = out["end"]
		ways["%d/%s" % [width, end["how"]]] = true
		var left := 0
		for key: int in end["men"]:
			left += int(end["men"][key])
		var lost: int = end["killed"][0] + end["killed"][1] + end["wounded_total"][0] + end["wounded_total"][1]
		assert_eq(left + lost, men, "seed %d: every man counted" % seed_value)
		for frame: Dictionary in out["frames"]:
			for side: int in 2:
				var line: PackedInt32Array = frame["lanes"][side]
				assert_eq(line.size(), width, "seed %d" % seed_value)
				for key: int in line:
					if key != CombatState.EMPTY:
						assert_eq(line.count(key), 1, "seed %d: one lane a company" % seed_value)
						assert_gt(int(frame["men"][key]), 0, "seed %d: the dead leave the line" % seed_value)
	for wanted: String in ["5/broke", "7/broke"]:
		assert_true(ways.has(wanted), "a battle ended %s: %s" % [wanted, ways.keys()])


func test_it_replays_from_its_record() -> void:
	var r := _seven()
	var again := Combat.replay(_g.defs.war, r)
	assert_eq(again["frames"], r.frames)
	assert_eq(again["end"]["men"], r.end["men"])
	assert_eq(Combat.replay_traced(_g.defs.war, r)["frames"], r.frames)
	assert_eq(BattleRecord.width_in(r.input), 7)
	# P: the same record without its width is fought on three lanes, which is another battle.
	r.input.erase("width")
	var narrower: Array = Combat.replay(_g.defs.war, r)["frames"]
	assert_ne(narrower, r.frames)
	assert_eq((narrower[0]["lanes"][0] as PackedInt32Array).size(), 3)


func test_it_saves_and_loads() -> void:
	var r := _seven()
	var dir := "user://test_battle_width_%d" % Time.get_ticks_usec()
	_dirs.append(dir)
	assert_eq(SaveFile.write(_g, "1", {}, {}, dir), "")
	var read := SaveFile.read("1", dir)
	assert_eq(str(read["problem"]), "")
	var restored := Snapshot.restore(read["body"] as Dictionary, _g.map, _g.defs)
	assert_not_null(restored["game"], str(restored["problem"]))
	var back := restored["game"] as Game
	var loaded := Battles.record(back, r.id)
	assert_eq(loaded.digest(), r.digest())
	assert_eq(loaded.frames, r.frames)
	assert_eq(int(loaded.input["width"]), 7)
	assert_eq(Combat.replay(back.defs.war, loaded)["frames"], r.frames, "the loaded record replays")
	assert_eq(back.digest(), _g.digest())
	assert_eq(var_to_bytes(Snapshot.of(back)), var_to_bytes(Snapshot.of(_g)), "save, load, save: byte-equal")
	assert_true(bool(BattleWindowView.of(back, GEN, r.id, 1)["replayed"]))
	var text := _read(r.to_dict())
	assert_eq(text.digest(), r.digest(), "and through JSON")


func test_a_record_whose_width_and_lanes_disagree_is_refused() -> void:
	var saved := _seven().to_dict()
	assert_not_null(_read(saved))
	for bad: Variant in [3, 5, 4, 9, "7", 7.5, null]:
		var forged := saved.duplicate(true)
		forged["input"]["width"] = bad
		assert_null(_read(forged), "P: seven lanes with width %s" % [bad])
	var unnamed := saved.duplicate(true)
	(unnamed["input"] as Dictionary).erase("width")
	assert_null(_read(unnamed), "P: seven lanes and no width")
	var short := saved.duplicate(true)
	var line: Array = Array(short["frames"][1]["lanes"][1])
	line.pop_back()
	short["frames"][1]["lanes"][1] = line
	assert_null(_read(short), "P: one frame a lane short")


## A saved record from before the width: no key, lanes of three.
func test_a_record_without_a_width_loads_as_three_lanes() -> void:
	var input := BattleSample.input_of(_g, BattleSample.EIGHT, BattleSample.EIGHT)
	var r := BattleSample.fought(_g, input, _hex, GEN, SAV, SEED)
	var saved := r.to_dict()
	assert_false((saved["input"] as Dictionary).has("width"))
	var back := _read(saved)
	assert_not_null(back)
	assert_eq([BattleRecord.width_in(back.input), BattleView.width_of(back)], [3, 3])
	assert_eq(back.digest(), r.digest())
	assert_eq(CombatInput.validate(_g.defs.war, back.input, _g.defs.units.size()), [] as Array[String])
	assert_eq(Combat.replay(_g.defs.war, back)["frames"], r.frames)
	var v := _view(r)
	assert_eq([v.width, v.centre, v.replayed], [3, 1, true])
	# P: its lanes read as five are refused.
	var forged := saved.duplicate(true)
	forged["input"]["width"] = 5
	assert_null(_read(forged))


# --- the width a live battle gets -----------------------------------------------------------------------------------------


## Two armies of `per_side` companies in a battle on ground that is neither rough nor narrow.
func _live(per_side: int) -> Battle:
	Occupation.setup(_g)
	var other := WarFixture.neighbour_of(_g, GEN)
	for i: int in _g.map.hex_count():
		var h := _g.map.hex_of(i)
		if not _g.map.is_land(h) or Territory.owner_tag(_g, h) != other or Occupation.fortress_level(_g, h) > 0:
			continue
		var ground := Battles.ground_at(_g, h)
		if bool(ground["rough"]) or bool(ground["narrow"]):
			continue
		for d: int in 6:
			var from := _g.map.neighbour(h, d)
			if _g.map.has(from) and _g.map.is_land(from) and Territory.owner_tag(_g, from) == GEN:
				WarFixture.at_war(_g, GEN, other)
				var attacker := WarFixture.army_at(_g, GEN, from, per_side)
				WarFixture.army_at(_g, other, h, per_side)
				assert_true(Battles.engage(_g, attacker, h, 1, -1), "precondition: a battle")
				return Battles.at(_g, h)
	fail_test("no open border hex")
	return null


func test_a_live_battle_of_six_a_side_names_no_width() -> void:
	var b := _live(6)
	var input := Battles.input_of(_g, b)
	assert_false(input.has("width"), "P: six a side stay on three lanes")
	var got: Array = input.keys()
	got.sort()
	var want: Array = CombatInput.KEYS + ["plans", "commanded"]
	want.sort()
	assert_eq(got, want, "the keys of a battle of three lanes, whatever their order (step 4: plans)")


func test_a_live_battle_of_the_committed_war_with_eight_a_side_has_five_lanes() -> void:
	var b := _live(8)
	assert_eq(int(Battles.input_of(_g, b).get("width", 3)), 5)


func test_a_live_battle_gets_the_width_of_its_armies_and_keeps_it() -> void:
	assert_eq([_g.defs.stack_limit, _g.defs.war.width_max], [12, 7], "precondition: the committed numbers")
	var b := _live(12)
	var input := Battles.input_of(_g, b)
	assert_eq([int(input.get("width", 3)), bool(input["assault"])], [7, false])
	Battles.season(_g)
	var r: BattleRecord = _g.battle_records[0]
	assert_eq(int(r.input["width"]), 7)
	assert_eq((r.frames[0]["lanes"][0] as PackedInt32Array).size(), 7)
	assert_eq(Combat.replay(_g.defs.war, r)["frames"], r.frames)
	var body := Battles.to_dict(_g)
	var digest := Battles.digest(_g)
	assert_eq(Battles.from_dict(body, _g), "")
	assert_eq(Battles.digest(_g), digest)


## P: with the garrison counted as a company, seven against five would be five lanes.
func test_a_garrison_counts_for_no_company() -> void:
	_g.defs.war.width_max = 7
	_g.defs.war.width_caps[&"assault"] = 7
	Occupation.setup(_g)
	for i: int in _g.war_cache.fortresses(_g):
		var fort := _g.map.hex_of(i)
		var holder := Occupation.controller_tag(_g, fort)
		if holder == GEN or holder == &"" or Occupation.garrison_of(_g, fort) <= 0 				or bool(Battles.ground_at(_g, fort)["narrow"]):
			continue
		WarFixture.at_war(_g, GEN, holder)
		var attacker := WarFixture.army_at(_g, GEN, fort, 7)
		WarFixture.army_at(_g, holder, fort, 5)
		var b := Battle.new()
		b.hex = fort
		b.attacker = GEN
		b.defender = holder
		b.assault = true
		b.set_group(String(GEN), PackedInt32Array([attacker.id]))
		b.set_group(String(holder), PackedInt32Array([Armies.at(_g, fort).back().id]))
		var input := Battles.input_of(_g, b)
		assert_eq([bool(input["assault"]), (input["garrison"] as Dictionary).is_empty()], [true, false], "precondition")
		assert_eq((input["fighters"] as Array).size(), 12, "precondition: seven against five")
		assert_false(input.has("width"), "three lanes")
		WarFixture.army_at(_g, holder, fort, 1)
		b.set_group(String(holder), PackedInt32Array([Armies.at(_g, fort)[1].id, Armies.at(_g, fort).back().id]))
		assert_eq(int(Battles.input_of(_g, b).get("width", 3)), 5, "a sixth company makes five lanes")
		return
	fail_test("no garrisoned fortress off narrow ground")


# --- what the window reads ------------------------------------------------------------------------------------------------


func test_the_window_reads_every_round_of_seven_lanes() -> void:
	var r := _seven()
	var wide_blows := 0
	var flank_blows := 0
	var signs := {}
	for day: int in range(0, r.frames.size() + 1):
		var v := _view(r, day)
		assert_eq([v.width, v.centre, v.replayed, v.detail], [7, 3, true, true], "round %d" % day)
		for role: StringName in BattleWindowView.ROLES:
			var side: int = BattleWindowView.ROLES.find(role)
			var rows: Dictionary = v.sides[role]
			assert_eq([(rows.front_row as Array).size(), (rows.back_row as Array).size()], [7, 7])
			if day > 0:
				var line: PackedInt32Array = r.frames[day - 1]["lanes"][side]
				var shown: Array = (rows.front_row as Array).map(
						func(t: Dictionary) -> int: return int(t.get("key", CombatState.EMPTY)))
				assert_eq(shown, Array(line), "round %d: the front row is the frame's lanes" % day)
		if day == 0:
			assert_eq([v.signs, v.strikes, v.dawn], [[] as Array[Dictionary], [], {}])
			continue
		assert_false((v.strikes as Array).is_empty(), "round %d: someone struck" % day)
		assert_eq((v.dawn[&"attacker"]["front_row"] as Array).size(), 7)
		assert_eq((v.dawn[&"defender"]["back_row"] as Array).size(), 7)
		for blow: Dictionary in v.strikes:
			var from: Dictionary = blow["from"]
			var to: Dictionary = blow["to"]
			if blow["phase"] == CombatHit.PHASE_SHOCK:
				assert_eq(from["lane"], to["lane"], "the two companies of a lane fight each other")
				if int(from["lane"]) > 2:
					wide_blows += 1
			elif blow["phase"] == CombatHit.PHASE_FLANK:
				flank_blows += 1
				assert_ne(int(from["lane"]), 3, "the centre never flanks")
		for entry: Dictionary in v.signs:
			signs[entry["kind"]] = true
			for lane: int in entry["lanes"] as PackedInt32Array:
				assert_between(lane, 0, 6)
			assert_false(str(entry["explanation"]).contains("of 3"), str(entry["explanation"]))
	assert_gt(wide_blows, 0, "blows in the lanes past the third")
	assert_gt(flank_blows, 0, "a blow from the side")
	assert_true(signs.has(&"flank"), "signs: %s" % [signs.keys()])
	assert_false((_view(r).card as Dictionary).is_empty(), "the result card on the last round")


## W6: the back row is the reserve behind the line, guns and shot first from the centre out; the rest wait in the strip.
func test_the_back_row_and_the_reserve_of_seven_lanes() -> void:
	var many: Array = BattleSample.TWELVE.duplicate()
	many.append_array(["pikemen", "pikemen", "pikemen", "crossbowmen"])
	var r := _seven(many)
	var rows: Dictionary = _view(r, 0).sides.attacker
	var back: Array = rows.back_row
	var order := BattleTiles.centre_out(7)
	var families: Array = []
	for i: int in 7:
		families.append((back[order[i]] as Dictionary).get("family", &""))
	assert_eq(families.slice(0, 5), [&"guns", &"shot", &"shot", &"shot", &"shot"], "guns, then shot: %s" % [families])
	for family: StringName in families.slice(5):
		assert_false(BattleTiles.BACK_FIRST.has(family), "foot and horse fill the rest of the row: %s" % [families])
	assert_eq((rows.reserve as Array).size(), 16 - 7 - 7, "the rest in the reserve strip")
	for tile: Dictionary in rows.reserve:
		assert_false(BattleTiles.BACK_FIRST.has(tile["family"]), "no gun or shot waits behind the back row")


func test_a_witness_reads_seven_front_lanes_and_one_reserve() -> void:
	var r := _seven(BattleSample.TWELVE, PackedStringArray([String(GEN)]))
	r.attacker = &"MLO"
	r.input["attacker"] = "MLO"
	r.end["loser"] = "SAV" if int(r.end["winner"]) == 0 else "MLO"
	var v := _view(r, 1)
	assert_eq([v.access, v.width, v.detail], [&"seen", 7, false])
	var rows: Dictionary = v.sides.attacker
	assert_eq([(rows.front_row as Array).size(), (rows.back_row as Array).size(), (rows.reserve as Array).size()], [7, 0, 1])
	for tile: Dictionary in rows.front_row:
		assert_false(tile.has("key"), "P: a witness reads no company id")
	for blow: Dictionary in v.strikes:
		assert_eq([blow["from"]["row"], blow["to"]["row"]], [BattleTiles.FRONT, BattleTiles.FRONT])
