## A battle fought round by round through the App headless (docs/architecture/battle-board-build-plan.md BB9 and BB9b):
## north Italy's 1480 game as Savoy, a passive world, with real pointer and key events. A march into a Milanese army
## opens the window after the army's walk, with nothing fought; End turn and Save wait in the rules' words; Enter and
## Space fight rounds and end no season; the menu opens over the window and loads or leaves; a withdrawal and an Auto
## end it on the result card; Close gives the map back; a second march opens the next window; the season report tells
## the battles. Planted faults (P): a battle decided before the window; a live battle left with no window; a season begun
## or a save written under it; a window over the menu.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const SAV := &"SAV"
const MLO := &"MLO"
const VERCELLI := Vector2i(6, 9)
const CHIVASSO := Vector2i(5, 10)

var _prev_game: Game = null
var _old_save_dir: String = ""
var _old_lock_path: String = ""


func before_each() -> void:
	Session.ai_enabled = false
	Bindings.reset_defaults()
	_prev_game = Session.game
	_old_save_dir = Session.save_dir
	_old_lock_path = RunLock.path
	Session.save_dir = "user://test_flow_battle_live_saves"
	RunLock.path = "user://test_flow_battle_live_running.lock"


func after_each() -> void:
	Session.end_game()
	for slot: String in SaveFile.SLOTS + SaveFile.AUTO_SLOTS:
		SaveFile.remove(slot, Session.save_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Session.save_dir))
	RunLock.clear()
	Session.save_dir = _old_save_dir
	RunLock.path = _old_lock_path
	Session.game = _prev_game
	Session.ai_enabled = true
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _wait_frames(frames: int = 3) -> void:
	for _i: int in range(frames):
		await get_tree().process_frame


func _wait_until(done: Callable, limit: int = 3000) -> bool:
	var frames := 0
	while not bool(done.call()) and frames < limit:
		await get_tree().process_frame
		frames += 1
	return bool(done.call())


func _app_up(reduce_motion: bool) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = false
	add_child_autofree(vp)
	var app := APP_SCENE.instantiate() as App
	app.settings_path = ""
	app.allow_tree_quit = false
	app.pause_tree_when_modal = false
	app.cli_args_override = PackedStringArray(["--new-game", "--country=SAV", "--seed=1480"])
	var s := Settings.new("macOS", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("graphics/season_change", "instant")
	s.set_value("game/season_report", "full")
	s.set_value("game/movement", "slow")
	s.set_value("game/confirm_moves", false)
	s.set_value("accessibility/reduce_motion", reduce_motion)
	app.set_settings_override(s)
	vp.add_child(app)
	assert_true(await _wait_until(func() -> bool:
		return app.map_scene() != null and app.stack().count() == 0 and not app.is_starting()), "the game is up")
	await _wait_frames(3)
	return {"vp": vp, "app": app}


func _key(vp: SubViewport, keycode: Key, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.shift_pressed = shift
		ev.pressed = pressed
		vp.push_input(ev)


## The first key of an action as the Bindings have it.
func _press(vp: SubViewport, action: StringName) -> void:
	var base := Bindings.events_for(action)[0] as InputEventKey
	for pressed: bool in [true, false]:
		var ev := base.duplicate() as InputEventKey
		ev.pressed = pressed
		vp.push_input(ev)


func _window(app: App) -> BattleWindow:
	return app.requests().war.window()


func _live_window_up(app: App) -> bool:
	return await _wait_until(func() -> bool:
		return _window(app) != null and _window(app).is_live() and app.stack().top() == _window(app), 900)


## A war begun a season ago, and two Savoyard armies, each beside a Milanese one: [[army, hex of its enemy], ...].
func _two_fronts() -> Array:
	var g := Session.game
	g.turn += 2
	WarFixture.at_war(g, SAV, MLO)
	var out: Array = []
	for home: Vector2i in [VERCELLI, CHIVASSO]:
		var army := ArmyFixture.army(g, SAV, home, 0, 6, 0)
		army.points = Allowance.full(g, army)
		army.name = "Army of front %d" % out.size()
		var enemy: Army = null
		for d: int in 6:
			var n := g.map.neighbour(home, d)
			if g.map.index_of(n) < 0 or not g.map.is_land(n) or not Armies.at(g, n).is_empty():
				continue
			enemy = ArmyFixture.army(g, MLO, n, 0, 3, 0)
			g.version += 1
			Sight.refresh(g)
			if bool(g.check("march", {"army": army.id, "goal": n, "tag": SAV})["ok"]) \
					and int(MovePreview.leg_of(g, SAV, army.id, n).get("points_after", -1)) >= 0 \
					and not (MovePreview.leg_of(g, SAV, army.id, n)["hexes"] as Array).is_empty() \
					and MovePreview.leg_of(g, SAV, army.id, n)["end"] == n:
				break
			Armies.remove(g, enemy)
			enemy = null
		assert_not_null(enemy, "precondition: an enemy one walk from %s" % home)
		if enemy != null:
			out.append([army.id, enemy.hex])
	g.version += 1
	Sight.refresh(g)
	return out


## The army selected and ordered onto the enemy.
func _attack(app: App, front: Array) -> void:
	var armies := app.map_scene().get_node("MapArmies") as MapArmies
	assert_true(armies.select_army(int(front[0])))
	assert_true(armies.command(front[1] as Vector2i))
	await _wait_frames(1)


func test_a_march_opens_the_window_before_anything_is_decided_and_the_round_is_the_players() -> void:
	var env := await _app_up(false)
	var vp := env["vp"] as SubViewport
	var app := env["app"] as App
	var fronts := _two_fronts()
	if fronts.size() < 2:
		return
	app.map_scene().get_node("MapArmies").call(&"sync")
	await _wait_frames(2)
	_key(vp, KEY_F5)
	assert_true(await _wait_until(func() -> bool: return Session.current_slot == SaveRows.QUICK_SLOT), "a save before")
	var turn := Session.game.turn
	var men := _men(int(fronts[0][0]))

	await _attack(app, fronts[0])
	var game := Session.game
	var battle := BattleLive.live(game)
	assert_not_null(battle, "the march opens a live battle")
	if battle == null:
		return
	var replay := app.requests().replay
	assert_true(replay.live_active(), "the walk plays first")
	assert_null(_window(app), "no window while the walk plays")
	assert_true(AppFlowHelpers.has_toast(app, battle.name), str(AppFlowHelpers.toasts(app)))
	assert_eq([game.battle_records.size(), game.live_battle.frames.size(), _men(int(fronts[0][0]))], [0, 0, men],
		"P: a battle decided before it is watched")
	# The map while the walk plays: the panels show, their orders are shut in the rules' words, nothing waits to be
	# decided and the army in the battle is not listed as awaiting orders.
	app.map_scene().select_hex(VERCELLI)
	await _wait_frames(2)
	assert_true(app.hud().tile_window().visible, "the tile window opens on a hex")
	app.map_scene().select_hex(battle.hex)
	await _wait_frames(2)
	assert_eq(app.hud().tile_window().shown_hex(), battle.hex)
	(app.map_scene().get_node("MapArmies") as MapArmies).select_army(int(fronts[0][0]))
	await _wait_frames(2)
	var panel_words := " | ".join(AppFlowHelpers.labels_under(app.hud().army_panel()))
	assert_string_contains(panel_words, "In battle: %s" % battle.name)
	assert_eq(Session.check("set_standing", {"army": fronts[0][0], "standing": "withdraw"}),
		{"ok": false, "reason": BattleLive.blocked(game)})
	assert_false(str(Reminders.army_idle(game, SAV).get("text", "")).contains(Armies.by_id(game, int(fronts[0][0])).name))
	assert_eq(app.requests().decisions.count(), 0)
	assert_true(replay.live_active(), "precondition: the walk still plays")
	# The menu during the walk: Save is greyed in the rules' words, and the window waits for the menu to go.
	_press(vp, &"app_menu")
	await _wait_frames(2)
	_assert_save_shut(app, battle)
	await _wait_frames(20)
	assert_null(_window(app), "P: a window over the menu")
	_key(vp, KEY_ESCAPE)
	assert_true(await _live_window_up(app), "the window opens after the walk")
	var window := _window(app)
	assert_eq([window.shown_day(), window.shown_hex(), window.fight_button().text], [0, battle.hex, "Fight round 1"])
	assert_false(replay.live_active())

	# Space and Enter fight rounds; no season ends.
	_key(vp, KEY_SPACE)
	await _wait_frames(2)
	window.advance_effects(1.0)
	assert_eq([game.live_battle.frames.size(), window.shown_day(), game.turn, Session.in_season()], [1, 1, turn, false])
	assert_false(app.requests().flow.request_end(false), "P: End turn under a live battle")
	assert_true(AppFlowHelpers.has_toast(app, BattleLive.blocked(game)), str(AppFlowHelpers.toasts(app)))
	assert_eq([app.requests().flow.state(), game.turn], [SeasonFlow.State.IDLE, turn])
	assert_false(app.requests().war.open_battle(0), "no other battle opens")
	# F5 saves nothing.
	var unsaved := Session.unsaved_actions
	_key(vp, KEY_F5)
	await _wait_frames(4)
	assert_true(AppFlowHelpers.has_toast(app, "Could not save: %s." % BattleLive.blocked(game)),
		str(AppFlowHelpers.toasts(app)))
	assert_eq(Session.unsaved_actions, unsaved, "P: a save written under a live battle")
	assert_eq(app.stack().top(), window)
	# The menu opens over the window; F9 loads from there, and the battle is gone.
	_press(vp, &"app_menu")
	await _wait_frames(2)
	_assert_save_shut(app, battle)
	_key(vp, KEY_ESCAPE)
	await _wait_frames(2)
	assert_eq(app.stack().top(), window, "Resume gives the battle back")
	_key(vp, KEY_F9)
	assert_true(await _wait_until(func() -> bool: return app.stack().top() is Confirm, 120), "the load asks")
	(app.stack().top() as Confirm).button_for(&"confirm").pressed.emit()
	assert_true(await _wait_until(func() -> bool:
		return Session.game != game and app.stack().count() == 0 and not app.is_starting() and app.map_scene() != null \
			and not app.map_scene().is_loading()), "the load works")
	await _wait_frames(5)
	assert_eq([BattleLive.live(Session.game), app.stack().count()], [null, 0], "the battle went with its game")
	assert_true(Session.game.hosts_battles)


func _assert_save_shut(app: App, battle: Battle) -> void:
	var pause := app.stack().top() as PauseMenu
	assert_not_null(pause, "the menu is up")
	if pause == null:
		return
	assert_true(pause.save_button().disabled, "P: Save offered under a live battle")
	assert_eq(pause.save_button().reason_text(), BattleLive.HELD_WORDS % battle.name)


func _men(army: int) -> int:
	var a := Armies.by_id(Session.game, army)
	var total := 0
	for u: Unit in a.units if a != null else []:
		total += u.men
	return total


func test_two_battles_one_after_another_and_the_report_afterwards() -> void:
	var env := await _app_up(true)
	var vp := env["vp"] as SubViewport
	var app := env["app"] as App
	var fronts := _two_fronts()
	if fronts.size() < 2:
		return
	app.map_scene().get_node("MapArmies").call(&"sync")
	var game := Session.game
	var turn := game.turn
	await _attack(app, fronts[0])
	assert_true(await _live_window_up(app), "with reduce motion the window opens at once")
	var window := _window(app)
	var first := BattleLive.live(game)
	_key(vp, KEY_ENTER)
	await _wait_frames(2)
	assert_eq(window.shown_day(), 1)
	if BattleLive.live(game) != null:
		assert_false(window.withdraw_button().disabled, window.withdraw_button().reason_text())
		_key(vp, KEY_W, true)
		await _wait_frames(2)
	assert_null(BattleLive.live(game), "the withdrawal ends it")
	assert_eq(game.battle_records.size(), 1)
	var record := game.battle_records[0]
	assert_eq([window.is_live(), window.shown_record(), window.result_card().visible], [false, record.id, true])
	assert_string_contains(" | ".join(window.result_card().words()), "pulled out")
	var back := Armies.by_id(game, int(fronts[0][0]))
	assert_true(back == null or back.hex != first.hex, "the army that left stands elsewhere")
	window.done_button().pressed.emit()
	assert_true(await _wait_until(func() -> bool: return app.stack().count() == 0), "Close gives the map back")
	await _wait_frames(5)
	assert_eq(app.stack().count(), 0, "P: the window comes back")

	await _attack(app, fronts[1])
	assert_true(await _live_window_up(app), "the next march opens the next window")
	var second := BattleLive.live(game)
	assert_ne(second.name, first.name)
	_key(vp, KEY_A, true)
	await _wait_frames(2)
	assert_null(BattleLive.live(game))
	_key(vp, KEY_ESCAPE)
	assert_true(await _wait_until(func() -> bool: return app.stack().count() == 0), "Esc closes the result")

	await _wait_until(func() -> bool: return Time.get_ticks_msec() > app.requests().flow.guard_until, 600)
	_key(vp, KEY_SPACE)
	assert_true(await _wait_until(func() -> bool:
		if app.stack().top() is Confirm:
			var button := (app.stack().top() as Confirm).button_for(&"report")
			if button != null:
				button.pressed.emit()
		return app.stack().top() is SeasonReport, 6000), "End turn works again, to the report")
	assert_eq(game.turn, turn + 1)
	var words := " | ".join(AppFlowHelpers.labels_under(app.stack().top()))
	for name: String in [first.name, second.name]:
		assert_string_contains(words, name.get_slice(",", 0))


func test_the_main_menu_is_reached_from_a_live_battle() -> void:
	var env := await _app_up(true)
	var vp := env["vp"] as SubViewport
	var app := env["app"] as App
	var fronts := _two_fronts()
	if fronts.is_empty():
		return
	app.map_scene().get_node("MapArmies").call(&"sync")
	await _attack(app, fronts[0])
	assert_true(await _live_window_up(app))
	# Esc asks; No goes back.
	_key(vp, KEY_ESCAPE)
	assert_true(await _wait_until(func() -> bool: return app.stack().top() is Confirm, 60), "Esc asks")
	_key(vp, KEY_ESCAPE)
	assert_true(await _wait_until(func() -> bool: return app.stack().top() == _window(app), 60))
	assert_not_null(BattleLive.live(Session.game))
	_press(vp, &"app_menu")
	await _wait_frames(2)
	(app.stack().top() as PauseMenu).main_menu_button().pressed.emit()
	await _wait_frames(2)
	(app.stack().top() as Confirm).button_for(&"confirm").pressed.emit()
	assert_true(await _wait_until(func() -> bool:
		return Session.game == null and app.stack().top() != null and app.stack().top().screen_id == &"main_menu"))
	await _wait_frames(5)
	assert_eq(app.stack().count(), 1, "P: a battle window over the main menu")


## Esc skips the walk that led to the battle; a study opened during the walk gives way to the window.
func test_the_window_comes_over_a_study_opened_during_the_walk() -> void:
	var env := await _app_up(false)
	var vp := env["vp"] as SubViewport
	var app := env["app"] as App
	var fronts := _two_fronts()
	if fronts.is_empty():
		return
	app.map_scene().get_node("MapArmies").call(&"sync")
	await _attack(app, fronts[0])
	assert_true(app.requests().replay.live_active())
	_press(vp, &"game_study")
	assert_true(await _live_window_up(app), "the window opens")
	assert_false(app.stack().has_screen(&"study"), "the study closed")
