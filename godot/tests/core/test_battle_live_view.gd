## The view of a battle still being fought (docs/architecture/battle-board-build-plan.md BB6; battle-board-build-spec.md
## R28 and its amendment): BattleView.of_live and BattleWindowView.of_live on BoardFixture's battle. Planted faults (P): a
## round of the live view that differs from the same round of the kept battle's view; a view that fights a round not fought
## yet, or draws from the game's luck; a witness given a live view; a card or a result before the end; a price that does not
## follow the war's numbers.
extends GutTest

const SAV := BoardFixture.SAV
const MLO := BoardFixture.MLO
## What a round's model holds that does not change when the battle goes on.
const SAME: Array[String] = ["hex", "day", "line_up", "replayed", "width", "ground", "signs", "strikes", "dawn", "sides"]


func _live(companies: int = 2) -> Dictionary:
	var s := BoardFixture.scene(true, companies)
	BoardFixture.opened(s)
	return s


func _round(g: Game, hex: Vector2i) -> Dictionary:
	var out := g.act("battle_day", {"hex": hex, "tag": SAV})
	assert_true(bool(out["ok"]), str(out.get("reason", "")))
	return out


## The parts of a model that a round keeps for good.
func _kept_parts(model: Dictionary) -> Dictionary:
	var out := {}
	for key: String in SAME:
		out[key] = model[key]
	return out.duplicate(true)


func test_before_round_one_it_is_the_line_up_with_nothing_drawn() -> void:
	var s := _live(4)
	var g := s["game"] as Game
	var hex: Vector2i = s["hex"]
	var luck := g.luck.world.get_state()
	var digest := g.digest()
	var model := BattleWindowView.of_live(g, SAV)
	assert_eq([model["kept"], model["id"], model["line_up"], model["day"], model["days"], model["hex"], model["replayed"]],
		[true, -1, true, 0, 0, hex, true])
	assert_eq([model["card"], model["log"], model["signs"], model["strikes"], model["result"]["text"]], [{}, [], [], [], ""])
	assert_eq(model["days_max"], g.defs.war.battle_days)
	assert_eq(model["viewer_side"], &"attacker")
	for role: StringName in BattleWindowView.ROLES:
		var side: Dictionary = model["sides"][role]
		assert_eq([side["men"], side["round"]["lost"], side["total"]["lost"], side["die"]["roll"], side["pulled_out"]],
			[side["start"], 0, 0, 0, false], String(role))
		var standing: int = (side["front_row"] as Array).filter(func(t: Dictionary) -> bool:
			return t["state"] == BattleTiles.COMPANY).size()
		assert_gt(standing, 0, "%s: its line-up stands in the lanes" % role)
	var dock := BattleView.of_live(g, SAV, hex)
	assert_eq([dock["day"], dock["index"], dock["days"], dock["log"], dock["result"]["winner"]], [0, -1, 0, [], ""])
	assert_eq([g.luck.world.get_state(), g.digest()], [luck, digest], "P: a view that draws or writes")


## P: a live round that shows another dawn, another blow or another number than the kept battle does later.
func test_every_round_reads_as_the_kept_battle_reads_it_afterwards() -> void:
	var s := _live(4)
	var g := s["game"] as Game
	var hex: Vector2i = s["hex"]
	var seen: Array[Dictionary] = [_kept_parts(BattleWindowView.of_live(g, SAV))]
	var record := -1
	while record < 0:
		var out := _round(g, hex)
		record = int(out["record"])
		if record >= 0:
			break
		var luck := g.luck.world.get_state()
		var model := BattleWindowView.of_live(g, SAV)
		assert_eq([model["day"], model["days"], model["line_up"], model["replayed"], model["card"]],
			[int(out["day"]), int(out["day"]), false, true, {}])
		assert_eq(g.luck.world.get_state(), luck, "P: a view that draws")
		assert_eq(BattleWindowView.of_live(g, SAV, 0)["line_up"], true, "the line-up can still be read")
		var r := BattleView.live_record(g, SAV, hex)
		var trace := Combat.trace_days(g.defs.war, r, r.frames.size())
		assert_eq([(trace["frames"] as Array).size(), (trace["dawns"] as Array).size()], [r.frames.size(), r.frames.size()],
			"P: a trace that fights a round to come")
		seen.append(_kept_parts(model))
	assert_gt(seen.size(), 3, "precondition: the battle lasted some rounds")
	for day: int in seen.size():
		var kept := _kept_parts(BattleWindowView.of(g, SAV, record, day))
		if day == 0:
			# The enemy's standing order is told only once a round has been fought: the kept line-up has it.
			var live: Dictionary = seen[0]["sides"][&"defender"]
			var enemy: Dictionary = kept["sides"][&"defender"]
			assert_eq([live["stance_text"], enemy["stance_text"]], ["", "Fought on: Hold"])
			for field: String in ["stance", "stance_text"]:
				enemy[field] = live[field]
		for key: String in SAME:
			assert_eq(seen[day][key], kept[key], "round %d: %s" % [day, key])
	assert_eq(BattleWindowView.of_live(g, SAV), {}, "no battle is live any more")
	assert_eq(BattleView.of_live(g, SAV, hex), {})


func test_only_a_side_and_the_watcher_of_everything_read_it() -> void:
	var s := _live()
	var g := s["game"] as Game
	var hex: Vector2i = s["hex"]
	_round(g, hex)
	for viewer: StringName in [SAV, MLO, &""]:
		assert_false(BattleWindowView.of_live(g, viewer).is_empty(), "'%s' reads it" % viewer)
		assert_eq(BattleView.of_live(g, viewer, hex)["access"], &"exact")
	assert_eq(BattleWindowView.of_live(g, &"GEN"), {}, "P: a witness given a live view")
	assert_eq(BattleView.of_live(g, &"GEN", hex), {})
	assert_eq(BattleView.of_live(g, SAV, hex + Vector2i(1, 0)), {}, "no live battle on that hex")


func test_with_no_live_battle_there_is_nothing() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	assert_eq(BattleWindowView.of_live(g, SAV), {})
	assert_eq(BattleView.of_live(g, SAV, s["hex"] as Vector2i), {})
	assert_eq(BattleWindowView.of_live(null, SAV), {})


## P: the enemy's standing order told before a blow is struck.
func test_the_enemys_standing_order_is_told_from_the_first_round_on() -> void:
	var s := BoardFixture.scene(true, 2)
	(s["defender"] as Army).standing = Army.STANDING_WITHDRAW
	var g := BoardFixture.opened(s)
	var told := func(viewer: StringName, day: int) -> Array:
		var sides: Dictionary = BattleWindowView.of_live(g, viewer, day)["sides"]
		return [sides[&"attacker"]["stance"], sides[&"attacker"]["stance_text"], sides[&"defender"]["stance"],
			sides[&"defender"]["stance_text"]]
	assert_eq(told.call(SAV, -1), [&"attack", "Fought on: Attack", &"", ""], "the attacker before round 1")
	assert_eq(told.call(MLO, -1), [&"", "", &"withdraw", "Fought on: Withdraw"], "the defender before round 1")
	assert_eq(told.call(&"", -1), [&"attack", "Fought on: Attack", &"withdraw", "Fought on: Withdraw"])
	assert_false(" | ".join(_card_lines(g)).contains("Fought on"), "nor in the enemy's hover card")
	_round(g, s["hex"])
	assert_eq(told.call(SAV, -1), [&"attack", "Fought on: Attack", &"withdraw", "Fought on: Withdraw"])


## The lines of the defender's hover card as Savoy reads it.
func _card_lines(g: Game) -> PackedStringArray:
	var card := BattleWords.of_side(BattleWindowView.of_live(g, SAV)["sides"][&"defender"])
	var out := PackedStringArray()
	for line: Array in card["lines"]:
		out.append(str(line[0]))
	return out


## P: a battle that ran out of rounds told as one side pulling out.
func test_a_battle_at_its_last_round_says_who_left_the_field() -> void:
	var s := BoardFixture.scene(true, 2)
	BoardFixture.slow(s["game"] as Game)
	var g := BoardFixture.opened(s)
	var record := -1
	while record < 0:
		record = int(_round(g, s["hex"])["record"])
	var end := Battles.record(g, record).end
	assert_eq([end["cause"], end["days"]], ["cap", g.defs.war.battle_days], "precondition: no round was left")
	var card: Dictionary = BattleWindowView.of(g, SAV, record)["card"]
	var loser: Dictionary = BattleWindowView.of(g, SAV, record)["sides"][
		BattleWindowView.ROLES[1 - int(end["winner"])]]
	assert_eq(card["how"], "The battle ran %d rounds; %s left the field" % [end["days"], loser["name"]])
	# #518: the side's hover and the sign do not say it pulled out.
	var view: Dictionary = BattleWindowView.of(g, SAV, record)
	var side: Dictionary = view["sides"][BattleWindowView.ROLES[1 - int(end["winner"])]]
	assert_true(bool(side["left_at_cap"]), "P: the loser is told as leaving at the cap")
	var hover_lines: Array = []
	for line: Array in BattleWords.of_side(side)["lines"]:
		hover_lines.append(str(line[0]))
	assert_false(hover_lines.has("Pulled out this round"), str(hover_lines))
	assert_true(hover_lines.has("Left the field: the last round was fought"), str(hover_lines))
	var leaving := 0
	for sign: Dictionary in view["signs"]:
		assert_ne(str(sign["label"]), "Pulling out", "P: a pull-out sign at the cap")
		leaving += 1 if str(sign["label"]) == "Leaving the field" else 0
	assert_eq(leaving, 1, "the sign of the side that left at the cap")


## P: a price typed into the words instead of read from the war.
func test_the_prices_are_the_wars_own() -> void:
	var s := _live()
	var g := s["game"] as Game
	g.defs.war.withdraw_pursuit_attacker_permille = 205
	g.defs.war.withdraw_morale = 300
	g.version += 1
	var prices: Dictionary = BattleWindowView.of_live(g, SAV)["prices"]
	assert_eq([prices["withdraw_attacker"], prices["withdraw_morale"], prices["withdraw"], prices["withdraw_day"]],
		[205, 300, g.defs.war.withdraw_pursuit_permille, g.defs.war.withdraw_day])


## A walk's toast names the live battle it opened.
func test_the_walks_words_name_the_battle() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	BoardFixture.slow(g)
	g.hosts_battles = true
	var army := s["attacker"] as Army
	var out := g.act("march", {"army": army.id, "goal": s["hex"], "tag": SAV})
	var walk: Dictionary = out["walk"]
	assert_true(bool(walk.get("live", false)), "precondition: the walk opened a live battle")
	var words := str(MoveWords.of(g, SAV, army.id, walk)["text"])
	assert_string_contains(words, BattleLive.live(g).name)
	var idle := Reminders.army_idle(g, SAV)
	assert_false(str(idle.get("text", "")).contains(army.name), "P: an army in a battle awaiting orders")
