## The End season that waits at the player's battles (docs/architecture/battle-board-build-plan.md BB2 and BB18; spec R18,
## R20 to R23 and R46 as the amendments of its head leave them): with no hook the season is today's; a hosted one stops
## before each of the player's battles, in hex order, is fought with the live battle's actions and goes on; the computer's
## attacks at once on the player wait for the battles phase; the log replays it, cut anywhere. Every case names its
## planted fault (P).
extends GutTest

const SAV := SeasonWaitFixture.SAV
const MLO := SeasonWaitFixture.MLO
const GEN := SeasonWaitFixture.GEN
const WAIT := "wait for the season to end"

var _dir := ""


func before_each() -> void:
	MovementPhase.end_turn_leg = true  # these tests keep the R22a End-turn leg (switched off for the game by issue 524)
	Movement.clear_test_hostility()
	_dir = "user://test_season_wait_%d/" % Time.get_ticks_usec()


func after_each() -> void:
	MovementPhase.end_turn_leg = false
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir + f)
		DirAccess.remove_absolute(_dir)


func _args(g: Game) -> Dictionary:
	return {"hex": SeasonBattles.waiting(g).hex, "tag": SAV}


func _hexes(g: Game) -> Array:
	return g.battle_records.map(func(r: BattleRecord) -> Vector2i: return r.hex)


func _of(g: Game, action: String) -> Array:
	return g.action_log.filter(func(r: Dictionary) -> bool: return r["action"] == action)


## Fights every waited battle with `action` and goes on until the season is over; how many it waited at.
func _through(g: Game, action: String = "battle_auto") -> int:
	var waits := 0
	while SeasonBattles.paused(g):
		waits += 1
		while SeasonBattles.waiting(g) != null:
			var done := g.act(action, _args(g))
			assert_true(bool(done["ok"]), str(done.get("reason", "")))
		var res := Season.resume(g)
		assert_true(bool(res["ok"]), str(res["reason"]))
	return waits


# --- no hook: today's season -----------------------------------------------------------------------------------------


## P: a hook that is on by itself; a season of an AI-only game or with no player that waits.
func test_without_a_hook_nothing_waits() -> void:
	var g := SeasonWaitFixture.field([GEN, SAV, GEN])["game"] as Game
	assert_null(g.battle_hook, "off by default")
	var res := Season.run(g)
	assert_eq(res, {"ok": true, "reason": ""})
	assert_null(g.season_wait)
	assert_eq(g.battle_records.size(), 3)
	assert_eq(g.battles.size(), 0)
	assert_false((_of(g, "end_season")[0] as Dictionary).has("hosted"))
	assert_eq(_of(g, "battle_wait") + _of(g, "battle_go_on"), [])
	for watched: bool in [true, false]:
		var twin := SeasonWaitFixture.field([GEN, SAV, GEN])["game"] as Game
		twin.battle_hook = SeasonWaitFixture.Asked.new()
		if watched:
			twin.ai_only = true
		else:
			twin.player = &""
		assert_false(SeasonBattles.open(twin), "P: nobody to wait for")


## P: a host that changes an AI-only game.
func test_an_ai_only_game_with_a_hook_is_the_same_game() -> void:
	var g := AiFixture.watch()
	var hook := SeasonWaitFixture.Asked.new()
	g.battle_hook = hook
	var twin := AiFixture.watch()
	for n: int in 16:
		assert_eq(Season.run(g), {"ok": true, "reason": ""})
		Season.run(twin)
	assert_eq(g.digest(), twin.digest())
	assert_eq(hook.names, PackedStringArray())


# --- the stop --------------------------------------------------------------------------------------------------------


## P: a step that fights two battles at once; a draw taken before the first round; the player's battle moved to the end.
func test_the_battles_phase_stops_before_the_players_battle_in_hex_order() -> void:
	var s := SeasonWaitFixture.field([GEN, SAV, GEN])
	var g := s["game"] as Game
	var sites: Array = s["sites"]
	var hook := SeasonWaitFixture.Asked.new()
	g.battle_hook = hook
	var turn := g.turn
	var version := g.version
	var res := Season.run(g)
	assert_eq(res, {"ok": true, "reason": "", "waiting": true})
	assert_true(SeasonBattles.paused(g))
	var battle := SeasonBattles.waiting(g)
	assert_eq(battle.hex, sites[1]["hex"])
	assert_eq(BattleLive.live(g), battle)
	assert_eq(g.season_wait.phase, &"battles")
	assert_eq(_hexes(g), [sites[0]["hex"]], "only the lower battle is fought")
	assert_eq(g.battles.map(func(b: Battle) -> Vector2i: return b.hex), [sites[1]["hex"], sites[2]["hex"]])
	assert_eq(hook.names, PackedStringArray([battle.name]), "only the player's is asked about")
	assert_eq(SeasonBattles.count(g), 1)
	assert_eq(g.turn, turn)
	assert_gt(g.version, version, "the views read the stopped game anew")
	assert_eq(g.live_battle.frames.size(), 0)
	assert_eq(BattleLive.record_so_far(g).luck_before, g.luck.world.get_state(), "nothing drawn for it")
	assert_true((_of(g, "end_season")[0] as Dictionary)["hosted"])
	var waits: Array = _of(g, "battle_wait")
	assert_eq(waits.size(), 1)
	assert_eq(waits[0]["args"], {"hex": battle.hex, "name": battle.name})
	assert_eq(g.events.filter(func(e: Dictionary) -> bool: return e["kind"] == "battle_live").size(), 1)
	assert_false(Season.run_phase(g, &"battles"), "P: a second call that fights it by itself")
	assert_false(Season.run_phase(g, &"supply"), "P: a later phase run in the wait")
	assert_eq(_hexes(g), [sites[0]["hex"]])
	assert_eq(_through(g, "battle_day"), 1)
	assert_eq(g.turn, turn + 1)
	assert_eq(_hexes(g), sites.map(func(x: Dictionary) -> Vector2i: return x["hex"]), "hex order kept")
	assert_null(g.season_wait)
	assert_eq(g.battles.size(), 0)
	assert_eq(_of(g, "battle_go_on").size(), 1)
	assert_eq(Season.resume(g)["ok"], false)


## P: an action, End season, a save or a developer's change accepted while the season waits, or between the battle's end
## and the way on.
func test_everything_else_waits_for_the_season() -> void:
	var s := SeasonWaitFixture.field([SAV, GEN])
	var g := s["game"] as Game
	g.battle_hook = BattleHook.new()
	Season.run(g)
	var words := "Finish the %s first" % SeasonBattles.waiting(g).name
	var army: Army = (s["sites"] as Array)[0]["defender"]
	for fought: bool in [false, true]:
		if fought:
			words = WAIT
			assert_true(bool(g.act("battle_auto", _args(g))["ok"]))
			assert_null(g.live_battle)
			assert_true(SeasonBattles.paused(g))
		var digest := g.digest()
		var logged := g.action_log.size()
		var args := {"army": army.id, "goal": army.hex, "hex": army.hex, "tag": SAV, "level": 0}
		for action: String in Actions.NAMES:
			if not action.begins_with("battle_"):
				assert_eq(g.act(action, args), {"ok": false, "reason": words}, "act %s" % action)
		assert_eq(Season.end_check(g), {"ok": false, "reason": words})
		assert_eq(Season.run(g), {"ok": false, "reason": words})
		assert_eq(SaveFile.write(g, "1", {"saved_unix": 1}, {}, _dir), words)
		assert_false(g.dev_money(SAV, 100))
		assert_false(g.dev_goods(SAV, 0, 100))
		assert_false(g.dev_people(army.hex, 100))
		assert_false(g.dev_barracks(army.hex))
		assert_eq(g.dev_transfer([army.hex] as Array[Vector2i], ArmyFixture.id_of(g, MLO)), 0)
		assert_eq(g.dev_muster([1] as Array[int]), [] as Array[int])
		assert_eq([g.digest(), g.action_log.size()], [digest, logged])
		if not fought:
			assert_eq(Season.resume(g), {"ok": false, "reason": words}, "P: going on past a battle not fought")
	assert_eq(g.act("battle_auto", {"hex": army.hex, "tag": SAV})["reason"], "no battle is fought there")
	assert_true(bool(Season.resume(g)["ok"]))
	assert_true(bool(Season.end_check(g)["ok"]))
	assert_eq(SaveFile.write(g, "1", {"saved_unix": 1}, {}, _dir), "", "the save is taken after the season")


## The waited season is the season: with default orders every record, army, draw and number comes out as with no hook,
## whether each battle is fought by Auto, round by round, or by the season after "fight all". P: a battle fought out of its
## place, two at once, the flush or the sight between two battles.
func test_a_waited_season_gives_the_same_game() -> void:
	for kinds: Array in [[GEN, SAV, GEN], [SAV, SAV, GEN, SAV]]:
		var typed: Array[StringName] = []
		typed.assign(kinds)
		var digests := PackedStringArray()
		var mine := kinds.count(SAV)
		for way: String in ["no hook", "auto", "days", "all by itself", "fight all at the first"]:
			var g := SeasonWaitFixture.field(typed)["game"] as Game
			var hook := BattleHook.new()
			if way != "no hook":
				g.battle_hook = hook
			hook.automatic = way == "all by itself"
			Season.run(g)
			var waits := 0
			if way == "fight all at the first":
				assert_eq(SeasonBattles.count(g), mine, "N of the question")
				hook.automatic = true
				waits = _through(g)
			elif SeasonBattles.paused(g):
				waits = _through(g, "battle_day" if way == "days" else "battle_auto")
			assert_eq(waits, {"no hook": 0, "all by itself": 0, "fight all at the first": 1}.get(way, mine), way)
			assert_eq(g.battle_records.size(), kinds.size(), way)
			for r: BattleRecord in g.battle_records:
				assert_false(r.input.has("own_retreat"), "precondition: both sides have a way home")
			digests.append(g.digest())
		for k: int in range(1, digests.size()):
			assert_eq(digests[k], digests[0], "way %d of %s" % [k, str(kinds)])


## P: the count that includes the computer's battles; a second wait skipped.
func test_several_battles_wait_each_in_turn() -> void:
	var s := SeasonWaitFixture.field([SAV, GEN, SAV])
	var g := s["game"] as Game
	var sites: Array = s["sites"]
	g.battle_hook = BattleHook.new()
	Season.run(g)
	var seen: Array[Vector2i] = []
	var counts: Array[int] = []
	while SeasonBattles.paused(g):
		seen.append(SeasonBattles.waiting(g).hex)
		counts.append(SeasonBattles.count(g))
		var before := g.battle_records.size()
		g.act("battle_auto", _args(g))
		assert_eq(g.battle_records.size(), before + 1, "one battle an answer")
		Season.resume(g)
	assert_eq(seen, [sites[0]["hex"], sites[2]["hex"]] as Array[Vector2i])
	assert_eq(counts, [2, 1] as Array[int])
	assert_eq(SeasonBattles.count(g), 0)


## The walks of the marches told so far (a retreat is not one).
func _walks(g: Game) -> int:
	return g.events.filter(func(e: Dictionary) -> bool: return e["kind"] == "unit_moved" and str(e["why"]) == "march").size()


## The player's own standing march arriving in the End-turn leg waits too, and going on does not walk the leg again. P: a
## way on that runs march_on from its beginning.
func test_the_end_turn_leg_waits_and_goes_on_without_walking_again() -> void:
	var plain := SeasonWaitFixture.field([SAV, GEN], [0, 1])["game"] as Game
	Season.run(plain)
	var s := SeasonWaitFixture.field([SAV, GEN], [0, 1])
	var g := s["game"] as Game
	g.battle_hook = BattleHook.new()
	Season.run(g)
	assert_eq(g.season_wait.phase, &"march_on")
	assert_eq(SeasonBattles.waiting(g).attacker, SAV)
	assert_eq(g.battle_records.size(), 0, "the lower one is the player's")
	var marks := g.leg_marks.duplicate()
	assert_eq(_walks(g), 2, "both walked their leg")
	assert_true(bool(g.act("battle_auto", _args(g))["ok"]))
	assert_eq(g.leg_marks, marks)
	assert_true(bool(Season.resume(g)["ok"]))
	assert_eq(_walks(g), 2, "no army walks on the way on")
	assert_eq(g.digest(), plain.digest())


## Milan's computer storms a fortress of the player's that holds `garrison` men and no army, with `companies`: {game,
## fort, orders}.
func _stormed(garrison: int, companies: int) -> Dictionary:
	var s := SeasonWaitFixture.attacked()
	var g := s["game"] as Game
	Armies.remove(g, s["site"]["defender"] as Army)
	var fort := Army.NO_HEX
	for i: int in g.war_cache.fortresses(g):
		if Armies.at(g, g.map.hex_of(i)).is_empty():
			fort = g.map.hex_of(i)
			break
	g.state.owner[g.map.index_of(fort)] = ArmyFixture.id_of(g, SAV)
	g.war_cache.forget_areas()
	g.war_cache.forget_control()
	Occupation.set_garrison(g, fort, garrison)
	var army := ArmyFixture.army(g, MLO, fort, 0, companies)
	Sight.refresh(g)
	var orders := SeasonWaitFixture.Orders.new()
	orders.list = [["storm", {"army": army.id, "goal": fort, "tag": MLO}]]
	g.orders = orders
	return {"game": g, "fort": fort, "orders": orders}


## A storm on a garrison of the player's with no army: it waits, no withdrawal is open to it, Auto settles it. P: a
## garrison-only battle fought without asking.
func test_a_storm_on_a_garrison_of_the_players_waits() -> void:
	var s := _stormed(200, 4)
	var g := s["game"] as Game
	var fort: Vector2i = s["fort"]
	g.battle_hook = BattleHook.new()
	Season.run(g)
	var done: Dictionary = (s["orders"] as SeasonWaitFixture.Orders).results[0]
	assert_true(bool(done["ok"]), str(done.get("reason", "")))
	assert_true(SeasonBattles.paused(g))
	var battle := SeasonBattles.waiting(g)
	assert_eq([battle.hex, battle.attacker, battle.defender, battle.assault], [fort, MLO, SAV, true])
	assert_true(bool(g.act("battle_day", _args(g))["ok"]))
	if g.live_battle != null:
		assert_string_starts_with(str(g.check("battle_day", {"hex": fort, "stance": "withdraw", "tag": SAV})["reason"]),
			"no hex of your own to fall back to")
	_through(g)
	assert_eq(_hexes(g), [fort])
	assert_null(g.season_wait)


## The player attacked in the season may withdraw to its own land from the second round, as in a live battle, and not
## without a hex of its own to go to. P: a waited battle that takes the input of a battle fought at once.
func test_the_attacked_player_withdraws_home_or_not_at_all() -> void:
	for home: bool in [true, false]:
		var s := _attacked_by_orders()
		var g := s["game"] as Game
		BoardFixture.slow(g)
		var site: Dictionary = s["site"]
		if not home:
			g.state.owner[g.map.index_of(site["home"])] = ArmyFixture.id_of(g, MLO)
			g.war_cache.forget_control()
		g.battle_hook = BattleHook.new()
		Season.run(g)
		assert_eq(SeasonBattles.waiting(g).defender, SAV)
		assert_true(bool(g.act("battle_day", _args(g))["ok"]))
		var res := g.act("battle_day", {"hex": site["hex"], "stance": "withdraw", "tag": SAV})
		if home:
			assert_true(bool(res["ok"]) and bool(res["ended"]), str(res))
			assert_eq(Armies.by_id(g, (site["defender"] as Army).id).hex, site["home"])
		else:
			assert_false(bool(res["ok"]))
			assert_string_starts_with(str(res["reason"]), "no hex of your own to fall back to")
		_through(g)
		assert_null(g.season_wait)


## The occupation changes hands once, after the phase's last battle, as in a season nobody waits at: a storm that takes
## the player's fortress is not flushed while the season waits at a later battle's turn. P: a flush after each waited
## battle.
func test_the_phase_flushes_after_its_last_battle() -> void:
	var s := _stormed(10, 6)
	var g := s["game"] as Game
	g.battle_hook = BattleHook.new()
	Season.run(g)
	g.events.clear()
	assert_true(bool(g.act("battle_auto", _args(g))["ok"]))
	assert_true(bool(g.battle_records[0].end["stormed"]), "precondition: the fortress falls")
	assert_eq(_changes(g), 0, "not before the way on")
	assert_true(bool(Season.resume(g)["ok"]))
	assert_gt(_changes(g), 0)


func _changes(g: Game) -> int:
	return g.events.filter(func(e: Dictionary) -> bool: return e["kind"] == "controllers_changed").size()


# --- the computer's attacks at once (BB18) ----------------------------------------------------------------------------


func _attacked_by_orders() -> Dictionary:
	var s := SeasonWaitFixture.attacked()
	var g := s["game"] as Game
	var orders := SeasonWaitFixture.Orders.new()
	orders.list = [["march", {"army": (s["site"]["attacker"] as Army).id, "goal": s["site"]["hex"], "tag": MLO}]]
	g.orders = orders
	s["orders"] = orders
	return s


## R46. P: a battle fought inside the computer's orders phase; a luck draw there; an attacker that keeps its points.
func test_the_computers_attack_waits_for_the_battles_phase() -> void:
	for automatic: bool in [false, true]:
		var s := _attacked_by_orders()
		var g := s["game"] as Game
		var hook := BattleHook.new()
		hook.automatic = automatic
		g.battle_hook = hook
		var luck := g.luck.world.get_state()
		Season.begin(g)
		assert_true(Season.run_phase(g, &"ai_orders"))
		var walk: Dictionary = (s["orders"] as SeasonWaitFixture.Orders).results[0]["walk"]
		assert_eq([walk["waits"], walk["battle"], walk["stopped"]], [true, -1, WalkNow.FOUGHT])
		assert_false(walk.has("live"))
		assert_eq(g.battle_records.size(), 0)
		assert_eq(g.battles.size(), 1)
		assert_null(g.live_battle)
		assert_false(SeasonBattles.paused(g))
		assert_eq(g.luck.world.get_state(), luck)
		assert_eq((s["site"]["attacker"] as Army).points, 0)
		assert_true(Season.run_phase(g, &"movement"))
		assert_eq(g.battle_records.size(), 0)
		assert_eq(Season.run_phase(g, &"battles"), automatic)
		assert_eq(g.battle_records.size(), 1 if automatic else 0)
		assert_eq(SeasonBattles.waiting(g) == null, automatic)


## P: the deferral without a hook (today the computer's attack is fought at once).
func test_without_a_hook_the_computers_attack_is_fought_at_once() -> void:
	var s := _attacked_by_orders()
	var g := s["game"] as Game
	Season.begin(g)
	Season.run_phase(g, &"ai_orders")
	var walk: Dictionary = (s["orders"] as SeasonWaitFixture.Orders).results[0]["walk"]
	assert_false(walk.has("waits"))
	assert_gt(int(walk["battle"]), 0)
	assert_eq(g.battle_records.size(), 1)
	assert_eq(g.battles.size(), 0)


## A peace of others can send an army of a waiting battle away before the phase: the battle ends unfought. P: a battle
## fought by armies that are not on its hex.
func test_a_waiting_battle_whose_army_has_left_is_not_fought() -> void:
	var s := _attacked_by_orders()
	var g := s["game"] as Game
	g.battle_hook = BattleHook.new()
	Season.begin(g)
	Season.run_phase(g, &"ai_orders")
	var attacker: Army = s["site"]["attacker"]
	Armies.set_hex(g, attacker, s["site"]["stand"], s["site"]["hex"])  # a test's state: sent home
	var luck := g.luck.world.get_state()
	assert_true(Season.run_phase(g, &"battles"))
	assert_eq(g.battles.size(), 0)
	assert_eq(g.battle_records.size(), 0)
	assert_eq(g.luck.world.get_state(), luck)
	assert_eq(g.events.filter(func(e: Dictionary) -> bool: return e["kind"] == "battle_ended")[0]["how"], "peace")


## The same for a storm whose fortress has passed to another before the phase. P: a storm fought for a lost fortress.
func test_a_waiting_storm_on_a_fortress_that_changed_hands_is_not_fought() -> void:
	var s := _stormed(200, 4)
	var g := s["game"] as Game
	g.battle_hook = BattleHook.new()
	Season.begin(g)
	Season.run_phase(g, &"ai_orders")
	assert_eq(g.battles.size(), 1)
	g.state.owner[g.map.index_of(s["fort"])] = ArmyFixture.id_of(g, GEN)  # a test's state: ceded in a peace
	g.war_cache.forget_control()
	assert_true(Season.run_phase(g, &"battles"))
	assert_eq([g.battles.size(), g.battle_records.size()], [0, 0])


# --- the replay ------------------------------------------------------------------------------------------------------


## The 1480 scenario with armies of Savoy and Milan facing each other on `pairs` places of their border.
func _border_defs(pairs: int) -> GameDefs:
	var d := ArmyFixture.defs()
	var scenario := d.scenarios[d.scenarios.size() - 1].duplicate() as ScenarioDef
	var probe := Game.new_scenario(EconomyFixture.map(), d, d.scenarios[d.scenarios.size() - 1], EconomyFixture.SEED)
	var steps := StepCosts.of(probe.map, d)
	var used: Array[Vector2i] = []
	var starts: Array[Dictionary] = []
	for i: int in probe.map.hex_count():
		var hex := probe.map.hex_of(i)
		if used.size() >= pairs or probe.map.land[i] != 1 or Territory.owner_tag(probe, hex) != SAV \
				or used.any(func(h: Vector2i) -> bool: return ImproveRules.hex_distance(h, hex) < 2):
			continue
		for k: int in 6:
			var n := probe.map.neighbour(hex, k)
			var back := steps.cost(probe.map.index_of(n), Movement.direction(probe.map, probe.map.index_of(n), i), false) \
					if probe.map.index_of(n) >= 0 else StepCosts.BLOCKED
			if probe.map.index_of(n) >= 0 and probe.map.is_land(n) and Territory.owner_tag(probe, n) == MLO \
					and back >= 1 and back <= 4:
				used.append(hex)
				starts.append({"tag": SAV, "hex": hex, "kind": 0, "count": 1})
				starts.append({"tag": MLO, "hex": n, "kind": 0, "count": 1})
				break
	assert_eq(used.size(), pairs, "precondition: the border has the places")
	scenario.start_armies = starts
	var scenarios: Array[ScenarioDef] = []
	scenarios.assign(d.scenarios)
	scenarios[scenarios.size() - 1] = scenario
	d.scenarios = scenarios
	return d


## A game whose log replays: war declared a season ahead, then Milan attacks every Savoyard army at once in one season,
## the shell's hook waiting. `points` notes the log's length and the digest after every step.
func _logged(points: Array, d: GameDefs) -> Game:
	var scenario := d.scenarios[d.scenarios.size() - 1]
	var g := Game.new_scenario(EconomyFixture.map(), d, scenario, EconomyFixture.SEED)
	assert_true(bool(g.act("choose_country", {"tag": SAV})["ok"]))
	assert_true(bool(g.act("declare_war", {"target": MLO, "tag": SAV})["ok"]))
	Season.run(g)
	var orders := SeasonWaitFixture.Orders.new()
	for a: Army in g.armies:
		if a.tag == MLO:
			for o: Dictionary in scenario.start_armies:
				if o["tag"] == SAV and ImproveRules.hex_distance(o["hex"], a.hex) == 1:
					orders.list.append(["march", {"army": a.id, "goal": o["hex"], "tag": MLO}])
					break
	g.orders = orders
	g.battle_hook = BattleHook.new()
	var note := func() -> void: points.append([g.action_log.size(), g.digest(), SeasonBattles.paused(g),
			SeasonBattles.waiting(g) != null])
	assert_true(bool(Season.run(g).get("waiting", false)), "precondition: a wait")
	note.call()
	var turn_of := 0
	while SeasonBattles.paused(g):
		while SeasonBattles.waiting(g) != null:
			var action := "battle_day" if turn_of % 2 == 0 else "battle_auto"
			assert_true(bool(g.act(action, _args(g))["ok"]))
			note.call()
		turn_of += 1
		assert_true(bool(Season.resume(g)["ok"]))
		note.call()
	g.orders = null
	g.battle_hook = null
	assert_gt(turn_of, 1, "precondition: more than one wait")
	Season.run(g)
	note.call()
	return g


func _replay(g: Game, log: Array[Dictionary]) -> Game:
	return Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, log)


## P: a replay that plays a record twice, waits at another battle or runs through a wait; a log cut in a waited season
## that comes out as another game.
func test_a_waited_season_replays_cut_anywhere() -> void:
	var points: Array = []
	var g := _logged(points, _border_defs(3))
	assert_eq(Invariants.reload_lines(g), PackedStringArray(), "the log with the waits' records saves and loads")
	var again := _replay(g, g.action_log)
	assert_eq(again.digest(), g.digest())
	assert_null(again.season_wait)
	assert_null(again.battle_hook)
	assert_eq(var_to_bytes(again.action_log), var_to_bytes(g.action_log))
	for p: Array in points:
		var cut: Array[Dictionary] = g.action_log.slice(0, p[0])
		var part := _replay(g, cut)
		assert_eq(part.digest(), p[1], "the first %d records" % p[0])
		assert_eq([SeasonBattles.paused(part), SeasonBattles.waiting(part) != null], [p[2], p[3]], "at %d" % p[0])
		assert_null(part.battle_hook)
	# A replayed game stopped in the wait plays on to the same game.
	var first: Array = points[0]
	var stopped := _replay(g, g.action_log.slice(0, first[0]))
	stopped.battle_hook = LogBattleHook.over(g.action_log, first[0])
	for r: Dictionary in g.action_log.slice(first[0]):
		if r["action"] == "end_season":
			break
		if r["action"] == "battle_go_on":
			assert_true(bool(Season.resume(stopped)["ok"]))
		elif r["action"] != "battle_wait":
			assert_true(bool(stopped.act(r["action"], r["args"])["ok"]))
	assert_eq(stopped.digest(), points[points.size() - 2][1])


## P: a replay that hosts a season whose record says nothing.
func test_an_old_log_replays_with_no_wait() -> void:
	var d := _border_defs(2)
	var g := Game.new_scenario(EconomyFixture.map(), d, d.scenarios[d.scenarios.size() - 1], EconomyFixture.SEED)
	g.act("choose_country", {"tag": SAV})
	g.act("declare_war", {"target": MLO, "tag": SAV})
	Season.run(g)
	for a: Army in g.armies.duplicate():
		for b: Army in g.armies:
			if a.tag == SAV and b.tag == MLO and ImproveRules.hex_distance(a.hex, b.hex) == 1:
				g.act("march", {"army": a.id, "goal": b.hex, "tag": SAV})
				break
	Season.run(g)
	assert_gt(g.battle_records.size(), 0, "precondition")
	var again := _replay(g, g.action_log)
	assert_eq(again.digest(), g.digest())
	assert_null(again.season_wait)


## A season whose hook answered "fight all": no wait is logged, and the replay still holds the computer's attacks for the
## battles phase. P: an end_season record that does not say it was hosted.
func test_a_hosted_season_that_never_waits_replays() -> void:
	var d := _border_defs(3)
	var results: Array[String] = []
	for hosted: bool in [true, false]:
		var scenario := d.scenarios[d.scenarios.size() - 1]
		var g := Game.new_scenario(EconomyFixture.map(), d, scenario, EconomyFixture.SEED)
		g.act("choose_country", {"tag": SAV})
		g.act("declare_war", {"target": MLO, "tag": SAV})
		Season.run(g)
		var orders := SeasonWaitFixture.Orders.new()
		for a: Army in g.armies:
			for o: Dictionary in scenario.start_armies:
				if a.tag == MLO and o["tag"] == SAV and ImproveRules.hex_distance(o["hex"], a.hex) == 1:
					orders.list.append(["march", {"army": a.id, "goal": o["hex"], "tag": MLO}])
		# The order of the attacks is turned round: at once they are fought as ordered, in the phase in hex order.
		orders.list.reverse()
		g.orders = orders
		if hosted:
			var hook := BattleHook.new()
			hook.automatic = true
			g.battle_hook = hook
		assert_eq(Season.run(g), {"ok": true, "reason": ""})
		assert_eq((_of(g, "end_season")[1] as Dictionary).has("hosted"), hosted)
		assert_eq(_of(g, "battle_wait"), [])
		assert_eq(_replay(g, g.action_log).digest(), g.digest(), "hosted %s" % hosted)
		results.append(g.digest())
	assert_ne(results[0], results[1], "control: the order of the battles differs")
