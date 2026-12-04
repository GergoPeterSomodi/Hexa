## Capitals (docs/design/recruitment-queue.md 4.4, decisions 26 to 30; task RQ8b): every country has a capital (an outside
## power's is its settlement with the most people); the capital raises companies with or without a barracks; no barracks is
## built on it and none stands at the start; it moves the moment its country no longer holds it, to its free settlement with
## the most people (equal: the first in map order), stays where it is while nothing is free, and stays moved when the old one
## comes back; a country with no settlement has none. Each move is told to its owner alone. Saves keep it and refuse a
## capital the rules would not leave there.
extends GutTest

const MLO := &"MLO"
const SAV := &"SAV"
const GEN := &"GEN"
const VEN := &"VEN"
const FRA := &"FRA"
const MAN := &"MAN"
const MILAN := Vector2i(9, 9)
const PAVIA := Vector2i(10, 9)
const TURIN := Vector2i(5, 9)
const GENEVA := Vector2i(1, 4)
const GENOA := Vector2i(8, 13)
const SAVONA := Vector2i(6, 13)
const MANTUA := Vector2i(14, 10)
const LODI := Vector2i(11, 9)
const PIKE := 0
const INFO := {"build": "0.3.0", "name": "Capitals", "saved_unix": 1700000000, "play_seconds": 5}

var _dirs: Array[String] = []


func after_each() -> void:
	for dir: String in _dirs:
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()


# ----- helpers ---------------------------------------------------------------------------------------------------------


## The calm 1480 game with `player` chosen, every country with money and goods to spare (the logged doors).
func _game(player: StringName = MLO) -> Game:
	var g := EconomyFixture.game(player, false, true, EconomyFixture.SEED, true, false)
	for c: Country in g.countries:
		g.dev_money(c.tag, 100000)
		for gid: int in g.defs.goods.size():
			g.dev_goods(c.tag, gid, 500)
	g.events.clear()
	return g


func _cap(g: Game, tag: StringName) -> Vector2i:
	return Countries.by_tag(g, tag).capital


func _war(g: Game, tag: StringName, target: StringName) -> void:
	assert_true(bool(g.act("declare_war", {"target": target, "tag": tag})["ok"]), "%s declares war on %s" % [tag, target])


func _events(g: Game, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in g.events:
		if str(e.get("kind", "")) == kind:
			out.append(e)
	return out


func _kinds(g: Game) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in g.events:
		out.append(str(e.get("kind", "")))
	return out


## The settlement of `tag` with the most people that nobody occupies, the first in map order among equals (the rule, written
## out again for the tests).
func _largest_free(g: Game, tag: StringName) -> Vector2i:
	var best := Country.NO_HEX
	var most := -1
	for i: int in Territory.districts(g, Countries.by_tag(g, tag).id):
		if int(g.state.main_use[i]) == ImproveRules.SETTLEMENT and int(g.state.occupier[i]) == 0 and int(g.state.people[i]) > most:
			most = int(g.state.people[i])
			best = g.map.hex_of(i)
	return best


func _settlements(g: Game, tag: StringName) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in Territory.districts(g, Countries.by_tag(g, tag).id):
		if int(g.state.main_use[i]) == ImproveRules.SETTLEMENT:
			out.append(g.map.hex_of(i))
	return out


func _dir() -> String:
	var dir := "user://test_capitals_%d_%d" % [Time.get_ticks_usec(), _dirs.size()]
	_dirs.append(dir)
	return dir


## The save loads, is byte-equal written again, has the same digest, and plays one season on as the live game does.
func _saves_and_plays_on(g: Game, label: String) -> void:
	var first := _dir()
	assert_eq(SaveFile.write(g, "3", INFO, {}, first), "")
	var read := SaveFile.read("3", first)
	var r := Snapshot.restore(read["body"] as Dictionary, g.map, g.defs)
	assert_eq(r["problem"], "", "%s: the save loads" % label)
	var back := r["game"] as Game
	if back == null:
		return
	var second := _dir()
	assert_eq(SaveFile.write(back, "3", INFO, {}, second), "")
	assert_true(FileAccess.get_file_as_bytes(SaveFile.path_of("3", first))
		== FileAccess.get_file_as_bytes(SaveFile.path_of("3", second)), "%s: byte-equal" % label)
	assert_eq(back.digest(), g.digest(), "%s: the same digest" % label)
	Season.run(g)
	Season.run(back)
	assert_eq(back.digest(), g.digest(), "%s: the loaded game plays on as the live one" % label)


## The body of `g` with `change` applied loads (true) or is refused (false).
func _loads_with(g: Game, change: Callable) -> bool:
	var body := Snapshot.of(g)
	change.call(body)
	return Snapshot.restore(body, g.map, g.defs)["problem"] == ""


# ----- the start -------------------------------------------------------------------------------------------------------


func test_every_country_has_a_capital_and_the_outside_powers_their_largest_settlement() -> void:
	var g := _game()
	var caps := {}
	for c: Country in g.countries:
		caps[c.tag] = c.capital
	assert_eq(caps, {&"FRA": Vector2i(1, 0), &"AUS": Vector2i(15, 3), &"SWI": Vector2i(5, 0), &"SAV": TURIN, &"MLO": MILAN,
		&"VEN": Vector2i(18, 7), &"GEN": GENOA, &"TUS": Vector2i(15, 15), &"PAP": Vector2i(16, 12), &"MAN": MANTUA,
		&"FER": Vector2i(16, 10), &"SIE": Vector2i(16, 16), &"LUC": Vector2i(12, 15)},
		"France's three villages hold 3,000 each: the first in map order; Austria's two towns, Bolzano first; Bologna")
	var playable := g.countries.filter(func(c: Country) -> bool: return Countries.playable(g, c.tag))
	assert_eq(playable.size(), g.countries.size(), "every country can be chosen")
	assert_eq(g.state.barracks.count(0), g.state.barracks.size(), "no barracks at the start (decision 30)")
	assert_true(Capitals.load_ok(g))


func test_an_outside_power_can_be_chosen_and_plays_from_its_capital() -> void:
	var g := EconomyFixture.game()
	assert_true(bool(g.act("choose_country", {"tag": FRA})["ok"]), "France is playable now")
	var card := CountryCard.of(g, FRA)
	assert_eq([card["capital"]["hex"], card["capital"]["off_map"], card["playable"], card["play_reason"]],
		[Vector2i(1, 0), false, true, ""])
	assert_eq(card["relation"], &"you")


func test_every_country_can_raise_at_its_capital_at_the_start() -> void:
	var g := _game()
	var refused := {}
	for c: Country in g.countries:
		var v := g.check("raise", {"hex": c.capital, "kind": PIKE, "count": 1, "tag": c.tag})
		if not bool(v["ok"]):
			refused[c.tag] = v["reason"]
	assert_eq(refused, {}, "no country is shut out at the start")


# ----- raising and barracks ---------------------------------------------------------------------------------------------


func test_the_capital_raises_without_a_barracks_and_other_settlements_do_not() -> void:
	var g := _game()
	assert_false(Recruiting.has_barracks(g, MILAN))
	assert_eq(Recruiting.queue_size(g, MLO, MILAN), g.defs.recruit_queue_size)
	assert_eq(Recruiting.queue_size(g, MLO, PAVIA), 0)
	var v := g.act("raise", {"hex": MILAN, "kind": PIKE, "count": g.defs.recruit_queue_size, "tag": MLO})
	assert_true(bool(v["ok"]), str(v))
	assert_eq(str(g.check("raise", {"hex": MILAN, "kind": PIKE, "count": 1, "tag": MLO})["reason"]),
		"Milan (9, 9) has its queue full: 5 of 5 companies", "five places, as a barracks")
	assert_eq(str(g.check("raise", {"hex": PAVIA, "kind": PIKE, "count": 1, "tag": MLO})["reason"]),
		"no barracks at Pavia (10, 9): companies are raised at your capital or where a barracks stands")
	g.dev_barracks(PAVIA)
	assert_true(bool(g.check("raise", {"hex": PAVIA, "kind": PIKE, "count": 1, "tag": MLO})["ok"]), "a barracks raises")


func test_no_barracks_is_built_on_the_capital_and_none_in_a_village() -> void:
	var g := _game()
	assert_eq(str(g.check("build_barracks", {"hex": MILAN, "tag": MLO})["reason"]),
		"Milan (9, 9) is your capital: companies are raised there without a barracks")
	assert_eq(str(g.check("build_barracks", {"hex": LODI, "tag": MLO})["reason"]), "a barracks is built in a town or larger")
	assert_true(bool(g.check("build_barracks", {"hex": PAVIA, "tag": MLO})["ok"]))
	# Another country hears only that the land is not its own (the owner row comes first).
	assert_false(str(g.check("build_barracks", {"hex": MILAN, "tag": SAV})["reason"]).contains("capital"))


func test_no_village_exception_for_a_country_with_no_town() -> void:
	var g := _game(FRA)
	for hex: Vector2i in _settlements(g, FRA):
		if hex != _cap(g, FRA):
			assert_eq(str(g.check("build_barracks", {"hex": hex, "tag": FRA})["reason"]), "a barracks is built in a town or larger")
			return
	fail_test("France has a village that is not its capital")


# ----- when it moves -----------------------------------------------------------------------------------------------------


func test_a_captured_capital_moves_to_the_largest_free_settlement_after_the_queue_is_lost() -> void:
	var g := _game(SAV)
	assert_true(bool(g.act("raise", {"hex": MILAN, "kind": PIKE, "count": 2, "tag": MLO})["ok"]))
	_war(g, SAV, MLO)
	g.events.clear()
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	assert_eq(_cap(g, MLO), PAVIA, "Pavia, 30,000, is Milan's largest free settlement")
	assert_eq(_cap(g, MLO), _largest_free(g, MLO))
	var order := _kinds(g).filter(func(k: String) -> bool: return ["district_captured", "muster_lost", "capital_moved"].has(k))
	assert_eq(order, ["district_captured", "muster_lost", "capital_moved"], "the queue is lost before the capital moves")
	var e := _events(g, "capital_moved")[0]
	assert_eq([e["tag"], e["hex"], e["from"], e["by"], Array(e["witnesses"])], [MLO, PAVIA, MILAN, SAV, ["MLO"]])
	assert_true(Recruiting.raises_here(g, PAVIA), "the new capital raises")
	assert_false(Recruiting.raises_here(g, MILAN), "the old one is an ordinary town")
	assert_true(Capitals.load_ok(g))


func test_equal_settlements_go_to_the_first_in_map_order() -> void:
	var g := _game(SAV)
	assert_true(g.dev_people(PAVIA, 10000))
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"walk", {})
	assert_eq(_cap(g, MLO), Vector2i(8, 4), "Lugano: the first of the 10,000 towns in map order")


func test_a_larger_town_elsewhere_moves_nothing() -> void:
	var g := _game()
	assert_true(g.dev_people(PAVIA, People.PEOPLE_MAX))
	Capitals.follow(g)
	assert_eq(_cap(g, MLO), MILAN)


func test_a_retaken_old_capital_does_not_call_the_capital_back() -> void:
	var g := _game(SAV)
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	Occupation.capture(g, MILAN, MLO, &"retaken", {})
	assert_eq(_cap(g, MLO), PAVIA, "it stays moved")
	assert_false(Recruiting.raises_here(g, MILAN))
	assert_eq(str(g.check("build_barracks", {"hex": MILAN, "tag": MLO})["reason"]).contains("capital"), false,
		"a barracks may be built on the old capital")


func test_several_captures_in_one_season_and_the_new_capital_taken_at_once() -> void:
	var g := _game(SAV)
	_war(g, SAV, MLO)
	g.events.clear()
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	Occupation.capture(g, PAVIA, SAV, &"storm", {})
	Occupation.capture(g, Vector2i(8, 4), SAV, &"walk", {})
	assert_eq(_cap(g, MLO), Vector2i(9, 4), "Milan, then Pavia, then Lugano: Bellinzona")
	assert_eq(_events(g, "capital_moved").map(func(e: Dictionary) -> Vector2i: return e["hex"]),
		[PAVIA, Vector2i(8, 4), Vector2i(9, 4)])
	assert_true(Capitals.load_ok(g))


func test_nowhere_to_go_it_stays_and_moves_when_one_is_free_again() -> void:
	var g := _game(SAV)
	_war(g, SAV, GEN)
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	assert_eq(_cap(g, GEN), SAVONA)
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	assert_eq(_cap(g, GEN), SAVONA, "every settlement occupied: it stays where it is")
	assert_true(Capitals.load_ok(g))
	g.events.clear()
	Occupation.capture(g, GENOA, GEN, &"retaken", {})
	assert_eq(_cap(g, GEN), GENOA, "moves as soon as one is free again")
	assert_eq(_events(g, "capital_moved").size(), 1)


func test_a_country_with_a_single_settlement_keeps_it_while_occupied() -> void:
	var g := _game(MLO)
	_war(g, MLO, MAN)
	Occupation.capture(g, MANTUA, MLO, &"walk", {})
	assert_eq(_cap(g, MAN), MANTUA)
	assert_eq(str(g.check("raise", {"hex": MANTUA, "kind": PIKE, "count": 1, "tag": MAN})["reason"]).begins_with("held by"), true,
		"it cannot raise while it is held")
	Occupation.capture(g, MANTUA, MAN, &"retaken", {})
	assert_true(bool(g.check("raise", {"hex": MANTUA, "kind": PIKE, "count": 1, "tag": MAN})["ok"]), "free again: it raises")


func test_a_transfer_moves_the_capital_and_one_of_everything_leaves_none_until_it_holds_one() -> void:
	var g := _game(SAV)
	g.events.clear()
	assert_eq(g.dev_transfer([MILAN] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	assert_eq(_cap(g, MLO), PAVIA, "the owner changed: it moves at once")
	assert_eq(_events(g, "capital_moved")[0]["by"], SAV)
	g.dev_transfer(_settlements(g, MAN), Countries.by_tag(g, SAV).id)
	assert_eq(_cap(g, MAN), Country.NO_HEX, "no settlement, no capital")
	assert_false(Countries.playable(g, MAN))
	assert_true(Capitals.load_ok(g))
	g.dev_transfer([LODI] as Array[Vector2i], Countries.by_tag(g, MAN).id)
	assert_eq(_cap(g, MAN), LODI, "holds one again: its capital")
	_replays(g, "transfers")
	_saves_and_plays_on(g, "transfers")


func test_the_capital_of_a_country_whose_every_settlement_is_occupied_that_changes_owner_goes_to_its_largest() -> void:
	var g := _game(SAV)
	_war(g, SAV, GEN)
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	g.dev_transfer([SAVONA] as Array[Vector2i], Countries.by_tag(g, VEN).id)
	assert_eq(_cap(g, GEN), GENOA, "Savona went to Venice; Genoa, occupied, is all it owns")
	assert_true(Capitals.load_ok(g))


# ----- told and fogged ---------------------------------------------------------------------------------------------------


func test_only_the_owner_is_told_in_the_log() -> void:
	var g := _game(SAV)
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	var entry: Dictionary = g.chronicle.entries.filter(func(c: Dictionary) -> bool: return str(c["kind"]) == "capital_moved")[0]
	var own := LogLines.line_of(g, entry, MLO)
	assert_eq([own["text"], own["hex"], own["notify"], own["keyword"]],
		["Your capital moved to Pavia (10, 9): Milan (9, 9) is held by the Duchy of Savoy.", PAVIA, true, "Capital"])
	assert_true((own["filters"] as Array).has(&"war"))
	assert_eq(LogLines.line_of(g, entry, SAV), {}, "the taker is not told where it went")
	assert_eq(LogLines.filters_of(g, entry, VEN), [] as Array[StringName])


## Two games that differ only in where Milan's capital moved, on land France has not discovered, read the same to France.
func test_twin_games_with_the_capital_moved_to_undiscovered_land_look_alike_to_another_country() -> void:
	var twins: Array[Game] = []
	for to: Vector2i in [Vector2i(12, 9), Vector2i(13, 11)]:
		var g := _game(FRA)
		FogFixture.thin(g, FRA, 0)  # France knows its own land alone
		assert_false(Knowledge.discovered(g, FRA, to), "precondition: France has not discovered %s" % to)
		assert_false(Knowledge.discovered(g, FRA, MILAN), "precondition: nor Milan")
		_war(g, MLO, SAV)
		for hex: Vector2i in _settlements(g, MLO):
			if hex != to and int(g.state.people[g.map.index_of(hex)]) >= int(g.state.people[g.map.index_of(to)]):
				Occupation.capture(g, hex, SAV, &"walk", {})
		assert_eq(_cap(g, MLO), to, "precondition: the capital went to %s" % to)
		twins.append(g)
	var seen: Array = []
	for g: Game in twins:
		var lines: Array = []
		for entry: Dictionary in g.chronicle.entries:
			var line := LogLines.line_of(g, entry, FRA)
			if not line.is_empty():  # the twins hold different numbers of entries France is not told of
				lines.append(line)
		var checks: Array = []
		for hex: Vector2i in [Vector2i(12, 9), Vector2i(13, 11), MILAN]:
			checks.append([g.check("build_barracks", {"hex": hex, "tag": FRA}), g.check("raise", {"hex": hex, "kind": PIKE,
				"count": 1, "tag": FRA}), HexCard.of(g, hex)])
		var card := CountryCard.of(g, MLO)
		seen.append([card["capital"], card["focus"], CapitalView.known(g, FRA, MLO), AiKnow.known_capital(g, FRA, MLO), lines,
			checks, ParchmentView.towns(g, FRA), Reminders.unfinished(g, FRA)])
	var a: Array = seen[0]
	var b: Array = seen[1]
	assert_eq([a[0], a[1], a[2], a[3]], [b[0], b[1], b[2], b[3]], "the card, its focus and the known capital")
	assert_eq(var_to_str(a[4]), var_to_str(b[4]), "the log (compared as text: the lines are dictionaries)")
	assert_eq(var_to_str(a[5]), var_to_str(b[5]), "the checks and the hex cards")
	assert_eq(var_to_str(a[6]), var_to_str(b[6]), "the parchment's towns")
	assert_eq(var_to_str(a[7]), var_to_str(b[7]), "the reminders")
	assert_eq((seen[0] as Array)[2], MILAN, "France still takes Milan for the capital: it has seen nothing else")


func test_a_capital_on_discovered_land_is_known_and_tagged() -> void:
	var g := _game(SAV)
	assert_true(Knowledge.discovered(g, SAV, TURIN))
	assert_true(str(HexCard.of(g, TURIN)["subtitle"]).contains("capital"))
	_war(g, MLO, SAV)
	Occupation.capture(g, TURIN, MLO, &"walk", {})
	assert_false(str(HexCard.of(g, TURIN)["subtitle"]).contains("capital"), "the old capital is an ordinary town")
	assert_true(str(HexCard.of(g, GENEVA)["subtitle"]).contains("capital"), "Geneva, 30,000, is Savoy's capital now")
	assert_eq(Reminders.capital_link(g, SAV)["action_label"], "Show Geneva", "the link names the town it is in now")


# ----- saves and replay --------------------------------------------------------------------------------------------------


func _replays(g: Game, label: String) -> void:
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_not_null(again, label)
	if again != null:
		assert_eq(again.digest(), g.digest(), "%s: the replay gives the same game" % label)


func test_a_moved_capital_saves_loads_and_plays_on() -> void:
	var g := _game(SAV)
	_war(g, SAV, GEN)
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	_saves_and_plays_on(g, "moved")


func test_a_capital_the_rules_would_not_leave_there_is_refused_on_load() -> void:
	var g := _game(SAV)
	_war(g, SAV, GEN)
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	assert_true(_loads_with(g, func(_b: Dictionary) -> void: pass), "precondition: the body loads")
	var gen_index := Countries.by_tag(g, GEN).id - 1
	var put := func(hex: Vector2i) -> Callable:
		return func(b: Dictionary) -> void: ((b["countries"] as Array)[gen_index] as Dictionary)["capital"] = [hex.x, hex.y]
	var wild := Country.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, GEN).id):
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT:
			wild = g.map.hex_of(i)
	var verdicts := {}
	for case: Array in [["occupied while Savona is free", GENOA], ["no settlement", wild],
			["another country's", TURIN], ["none while it holds Savona", Country.NO_HEX]]:
		verdicts[case[0]] = _loads_with(g, put.call(case[1]))
	assert_eq(verdicts, {"occupied while Savona is free": false, "no settlement": false, "another country's": false,
		"none while it holds Savona": false})


# ----- the review's cases (RQ8b review) ------------------------------------------------------------------------------


## France has discovered Milan, the scenario's capital, and nothing else of Milan's: once the capital moves to Pavia, France
## sees no pennant at Milan and knows none (it does not keep taking Milan for it, nor learn Pavia).
func test_a_viewer_that_discovered_the_old_capital_knows_none_after_the_move() -> void:
	var g := _game(FRA)
	FogFixture.thin(g, FRA, 0)
	Sight.see_path(g, FRA, [MILAN] as Array[Vector2i], 0)
	assert_true(Knowledge.discovered(g, FRA, MILAN) and not Knowledge.discovered(g, FRA, PAVIA), "precondition")
	assert_eq(CapitalView.known(g, FRA, MLO), MILAN, "unmoved: Milan")
	_war(g, MLO, SAV)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	assert_eq(_cap(g, MLO), PAVIA)
	assert_eq(CapitalView.known(g, FRA, MLO), Country.NO_HEX)
	var card: Dictionary = CountryCard.of(g, MLO)["capital"]
	assert_eq([card["hex"], card["text"]], [Country.NO_HEX, "not known"])


## The links of another country's tax and rule lines lead to its capital as the viewer knows it (Milan, the scenario's), not
## to where it moved on land the viewer has not discovered (Pavia).
func test_the_tax_and_rule_lines_of_another_country_link_its_known_capital() -> void:
	var g := _game(FRA)
	FogFixture.thin(g, FRA, 0)
	Sight.see_path(g, FRA, [Vector2i(8, 4)] as Array[Vector2i], 0)  # Lugano: France knows Milan, not Milan or Pavia
	assert_false(Knowledge.discovered(g, FRA, MILAN) or Knowledge.discovered(g, FRA, PAVIA), "precondition")
	_war(g, MLO, SAV)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	assert_eq(_cap(g, MLO), PAVIA, "precondition: moved")
	var tax := LogLines.line_of(g, {"kind": "tax_set", "tag": "MLO", "level": 2, "turn": g.turn}, FRA)
	var rule := LogLines.line_of(g, {"kind": "country_chosen", "tag": "MLO", "turn": g.turn}, FRA)
	assert_eq([tax.get("hex"), rule.get("hex")], [MILAN, MILAN], "the links follow what France knows")


func test_a_country_that_gets_a_capital_again_is_told_where() -> void:
	var g := _game(MAN)
	g.dev_transfer(_settlements(g, MAN), Countries.by_tag(g, SAV).id)
	g.dev_transfer([LODI] as Array[Vector2i], Countries.by_tag(g, MAN).id)
	var entries := g.chronicle.entries.filter(func(c: Dictionary) -> bool: return str(c["kind"]) == "capital_moved")
	var texts: Array = entries.map(func(c: Dictionary) -> String: return str(LogLines.line_of(g, c, MAN).get("text", "")))
	assert_eq(texts, ["You hold no settlement: you have no capital.", "Your capital is now %s." % Words.place(g, LODI)])


func test_the_season_report_explains_the_capital_term() -> void:
	var g := _game(MLO)
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	var turn := g.turn
	Season.run(g)
	var text := str(SeasonSummary.of(g, MLO, turn))
	assert_true(text.contains("they hold a town that was your capital (%s)" % Words.signed(-3)), "the war score line names it")
