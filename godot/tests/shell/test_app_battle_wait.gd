## The End season that waits at the player's battles (docs/architecture/battle-board-build-plan.md BB7; spec R44, R47)
## through the real App in the ROOT window, so a modal screen pauses the tree as it does for a player: north Italy's 1480
## game as Savoy, a computer whose only order is one march at once into a Savoyard army, and a standing march of Savoy's
## onto a Milanese army, so two battles wait in the battles phase; real key events. Planted faults (P): a battle decided
## before its window; a window over the question; a season that goes on under a live battle or its result card; a second
## question in one season; a save written in the wait; a question or a window left over another game or the main menu; an
## End season that stays refused after a wait was left.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const SAV := &"SAV"
const MLO := &"MLO"
const KEY := AutoBattlesAsk.SETTING
## The shell's clock step per frame waited (SimClock.step_s): a round's effects, the guard and the walks take the same
## number of frames on a fast machine as on a slow one.
const FRAME_S := 1.0 / 60.0

var _app: App = null
var _old: Array = []
var _root_old: Array = []


func before_each() -> void:
	SimClock.reset()
	SimClock.step_s = FRAME_S
	var root := get_tree().root
	_root_old = [root.theme, root.content_scale_factor, root.content_scale_size, root.size, Engine.max_fps,
		get_tree().auto_accept_quit, Session.game]
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_battle_wait_saves"
	RunLock.path = "user://test_battle_wait_running.lock"
	Session.ai_enabled = false
	Bindings.reset_defaults()


func after_each() -> void:
	SimClock.step_s = -1.0
	if _app != null:
		_app.free()
		_app = null
	get_tree().paused = false
	Session.end_game()
	for slot: String in SaveFile.SLOTS + SaveFile.AUTO_SLOTS:
		SaveFile.remove(slot, Session.save_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Session.save_dir))
	RunLock.clear()
	Session.save_dir = _old[0]
	RunLock.path = _old[1]
	Session.ai_enabled = _old[2]
	var root := get_tree().root
	root.theme = _root_old[0]
	root.content_scale_factor = _root_old[1]
	root.content_scale_size = _root_old[2]
	root.size = _root_old[3]
	Engine.max_fps = _root_old[4]
	get_tree().auto_accept_quit = _root_old[5]
	Session.game = _root_old[6]
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _frames(count: int = 3) -> void:
	for _i: int in count:
		SimClock.tick()
		await get_tree().process_frame


func _until(done: Callable, limit: int = 3000) -> bool:
	var frames := 0
	while not bool(done.call()) and frames < limit:
		SimClock.tick()
		await get_tree().process_frame
		frames += 1
	return bool(done.call())


func _up(answer: String = "ask", report: String = "off") -> bool:
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.use_run_lock = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=SAV", "--seed=1480"])
	var s := Settings.new("Windows", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("game/season_report", report)
	s.set_value("graphics/season_change", "instant")
	s.set_value("game/movement", "slow")
	s.set_value("game/confirm_moves", false)
	s.set_value("accessibility/reduce_motion", false)
	s.set_value(KEY, answer)
	_app.set_settings_override(s)
	get_tree().root.add_child(_app)
	var ready := await _until(func() -> bool:
		return _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting())
	assert_true(ready, "the game is up")
	await _frames()
	return ready


## Two battles for the season to come: Savoy's army of front 0 has a standing march onto its enemy, and the computer's one
## order sends the enemy of front 1 at once into Savoy's army. {} (and a failure) when the map gives no two fronts.
## Returns {mine (the army marching), mine_at (its enemy's hex), theirs (the Milanese attacker), theirs_at (Savoy's army),
## from (where the attacker stands)}.
func _arm() -> Dictionary:
	var fronts := AppFlowHelpers.two_fronts()
	assert_eq(fronts.size(), 2, "precondition: an enemy one walk from each army")
	if fronts.size() < 2:
		return {}
	var g := Session.game
	var marching := Armies.by_id(g, int(fronts[0][0]))
	assert_true(MovesFixture.standing(g, marching, fronts[0][1]), "a standing march onto the enemy")
	var held := Armies.by_id(g, int(fronts[1][0]))
	var attacker := Armies.at(g, fronts[1][1])[0]
	attacker.points = Allowance.full(g, attacker)
	var orders := SeasonWaitFixture.Orders.new()
	orders.list = [["march", {"army": attacker.id, "goal": held.hex, "tag": MLO}]]
	g.orders = orders
	var out := {"mine": marching.id, "mine_at": fronts[0][1], "theirs": attacker.id, "theirs_at": held.hex,
		"from": attacker.hex}
	g.version += 1
	(_app.map_scene().get_node("MapArmies") as MapArmies).sync()
	await _frames()
	return out


func _flow() -> SeasonFlow:
	return _app.requests().flow


func _window() -> BattleWindow:
	return _app.requests().war.window()


func _top() -> Screen:
	return _app.stack().top()


func _top_id() -> StringName:
	return _top().screen_id if _top() != null else &""


func _key(keycode: Key, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.shift_pressed = shift
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


func _press(action: StringName) -> void:
	var base := Bindings.events_for(action)[0] as InputEventKey
	for pressed: bool in [true, false]:
		var ev := base.duplicate() as InputEventKey
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


## Space on the map: the season begins (after the guard of a report just closed).
func _end_season() -> void:
	await _until(func() -> bool: return SimClock.msec() >= _flow().guard_until, 600)
	await _key(KEY_SPACE)


func _question_up() -> AutoBattlesAsk:
	assert_true(await _until(func() -> bool: return _top() is AutoBattlesAsk, 1500), "the question: top %s" % _top_id())
	await _frames()
	return _top() as AutoBattlesAsk


func _live_window() -> BattleWindow:
	var up := await _until(func() -> bool:
		return _window() != null and _window().is_live() and _top() == _window(), 1500)
	assert_true(up, "the live window is up: top %s, state %d" % [_top_id(), _flow().state()])
	await _frames()
	return _window()


## The season is over: its replay skipped, nothing left up.
func _season_over() -> void:
	assert_true(await _until(func() -> bool:
		return _flow().state() != SeasonFlow.State.RUNNING and _flow().state() != SeasonFlow.State.BATTLE, 1500),
		"the season ends: state %d, top %s" % [_flow().state(), _top_id()])
	if _flow().state() == SeasonFlow.State.REPLAY:
		await _key(KEY_SPACE)
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.IDLE, 600),
		"idle: state %d, top %s" % [_flow().state(), _top_id()])
	await _frames()


## Nothing of a wait is left: IDLE, no season, no screen but `screens`, and End season runs a whole season.
func _assert_a_clean_season(words: String) -> void:
	await _frames(5)
	assert_eq([_flow().state(), Session.in_season(), BattleLive.blocked(Session.game), _app.stack().count(),
		_flow().question_pending(), _app.requests().decisions.count()],
		[SeasonFlow.State.IDLE, false, "", 0, false, 0], "P: %s: something is left of the wait" % words)
	assert_false(_app.hud().date_end().is_busy(), "%s: the date is not busy" % words)
	var turn := Session.game.turn
	Session.game.orders = null  # the fixture's order is spent
	await _end_season()
	assert_true(await _until(func() -> bool:
		if _top() is AutoBattlesAsk:
			(_top() as AutoBattlesAsk).button_for(AutoBattlesAsk.YES).pressed.emit()
		return Session.game.turn == turn + 1 and not Session.in_season(), 1500),
		"P: %s: End season stays refused or stuck (state %d, top %s)" % [words, _flow().state(), _top_id()])
	await _season_over()


func test_no_stops_the_season_at_each_battle_before_it_is_decided() -> void:
	if not await _up("ask", "full"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var game := Session.game
	var turn := game.turn
	var records := game.battle_records.size()
	await _end_season()
	var ask := await _question_up()
	if ask == null:
		return
	assert_true(get_tree().paused, "precondition: the question pauses the tree")
	assert_eq([ask.sheet().title, _flow().state(), _window()],
		["Fight your 2 battles automatically?", SeasonFlow.State.BATTLE, null], "P: a window over the question")
	assert_eq([game.battle_records.size(), game.live_battle.frames.size()],
		[records, 0], "P: a battle decided before it is watched")
	assert_false(_app.requests().replay.active(), "P: the season's moves play before the fight")
	assert_eq(Armies.by_id(game, int(s["theirs"])).hex, s["theirs_at"], "the attacker stands on the battle hex")
	await _frames(20)
	assert_eq(_window(), null, "P: the window comes over the question by itself")
	assert_eq(get_tree().root.gui_get_focus_owner(), ask.button_for(AutoBattlesAsk.NO))
	await _key(KEY_SPACE)  # No

	var window := await _live_window()
	var first := BattleLive.live(game)
	assert_eq([window.shown_day(), window.fight_button().text, _app.stack().count()], [0, "Fight round 1", 1])
	assert_true(get_tree().paused)
	assert_eq(_app.settings().get_value(KEY), "ask", "no box, nothing kept")
	# The wait refuses the rest in the rules' words.
	var words := BattleLive.blocked(game)
	assert_eq(Session.check("set_tax", {"level": 1}), {"ok": false, "reason": words})
	assert_eq(Session.save_game("1"), words, "P: a save written in the wait")
	assert_false(_flow().request_end(), "End season is refused")
	assert_true(AppFlowHelpers.has_toast(_app, words + "."), str(AppFlowHelpers.toasts(_app)))
	await _press(&"app_menu")
	var pause := _top() as PauseMenu
	assert_not_null(pause, "the menu opens over the window")
	assert_true(pause.save_button().disabled, "P: Save offered in the wait")
	assert_eq(pause.save_button().reason_text(), words)
	await _key(KEY_F5)
	assert_eq(Session.current_slot, "", "P: F5 saved in the wait")
	await _key(KEY_ESCAPE)
	assert_eq(_top(), window)
	# Esc asks about this battle; No goes back.
	await _key(KEY_ESCAPE)
	assert_not_null(window.question(), "Esc asks to fight the rest")
	await _key(KEY_ESCAPE)
	assert_eq(_top(), window)
	# Round by round: the season stands still.
	var rounds := 0
	while BattleLive.live(game) == first and rounds < 40:
		await _key(KEY_ENTER)
		await _frames(50)
		rounds += 1
	assert_null(BattleLive.live(game), "fought to its end")
	assert_eq(game.battle_records.size(), records + 1)
	await _frames(30)
	assert_eq([_top(), window.result_card().visible, _flow().state(), game.turn, Session.in_season()],
		[window, true, SeasonFlow.State.BATTLE, turn, true], "P: the season goes on under the result card")
	assert_eq(Session.save_game("1"), SeasonBattles.WAIT_WORDS, "P: a save between the battle and the way on")
	await _key(KEY_ESCAPE)  # Close

	window = await _live_window()
	var second := BattleLive.live(game)
	assert_not_null(second, "the next battle")
	if second == null:
		return
	assert_ne(second.name, first.name)
	assert_eq(_app.stack().count(), 1, "P: a second question in one season")
	await _key(KEY_A, true)
	assert_eq([BattleLive.live(game), _flow().state(), game.turn], [null, SeasonFlow.State.BATTLE, turn])
	window.done_button().pressed.emit()
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.REPLAY, 600),
		"the season runs on to its moves: state %d, top %s" % [_flow().state(), _top_id()])
	assert_eq([game.turn, game.battle_records.size()], [turn + 1, records + 2])
	await _key(KEY_SPACE)
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.IDLE and _app.stack().count() == 0, 600), "the season ends with no report (#523)")
	await _key(KEY_J)
	assert_true(await _until(func() -> bool: return _top() is SeasonReport, 600), "J opens the report")
	var report := " | ".join(AppFlowHelpers.labels_under(_top()))
	for name: String in [first.name, second.name]:
		assert_string_contains(report, name.get_slice(",", 0))


func test_yes_fights_them_all_and_shows_no_window() -> void:
	if not await _up():
		return
	if (await _arm()).is_empty():
		return
	var game := Session.game
	var turn := game.turn
	var records := game.battle_records.size()
	var windows: Array[Screen] = []
	_app.stack().changed.connect(func() -> void:
		if _window() != null:
			windows.append(_window()))
	await _end_season()
	var ask := await _question_up()
	if ask == null:
		return
	ask.box().button_pressed = true
	ask.button_for(AutoBattlesAsk.YES).pressed.emit()
	await _season_over()
	assert_eq([game.turn, game.battle_records.size(), windows.size(), _app.stack().count()],
		[turn + 1, records + 2, 0, 0], "P: a window after Yes")
	assert_eq(_app.settings().get_value(KEY), "auto", "the box keeps the answer")


func test_the_setting_auto_never_stops_and_board_asks_nothing() -> void:
	if not await _up("auto"):
		return
	if (await _arm()).is_empty():
		return
	var game := Session.game
	var turn := game.turn
	var records := game.battle_records.size()
	var states: Array[int] = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end_season()
	await _season_over()
	assert_eq([game.turn, game.battle_records.size(), states.has(SeasonFlow.State.BATTLE)], [turn + 1, records + 2, false])
	assert_true(game.action_log.any(func(r: Dictionary) -> bool: return r.get("hosted", false) == true),
		"the computer's attack still waited for the battles phase")
	# "board": the window at once, with no question.
	_app.settings().set_value(KEY, "board")
	if (await _arm()).is_empty():
		return
	turn = game.turn
	await _end_season()
	var window := await _live_window()
	assert_eq([_app.stack().count(), game.turn], [1, turn], "P: a question with the setting board")
	await _key(KEY_A, true)
	await _key(KEY_ESCAPE)
	await _live_window()
	await _key(KEY_A, true)
	await _key(KEY_ESCAPE)
	await _season_over()
	assert_eq(game.turn, turn + 1)


func test_the_question_waits_for_the_menu_and_esc_leaves_the_battle_to_the_window() -> void:
	if not await _up():
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	await _press(&"app_menu")
	assert_eq(_top_id(), &"pause_menu", "precondition: the menu opened while the countries moved")
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.BATTLE, 1500))
	await _frames(20)
	assert_eq([_top_id(), _app.stack().count()], [&"pause_menu", 1], "P: a question or a window over the menu")
	await _key(KEY_ESCAPE)
	var ask := await _question_up()
	if ask == null:
		return
	await _press(&"app_menu")
	assert_eq(_top_id(), &"pause_menu", "the menu opens over the question")
	await _key(KEY_ESCAPE)
	assert_eq(_top(), ask)
	ask.box().button_pressed = true
	await _key(KEY_ESCAPE)
	var window := await _live_window()
	assert_eq([_app.stack().count(), Session.game.live_battle.frames.size(), _app.settings().get_value(KEY)],
		[1, 0, "ask"], "Esc fights nothing and keeps nothing")
	assert_not_null(window)


## The study opened while the countries moved gives way to the question.
func test_the_study_gives_way_to_the_question() -> void:
	if not await _up():
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	await _press(&"game_study")
	assert_eq(_top_id(), &"study", "precondition")
	var ask := await _question_up()
	assert_false(_app.stack().has_screen(&"study"), "the study closed")
	assert_eq(_app.stack().count(), 1)
	assert_not_null(ask)


## The window stops the map's clock, so a selected army lost in a battle fought there must be let go at once: no ring,
## no panel and no token of it under the result card.
func test_a_selected_army_lost_in_the_window_is_let_go_at_once() -> void:
	if not await _up("board"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var game := Session.game
	var doomed := Armies.at(game, s["theirs_at"])[0]  # Savoy's army the computer attacks, down to one man
	doomed.units.resize(1)
	doomed.units[0].men = 1
	game.version += 1
	var armies := _app.map_scene().get_node("MapArmies") as MapArmies
	armies.sync()
	assert_true(armies.select_army(doomed.id), "precondition: selected")
	var id := doomed.id
	var hex := doomed.hex
	await _end_season()
	var window := await _live_window()
	await _key(KEY_A, true)
	if Armies.by_id(game, id) != null:  # the other battle came first
		await _key(KEY_ESCAPE)
		window = await _live_window()
		await _key(KEY_A, true)
	assert_null(Armies.by_id(game, id), "precondition: the selected army is lost")
	assert_eq([_top(), get_tree().paused], [window, true], "precondition: its window is still up")
	assert_eq([armies.selected_army(), _app.hud().army_panel().visible, armies.tokens().token_at(hex, SAV)],
		[-1, false, null], "P: the lost army stays selected under the window")


## The setting changed as Options writes it, from the menu.
func _choose(value: String) -> void:
	_app.settings().set_value(KEY, value)


func test_auto_chosen_while_the_countries_move_holds_at_once() -> void:
	if not await _up():
		return
	if (await _arm()).is_empty():
		return
	var game := Session.game
	var records := game.battle_records.size()
	var states: Array[int] = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end_season()
	assert_eq(_flow().state(), SeasonFlow.State.RUNNING, "precondition: the countries move")
	_choose("auto")
	var rig := _app.map_scene().camera_rig()
	rig.look_at(Vector2.ZERO, 1.0, true)
	var panned := _app.map_scene().camera().position
	await _season_over()
	assert_eq([game.battle_records.size(), states.has(SeasonFlow.State.BATTLE)], [records + 2, false],
		"P: a stop although the setting is auto")
	assert_eq(_app.map_scene().camera().position, panned, "P: a view put back with no battle window to move it")


func test_board_chosen_while_the_countries_move_stops_an_auto_season() -> void:
	if not await _up("auto"):
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	assert_eq(_flow().state(), SeasonFlow.State.RUNNING, "precondition: the countries move")
	_choose("board")
	await _live_window()
	assert_eq(_app.stack().count(), 1, "P: a question with the setting board")


## Under the menu, the question not yet up: auto fights without one. Under the question: board takes it away.
func test_a_setting_chosen_while_the_question_waits_or_is_up_holds_at_once() -> void:
	if not await _up():
		return
	if (await _arm()).is_empty():
		return
	var game := Session.game
	var records := game.battle_records.size()
	await _end_season()
	await _press(&"app_menu")
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.BATTLE, 1500))
	assert_true(_flow().question_pending(), "precondition: the question waits for the menu")
	_choose("auto")
	assert_true(await _until(func() -> bool: return game.battle_records.size() == records + 2, 1500),
		"P: auto leaves the battle waiting: state %d" % _flow().state())
	assert_eq([_top_id(), _app.stack().count(), _window()], [&"pause_menu", 1, null], "no question and no window")
	await _key(KEY_ESCAPE)
	await _season_over()

	_choose("ask")
	if (await _arm()).is_empty():
		return
	await _end_season()
	var ask := await _question_up()
	if ask == null:
		return
	_choose("board")
	var window := await _live_window()
	assert_eq([_app.stack().count(), window.shown_day()], [1, 0], "P: the question stays with the setting board")


func test_auto_chosen_at_the_first_battle_asks_for_no_second_window() -> void:
	if not await _up("board"):
		return
	if (await _arm()).is_empty():
		return
	var game := Session.game
	var records := game.battle_records.size()
	await _end_season()
	var window := await _live_window()
	_choose("auto")
	await _frames(5)
	assert_true(window.is_live(), "the open window is left to the player")
	await _key(KEY_A, true)
	var windows: Array[Screen] = []
	_app.stack().changed.connect(func() -> void:
		if _window() != null and _window().is_live():
			windows.append(_window()))
	window.done_button().pressed.emit()
	await _season_over()
	assert_eq([game.battle_records.size(), windows.size()], [records + 2, 0], "P: a second window with the setting auto")


## A window on an old battle, opened while the countries move, goes when the season stops.
func test_an_old_battles_window_goes_when_the_season_stops() -> void:
	if not await _up("auto"):
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	await _season_over()
	_choose("ask")
	if (await _arm()).is_empty():
		return
	var game := Session.game
	var turn := game.turn
	await _end_season()
	_app.context().request(&"battle", {"record": game.battle_records[0].id})
	await _frames()
	assert_eq([_flow().state(), _window() != null and not _window().is_live()], [SeasonFlow.State.RUNNING, true],
		"precondition: an old battle's window while the countries move")
	var ask := await _question_up()
	if ask == null:
		return
	assert_eq([_window(), _app.stack().count()], [null, 1], "P: the old window stays under the question")
	ask.button_for(AutoBattlesAsk.YES).pressed.emit()
	await _season_over()
	assert_eq(game.turn, turn + 1, "P: the season waits behind the old window")


## The battle windows move the camera; the season's replay (the stops' replays play where the camera stands), timed by what is
## in view, starts from the view at End season.
func test_the_replay_starts_from_the_view_at_end_season() -> void:
	if not await _up("board"):
		return
	if (await _arm()).is_empty():
		return
	var scene := _app.map_scene()
	scene.camera_rig().look_at(scene.view().centre_of(Vector2i(6, 9)), 1.0, true)  # the marches are in view
	await _frames()
	var before := [scene.camera().position, scene.camera().zoom]
	var at_replay: Array = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void:
		if state == SeasonFlow.State.REPLAY and not Session.in_season():  # the season's own, not a stop's
			at_replay.append([scene.camera().position, scene.camera().zoom]))
	await _end_season()
	for i: int in 2:
		var window := await _live_window()
		assert_ne([scene.camera().position, scene.camera().zoom], before, "precondition: the window moved the camera")
		await _key(KEY_A, true)
		window.done_button().pressed.emit()
		await _frames()
	await _season_over()
	assert_eq(at_replay, [before], "P: the replay starts beside the last battle")
	assert_eq([scene.camera().position, scene.camera().zoom], before, "and the view stays there")


## The main menu from the question, from the live window and from the result card; then a new game ends its season.
func test_the_main_menu_leaves_a_waiting_season_clean() -> void:
	if not await _up():
		return
	for from: String in ["question", "window", "result"]:
		if (await _arm()).is_empty():
			return
		await _end_season()
		var ask := await _question_up()
		if ask == null:
			return
		if from != "question":
			ask.button_for(AutoBattlesAsk.NO).pressed.emit()
			await _live_window()
		if from == "result":
			await _key(KEY_A, true)
		await _press(&"app_menu")
		assert_eq(_top_id(), &"pause_menu", from)
		(_top() as PauseMenu).main_menu_button().pressed.emit()
		await _frames()
		if _top_id() == &"confirm":
			(_top() as Confirm).button_for(&"confirm").pressed.emit()
		assert_true(await _until(func() -> bool: return Session.game == null and _top_id() == &"main_menu"), from)
		await _frames(10)
		assert_eq([_app.stack().count(), _flow().state(), Session.in_season(), _flow().question_pending()],
			[1, SeasonFlow.State.IDLE, false, false], "P: %s: something over the main menu" % from)
		_app.context().request(&"new_game", {"scenario": "north_italy_1480", "seed": 1480, "country": SAV})
		assert_true(await _until(func() -> bool:
			return _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting()), "a new game")
		await _frames()
		assert_false(_app.hud().busy_pill().visible, "%s: no pill of the old season" % from)
		await _assert_a_clean_season("after the menu from the " + from)


## F9 from the question, from the live window and from the result card gives the saved game, free.
func test_a_load_leaves_a_waiting_season_clean() -> void:
	if not await _up():
		return
	await _key(KEY_F5)
	assert_true(await _until(func() -> bool: return Session.current_slot == SaveRows.QUICK_SLOT), "a save before")
	var saved := Session.game.digest()
	for from: String in ["question", "window", "result"]:
		if (await _arm()).is_empty():
			return
		var game := Session.game
		await _end_season()
		var ask := await _question_up()
		if ask == null:
			return
		if from != "question":
			ask.button_for(AutoBattlesAsk.NO).pressed.emit()
			await _live_window()
		if from == "result":
			await _key(KEY_A, true)
		await _key(KEY_F9)
		if _top_id() == &"confirm":
			(_top() as Confirm).button_for(&"confirm").pressed.emit()
		assert_true(await _until(func() -> bool:
			return Session.game != game and _app.stack().count() == 0 and not _app.is_starting() \
				and _app.map_scene() != null and not _app.map_scene().is_loading()), "%s: the load works" % from)
		await _frames(10)
		assert_eq(Session.game.digest(), saved, "%s: the saved game" % from)
		assert_false(_app.hud().busy_pill().visible, "%s: no pill of the old season" % from)
		await _assert_a_clean_season("after a load from the " + from)
		_app.context().request(&"load", {"slot": SaveRows.QUICK_SLOT})
		assert_true(await _until(func() -> bool:
			return not _app.is_starting() and _app.map_scene() != null and not _app.map_scene().is_loading() \
				and _app.stack().count() == 0))
		await _frames(5)
