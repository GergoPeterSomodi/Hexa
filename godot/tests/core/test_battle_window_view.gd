## BattleWindowView, BattleTiles and BattleSigns (docs/architecture/battle-board-build-plan.md 0, BB23): the battle window's
## model of a kept battle. Genoa (GEN, the player), Savoy (SAV) and Milan (MLO) fight in made records. Planted faults (P):
## a witness given a company key, a rank, a stance or the make-up of a reserve; a sign that the day's hits did not carry; a
## factor of a hit that the list leaves out; a company counted twice or not at all; a traced replay that fights differently.
extends GutTest

const SAV := &"SAV"
const MLO := &"MLO"
const KINDS: Array[String] = ["pikemen", "crossbowmen", "knights", "bombards"]
## What a witness never reads of a company or a blow.
const SECRET_KEYS: Array[String] = ["key", "rank", "rank_name", "attack", "defence", "hungry", "army"]

var _g: Game
var _hex: Vector2i


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)


func _company(kind: String, key: int, side: int) -> Dictionary:
	match kind:
		"crossbowmen":
			return CombatFixture.crossbowmen(key, side)
		"knights":
			return CombatFixture.knights(key, side)
		"bombards":
			return CombatFixture.bombards(key, side)
	return CombatFixture.pikemen(key, side)


## Fighters of the given kinds, the attacker's keys from 101 and the defender's from 201.
func _fighters(att: Array, dfn: Array) -> Array:
	var out: Array = []
	for i: int in att.size():
		out.append(_company(str(att[i]), 101 + i, 0))
	for i: int in dfn.size():
		out.append(_company(str(dfn[i]), 201 + i, 1))
	return out


func _battle_input(att: Array, dfn: Array) -> Dictionary:
	return CombatFixture.input_of(_g.defs.war, _fighters(att, dfn))


## Fights an input and keeps the record in the game.
func _keep(input: Dictionary, luck_seed: int = 1480, attacker: StringName = ArmyFixture.TAG, defender: StringName = SAV,
		witnesses: PackedStringArray = PackedStringArray()) -> BattleRecord:
	input["attacker"] = String(attacker)
	input["defender"] = String(defender)
	var r := CombatFixture.record_of(_g.defs.war, input, luck_seed)
	r.id = _g.next_record_id
	_g.next_record_id += 1
	r.turn = _g.turn
	r.hex = _hex
	r.attacker = attacker
	r.defender = defender
	r.witnesses = witnesses
	_g.battle_records.append(r)
	return r


## A battle of up to nine companies a side with every rule that may apply, from a seed.
func _random_input(seed_value: int, plans: bool = false) -> Dictionary:
	var rng := Rng.new()
	rng.seed_with(seed_value * 7919)
	var fighters: Array = []
	for side: int in 2:
		for i: int in rng.randi_range(1, 9):
			var f := _company(KINDS[rng.randi_range(0, 3)], 101 + side * 100 + i, side)
			f["rank"] = rng.randi_range(0, 2)
			f["men"] = rng.randi_range(1, int(f["full"]))
			f["morale"] = rng.randi_range(150, 1000)
			fighters.append(f)
	var war := _g.defs.war
	var input := CombatFixture.input_of(war, fighters, rng.randi_range(0, 4) * 250, rng.randi_range(0, 3) == 0,
		rng.randi_range(0, 4) == 0, rng.randi_range(0, 6))
	input["crossing"] = rng.randi_range(0, 2) == 0
	input["river"] = rng.randi_range(0, 2) == 0
	input["uphill"] = rng.randi_range(0, 2) == 0
	input["stance"]["def"] = "withdraw" if rng.randi_range(0, 3) == 0 else "hold"
	input["can_retreat"] = {"att": rng.randi_range(0, 1) == 0, "def": rng.randi_range(0, 1) == 0}
	if rng.randi_range(0, 3) == 0:
		input["assault"] = true
		input["garrison"] = {"men": rng.randi_range(1, 800), "full": 800, "level": rng.randi_range(1, 3), "morale": 1000}
	# Plans on (step 4, only where asked): the computer picks for both sides, so the plan factors are in the battles too.
	if plans:
		input["plans"] = true
		input["commanded"] = {"att": true, "def": true}
	return input


## A list of a model, typed.
func _list(value: Variant) -> Array:
	return value


func _view(r: BattleRecord, day: int = -1, viewer: StringName = ArmyFixture.TAG) -> Dictionary:
	return BattleWindowView.of(_g, viewer, r.id, day)


## The company tiles of a side's board (gone ones too), in row order.
func _companies(side: Dictionary) -> Array:
	var out: Array = []
	for row: String in ["front_row", "back_row", "reserve", "ran", "gone"]:
		for tile: Dictionary in side.get(row, []):
			if tile.state == &"company":
				out.append(tile)
	return out


func _kinds_of(signs: Array) -> Array:
	return signs.map(func(s: Dictionary) -> StringName: return s.kind)


func _sign(v: Dictionary, kind: StringName, side: StringName) -> Dictionary:
	for s: Dictionary in v.signs:
		if s.kind == kind and s.side == side:
			return s
	return {}


## True when a key of this name appears anywhere in a view.
func _has_key(value: Variant, name: String) -> bool:
	if value is Dictionary:
		for k: Variant in value:
			if str(k) == name or _has_key((value as Dictionary)[k], name):
				return true
	elif value is Array:
		for item: Variant in value:
			if _has_key(item, name):
				return true
	return false


func test_a_traced_replay_is_the_fight_and_its_factors_make_every_hit() -> void:
	var war := _g.defs.war
	var seen_kinds := {}
	var checked := 0
	var told: Array = BattleSigns.NOT_SIGNS.duplicate()
	for entry: Dictionary in BattleSigns.SIGNS:
		told.append(entry.kind)
	for seed_value: int in range(1, 401):
		var r := CombatFixture.record_of(war, _random_input(seed_value, true), seed_value)
		var plain := Combat.replay(war, r)
		var traced := Combat.replay_traced(war, r)
		assert_eq(traced.frames, plain.frames, "P: seed %d: tracing changes no frame" % seed_value)
		assert_eq(traced.end, plain.end, "P: seed %d: nor the end" % seed_value)
		assert_eq((traced.dawns as Array).size(), (traced.frames as Array).size())
		var full := {}
		var stats := {}
		for f: Dictionary in r.input.fighters:
			full[int(f.key)] = int(f.full)
			stats[int(f.key)] = f
		if not (r.input.garrison as Dictionary).is_empty():
			var level := int(r.input.garrison.level)
			full[-1] = int(r.input.garrison.full)
			stats[-1] = {"attack": war.garrison_attack,
				"defence": war.garrison_defence + war.garrison_defence_per_level * level}
		for hit: Dictionary in traced.hits:
			var s: Dictionary = stats[int(hit.striker)]
			var t: Dictionary = stats[int(hit.target)]
			var want := float(full[int(hit.target)]) * float(hit.base) * float(s.attack) / float(t.defence)
			want *= float(hit.striker_men) / float(full[int(hit.striker)]) * float(hit.spread) / 1000000.0
			for factor: Dictionary in hit.factors:
				seen_kinds[factor.kind] = true
				assert_true(told.has(factor.kind), "P: the factor %s is a sign or is named as none" % factor.kind)
				if factor.on == CombatHit.ON_DEFENCE:
					want /= float(factor.permille) / 1000.0
				else:
					want *= float(factor.permille) / 1000.0
			checked += 1
			# Whole-number floors lose under one part in a hundred and one man.
			if absf(want - float(hit.men)) > 1.5 + want * 0.02:
				assert_almost_eq(float(hit.men), want, 1.5 + want * 0.02,
					"P: seed %d: the factors listed make the hit %s" % [seed_value, hit])
				return
	assert_gt(checked, 3000, "enough hits were checked")
	for entry: Dictionary in BattleSigns.SIGNS:
		if entry.kind != BattleSigns.PULLING_OUT:
			assert_true(seen_kinds.has(entry.kind), "the random battles met the factor %s" % entry.kind)


func test_every_company_stands_once_and_the_losses_add_up() -> void:
	for seed_value: int in range(1, 81):
		var r := _keep(_random_input(seed_value), seed_value)
		var alive := {}
		for f: Dictionary in r.input.fighters:
			alive[int(f.key)] = int(f.side)
		if not (r.input.garrison as Dictionary).is_empty():
			alive[-1] = 1
		for day: int in range(0, r.frames.size() + 1):
			var v := _view(r, day)
			assert_true(v.replayed, "seed %d replays" % seed_value)
			assert_eq(int(v.day), day)
			for side: int in 2:
				var s: Dictionary = v.sides[BattleWindowView.ROLES[side]]
				var keys: Array = []
				var men := 0
				var lost := 0
				for tile: Dictionary in _companies(s):
					keys.append(int(tile.key))
					men += int(tile.men)
					lost += int(tile.lost)
				var want: Array = []
				for key: int in alive:
					var now: int = 1
					var was: int = 1
					if day > 0:
						now = int(r.frames[day - 1].men[key])
					if day > 1:
						was = int(r.frames[day - 2].men[key])
					if alive[key] == side and (now > 0 or was > 0):
						want.append(key)
				keys.sort()
				want.sort()
				assert_eq(keys, want, "P: seed %d day %d side %d: each company once" % [seed_value, day, side])
				assert_eq(men, int(s.men), "the tiles hold the side's men")
				assert_eq(lost, int(s.round.lost), "P: seed %d day %d: the tiles' losses are the round's" % [seed_value, day])
				var family_men := 0
				for family: Dictionary in s.families:
					family_men += int(family.men)
				assert_eq(family_men, int(s.men), "the arms add up")
				assert_eq((s.front_row as Array).size(), 3)
				assert_eq((s.back_row as Array).size(), 3)
				if day > 0:
					assert_eq(int(s.front), int(r.frames[day - 1].front[side]))
					assert_eq(int(s.die.roll), int(r.frames[day - 1].rolls[side]))


func test_header_line_up_and_the_back_row() -> void:
	var r := _keep(_battle_input(["pikemen", "pikemen", "pikemen", "pikemen", "crossbowmen", "bombards", "knights", "pikemen"],
		["pikemen", "pikemen"]))
	var v := _view(r, 0)
	assert_true(v.line_up and v.has_line_up and v.detail)
	assert_eq(int(v.width), 3)
	assert_eq(int(v.centre), 1)
	assert_eq(int(v.flee_morale), 100)
	assert_eq(v.signs, [] as Array[Dictionary], "nothing has happened yet")
	assert_eq(v.card, {})
	var s: Dictionary = v.sides.attacker
	assert_eq(s.general, {}, "the place for a general is empty")
	assert_eq(int(s.men), 5 * 500 + 500 + 100 + 250)
	assert_eq(int(s.companies), 8)
	assert_eq(int(s.round.lost), 0)
	assert_eq(int(s.die.roll), 0)
	assert_eq(s.stance, &"attack")
	assert_eq(_list(s.families).map(func(f: Dictionary) -> StringName: return f.family),
		[&"foot", &"shot", &"horse", &"guns"] as Array)
	assert_eq(int(s.families[0].men), 2500)
	assert_eq(int(s.families[0].companies), 5)
	# The line: knights on a flank, pikemen the rest; behind it guns first at the centre, then shot, then by id.
	assert_eq(_list(s.front_row).map(func(t: Dictionary) -> int: return t.key), [107, 101, 102] as Array)
	assert_eq(_list(s.back_row).map(func(t: Dictionary) -> int: return t.key), [105, 106, 103] as Array)
	assert_eq(_list(s.reserve).map(func(t: Dictionary) -> int: return t.key), [104, 108] as Array)
	var tile: Dictionary = s.front_row[1]
	assert_eq([tile.state, tile.row, tile.lane, tile.family, tile.name], [&"company", &"front", 1, &"foot", "Pikemen"])
	assert_eq([tile.men, tile.full, tile.morale, tile.attack, tile.defence, tile.rank], [500, 500, 1000, 4, 5, 0])
	var hover: Array = _list(tile.hover).map(func(h: Dictionary) -> String: return h.text)
	assert_true(str(hover[0]).begins_with("Pikemen · "), str(hover))
	assert_eq(hover.slice(1), ["Front line, lane 2 of 3.", "500 of 500 men · morale 100 %", "Attack 4 · Defence 5",
		"Strong against horse", "Weak against shot and guns from the back"])
	assert_eq(str(s.back_row[1].hover[1].text), "Back row, lane 2 of 3: shoots from here.")
	assert_eq(str(s.back_row[2].hover[1].text), "Back row, lane 3 of 3: waits to step up.")


func test_the_dawn_and_the_round() -> void:
	var r := _keep(_battle_input(["pikemen", "crossbowmen", "pikemen", "bombards"], ["pikemen", "pikemen", "pikemen", "knights"]))
	var v := _view(r, 1)
	assert_false((v.dawn as Dictionary).is_empty())
	var dawn: Dictionary = v.dawn.attacker
	assert_eq(int(dawn.front_row[1].men), 500, "the dawn has the men before the blows")
	assert_eq(int(dawn.front_row[1].lost), 0)
	assert_gt(_list(v.strikes).size(), 0)
	var shock := 0
	for strike: Dictionary in v.strikes:
		if strike.phase == CombatHit.PHASE_SHOCK:
			shock += 1
			assert_eq(strike.from.lane, strike.to.lane, "a shock goes across its lane")
			assert_ne(strike.from.side, strike.to.side)
	assert_eq(shock, 6, "three lanes, both ways")
	var gun_blows: Array = _list(v.strikes).filter(
		func(s: Dictionary) -> bool: return s.from.key == 104 and s.phase == CombatHit.PHASE_FIRE)
	assert_gt(gun_blows.size(), 0, "the gun at the back fired")
	assert_eq([gun_blows[0].from.row, gun_blows[0].from.family], [&"back", &"guns"])
	var gunner: Array = _companies(v.sides.attacker).filter(func(t: Dictionary) -> bool: return t.key == 104)
	assert_true(bool(gunner[0].struck))
	assert_eq((v.log as Array).size(), 1)


func test_the_dawn_shows_a_company_the_deploy_routed_as_ran() -> void:
	# [seed, side, key]: in round 2 the lanes that broke at dawn take the company's last morale.
	for case: Array in [[345, 1, 202], [520, 0, 101], [527, 0, 101]]:
		var r := _keep(_random_input(int(case[0])), int(case[0]))
		var key := int(case[2])
		assert_false((r.frames[0].routed as PackedInt32Array).has(key), "seed %d: not routed in round 1" % case[0])
		assert_true((r.frames[1].routed as PackedInt32Array).has(key))
		var v := _view(r, 2)
		assert_true(v.replayed)
		var rows: Dictionary = (v.dawn as Dictionary)[BattleWindowView.ROLES[int(case[1])]]
		for row: String in ["front_row", "back_row", "reserve"]:
			for tile: Dictionary in rows[row]:
				assert_ne(int(tile.get("key", -9)), key, "P: seed %d: routed at dawn, shown in %s" % [case[0], row])
		var ran: Array = _list(rows.ran).filter(func(t: Dictionary) -> bool: return t.key == key)
		assert_eq(ran.size(), 1, "seed %d: among those who ran" % case[0])
		if not ran.is_empty():
			assert_eq(int(ran[0].morale), 0, "seed %d: with the morale the deploy left" % case[0])


func test_pikes_horse_flank_and_river_signs() -> void:
	var input := _battle_input(["knights", "knights"], ["pikemen", "pikemen", "pikemen"])
	input["river"] = true
	var r := _keep(input)
	var v := _view(r, 1)
	var kinds := _kinds_of(v.signs)
	assert_eq(str(_sign(v, &"river", &"attacker").label), "River " + Words.MINUS + "20 %")
	assert_false(bool(_sign(v, &"river", &"attacker").good))
	assert_eq(str(_sign(v, &"fit_horse", &"attacker").label), "Horse +40 %")
	assert_true(bool(_sign(v, &"fit_horse", &"attacker").good))
	assert_true(str(_sign(v, &"fit_horse", &"attacker").explanation).contains("on open ground"))
	assert_eq(str(_sign(v, &"pikes", &"defender").label), "Pikes +25 %")
	assert_eq(kinds.count(&"pikes"), 1, "one sign for attack and defence")
	assert_eq(str(_sign(v, &"flank", &"defender").label), "Flank +25 %")
	assert_true(str(_sign(v, &"flank", &"defender").explanation).contains("nobody stood in front"))
	assert_true(kinds.find(&"flank") < kinds.find(&"river"), "the table's order")
	assert_true(kinds.find(&"river") < kinds.find(&"fit_horse"))
	for s: Dictionary in v.signs:
		assert_false(BattleSigns.NOT_SIGNS.has(s.kind))
		assert_eq(s.side_index, 0 if s.side == &"attacker" else 1)
		assert_false(str(s.explanation).contains("{"), str(s.explanation))
	if r.frames.size() > 1:
		assert_false(_kinds_of(_view(r, 2).signs).has(&"river"), "P: the river counts in round 1 only")


func test_ground_rank_and_walls_signs() -> void:
	var war := _g.defs.war
	var fighters := _fighters(["knights", "knights", "knights"], ["pikemen"])
	fighters[3]["rank"] = 1
	var input := CombatFixture.input_of(war, fighters, 0, true)
	input["uphill"] = true
	input["crossing"] = true
	var v := _view(_keep(input), 1)
	assert_eq(str(_sign(v, &"fit_horse", &"attacker").label), "Horse " + Words.MINUS + "30 %")
	assert_eq(_kinds_of(v.signs).count(&"fit_horse"), 1, "P: horse's defence in rough ground is not told as its attack")
	assert_eq(str(_sign(v, &"uphill", &"attacker").label), "Uphill " + Words.MINUS + "5 %")
	assert_eq(str(_sign(v, &"crossing", &"attacker").label), "Pass " + Words.MINUS + "30 %")
	assert_eq(str(_sign(v, &"veteran", &"defender").label), "Veteran +10 %")
	var assault := CombatFixture.assault_input(war, _fighters(["pikemen", "pikemen"], []), 800, 2)
	var storm := _keep(assault)
	var first := _view(storm, 1)
	assert_eq(str(_sign(first, &"walls", &"defender").label), "Walls +50 %")
	var garrison: Dictionary = first.sides.defender.front_row[1]
	assert_eq([garrison.name, garrison.key, garrison.kind, garrison.family], ["The garrison", -1, -1, &"foot"])
	assert_eq([garrison.attack, garrison.defence], [3, 7])


func test_a_company_that_moves_up_and_one_that_withdraws() -> void:
	var fighters := _fighters(["pikemen", "pikemen", "pikemen"], ["pikemen", "pikemen", "pikemen", "pikemen"])
	fighters[3]["morale"] = 20
	var input := CombatFixture.input_of(_g.defs.war, fighters)
	input["stance"]["def"] = "withdraw"
	input["can_retreat"]["def"] = true
	var r := _keep(input)
	assert_eq(r.frames.size(), 2, "the defender leaves at day 2")
	var one := _view(r, 1)
	assert_eq(_list(one.sides.defender.ran).size(), 1)
	assert_true(one.sides.defender.ran[0].ran_now)
	var two := _view(r, 2)
	assert_false(two.sides.defender.ran[0].ran_now)
	assert_eq(str(_sign(two, &"moved_up", &"defender").label), "Moved up " + Words.MINUS + "50 %")
	var up: Array = _companies(two.sides.defender).filter(func(t: Dictionary) -> bool: return t.moved_up)
	assert_eq(up.size(), 1)
	var out_sign: Dictionary = two.signs[0]
	assert_eq([out_sign.kind, out_sign.side, out_sign.tone, out_sign.good], [&"pulling_out", &"defender", &"warn", false])
	assert_true(str(out_sign.explanation).contains("5 % of its men"), str(out_sign.explanation))
	assert_true(two.sides.defender.pulled_out)
	assert_false(two.sides.attacker.pulled_out)
	var card: Dictionary = two.card
	assert_eq(card.outcome, &"victory")
	assert_true(str(card.title).begins_with("Victory "), str(card.title))
	assert_true(str(card.how).ends_with("pulled out · round 2"), str(card.how))
	assert_eq(card.winner, &"attacker")
	assert_eq(one.card, {}, "the card belongs to the last round")
	for side: int in 2:
		var start: int = int(two.sides[BattleWindowView.ROLES[side]].start)
		assert_eq(int(card.lost[side]) + int(card.left[side]), start, "lost and left make the army")


func test_the_card_of_a_retreat_a_surrender_and_a_watcher() -> void:
	var r := _keep(_battle_input(["pikemen", "pikemen"], ["pikemen"]), 3, SAV, MLO, PackedStringArray([String(ArmyFixture.TAG)]))
	r.end["winner"] = 0
	r.end["how"] = "broke"
	r.end["cause"] = "morale"
	r.end["retreat"] = {4: _hex}
	var watched: Dictionary = _view(r).card
	assert_eq(watched.outcome, &"watched")
	assert_true(str(watched.title).contains(" wins "), str(watched.title))
	assert_true(str(watched.how).contains(" fled · round "), str(watched.how))
	assert_eq(watched.retreat_hex, _hex)
	assert_true(str(watched.where).contains(" falls back to "), str(watched.where))
	_g.view_cache.clear()
	assert_eq(_view(r, -1, MLO).card.outcome, &"defeat")
	var last: Dictionary = r.frames[r.frames.size() - 1].men
	r.end["how"] = "surrendered"
	r.end["surrendered"] = PackedInt32Array([201])
	r.end["retreat"] = {}
	_g.view_cache.clear()
	var taken: Dictionary = _view(r, -1, MLO).card
	assert_eq(int(taken.captured[1]), int(last[201]))
	assert_eq(int(taken.left[1]), 0)
	assert_true(str(taken.where).ends_with("had no hex to fall back to."), str(taken.where))


func test_the_card_names_the_place_the_records_name_gives() -> void:
	# The hex of the record is not the place of the name: the card follows the name, as the window's title does.
	var r := _keep(_battle_input(["pikemen", "pikemen"], ["pikemen"]), 3, SAV, MLO)
	r.end["winner"] = 0
	var cases := {"Second Battle of Borgo of the Two Towers, 1480": "Victory at Borgo of the Two Towers",
		"Battle at (3, 8), 1480": "Victory at (3, 8)", "11th Battle of Gavi, 1502": "Victory at Gavi",
		"": "Victory %s" % Words.heading_place(_g, r.hex, SAV)}
	for full: String in cases:
		r.name = full
		_g.view_cache.clear()
		assert_eq(str(_view(r, -1, SAV).card.title), str(cases[full]), "P: the card of '%s'" % full)
	assert_eq(BattleWindowView.short_name("Battle of Gavi, 1480"), "Battle of Gavi")


func test_broken_empty_and_closed_lanes() -> void:
	var input := CombatFixture.input_of(_g.defs.war, _fighters(["pikemen", "pikemen"], ["pikemen", "pikemen"]), 0, false, true)
	input["fighters"][2]["morale"] = 1000
	input["fighters"][3]["men"] = 3
	input["fighters"][3]["morale"] = 10
	var r := _keep(input)
	var v := _view(r, 1)
	assert_eq(v.sides.defender.front_row[2].state, &"closed")
	assert_eq(v.sides.defender.front_row[0].state, &"broken", "P: a held lane with no one to fill it")
	assert_eq(str(v.sides.defender.front_row[0].hover[0].text), "Broken lane")
	var lone := _view(_keep(_battle_input(["pikemen"], ["pikemen"])), 0)
	assert_eq(lone.sides.attacker.front_row[0].state, &"empty", "no one ever stood there")


func test_a_witness_reads_the_lines_and_no_company_detail() -> void:
	var met := {}
	for seed_value: int in range(1, 81):
		var r := _keep(_random_input(seed_value), seed_value, SAV, MLO, PackedStringArray([String(ArmyFixture.TAG)]))
		r.end["returned"] = {201: 40}
		for day: int in range(0, r.frames.size() + 1):
			var v := _view(r, day)
			var exact := _view(r, day, SAV)
			assert_eq(v.access, &"seen")
			if day == r.frames.size():
				assert_eq(v.card.returned, PackedInt32Array([-1, -1]), "P: a witness told who came back")
				assert_eq(exact.card.returned, PackedInt32Array([0, 40]), "a side reads them")
			assert_false(v.detail)
			for name: String in SECRET_KEYS:
				assert_false(_has_key(v, name), "P: seed %d day %d: a witness given '%s'" % [seed_value, day, name])
			for role: StringName in BattleWindowView.ROLES:
				var s: Dictionary = v.sides[role]
				assert_eq(s.families, [], "P: no make-up of an army")
				assert_eq([s.stance, s.stance_text, s.companies, s.ran_count], [&"", "", -1, -1], "P: no stance, no counts")
				assert_eq(s.back_row, [], "P: no back row")
				assert_eq(s.gone, [])
				assert_true(_list(s.reserve).size() <= 1 and _list(s.ran).size() <= 1, "P: one tile for the reserve, one for the ran")
				assert_eq(int(s.men), int(exact.sides[role].men), "the exact men")
				assert_eq(int(s.round.lost), int(exact.sides[role].round.lost))
				var waiting := 0
				for tile: Dictionary in exact.sides[role].back_row + exact.sides[role].reserve:
					waiting += int(tile.get("men", 0))
				var shown := 0
				for tile: Dictionary in s.reserve:
					shown += int(tile.men)
				assert_eq(shown, waiting, "the reserve's men together")
				for tile: Dictionary in _companies(s):
					for line: Dictionary in tile.hover:
						assert_false(str(line.text).begins_with("Attack "), "P: no attack in a witness's hover")
			if day > 0:
				for rows: Dictionary in (v.dawn as Dictionary).values():
					assert_eq(rows.back_row, [])
			for blow: Dictionary in v.strikes:
				assert_eq([blow.from.row, blow.to.row], [&"front", &"front"], "P: only blows between the lines")
			for s: Dictionary in v.signs:
				met[s.kind] = true
				assert_false(BattleSigns.RANK_SIGNS.has(s.kind), "P: a witness told a rank")
				assert_false(str(s.explanation).contains("from the back"), str(s.explanation))
	assert_true(met.has(&"flank") and met.has(&"fit_horse"), "a witness still reads what the lines show")


func test_a_hidden_viewer_and_a_battle_no_longer_kept() -> void:
	var r := _keep(_battle_input(["pikemen"], ["pikemen"]), 1, SAV, MLO)
	assert_eq(_view(r), {}, "P: an unseen battle is nothing")
	assert_eq(BattleWindowView.of(_g, &"", 9999), {})
	_g.battle_records.erase(r)
	_g.chronicle.entries.append({"kind": "battle_ended", "turn": _g.turn, "tag": "SAV", "attacker": "SAV",
		"defender": "MLO", "winner": "SAV", "how": "broke", "cause": "centre", "days": 2, "record": r.id,
		"name": "Battle of Test, 1480", "year": 1480, "hex": _hex, "killed": {}, "wounded": {},
		"witnesses": PackedStringArray(["SAV"])})
	_g.view_cache.clear()
	var gone := BattleWindowView.of(_g, SAV, r.id)
	assert_false(bool(gone.kept))
	assert_eq(str(gone.note), BattleView.GONE_NOTE)


## The back companies are exposed while the centre lane in front is empty (the rule's back line); a centre that holds a company
## exposes nobody, and an empty back lane is tagged on nobody.
func test_the_back_companies_are_exposed_while_the_centre_is_empty() -> void:
	var empty := {"state": &"empty"}
	var rows := {"front_row": [{"state": &"company"}, empty, {"state": &"company"}],
		"back_row": [{"state": &"company", "name": "a"}, {"state": &"company", "name": "b"}, empty]}
	BattleWindowView.mark_exposed(rows)
	var back := rows["back_row"] as Array
	assert_true(bool((back[0] as Dictionary).get("exposed", false)), "P: no tag behind an empty centre")
	assert_true(bool((back[1] as Dictionary).get("exposed", false)), "P: no tag on the second company")
	assert_false((back[2] as Dictionary).has("exposed"), "P: a tag on nobody")
	var held := {"front_row": [{"state": &"empty"}, {"state": &"company"}, {"state": &"empty"}],
		"back_row": [{"state": &"company", "name": "a"}, {"state": &"empty"}, {"state": &"empty"}]}
	BattleWindowView.mark_exposed(held)
	assert_false((held["back_row"][0] as Dictionary).has("exposed"), "P: a tag while the centre holds a company")


## On real fights the Exposed tag comes and goes with the centre: in some round a side's back companies are exposed, and in
## every round a back company is exposed exactly when its side's centre lane in front is empty. Dawns are checked too.
func test_the_exposed_tag_follows_the_empty_centre_in_real_fights() -> void:
	var exposed := 0
	var held := 0
	for luck: int in range(1, 9):
		var input := _battle_input(_repeat("pikemen", 12), _repeat("pikemen", 12))
		input["width"] = 3
		var r := _keep(input, luck)
		for idx: int in r.frames.size():
			var v := _view(r, BattleView.int_of(r.frames[idx]["day"]))
			var sides: Array = [v.sides.attacker, v.sides.defender]
			var dawns: Dictionary = v.dawn
			for dawn: Variant in dawns.values():
				sides.append(dawn)
			for rows: Variant in sides:
				var front: Array = (rows as Dictionary).front_row
				var behind: Array = (rows as Dictionary).back_row
				var centre_front: Dictionary = front[int(front.size() / 2.0)]
				var centre_holds: bool = centre_front.state == &"company"
				for tile: Variant in behind:
					var company: Dictionary = tile
					if company.state != &"company":
						continue
					assert_eq(bool(company.get("exposed", false)), not centre_holds, "P: luck %d round %d" % [luck, idx])
					if centre_holds:
						held += 1
					else:
						exposed += 1
	assert_true(exposed > 0, "P: no real round shows the Exposed tag")
	assert_true(held > 0, "P: every real round holds its centre")


func _repeat(kind: String, count: int) -> Array:
	var out: Array = []
	for i: int in count:
		out.append(kind)
	return out


## The log is the newest rounds, at most three lines a round, and its first line tells the round's losses.
func test_the_short_log_is_the_newest_rounds_in_three_lines_or_fewer() -> void:
	var r := _keep(_random_input(3), 3, SAV, MLO)
	var v := _view(r, r.frames.size(), SAV)
	var log := v["short_log"] as Array
	assert_eq(log.size(), mini(BattleWindowView.SHORT_LOG_ROUNDS, r.frames.size()))
	for i: int in log.size():
		var entry := log[i] as Dictionary
		assert_eq(int(entry["day"]), r.frames.size() - i, "P: the newest first")
		var lines := entry["lines"] as Array
		# With plans, the round opens with its reveal line (step 4), then at most three lines of the round.
		assert_true(lines.size() >= 1 and lines.size() <= 4, "P: %d lines in a round" % lines.size())
		var at := 0 if str((lines[0] as Dictionary)["text"]).begins_with("Round %d:" % int(entry["day"])) else 1
		assert_true(str((lines[at] as Dictionary)["text"]).begins_with("Round %d:" % int(entry["day"])))
	assert_eq((_view(r, 0, SAV) as Dictionary).get("short_log", [1]), [], "the line-up has no log")


## The log names the sides the way the header does: the names the viewer is told (a side it does not know is "a country"), and
## no real name of a side the viewer is not told is in any of its lines.
func test_the_short_log_names_the_sides_as_the_viewer_is_told() -> void:
	for seed_value: int in range(1, 9):
		var r := _keep(_random_input(seed_value), seed_value, SAV, MLO, PackedStringArray([String(ArmyFixture.TAG)]))
		for viewer: StringName in [ArmyFixture.TAG, SAV, MLO]:
			var v := _view(r, -1, viewer)
			if v.is_empty() or not bool(v.get("kept", false)):
				continue
			var texts := PackedStringArray()
			for entry: Dictionary in v["short_log"] as Array:
				for line: Dictionary in entry["lines"] as Array:
					texts.append(str(line["text"]))
			var said := " ".join(texts)
			for role: String in ["attacker", "defender"]:
				var tag := SAV if role == "attacker" else MLO
				var shown := str((v["sides"] as Dictionary)[role]["name"])
				if shown == BattleView.UNKNOWN_NAME:
					assert_false(said.contains(Countries.def_of(_g, tag).name), "P: the log names %s to %s" % [tag, viewer])
				elif not said.is_empty():
					assert_true(said.contains(shown), "the log names the side as the header does: %s" % shown)


func test_a_record_that_no_longer_replays_shows_its_frames_only() -> void:
	var r := _keep(_battle_input(["pikemen", "knights"], ["pikemen", "pikemen"]))
	r.luck_before += 1
	var v := _view(r, 0)
	assert_false(v.replayed or v.line_up or v.has_line_up)
	assert_eq(int(v.day), 1, "with no line-up, day 0 is round 1")
	assert_eq(_list(v.log).size(), 1)
	assert_eq(v.signs, [] as Array[Dictionary], "P: no sign from a fight that is not this one")
	assert_eq([v.strikes, v.dawn], [[], {}])
	assert_eq(int(v.sides.attacker.men), int(r.frames[0].men[101]) + int(r.frames[0].men[102]))
	assert_gt(int(v.sides.attacker.round.lost), 0)
	var odd := _keep(_battle_input(["pikemen"], ["pikemen"]))
	(odd.input["fighters"] as Array).append("junk")
	assert_false(_view(odd).replayed, "a damaged input is not fought")


func test_a_record_that_no_longer_replays_has_no_pulling_out_sign() -> void:
	var input := _battle_input(["pikemen", "pikemen", "pikemen"], ["pikemen", "pikemen", "pikemen", "pikemen"])
	input["stance"]["def"] = "withdraw"
	input["can_retreat"]["def"] = true
	var r := _keep(input)
	assert_eq(_kinds_of(_view(r).signs).count(BattleSigns.PULLING_OUT), 1, "the case: a side pulls out")
	r.luck_before += 1
	_g.view_cache.clear()
	var v := _view(r)
	assert_false(v.replayed)
	assert_eq(v.signs, [] as Array[Dictionary], "P: a price from today's war numbers on an old battle")
	assert_true(v.sides.defender.pulled_out, "the record's own frame still says who left")


func test_after_a_surrender_the_header_and_the_card_agree() -> void:
	var input := _battle_input(["pikemen", "pikemen", "pikemen"], ["pikemen", "knights", "bombards", "pikemen"])
	input["stance"]["def"] = "withdraw"
	input["can_retreat"]["def"] = true
	var r := _keep(input, 1480, SAV, MLO, PackedStringArray([String(ArmyFixture.TAG)]))
	var rounds := r.frames.size()
	assert_gt(rounds, 1, "the case needs a round before the last")
	var earlier := _view(r, rounds - 1, SAV)
	var unbooked := _view(r, rounds, SAV)
	# As BattleEnd books a surrender: every company the loser has left is taken, its men booked as killed.
	var taken := PackedInt32Array()
	var held := 0
	for key: int in [201, 202, 203, 204]:
		if int(r.frames[rounds - 1].men[key]) > 0:
			taken.append(key)
			held += int(r.frames[rounds - 1].men[key])
	var killed: PackedInt32Array = r.end["killed"]
	killed[1] += held
	r.end["killed"] = killed
	r.end["surrendered"] = taken
	r.end["how"] = "surrendered"
	r.end["winner"] = 0
	r.end["retreat"] = {}
	_g.view_cache.clear()
	assert_gt(held, 0)
	for viewer: StringName in [SAV, MLO, ArmyFixture.TAG]:
		var v := _view(r, rounds, viewer)
		assert_eq(int(v.card.captured[1]), held)
		for side: int in 2:
			var s: Dictionary = v.sides[BattleWindowView.ROLES[side]]
			assert_eq(int(s.men), int(v.card.left[side]), "P: %s: the header's men are not the card's" % viewer)
			assert_eq(int(s.total.lost), int(v.card.lost[side]), "P: %s: the header's losses are not the card's" % viewer)
			assert_eq(int(s.total.killed) + int(s.total.wounded) + int(s.total.captured), int(s.total.lost))
			assert_eq(int(s.total.captured), int(v.card.captured[side]))
			assert_eq(int(s.total.killed), int(r.end.killed[side]) - int(v.card.captured[side]),
				"P: the captured told as killed")
			if v.detail:
				var men := 0
				var count := 0
				for family: Dictionary in s.families:
					men += int(family.men)
					count += int(family.companies)
				assert_eq([men, count], [int(s.men), int(s.companies)], "the arms add up to the header")
	var after := _view(r, rounds, SAV)
	assert_eq(int(after.sides.defender.round.lost), int(unbooked.sides.defender.round.lost) + held,
		"the captured are of the last round")
	assert_eq(int(after.sides.defender.companies), 0, "no company left holding men")
	assert_eq(after.sides.attacker, unbooked.sides.attacker, "the winner's header is as it was")
	assert_eq(_view(r, rounds - 1, SAV).sides, earlier.sides, "P: the captured counted before the last round")


func test_companies_are_those_holding_men_the_garrison_too() -> void:
	var lone := _keep(CombatFixture.assault_input(_g.defs.war,
		_fighters(["pikemen", "pikemen", "pikemen"], []), 400, 1), 3)
	assert_eq(int(_view(lone, 0).sides.defender.companies), 1, "P: the garrison is not counted")
	var destroyed := 0
	for seed_value: int in range(1, 81):
		var r := _keep(_random_input(seed_value), seed_value)
		for day: int in range(1, r.frames.size() + 1):
			var v := _view(r, day)
			for side: int in 2:
				var holding := 0
				var men: Dictionary = r.frames[day - 1].men
				for key: int in men:
					# The fixture's keys: the attacker's from 101, the defender's from 201, the garrison -1.
					if (1 if key < 0 or key >= 200 else 0) != side:
						continue
					if int(men[key]) > 0:
						holding += 1
					else:
						destroyed += 1
				var s: Dictionary = v.sides[BattleWindowView.ROLES[side]]
				var of_families := 0
				for family: Dictionary in s.families:
					of_families += int(family.companies)
				assert_eq([int(s.companies), of_families], [holding, holding],
					"P: seed %d day %d side %d: companies holding men" % [seed_value, day, side])
	assert_gt(destroyed, 0, "the random battles destroyed a company")


func test_a_saved_record_replays() -> void:
	var made := _keep(_random_input(12), 12)
	var back := BattleRecord.from_dict(JSON.parse_string(JSON.stringify(made.to_dict())) as Dictionary)
	_g.battle_records.erase(made)
	_g.battle_records.append(back)
	_g.view_cache.clear()
	assert_true(_view(back).replayed)


func test_a_hostile_record_gives_a_model_or_nothing() -> void:
	var odd := _keep(_battle_input(["pikemen", "pikemen"], ["pikemen", "knights"]))
	var fighters: Array = odd.input["fighters"]
	(fighters[0] as Dictionary)["kind"] = {"not": "a number"}
	fighters[1] = "junk"
	fighters.append(7)
	var huge := _keep(_battle_input(["pikemen"], ["pikemen"]))
	for f: Variant in huge.input["fighters"]:
		(f as Dictionary)["men"] = 9223372036854775807
	huge.frames[0]["rolls"] = PackedInt32Array([2147483647, -2147483648])
	var bogus := _keep(_battle_input(["pikemen"], ["pikemen"]))
	bogus.input["fighters"] = "bogus"
	for r: BattleRecord in [odd, huge, bogus]:
		for day: int in [-1, 0, 1]:
			var v := _view(r, day)
			assert_false(v.is_empty())
			assert_false(v.replayed)
	var missing := _keep(_battle_input(["pikemen"], ["pikemen"]))
	missing.frames[0].erase("men")
	assert_eq(_view(missing), {}, "a frame without its fields gives nothing")


## A front of seven lanes, as a later build's record will hold it: the model follows the record's width.
func test_a_front_of_seven_lanes() -> void:
	var kinds := ["pikemen", "pikemen", "pikemen", "pikemen", "pikemen", "pikemen", "pikemen", "bombards",
		"crossbowmen", "knights"]
	var input := _battle_input(kinds, kinds)
	input["width"] = 7
	var r := _keep(input)
	var men := {}
	var morale := {}
	for f: Dictionary in input.fighters:
		men[int(f.key)] = int(f.men)
		morale[int(f.key)] = 800
	var lanes := [PackedInt32Array([101, 102, 103, 104, 105, 106, -2]), PackedInt32Array([201, 202, 203, 204, 205, 206, 207])]
	r.frames.assign([{"day": 1, "rolls": PackedInt32Array([4, 2]), "lanes": lanes, "men": men, "morale": morale,
		"routed": PackedInt32Array(), "shaken": PackedInt32Array(), "killed": PackedInt32Array([0, 0]),
		"wounded": PackedInt32Array([0, 0]), "front": PackedInt32Array([800, 800]), "broke": -1, "cause": "",
		"withdrew": 0}])
	r.end["days"] = 1
	var v := _view(r)
	assert_eq([v.width, v.centre, v.replayed], [7, 3, false])
	var s: Dictionary = v.sides.attacker
	assert_eq(_list(s.front_row).size(), 7)
	assert_eq(_list(s.back_row).size(), 7)
	assert_eq(s.front_row[6].state, &"empty")
	assert_eq(_list(s.back_row).map(func(t: Dictionary) -> int: return int(t.get("key", 0))), [0, 110, 109, 108, 107, 0, 0] as Array)
	var old := BattleView.of(_g, ArmyFixture.TAG, r.id)
	assert_eq(int(old.ground.lanes_open), 7)
	assert_eq(_list(old.side[String(SAV)].lanes).size(), 7)
	assert_eq(BattleTiles.centre_out(7), PackedInt32Array([3, 2, 4, 1, 5, 0, 6]))
	assert_eq(BattleTiles.centre_out(3), PackedInt32Array([1, 0, 2]), "three lanes fill the centre, left, right")


## The triangle's words follow the war's numbers: pikes count against horse.
func test_the_families_cover_every_branch() -> void:
	for branch: StringName in WarDef.BRANCHES:
		assert_eq(str(BattleTiles.family_of(String(branch)).branch), String(branch))
	assert_gt(_g.defs.war.pikes_vs_horse_permille, 1000, "foot is told as strong against horse")


func test_the_model_changes_nothing() -> void:
	var r := _keep(_random_input(5), 5)
	var before := r.digest()
	var luck: int = _g.luck.world.get_state()
	_view(r, 0)
	_view(r)
	assert_eq(r.digest(), before)
	assert_eq(_g.luck.world.get_state(), luck, "P: no draw on the game's luck")
