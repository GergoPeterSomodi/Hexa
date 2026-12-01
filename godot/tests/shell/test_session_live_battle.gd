## The shell's door and the live battle (docs/architecture/battle-board-build-plan.md BB4, BB9): every game Session starts,
## new or loaded, hosts battles; it drains battle_live and battle_day as Events signals, and a save is refused in the
## battle's words until the battle ends. Headless; the saves go to a temporary folder.
extends GutTest

var _heard: Array = []
var _save_dir := ""
var _kept_dir := ""


func before_each() -> void:
	_heard = []
	_kept_dir = Session.save_dir
	_save_dir = "user://test_session_live_%d/" % Time.get_ticks_usec()
	Session.save_dir = _save_dir
	Events.battle_live.connect(_on_live)
	Events.battle_day_fought.connect(_on_day)


func after_each() -> void:
	Events.battle_live.disconnect(_on_live)
	Events.battle_day_fought.disconnect(_on_day)
	Session.end_game()
	Session.save_dir = _kept_dir
	if DirAccess.dir_exists_absolute(_save_dir):
		for f: String in DirAccess.get_files_at(_save_dir):
			DirAccess.remove_absolute(_save_dir + f)
		DirAccess.remove_absolute(_save_dir)


func _on_live(hex: Vector2i) -> void:
	_heard.append(["live", hex])


func _on_day(hex: Vector2i, day: int) -> void:
	_heard.append(["day", hex, day])


## P: a new game, or a loaded one, that fights the player's battle at once (hosting not set, or taken from the save).
func test_every_game_session_starts_hosts_battles() -> void:
	assert_eq(Session.new_scenario("north_italy_1480", 5, &"GEN"), "")
	assert_true(Session.game.hosts_battles, "a new game")
	assert_eq(Session.save_game("1"), "")
	Session.end_game()
	assert_eq(Session.load_game("1"), "")
	assert_true(Session.game.hosts_battles, "a loaded one")


## P: a signal not emitted; a save written during a live battle; the actions refused to the player's own tag.
func test_the_rounds_are_heard_and_the_save_waits() -> void:
	var s := BoardFixture.scene(true)
	var g := s["game"] as Game
	BoardFixture.slow(g)
	Session.start_game(g)
	var verdict := Session.act("march", {"army": (s["attacker"] as Army).id, "goal": s["hex"]})
	assert_true(bool(verdict["ok"]), str(verdict.get("reason", "")))
	assert_eq(_heard, [["live", s["hex"]]])
	var words := BattleLive.blocked(g)
	assert_ne(words, "")
	assert_eq(Session.save_game("1"), words)
	assert_eq(Session.end_season_check(), {"ok": false, "reason": words})
	assert_eq(Session.begin_season(), {"ok": false, "reason": words})
	assert_false(Session.dev_money(&"SAV", 10))
	var h := s["home"] as Vector2i
	var ctx := ShellContext.new(Settings.new(), null)
	for line: String in ["money 10 SAV", "goods iron 1 SAV", "people %d %d 100" % [h.x, h.y], "barracks %d %d" % [h.x, h.y],
			"muster", "give %d %d SAV" % [h.x, h.y], "end", "march %d %d %d" % [(s["attacker"] as Army).id, h.x, h.y]]:
		assert_eq(DevCommands.run(line, ctx), "Refused: %s" % words, "P: the console's words for '%s'" % line)
	assert_true(bool(Session.act("battle_day", {"hex": s["hex"]})["ok"]), "the tag is the player's")
	assert_eq(_heard, [["live", s["hex"]], ["day", s["hex"], 1]])
	assert_true(bool(Session.act("battle_auto", {"hex": s["hex"]})["ok"]))
	assert_eq(_heard.size(), 1 + g.battle_records[0].frames.size())
	assert_eq(Session.save_game("1"), "")


## A season begun with a hook waits at the player's battle: only that battle's actions pass, the rest and the save are
## refused in the rules' words, and finish_season goes on once it is fought. P: finish_season looping on a waiting
## battle; a phase passed over; another action let through the wait; a season without a hook that stops.
func test_a_season_begun_with_a_hook_waits_at_the_battle() -> void:
	Session.ai_enabled = false
	var g := SeasonWaitFixture.field([&"SAV"])["game"] as Game
	Session.start_game(g)
	var turn := g.turn
	assert_true(bool(Session.begin_season(BattleHook.new())["ok"]))
	Session.step_orders(INF)
	assert_false(Session.battle_wait(), "not before the battles phase")
	Session.finish_season()
	assert_eq([Session.battle_wait(), Session.battle_to_fight(), Session.in_season(), g.turn], [true, true, true, turn])
	var words := BattleLive.blocked(g)
	assert_string_starts_with(words, "Finish the ")
	var hex := BattleLive.live(g).hex
	var logged := g.action_log.size()
	assert_false(Session.finish_step(), "the step waits")
	assert_eq(g.action_log.size(), logged, "P: a step that does something while the battle waits")
	assert_eq(Session.check("set_tax", {"level": 1}), {"ok": false, "reason": words})
	assert_eq(Session.act("set_tax", {"level": 1}), {"ok": false, "reason": words})
	assert_eq(Session.save_game("1"), words)
	assert_eq(Session.begin_season(), {"ok": false, "reason": words})
	assert_true(bool(Session.check("battle_day", {"hex": hex})["ok"]))
	assert_true(bool(Session.act("battle_day", {"hex": hex})["ok"]))
	if Session.battle_to_fight():
		assert_true(bool(Session.act("battle_auto", {"hex": hex})["ok"]))
	assert_eq([Session.battle_wait(), Session.battle_to_fight()], [true, false], "fought, and not gone on")
	assert_eq(Session.act("battle_auto", {"hex": hex}), {"ok": false, "reason": SeasonBattles.WAIT_WORDS})
	assert_eq(Session.fight_season_battles(), {"ok": false, "reason": SeasonBattles.NO_BATTLE_WAITS})
	assert_eq(Session.save_game("1"), SeasonBattles.WAIT_WORDS)
	Session.finish_season()
	assert_eq([Session.battle_wait(), Session.in_season(), g.turn], [false, false, turn + 1])
	assert_eq(Session.save_game("1"), "")
	Session.ai_enabled = true


func test_a_season_without_a_hook_never_stops_and_a_new_game_drops_a_wait() -> void:
	Session.ai_enabled = false
	var g := SeasonWaitFixture.field([&"SAV"])["game"] as Game
	Session.start_game(g)
	assert_true(bool(Session.end_season()["ok"]))
	assert_eq([Session.in_season(), g.battle_records.size()], [false, 1])
	var waiting := SeasonWaitFixture.field([&"SAV"])["game"] as Game
	Session.start_game(waiting)
	Session.begin_season(BattleHook.new())
	Session.step_orders(INF)
	Session.finish_season()
	assert_true(Session.battle_to_fight(), "precondition")
	assert_eq(Session.new_scenario("north_italy_1480", 5, &"GEN"), "")
	assert_eq([Session.in_season(), Session.battle_wait()], [false, false])
	var turn := Session.game.turn
	assert_true(bool(Session.end_season()["ok"]))
	assert_eq(Session.game.turn, turn + 1, "the new game's season starts at its first step")
	Session.ai_enabled = true

