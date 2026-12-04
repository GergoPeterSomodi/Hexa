## Capitals in war (docs/design/recruitment-queue.md 4.4, decisions 28, 29 and 31; task RQ8b): the war score's capital term
## (+3 once a side while it holds, without a break since the capture, a town that was the enemy's capital when it took it in
## this war, or the enemy's current capital that had nowhere to move; it ends with the war), the peace that never takes the
## current capital but may hand over the old one, the ways a capital is lost through logged actions (siege, storm, walk-in)
## with their replay and saves, and the computer raising in every country from the first season.
extends GutTest

const MLO := &"MLO"
const SAV := &"SAV"
const GEN := &"GEN"
const MAN := &"MAN"
const MILAN := Vector2i(9, 9)
const PAVIA := Vector2i(10, 9)
const LUGANO := Vector2i(8, 4)
const GENOA := Vector2i(8, 13)
const SAVONA := Vector2i(6, 13)
const MANTUA := Vector2i(14, 10)
const PIKE := 0
const INFO := {"build": "0.3.0", "name": "Capitals", "saved_unix": 1700000000, "play_seconds": 5}

var _dirs: Array[String] = []
## Whether the last campaign's town fell in an act of the attacker's turn (a storm fought at once), not in a season.
var _in_act := false


func after_each() -> void:
	for dir: String in _dirs:
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()


func _game(player: StringName = SAV) -> Game:
	var g := EconomyFixture.game(player, false, true, EconomyFixture.SEED, true, false)
	for c: Country in g.countries:
		g.dev_money(c.tag, 100000)
		for gid: int in g.defs.goods.size():
			g.dev_goods(c.tag, gid, 500)
	g.events.clear()
	return g


func _war(g: Game, tag: StringName, target: StringName) -> void:
	assert_true(bool(g.act("declare_war", {"target": target, "tag": tag})["ok"]), "%s declares war on %s" % [tag, target])


func _cap(g: Game, tag: StringName) -> Vector2i:
	return Countries.by_tag(g, tag).capital


## [score, capital term held by a, by b] between a and b.
func _terms(g: Game, a: StringName, b: StringName) -> Array:
	return [Wars.score(g, a, b), Wars.holds_capital(g, a, b), Wars.holds_capital(g, b, a)]


func _dir() -> String:
	var dir := "user://test_capitals_war_%d_%d" % [Time.get_ticks_usec(), _dirs.size()]
	_dirs.append(dir)
	return dir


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


func _replays(g: Game, label: String) -> void:
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_not_null(again, label)
	if again != null:
		assert_eq(again.digest(), g.digest(), "%s: the replay gives the same game" % label)


# ----- the score -----------------------------------------------------------------------------------------------------------


func test_a_taken_capital_counts_while_held_after_the_capital_moved_and_once_a_side() -> void:
	var g := _game()
	_war(g, SAV, MLO)
	assert_eq(_terms(g, SAV, MLO), [0, false, false])
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	assert_eq(_cap(g, MLO), PAVIA)
	assert_eq(_terms(g, SAV, MLO), [1 + 3, true, false], "a district and the capital, held after it moved")
	assert_eq(Wars.score(g, MLO, SAV), -4, "antisymmetric")
	Occupation.capture(g, PAVIA, SAV, &"storm", {})
	assert_eq(_terms(g, SAV, MLO), [2 + 3, true, false], "two capitals taken count once")
	Occupation.capture(g, MILAN, MLO, &"retaken", {})
	assert_eq(_terms(g, SAV, MLO), [1 + 3, true, false], "Pavia is still held")
	Occupation.capture(g, PAVIA, MLO, &"retaken", {})
	assert_eq(_terms(g, SAV, MLO), [0, false, false], "both lost: the term ends")
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	assert_eq(_terms(g, SAV, MLO), [1, false, false], "Milan is no capital now: an ordinary town")
	assert_eq(CapitalView.score_note(g, SAV, MLO), "")
	Occupation.capture(g, LUGANO, SAV, &"walk", {})
	assert_eq(_terms(g, SAV, MLO), [2 + 3, true, false], "Lugano was the capital when taken")
	assert_eq(CapitalView.score_note(g, SAV, MLO), "you hold a town that was their capital (+3)")
	assert_eq(CapitalView.score_note(g, MLO, SAV), "they hold a town that was your capital (%s)" % Words.signed(-3))


func test_a_break_in_the_hold_is_not_mended_by_retaking() -> void:
	var g := _game()
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	Occupation.capture(g, MILAN, MLO, &"retaken", {})
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	assert_eq(_terms(g, SAV, MLO), [1, false, false], "taken again: Milan was no longer the capital")


func test_a_capital_with_nowhere_to_move_counts_and_each_side_has_its_own_term() -> void:
	var g := _game()
	_war(g, SAV, GEN)
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	assert_eq(_cap(g, GEN), GENOA, "nowhere to move")
	assert_eq(_terms(g, SAV, GEN), [2 + 3, true, false])
	var w := War.live_between(g.wars, SAV, GEN)
	w.capitals_of(SAV).clear()  # the record alone gone: the current capital held still counts (4.4)
	assert_eq(_terms(g, SAV, GEN), [2 + 3, true, false])


func test_the_term_ends_with_the_war_and_a_second_war_starts_fresh() -> void:
	var g := _game()
	_war(g, SAV, GEN)
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	var w := War.live_between(g.wars, SAV, GEN)
	Wars.end_war(g, w, &"white", SAV)
	assert_eq([w.capitals_a, w.capitals_b], [[] as Array[Vector2i], [] as Array[Vector2i]], "the ended war keeps none")
	assert_eq(_terms(g, SAV, GEN), [0, false, false])
	assert_eq(_cap(g, GEN), Vector2i(6, 13), "the peace gives Genoa back; the capital stays at Savona")
	g.turn += g.defs.war.truce_seasons + 1
	_war(g, SAV, GEN)
	assert_eq(_terms(g, SAV, GEN), [0, false, false], "a second war: nothing carried over")
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	assert_eq(_terms(g, SAV, GEN), [1, false, false], "Genoa is no capital now")


# ----- the peace -----------------------------------------------------------------------------------------------------------


func test_a_peace_may_cede_the_old_capital_and_never_the_current_one() -> void:
	var g := _game()
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	Occupation.capture(g, LUGANO, SAV, &"walk", {})
	var w := War.live_between(g.wars, SAV, MLO)
	assert_eq(Wars.ceded(g, w, &"take", SAV), [LUGANO, MILAN] as Array[Vector2i], "the old capital is an ordinary town")
	Occupation.capture(g, PAVIA, SAV, &"storm", {})
	assert_false(Wars.ceded(g, w, &"take", SAV).has(_cap(g, MLO)))
	var v := g.act("make_peace", {"target": MLO, "terms": "take", "tag": SAV})
	assert_true(bool(v["ok"]), str(v))
	assert_eq(Territory.owner_tag(g, MILAN), SAV, "Savoy keeps the old capital")
	assert_eq(_cap(g, MLO), Countries.by_tag(g, MLO).capital)
	assert_eq(Territory.owner_tag(g, _cap(g, MLO)), MLO, "the current capital stays Milan's")
	assert_true(Capitals.load_ok(g))


func test_a_take_peace_leaves_a_capital_with_nowhere_to_move() -> void:
	var g := _game()
	_war(g, SAV, GEN)
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	var w := War.live_between(g.wars, SAV, GEN)
	assert_eq(Wars.ceded(g, w, &"take", SAV), [SAVONA] as Array[Vector2i], "the current capital is never ceded")
	assert_true(bool(g.act("make_peace", {"target": GEN, "terms": "take", "tag": SAV})["ok"]))
	assert_eq([_cap(g, GEN), Territory.owner_tag(g, GENOA), Occupation.is_occupied(g, GENOA)], [GENOA, GEN, false])


# ----- the ways a capital is lost, through logged actions -------------------------------------------------------------


## `attacker` raises a full army at its settlement nearest `target`, declares war on its owner and goes for it with `order`
## (march or storm) until it holds it, at most 24 seasons; the district_captured's `by`, or &"" when it never fell. The
## defender queues at its capital before, so the order against the queue's loss is seen.
func _campaign(g: Game, attacker: StringName, target: Vector2i, order: String) -> StringName:
	var defender := Territory.owner_tag(g, target)
	var home := Army.NO_HEX
	var best := 1000
	for hex: Vector2i in AiKnow.settlements(g, attacker):
		if ImproveRules.hex_distance(hex, target) < best:
			best = ImproveRules.hex_distance(hex, target)
			home = hex
	assert_true(g.dev_people(home, 100000))
	for count: int in [5, 5, g.defs.stack_limit - 10]:  # a raise asks a queue's room (5) at most
		var raised := ArmyFixture.raise_now(g, {"hex": home, "kind": PIKE, "count": count, "tag": attacker})
		assert_true(bool(raised["ok"]), str(raised))
	var army := Armies.of_country(g, attacker)[0].id
	_war(g, attacker, defender)
	for _n: int in 24:
		g.events.clear()
		if Armies.by_id(g, army) == null:
			return &""
		# A storm is ordered once the army sees the town; until then it marches on it (a fortress's ring halts it beside).
		if not bool(g.act(order, {"army": army, "goal": target, "tag": attacker})["ok"]) and order == "storm":
			g.act("march", {"army": army, "goal": target, "tag": attacker})
		_in_act = Occupation.is_occupied(g, target)
		if not Occupation.is_occupied(g, target):
			Season.run(g)
		if Occupation.is_occupied(g, target):
			for e: Dictionary in g.events:
				if str(e.get("kind", "")) == "district_captured" and e["hex"] == target:
					return e["by"]
			return &"?"
	return &""


func _moved_to(g: Game) -> Array:
	var out: Array = []
	for e: Dictionary in g.events:
		if str(e.get("kind", "")) == "capital_moved":
			out.append(e["hex"])
	return out


func test_a_siege_of_a_capital_moves_it_and_replays_and_saves() -> void:
	var g := _game()
	assert_eq(_campaign(g, SAV, GENOA, "march"), &"siege")
	assert_eq([_cap(g, GEN), _moved_to(g)], [SAVONA, [SAVONA]])
	_replays(g, "siege")
	_saves_and_plays_on(g, "siege")


## Milan's city given to Venice by the logged developer door: the capital moves to Pavia, a walled town near Savoy, which
## Savoy then storms; the capital moves on to Lugano.
func test_a_storm_of_a_capital_of_logged_actions_replays_and_saves() -> void:
	var g := _game()
	g.dev_transfer([MILAN] as Array[Vector2i], Countries.by_tag(g, &"VEN").id)
	assert_eq(_cap(g, MLO), PAVIA, "precondition: the capital moved by the transfer")
	assert_eq(_campaign(g, SAV, PAVIA, "storm"), &"storm")
	assert_eq(_cap(g, MLO), LUGANO)
	assert_true(Wars.holds_capital(g, SAV, MLO))
	_replays(g, "storm")
	_saves_and_plays_on(g, "storm")


func test_a_walk_in_on_a_single_settlement_leaves_the_capital_with_nowhere_to_go() -> void:
	var g := _game(MLO)
	assert_eq(_campaign(g, MLO, MANTUA, "march"), &"walk")
	assert_eq([_cap(g, MAN), _moved_to(g)], [MANTUA, []], "Mantua has nowhere to go: it stays")
	assert_eq(Wars.score(g, MLO, MAN), 1 + 3)
	_replays(g, "walk-in")
	_saves_and_plays_on(g, "walk-in")


## A storm fought at once in the player's turn (a test's rig: a full army beside Milan, a thin garrison): the queue at the
## capital is lost, then the capital moves, before any season ends; the war remembers the town.
func test_a_storm_in_the_players_turn_moves_the_capital_at_once() -> void:
	var g := _game()
	assert_true(bool(g.act("raise", {"hex": MILAN, "kind": PIKE, "count": 2, "tag": MLO})["ok"]))
	_war(g, MLO, SAV)  # Milan declares, so Savoy's armies may enter this season
	g.events.clear()
	Occupation.set_garrison(g, MILAN, 100)
	var a := ArmyFixture.army(g, SAV, ImproveRules.neighbour(MILAN, 0), PIKE, g.defs.stack_limit)
	var turn := g.turn
	var v := g.act("storm", {"army": a.id, "goal": MILAN, "tag": SAV})
	assert_true(bool(v["ok"]), str(v))
	assert_eq(g.turn, turn, "no season ended")
	var order := g.events.map(func(e: Dictionary) -> String: return str(e["kind"])).filter(
		func(k: String) -> bool: return ["district_captured", "muster_lost", "capital_moved", "battle_ended"].has(k))
	assert_eq(order, ["district_captured", "muster_lost", "capital_moved", "battle_ended"],
		"the capture, the queue's loss, the move, then the battle's end (its record and sack)")
	assert_eq(_cap(g, MLO), PAVIA)
	assert_eq(Wars.score(g, SAV, MLO), 1 + 3)
	_saves_and_plays_on(g, "storm in the turn")


# ----- the computer ------------------------------------------------------------------------------------------------------


func test_every_computer_country_queues_at_its_capital_in_the_first_season() -> void:
	var defs := EconomyFixture.committed()
	var g := Game.new_scenario(EconomyFixture.map(), defs, defs.scenarios[defs.scenarios.size() - 1], 1480)
	g.watch()
	AiPlayers.attach(g)
	Season.run(g)
	var idle: Array[StringName] = []
	for c: Country in g.countries:
		var raised := Armies.of_country(g, c.tag).size() > 0 or not Recruiting.of_country(g, c.tag).is_empty()
		if not raised:
			idle.append(c.tag)
	assert_eq(idle, [] as Array[StringName], "every country raised or queued in its first season")
	assert_eq(g.state.barracks.count(0), g.state.barracks.size(), "and built nothing to do it")


# ----- the review's cases (RQ8b review) ------------------------------------------------------------------------------


func _moves(g: Game) -> Array:
	return g.events.filter(func(e: Dictionary) -> bool: return str(e.get("kind", "")) == "capital_moved").map(
		func(e: Dictionary) -> Array: return [e["from"], e["hex"]])


func _loads(g: Game) -> String:
	return str(Snapshot.restore(Snapshot.of(g), g.map, g.defs)["problem"])


## A third country's white peace frees Savona while Milan still holds Genoa: Genoa's capital, which had nowhere to go, moves
## to Savona in the peace (no transfer follows a white peace), and the game saves and loads.
func test_a_third_partys_white_peace_moves_a_capital_that_had_nowhere_to_go() -> void:
	var g := _game(GEN)
	_war(g, SAV, GEN)
	_war(g, MLO, GEN)
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	Occupation.capture(g, GENOA, MLO, &"storm", {})
	assert_eq(_cap(g, GEN), GENOA, "precondition: nowhere to go")
	g.turn += g.defs.war.peace_min_seasons
	g.events.clear()
	assert_true(bool(g.act("make_peace", {"target": SAV, "terms": "white", "tag": GEN})["ok"]))
	assert_eq([_cap(g, GEN), _moves(g)], [SAVONA, [[GENOA, SAVONA]]], "Savona is free again: the capital moves there once")
	assert_true(Capitals.load_ok(g))
	assert_eq(_loads(g), "", "the game saves and loads")


## A take peace that cedes Savona while Milan holds Genoa: the capital does not move onto Savona and back.
func test_a_peace_that_cedes_land_moves_no_capital_onto_it_and_back() -> void:
	var g := _game(GEN)
	_war(g, SAV, GEN)
	_war(g, MLO, GEN)
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	Occupation.capture(g, GENOA, MLO, &"storm", {})
	g.events.clear()
	assert_true(bool(g.act("make_peace", {"target": GEN, "terms": "take", "tag": SAV})["ok"]))
	assert_eq(Territory.owner_tag(g, SAVONA), SAV, "precondition: Savona ceded")
	assert_eq([_cap(g, GEN), _moves(g)], [GENOA, []], "no move onto the ceded town and back")
	var notices := g.chronicle.entries.filter(func(c: Dictionary) -> bool: return str(c["kind"]) == "capital_moved")
	assert_eq(notices.size(), 0, "no notice")


## The developer's transfer of an occupied town releases it and moves it at once: no move onto it and back either.
func test_a_developer_transfer_of_occupied_land_moves_no_capital_and_back() -> void:
	var g := _game()
	_war(g, SAV, GEN)
	Occupation.capture(g, SAVONA, SAV, &"walk", {})
	Occupation.capture(g, GENOA, SAV, &"storm", {})
	g.events.clear()
	g.dev_transfer([SAVONA] as Array[Vector2i], Countries.by_tag(g, &"VEN").id)
	assert_eq([_cap(g, GEN), _moves(g)], [GENOA, []])
	g.events.clear()
	g.dev_transfer([GENOA] as Array[Vector2i], Countries.by_tag(g, SAV).id)
	assert_eq([_cap(g, GEN), _moves(g)], [Country.NO_HEX, [[GENOA, Country.NO_HEX]]], "its last settlement gone: none")
	assert_eq(_loads(g), "")


## A capital town held by Savoy and given to Venice by the developer: the war forgets it (the hold is broken), so the save loads.
func test_a_transferred_capital_town_is_forgotten_by_the_war() -> void:
	var g := _game()
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	var w := War.live_between(g.wars, SAV, MLO)
	assert_eq(w.capitals_of(SAV), [MILAN] as Array[Vector2i], "precondition: remembered")
	g.dev_transfer([MILAN] as Array[Vector2i], Countries.by_tag(g, &"VEN").id)
	assert_eq(w.capitals_of(SAV), [] as Array[Vector2i], "the transfer broke the hold")
	assert_false(Wars.holds_capital(g, SAV, MLO))
	assert_eq(_loads(g), "", "and the save loads")


## A saved capital town that is not held as the rules keep it, or one in an ended war, is refused on load.
func test_a_saved_capital_town_the_rules_would_not_keep_is_refused() -> void:
	var g := _game()
	_war(g, SAV, MLO)
	Occupation.capture(g, MILAN, SAV, &"storm", {})
	var w := War.live_between(g.wars, SAV, MLO)
	var at := g.wars.find(w)
	var body := Snapshot.of(g)
	assert_eq(str(Snapshot.restore(body, g.map, g.defs)["problem"]), "", "precondition: the body loads")
	var not_held := Snapshot.of(g)
	var wars_a: Array = (not_held["war"] as Dictionary)["wars"]
	(wars_a[at] as Dictionary)["capitals_a" if w.a == SAV else "capitals_b"] = [[PAVIA.x, PAVIA.y]]
	assert_eq(str(Snapshot.restore(not_held, g.map, g.defs)["problem"]), Snapshot.PROBLEM_UNREADABLE,
		"Pavia is not Savoy's to hold")
	var raw := w.to_dict()
	raw["end_turn"] = g.turn
	raw["terms"] = "white"
	assert_null(War.from_dict(raw), "an ended war keeps no capital towns")
