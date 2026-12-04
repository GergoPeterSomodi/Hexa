## The battle fought round by round (docs/architecture/battle-board-build-plan.md BB4; spec R10, R14 to R17 as amended):
## the player's own march or storm opens it only where the shell hosts battles, nothing is fought or drawn at the opening,
## each action fights its rounds, the end settles it as a battle fought at once, everything else waits, and an ordered
## withdrawal goes home or is refused. Every case names its planted fault (P).
extends GutTest

const SAV := BoardFixture.SAV
const MLO := BoardFixture.MLO
const HELD := "Finish the %s first"

var _dir := ""


func before_each() -> void:
	Movement.clear_test_hostility()
	_dir = "user://test_battle_live_%d/" % Time.get_ticks_usec()


func after_each() -> void:
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir + f)
		DirAccess.remove_absolute(_dir)


func _march(s: Dictionary) -> Dictionary:
	var g := s["game"] as Game
	return g.act("march", {"army": (s["attacker"] as Army).id, "goal": s["hex"], "tag": SAV})


func _args(s: Dictionary, stance: String = "") -> Dictionary:
	var out := {"hex": s["hex"], "tag": SAV}
	if stance != "":
		out["stance"] = stance
	return out


func _events(g: Game, kind: String) -> Array:
	return g.events.filter(func(e: Dictionary) -> bool: return str(e.get("kind", "")) == kind)


func _men(g: Game) -> Array:
	return g.armies.map(func(a: Army) -> int: return a.men())


# --- the opening -----------------------------------------------------------------------------------------------------


## P: a hook that is on by itself.
func test_without_a_host_the_march_fights_at_once() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	assert_false(g.hosts_battles, "off by default")
	var res := _march(s)
	assert_true(bool(res["ok"]), str(res["reason"]))
	assert_null(g.live_battle)
	assert_eq(g.battles.size(), 0)
	assert_gt(int(res["walk"]["battle"]), 0)
	assert_false((res["walk"] as Dictionary).has("live"))
	assert_false((g.action_log.back() as Dictionary).has("live"))
	assert_eq(_events(g, "battle_live") + _events(g, "battle_day"), [])


## P: a round fought or a luck draw at the opening; an army that keeps its move points.
func test_a_hosted_march_opens_the_battle_and_fights_nothing() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	g.hosts_battles = true
	var luck := g.luck.world.get_state()
	var men := _men(g)
	var points := (s["defender"] as Army).points
	var res := _march(s)
	assert_true(bool(res["ok"]), str(res["reason"]))
	var walk: Dictionary = res["walk"]
	assert_eq([walk["live"], walk["battle"], walk["stopped"], walk["to"]], [true, -1, WalkNow.FOUGHT, s["hex"]])
	assert_not_null(g.live_battle)
	assert_eq(BattleLive.live(g), g.battles[0])
	assert_eq(g.battles.size(), 1)
	assert_eq(g.battle_records.size(), 0)
	assert_eq(g.luck.world.get_state(), luck, "nothing drawn")
	assert_eq(_men(g), men)
	var a: Army = s["attacker"]
	assert_eq([a.hex, a.points, a.order], [s["hex"], 0, Army.ORDER_NONE], "the army stands in its battle, its walk over")
	assert_eq((s["defender"] as Army).points, points, "the defender's season ends with the battle")
	assert_eq(_events(g, "battle_started").size(), 1)
	assert_eq(_events(g, "battle_live").size(), 1)
	assert_eq(_events(g, "battle_live")[0]["hex"], s["hex"])
	assert_eq(_events(g, "battle_ended") + _events(g, "battle_day"), [])
	assert_true(g.action_log.back()["live"], "the log says the march opened it")
	assert_string_contains(str(MoveWords.of(g, SAV, a.id, walk)["text"]), "attacks at")
	assert_eq(Invariants.act_lines(g), PackedStringArray())


## A storm standing on its fortress opens one too. P: the storm path that still fights at once.
func test_a_hosted_storm_opens_the_battle() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	Armies.remove(g, s["defender"] as Army)
	var fort := Army.NO_HEX
	for i: int in g.war_cache.fortresses(g):
		var h := g.map.hex_of(i)
		if Armies.at(g, h).is_empty():
			fort = h
			break
	assert_ne(fort, Army.NO_HEX)
	Occupation.set_garrison(g, fort, 200)
	var a := ArmyFixture.army(g, SAV, fort, 0, 4, 0)
	Sight.refresh(g)
	g.hosts_battles = true
	var res := g.act("storm", {"army": a.id, "goal": fort, "tag": SAV})
	assert_true(bool(res["ok"]), str(res["reason"]))
	var walk: Dictionary = res["walk"]
	assert_eq([walk.get("live"), walk["battle"]], [true, -1])
	assert_eq(BattleLive.live(g).hex, fort)
	assert_true(BattleLive.live(g).assault)
	assert_eq([a.points, walk["points"]], [0, 0], "P: a storm from the fortress hex that keeps its points while live")
	var done := g.act("battle_auto", {"hex": fort, "tag": SAV})
	assert_true(bool(done["ok"]) and bool(done["ended"]))
	assert_gt(int(done["record"]), 0)
	assert_eq(g.battles.size(), 0)


## P: a battle of the computer's walk, or of an AI-only game, left open for nobody.
func test_only_the_players_walk_opens_one() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	g.hosts_battles = true
	assert_true(BattleLive.hosts(g, SAV))
	assert_false(BattleLive.hosts(g, MLO), "the computer's walk")
	var res := g.act("march", {"army": (s["defender"] as Army).id, "goal": s["stand"], "tag": MLO})
	assert_true(bool(res["ok"]), str(res["reason"]))
	assert_gt(int(res["walk"]["battle"]), 0, "fought at once, the player's army attacked")
	assert_null(g.live_battle)
	g.ai_only = true
	assert_false(BattleLive.hosts(g, SAV), "an AI-only game")
	g.ai_only = false
	g.player = &""
	assert_false(BattleLive.hosts(g, &""), "no player")


func test_an_ai_only_game_with_a_host_opens_none() -> void:
	var g := AiFixture.watch()
	g.hosts_battles = true
	var twin := AiFixture.watch()
	for n: int in 12:
		assert_true(bool(Season.run(g)["ok"]))
		assert_true(bool(Season.run(twin)["ok"]))
		assert_null(g.live_battle)
	assert_eq(g.digest(), twin.digest())


# --- the rounds ------------------------------------------------------------------------------------------------------


## P: a click that fights two rounds; men that change before the end; battle_fought once a round.
func test_each_battle_day_fights_one_round() -> void:
	var s := BoardFixture.scene(true)
	var g := BoardFixture.opened(s)
	var men := _men(g)
	var days := g.defs.war.battle_days
	for day: int in range(1, days + 1):
		var luck := g.luck.world.get_state()
		var res := g.act("battle_day", _args(s))
		assert_true(bool(res["ok"]), str(res["reason"]))
		assert_ne(g.luck.world.get_state(), luck, "round %d draws" % day)
		assert_eq([res["day"], res["ended"]], [day, day == days])
		assert_eq(_events(g, "battle_day").size(), day)
		assert_eq(_events(g, "battle_day").back()["day"], day)
		if day < days:
			assert_eq(int(res["record"]), -1)
			assert_eq(_men(g), men, "the armies change when the battle ends")
			assert_eq(_events(g, "battle_fought") + _events(g, "battle_ended"), [])
			assert_eq(BattleLive.record_so_far(g).frames.size(), day)
	assert_null(g.live_battle)
	assert_eq(g.battles.size(), 0)
	assert_eq(g.battle_records.size(), 1)
	assert_eq(g.battle_records[0].frames.size(), days)
	assert_eq(_events(g, "battle_fought").size(), 1)
	assert_eq(_events(g, "battle_ended").size(), 1)
	assert_eq(g.act("battle_day", _args(s)), {"ok": false, "reason": "no battle is fought there"})
	for a: Army in g.armies:
		assert_eq(a.points, 0, "both sides' season is over")
	assert_eq(Invariants.act_lines(g), PackedStringArray())


## The record so far: the input before the first round, then the frames; it replays to them and reading it changes nothing.
func test_the_record_so_far_replays_the_rounds_fought() -> void:
	var s := BoardFixture.scene(false)
	var g := BoardFixture.opened(s)
	var digest := g.digest()
	var first := BattleLive.record_so_far(g)
	assert_eq([first.id, first.frames.size(), first.end], [-1, 0, {}])
	assert_eq(first.luck_before, g.luck.world.get_state())
	assert_eq(CombatInput.validate(g.defs.war, first.input, g.defs.units.size()), [] as Array[String])
	assert_eq(g.digest(), digest)
	for n: int in 3:
		g.act("battle_day", _args(s))
	var luck := g.luck.world.get_state()
	var rec := BattleLive.record_so_far(g)
	assert_eq(g.luck.world.get_state(), luck, "reading draws nothing")
	assert_eq(var_to_bytes(rec.input), var_to_bytes(first.input), "the input of the first round's dawn")
	assert_eq(rec.luck_before, first.luck_before)
	var again: Array = Combat.replay(g.defs.war, rec)["frames"]
	assert_eq(again.slice(0, 3), rec.frames as Array)
	(rec.frames[0]["men"] as Dictionary).clear()
	assert_false((g.live_battle.frames[0]["men"] as Dictionary).is_empty(), "a copy")


## Default orders are the identity: Auto, and round after round, give the game a battle fought at once gives. P: another
## luck draw, another order of settling, an input that differs.
func test_a_live_battle_with_default_orders_is_the_battle_fought_at_once() -> void:
	for home: bool in [true, false]:
		for draws: int in [0, 7, 31]:
			var digests: Array[String] = []
			var records: Array[String] = []
			for way: String in ["at once", "auto", "days"]:
				var s := BoardFixture.scene(true, 3)
				var g := s["game"] as Game
				for n: int in draws:
					g.luck.world.randi_range(1, 6)
				g.hosts_battles = way != "at once"
				if not home:
					g.state.owner[g.map.index_of(s["home"])] = ArmyFixture.id_of(g, MLO)
					g.war_cache.forget_control()
				assert_true(bool(_march(s)["ok"]))
				if way == "auto":
					assert_true(bool(g.act("battle_auto", _args(s))["ok"]))
				while g.live_battle != null:
					assert_true(bool(g.act("battle_day", _args(s))["ok"]))
				assert_eq(g.battle_records.size(), 1)
				digests.append(g.digest())
				var rec := g.battle_records[0]
				assert_eq(rec.input.has("own_retreat"), way != "at once" and not home, "%s, home %s" % [way, home])
				rec.input.erase("own_retreat")
				records.append(rec.digest())
			assert_eq([records[1], records[2]], [records[0], records[0]], "the records, home %s, %d" % [home, draws])
			if home:
				assert_eq([digests[1], digests[2]], [digests[0], digests[0]], "the games, %d" % draws)


# --- the guard -------------------------------------------------------------------------------------------------------


## BoardFixture's scene with two settlements of Savoy's: one with no barracks (`bare`) and one with a barracks and a company
## in its queue that can stand.
func _scene_with_towns() -> Dictionary:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	var towns: Array[Vector2i] = []
	for i: int in g.map.hex_count():
		var hex := g.map.hex_of(i)
		if towns.size() < 2 and g.map.land[i] == 1 and int(g.state.main_use[i]) == ImproveRules.SETTLEMENT \
				and hex != s["hex"] and hex != s["stand"] and Armies.at(g, hex).is_empty():
			g.state.owner[i] = ArmyFixture.id_of(g, SAV)
			towns.append(hex)
	assert_eq(towns.size(), 2, "precondition: two settlements")
	g.war_cache.forget_areas()
	g.war_cache.forget_control()
	Sight.refresh(g)
	g.version += 1
	assert_true(g.dev_money(SAV, 100000))
	assert_true(g.dev_people(towns[1], 100000), "precondition: men to raise")
	for good: int in g.defs.goods.size():
		g.dev_goods(SAV, good, 100)
	assert_true(g.dev_barracks(towns[1]), "precondition: a barracks")
	var raised := g.act("raise", {"hex": towns[1], "kind": 0, "count": 1, "tag": SAV})
	assert_true(bool(raised["ok"]), str(raised["reason"]))
	s["bare"] = towns[0]
	s["queued"] = [g.musters.back().id] as Array[int]
	return s


## P: an action, a season's end, a save or a developer's change accepted during a live battle.
func test_everything_else_waits_for_the_battle() -> void:
	var control := _scene_with_towns()
	var free := control["game"] as Game
	assert_true(free.dev_barracks(control["bare"]), "control: a barracks can be built there")
	assert_eq(free.dev_muster(control["queued"]), control["queued"], "control: the queued company can stand")
	var s := _scene_with_towns()
	var g := BoardFixture.opened(s)
	var words := HELD % BattleLive.live(g).name
	assert_string_starts_with(words, "Finish the Battle ")
	var digest := g.digest()
	var logged := g.action_log.size()
	var events := g.events.size()
	var args := {"army": (s["attacker"] as Army).id, "goal": s["stand"], "hex": s["home"], "tag": SAV, "level": 0}
	for action: String in Actions.NAMES:
		if action.begins_with("battle_"):
			continue
		assert_eq(g.check(action, args), {"ok": false, "reason": words}, "check %s" % action)
		assert_eq(g.act(action, args), {"ok": false, "reason": words}, "act %s" % action)
	assert_eq(g.check("nonsense", {})["reason"], "unknown action: nonsense")
	assert_eq(Season.end_check(g), {"ok": false, "reason": words})
	assert_eq(Season.run(g), {"ok": false, "reason": words})
	assert_eq(SaveFile.write(g, "1", {"saved_unix": 1}, {}, _dir), words)
	assert_false(FileAccess.file_exists(SaveFile.path_of("1", _dir)))
	var hexes: Array[Vector2i] = [s["home"]]
	assert_eq(g.dev_transfer(hexes, ArmyFixture.id_of(g, MLO)), 0)
	assert_false(g.dev_money(SAV, 100))
	assert_false(g.dev_goods(SAV, 0, 100))
	assert_false(g.dev_people(s["home"], 100))
	assert_false(g.dev_barracks(s["bare"]), "P: a barracks built under a live battle")
	assert_eq(g.dev_muster(s["queued"]), [] as Array[int], "P: a muster under a live battle")
	assert_eq([g.digest(), g.action_log.size(), g.events.size()], [digest, logged, events], "nothing changed")
	assert_true(bool(g.check("battle_day", _args(s))["ok"]))
	assert_true(bool(g.check("battle_auto", _args(s))["ok"]))
	assert_true(bool(g.act("battle_auto", _args(s))["ok"]))
	assert_true(bool(Season.end_check(g)["ok"]))
	assert_eq(SaveFile.write(g, "1", {"saved_unix": 1}, {}, _dir), "", "the save is taken after the end")
	assert_true(FileAccess.file_exists(SaveFile.path_of("1", _dir)))


## P: each refusal, in its words, changing nothing.
func test_the_battle_actions_refuse_in_words() -> void:
	var s := BoardFixture.scene(false)
	var g := s["game"] as Game
	assert_eq(g.check("battle_auto", _args(s)), {"ok": false, "reason": "no battle is fought there"})
	BoardFixture.opened(s)
	var digest := g.digest()
	for action: String in ["battle_day", "battle_auto"]:
		assert_eq(g.act(action, {"tag": SAV}), {"ok": false, "reason": "no hex given"})
		assert_eq(g.act(action, {"hex": s["stand"], "tag": SAV}), {"ok": false, "reason": "no battle is fought there"})
		assert_eq(g.act(action, {"hex": s["hex"], "tag": MLO}), {"ok": false, "reason": "not your battle"})
	assert_eq(g.act("battle_day", _args(s, "withdraw")),
			{"ok": false, "reason": "you can withdraw from the second round"})
	assert_eq(g.act("battle_day", _args(s, "hold")), {"ok": false, "reason": "not in this version"})
	assert_eq(g.digest(), digest)
	g.live_battle = null  # a test's state: a battle among the battles that no one fights round by round
	assert_eq(g.check("battle_day", _args(s))["reason"], "that battle is not fought round by round")


# --- the ordered withdrawal ------------------------------------------------------------------------------------------


## The owner (2026-12-01): far from home the order is refused and never ends in surrender.
func test_far_from_home_the_withdrawal_is_refused_and_nothing_surrenders() -> void:
	for draws: int in [0, 3, 8, 21]:
		var s := BoardFixture.scene(false)
		var g := s["game"] as Game
		for n: int in draws:
			g.luck.world.randi_range(1, 6)
		BoardFixture.opened(s)
		assert_true(bool(BattleLive.record_so_far(g).input["can_retreat"]["att"]), "precondition: it can flee")
		assert_true(bool(g.act("battle_day", _args(s))["ok"]))
		var place := Battles.place_name(g, s["hex"])
		var words := "no hex of your own to fall back to" + (" from %s" % place if place != "" else "")
		while g.live_battle != null:
			var digest := g.digest()
			assert_eq(g.act("battle_day", _args(s, "withdraw")), {"ok": false, "reason": words})
			assert_eq(g.digest(), digest)
			assert_true(bool(g.act("battle_day", _args(s))["ok"]))
		var rec := g.battle_records[0]
		assert_ne(str(rec.end["how"]), "surrendered")
		assert_eq(_stances(rec.orders), [] as Array[Dictionary], "no stance was ordered")


## The stance orders of a record's list, the plans taken out (step 4: every round records both sides' plan).
static func _stances(list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in list:
		var parts: Dictionary = (entry["orders"] as Dictionary).duplicate()
		parts.erase(BattleRecord.ORDER_PLAN)
		if not parts.is_empty():
			out.append({"day": entry["day"], "side": entry["side"], "orders": parts})
	return out


## Near home it goes home; the record keeps the order, replays with it, and both views read the stance of the day. P: a
## record without its orders; a view that reads the input's stance.
func test_an_ordered_withdrawal_goes_home_and_its_record_replays() -> void:
	var s := BoardFixture.scene(true)
	var g := BoardFixture.opened(s)
	assert_true(bool(g.act("battle_day", _args(s))["ok"]))
	assert_true(bool(g.check("battle_day", _args(s, "withdraw"))["ok"]))
	var res := g.act("battle_day", _args(s, "withdraw"))
	assert_true(bool(res["ok"]), str(res["reason"]))
	assert_eq([res["day"], res["ended"]], [2, true])
	var rec := Battles.record(g, int(res["record"]))
	assert_eq([str(rec.end["how"]), str(rec.end["cause"]), int(rec.end["winner"])], ["withdrew", "order", 1])
	assert_eq((rec.end["retreat"] as Dictionary).values(), [s["home"]])
	assert_eq(Armies.by_id(g, (s["attacker"] as Army).id).hex, s["home"])
	assert_eq(_stances(rec.orders), [{"day": 2, "side": 0, "orders": {"stance": "withdraw"}}] as Array[Dictionary])
	assert_eq(g.action_log.back()["args"]["stance"], "withdraw")
	var again := Combat.replay(g.defs.war, rec)
	assert_eq(again["frames"], rec.frames as Array)
	assert_eq(again["orders"], rec.orders as Array)
	var back := BattleRecord.from_dict(rec.to_dict())
	assert_eq(back.digest(), rec.digest())
	for day: int in [0, 1, 2]:
		var window := BattleWindowView.of(g, SAV, rec.id, day)
		assert_true(bool(window["replayed"]), "the record replays in the window")
		var att: Dictionary = window["sides"][&"attacker"]
		var word := "withdraw" if day == 2 else "attack"
		assert_eq([att["stance"], att["stance_text"]],
				[StringName(word), "Fought on: %s" % word.capitalize()], "round %d" % day)
		assert_eq(window["sides"][&"defender"]["stance"], &"hold")
	for day: int in [1, 2]:
		var old := BattleView.of(g, SAV, rec.id, day)
		var ref: String = old["sides"]["attacker"][0]
		assert_eq(old["side"][ref]["stance_text"], "Fought on: %s" % ("Withdraw" if day == 2 else "Attack"))
	var last := BattleView.of(g, SAV, rec.id)
	assert_eq(last["side"][last["sides"]["attacker"][0]]["stance_text"], "Fought on: Withdraw")
