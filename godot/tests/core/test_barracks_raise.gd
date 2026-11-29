## The raising places (docs/design/recruitment-queue.md decisions 11 and 26, 5.5 row 2, sections 4.3 and 4.4; tasks RQ8 and
## RQ8b): companies are queued only at the owner's current capital or where a barracks stands. The action's refusal and its
## place in the check table, the queue's size, every country at the start (at its capital), an occupied only raising place, a
## village capital, a captured, ceded or newly built barracks, a work that finishes during the computer's turn, the computer's
## choice, the saved entry, and a settlement that is gone.
extends GutTest

const MLO := &"MLO"
const SAV := &"SAV"
const GEN := &"GEN"
const FRA := &"FRA"
const SIE := &"SIE"
## France's village of Fréjus, and a French village where no winter halts a work (France's capital is (1, 0), 4.4).
const FREJUS := Vector2i(1, 17)
const COAST := Vector2i(0, 16)
const PAVIA := Vector2i(10, 9)
const PIKE := 0
const KNIGHT := 2
const BOMBARD := 3
const TOWN := 3
const INFO := {"build": "0.3.0", "name": "Barracks", "saved_unix": 1700000000, "play_seconds": 5}

var _dirs: Array[String] = []


func after_each() -> void:
	for dir: String in _dirs:
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()


# ----- helpers ---------------------------------------------------------------------------------------------------------


## The calm 1480 game with `player` chosen.
func _game(player: StringName = MLO) -> Game:
	var g := EconomyFixture.game(player)
	g.events.clear()
	return g


func _args(hex: Vector2i, tag: StringName, kind: int = PIKE, count: int = 1) -> Dictionary:
	return {"hex": hex, "kind": kind, "count": count, "tag": tag}


## The raise check's words ("" when it passes).
func _why(g: Game, hex: Vector2i, tag: StringName, kind: int = PIKE) -> String:
	return str(g.check("raise", _args(hex, tag, kind))["reason"])


## The check's refusal on a settlement with no barracks, in the design's words (5.5 row 2).
func _none(g: Game, hex: Vector2i) -> String:
	return "no barracks at %s: companies are raised at your capital or where a barracks stands" % Military.hex_text(g, hex)


## The settlements of `tag`, the raising places (`with`: its capital and its barracks, 4.4) or the others.
func _settlements(g: Game, tag: StringName, with: bool) -> Array[Vector2i]:
	return AiKnow.settlements(g, tag).filter(func(h: Vector2i) -> bool: return Recruiting.raises_here(g, h) == with)


## Every settlement of `tag` where it may queue a company of pikemen now.
func _raising(g: Game, tag: StringName) -> Array[Vector2i]:
	return AiKnow.settlements(g, tag).filter(func(h: Vector2i) -> bool: return _why(g, h, tag) == "")


func _occupy(g: Game, hex: Vector2i, by: StringName) -> void:
	var owner := Territory.owner_tag(g, hex)
	if by != owner:
		WarFixture.at_war(g, by, owner)
	Occupation.capture(g, hex, by, &"walk", {})
	g.version += 1


## Seasons until a barracks stands on `hex` (16 at the most).
func _wait_for_barracks(g: Game, hex: Vector2i) -> void:
	for n: int in 16:
		if Recruiting.has_barracks(g, hex):
			return
		Season.run(g)
	assert_true(Recruiting.has_barracks(g, hex), "the work on %s finished" % str(hex))


func _tmp() -> String:
	var dir := "user://tmp_barracks_raise_%d" % _dirs.size()
	DirAccess.make_dir_recursive_absolute(dir)
	_dirs.append(dir)
	return dir


## The problem word of the game written to a file and loaded again ("" when it loads with the same digest).
func _load_problem(g: Game) -> String:
	var dir := _tmp()
	assert_eq(SaveFile.write(g, "3", INFO, {}, dir), "")
	var read := SaveFile.read("3", dir)
	assert_eq(read["problem"], "", "the file reads")
	var restored := Snapshot.restore(read["body"] as Dictionary, g.map, g.defs)
	var back := restored["game"] as Game
	if back != null and back.digest() != g.digest():
		return "another digest"
	return str(restored["problem"])


# ----- the refusal ------------------------------------------------------------------------------------------------------


func test_a_settlement_with_no_barracks_refuses_and_nothing_changes() -> void:
	var g := _game()
	var bare := _settlements(g, MLO, false)
	assert_gt(bare.size(), 0, "precondition")
	var before := [g.digest(), g.action_log.size(), g.next_muster_id]
	var v := g.act("raise", _args(bare[0], MLO))
	assert_eq(v, {"ok": false, "reason": _none(g, bare[0])})
	assert_eq([g.digest(), g.action_log.size(), g.next_muster_id], before)
	assert_eq(Recruiting.queue_size(g, MLO, bare[0]), 0)
	assert_eq(_why(g, COAST, FRA), "no barracks at Brignoles (0, 16): companies are raised at your capital or where a barracks stands")


## Each of the 71 settlements of the start: its owner queues there exactly when it is its capital (no barracks stands at the
## start, decision 30: 13 capitals).
func test_at_the_start_a_country_queues_at_its_capital_and_nowhere_else() -> void:
	var g := _game()
	var wrong: Array[String] = []
	var with := 0
	var without := 0
	for c: Country in g.countries:
		for hex: Vector2i in AiKnow.settlements(g, c.tag):
			var held := hex == c.capital
			with += 1 if held else 0
			without += 0 if held else 1
			var want := "" if held else _none(g, hex)
			var size := g.defs.recruit_queue_size if held else 0
			if _why(g, hex, c.tag) != want or Recruiting.queue_size(g, c.tag, hex) != size:
				wrong.append("%s %s: %s" % [c.tag, str(hex), _why(g, hex, c.tag)])
	assert_eq([with, without], [13, 58])
	assert_eq(wrong, [] as Array[String])


func test_every_country_raises_a_company_at_the_start() -> void:
	var g := _game()
	var can: Array[StringName] = []
	for c: Country in g.countries:
		var at := _raising(g, c.tag)
		if at.size() == 1 and bool(g.act("raise", _args(at[0], c.tag))["ok"]):
			can.append(c.tag)
	assert_eq([g.countries.size(), can.size()], [13, 13], "each country, at its capital")
	var armies := {}
	for c: Country in g.countries:
		armies[c.tag] = _companies(g, c.tag)
	Season.run(g)
	var short := g.countries.filter(func(c: Country) -> bool: return _companies(g, c.tag) != int(armies[c.tag]) + 1)
	assert_eq([g.musters.size(), short.size()], [0, 0], "and each company is ready a season later")


func _companies(g: Game, tag: StringName) -> int:
	var n := 0
	for a: Army in Armies.of_country(g, tag):
		n += a.units.size()
	return n


## The rows before and after the barracks: the owner and the occupier first, no settlement next; the barracks before the
## kind's level, the siege, the men and the money.
func test_the_barracks_row_stands_second_in_the_check() -> void:
	var g := _game()
	var villages := _settlements(g, MLO, false).filter(
		func(h: Vector2i) -> bool: return int(g.state.level[g.map.index_of(h)]) < TOWN)
	assert_gt(villages.size(), 0, "precondition: a village of Milan")
	var village: Vector2i = villages[0]
	assert_eq(_why(g, village, MLO, BOMBARD), _none(g, village), "before the kind's level")
	assert_eq(_why(g, village, MLO, 99), _none(g, village), "and before the kind")
	Countries.by_tag(g, MLO).treasury = -100
	assert_eq(_why(g, village, MLO), _none(g, village), "before the money")
	assert_eq(str(g.check("raise", _args(village, MLO, PIKE, 9))["reason"]), _none(g, village), "before the queue's room")
	assert_ne(_why(g, village, SAV), _none(g, village), "another's land is told as that")
	var siege := Siege.new()
	siege.hex = village
	siege.besieger = SAV
	g.sieges.append(siege)
	assert_eq(_why(g, village, MLO), _none(g, village), "before the siege")
	g.sieges.clear()
	var wild := Army.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT:
			wild = g.map.hex_of(i)
			break
	assert_eq(_why(g, wild, MLO), "companies are raised in towns and villages: no settlement here")
	_occupy(g, village, SAV)
	assert_string_starts_with(_why(g, village, MLO), "held by the ")


# ----- occupied, retaken, ceded, shrunk ---------------------------------------------------------------------------------


func test_a_country_whose_only_raising_place_is_occupied_raises_nowhere_until_it_is_retaken() -> void:
	var g := _game()
	var own := _settlements(g, SIE, true)
	assert_eq(own.size(), 1, "precondition: Siena raises at its capital alone, its only settlement")
	var seat: Vector2i = own[0]
	assert_eq(_raising(g, SIE), own)
	_occupy(g, seat, MLO)
	assert_eq(_raising(g, SIE), [] as Array[Vector2i], "nowhere")
	assert_string_starts_with(_why(g, seat, SIE), "held by the ")
	assert_eq(AiKnow.raising_places(g, SIE), [] as Array[Vector2i])
	assert_ne(_why(g, seat, MLO), "", "nor does the occupier raise there")
	Occupation.capture(g, seat, SIE, &"walk", {})
	g.version += 1
	assert_eq(Countries.by_tag(g, SIE).capital, seat, "nowhere to go: it stayed the capital")
	assert_eq(_raising(g, SIE), own, "retaken: it raises again")


func test_a_ceded_barracks_serves_its_new_owner() -> void:
	var g := _game()
	assert_true(g.dev_barracks(FREJUS))
	g.dev_transfer([FREJUS] as Array[Vector2i], Countries.by_tag(g, SAV).id)
	assert_true(Recruiting.has_barracks(g, FREJUS))
	assert_eq(_raising(g, FRA), [Countries.by_tag(g, FRA).capital] as Array[Vector2i], "France raises at its capital alone")
	assert_true(g.dev_people(FREJUS, 20000))  # the village alone holds the men: its ring is not Savoy's
	assert_true(FREJUS in _raising(g, SAV))
	assert_true(bool(g.act("raise", _args(FREJUS, SAV))["ok"]))
	Season.run(g)
	assert_eq(Armies.at(g, FREJUS).filter(func(a: Army) -> bool: return a.tag == SAV).size(), 1, "Savoy's company stands there")
	assert_eq(_load_problem(g), "")


func test_a_village_capital_trains_no_bombards() -> void:
	var g := _game()
	var words: Array[String] = []
	for tag: StringName in [&"SWI", SIE, &"LUC", FRA]:
		var at := _settlements(g, tag, true)
		if at.size() == 1 and int(g.state.level[g.map.index_of(at[0])]) < TOWN:
			words.append("%s|%s|%s" % [tag, _why(g, at[0], tag), _why(g, at[0], tag, BOMBARD)])
	var want := "Bombards are raised in a town or larger"
	assert_eq(words, ["SWI||" + want, "SIE||" + want, "LUC||" + want, "FRA||" + want] as Array[String])


func test_a_town_that_shrank_keeps_raising_the_kinds_of_its_level() -> void:
	var g := _game(GEN)
	var seat: Vector2i = _settlements(g, GEN, true)[0]
	g.state.level[g.map.index_of(seat)] = 1
	g.version += 1
	assert_eq(_why(g, seat, GEN), "")
	assert_eq(_why(g, seat, GEN, KNIGHT), "Knights are raised in a village or larger")


# ----- a new barracks ---------------------------------------------------------------------------------------------------


## Milan loses its capital: Pavia, the new one, raises at once; a barracks built in another town raises once it stands.
func test_a_country_that_lost_its_capital_raises_at_the_new_one_and_at_a_barracks_it_builds() -> void:
	var g := _game()
	g.dev_money(MLO, 10000)
	var seat := Countries.by_tag(g, MLO).capital
	g.dev_transfer([seat] as Array[Vector2i], Countries.by_tag(g, SAV).id)
	assert_eq(_raising(g, MLO), [PAVIA] as Array[Vector2i], "the capital moved to Pavia and raises there")
	var towns := _settlements(g, MLO, false).filter(
		func(h: Vector2i) -> bool: return int(g.state.level[g.map.index_of(h)]) >= TOWN and g.map.climate[g.map.index_of(h)] != 0)
	assert_gt(towns.size(), 0, "precondition: another town")
	var town: Vector2i = towns[0]
	assert_true(bool(g.act("build_barracks", {"hex": town, "tag": MLO})["ok"]))
	assert_eq(_why(g, town, MLO), _none(g, town), "one being built raises nothing")
	_wait_for_barracks(g, town)
	assert_eq(_why(g, town, MLO), "")
	var had := _companies(g, MLO)
	assert_true(bool(g.act("raise", _args(town, MLO))["ok"]))
	Season.run(g)
	assert_eq(_companies(g, MLO), had + 1)
	assert_eq(_load_problem(g), "")


# ----- the computer -----------------------------------------------------------------------------------------------------


## The seat's raising alone (AiForces.forces), with a goal and room it will not reach.
func _forces(g: Game, hook: AiTurn, tag: StringName) -> void:
	var brief := AiBrief.make(g, tag)
	brief.goal_men = 100000
	brief.army_room = 100000
	AiForces.forces(hook, g, brief, 0)


func test_the_computer_queues_only_at_its_raising_places() -> void:
	var g := ArmyFixture.game()
	var hook := AiFixture.solo(g, MLO)
	g.dev_money(MLO, 100000)
	var seats := _settlements(g, MLO, true)
	assert_eq(seats.size(), 1, "precondition: the capital alone")
	_forces(g, hook, MLO)
	assert_eq(Recruiting.of_country(g, MLO).map(func(m: Muster) -> Vector2i: return m.hex), seats,
		"one company, at the capital, with 4 a turn to spend at war and 2 at peace")
	var bare: Vector2i = _settlements(g, MLO, false)[0]
	assert_false(AiKnow.may_queue(g, MLO, bare, 5))
	assert_true(g.dev_barracks(bare))
	assert_true(AiKnow.may_queue(g, MLO, bare, 5))
	_forces(g, hook, MLO)
	assert_eq(Recruiting.queue_at(g, MLO, bare).size(), 1)


func test_the_computer_with_its_only_barracks_occupied_queues_nothing() -> void:
	var g := ArmyFixture.game()
	var hook := AiFixture.solo(g, SIE)
	g.dev_money(SIE, 100000)
	_occupy(g, _settlements(g, SIE, true)[0], MLO)
	var refused := hook.refusals()
	_forces(g, hook, SIE)
	assert_eq([Recruiting.of_country(g, SIE).size(), hook.refusals() - refused], [0, 0])


## The works phase comes after the computer's orders: the computer's barracks that finishes in an End season raises from the
## next one, and the computer never acts on a refused check on the way.
func test_a_barracks_finishing_in_the_computers_season_raises_from_the_next() -> void:
	assert_lt(Season.PHASES.find(&"ai_orders"), Season.PHASES.find(&"works"), "precondition: the order of a season")
	var g := _game(GEN)  # Milan, which wants three raising places, is the computer's
	g.dev_money(MLO, 100000)
	var passive: Array[StringName] = []
	for c: Country in g.countries:
		if c.tag != MLO:
			passive.append(c.tag)
	var hook := AiPlayers.attach(g, passive)
	var acted: Array[String] = []
	var bad: Array[String] = []
	hook.judge = func(_t: StringName, action: String, args: Dictionary, verdict: Dictionary, result: Dictionary) -> void:
		acted.append("%s %s" % [action, str(args.get("hex", ""))])
		if not bool(verdict.get("ok", false)) or not bool(result.get("ok", false)):
			bad.append("%s %s" % [action, str(result.get("reason", ""))])
	Season.run(g)
	var begun := g.state.works.filter(func(w: Work) -> bool: return w.tag == MLO and w.action == Works.BARRACKS)
	assert_eq(begun.size(), 1, "precondition: the computer begins a barracks")
	if begun.size() != 1:
		return
	var town: Vector2i = (begun[0] as Work).hex
	(begun[0] as Work).seasons_left = 1
	acted.clear()
	g.events.clear()
	Season.run(g)
	assert_true(Recruiting.has_barracks(g, town), "finished in this season's works")
	assert_false(("raise %s" % str(town)) in acted, "not raised at before it stood")
	Season.run(g)
	assert_true(("raise %s" % str(town)) in acted, "raised at from the next season: %s" % str(acted))
	assert_eq(bad, [] as Array[String])


# ----- the saved entry --------------------------------------------------------------------------------------------------


## The Army tab's stop line points at the Town tab only where it can help, and names a barracks under way only to the
## country that is building it.
func test_the_stop_line_points_nowhere_under_occupation_and_ignores_anothers_work() -> void:
	var g := _game(MLO)
	g.dev_money(MLO, 100000)
	for gid: int in g.defs.goods.size():
		g.dev_goods(MLO, gid, 500)
	var town := Army.NO_HEX
	for hex: Vector2i in _settlements(g, MLO, false):
		if bool(g.check("build_barracks", {"hex": hex, "tag": MLO})["ok"]):
			town = hex
			break
	assert_ne(town, Army.NO_HEX, "precondition: a town that may build a barracks")
	var open := BarracksView.no_barracks_words(g, town)
	assert_true(bool(g.act("build_barracks", {"hex": town, "tag": MLO})["ok"]))
	var own := BarracksView.no_barracks_words(g, town)
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var theirs := BarracksView.no_barracks_words(g, town)
	_occupy(g, town, GEN)
	assert_eq([open, own, theirs, BarracksView.no_barracks_words(g, town)],
		["No barracks here: build one in the Town tab", "No barracks here: one is being built",
		"No barracks here: build one in the Town tab", "No barracks here"])


func test_p_a_saved_entry_where_no_barracks_stands_is_refused() -> void:
	var g := _game()
	assert_true(g.dev_barracks(PAVIA))
	assert_true(bool(g.act("raise", _args(PAVIA, MLO))["ok"]))
	var seat := Countries.by_tag(g, MLO).capital
	assert_true(bool(g.act("raise", _args(seat, MLO))["ok"]))
	assert_eq(_load_problem(g), "", "at its barracks and at its capital")
	g.state.barracks[g.map.index_of(PAVIA)] = 0
	assert_eq(_load_problem(g), Snapshot.PROBLEM_UNREADABLE, "an entry with no barracks under it")
	g.state.barracks[g.map.index_of(PAVIA)] = 1
	Countries.by_tag(g, MLO).capital = PAVIA  # a test's state: the capital elsewhere, the entry at Milan on no raising place
	assert_eq(_load_problem(g), Snapshot.PROBLEM_UNREADABLE, "an entry at a town that is no capital now")


## No rule of the game takes a settlement of the map off it, so this one is made by the test on a hex that is no place.
func test_a_settlement_that_is_gone_takes_its_barracks_and_its_queue_with_it() -> void:
	var g := _game()
	var hex := Army.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		var spot := g.map.hex_of(i)
		if Improve.place_of(g.map, spot).is_empty() and int(g.state.main_use[i]) == ImproveRules.NONE:
			hex = spot
			break
	assert_ne(hex, Army.NO_HEX, "precondition: a wild hex of Milan")
	g.improvement.put_piece(hex, ImproveRules.SETTLEMENT, 3)
	g.districts.clear()
	assert_true(g.dev_barracks(hex))
	assert_true(bool(g.act("raise", _args(hex, MLO))["ok"]))
	assert_true(bool(Improve.lower(g, {"hex": hex})["ok"]))
	assert_true(Recruiting.has_barracks(g, hex), "a settlement that shrinks keeps it")
	assert_true(bool(Improve.clear(g, {"hex": hex, "tag": MLO})["ok"]))
	assert_eq([Recruiting.has_barracks(g, hex), g.musters.size()], [false, 0])
