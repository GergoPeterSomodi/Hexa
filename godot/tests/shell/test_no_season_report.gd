## #523: End turn plays the season and the next one begins at once. No season report screen opens by itself: a toast says how
## the season went ("J: the report"), and J still opens the report on demand. A war declared on the player keeps its own Confirm.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")

var _prev_game: Game = null
var _old_save_dir: String = ""
var _old_lock_path: String = ""


func before_each() -> void:
	Session.ai_enabled = false
	Bindings.reset_defaults()
	_prev_game = Session.game
	_old_save_dir = Session.save_dir
	_old_lock_path = RunLock.path
	Session.save_dir = "user://test_no_report_saves"
	RunLock.path = "user://test_no_report_running.lock"


func after_each() -> void:
	for slot: String in SaveFile.SLOTS + SaveFile.AUTO_SLOTS:
		SaveFile.remove(slot, Session.save_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Session.save_dir))
	RunLock.clear()
	Session.save_dir = _old_save_dir
	RunLock.path = _old_lock_path
	Session.game = _prev_game
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _wait_until(done: Callable, limit: int = 3000) -> bool:
	var frames := 0
	while not bool(done.call()) and frames < limit:
		await get_tree().process_frame
		frames += 1
	return bool(done.call())


func _key(vp: SubViewport, keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.pressed = pressed
		vp.push_input(ev)


func _genoa_app() -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = false
	add_child_autofree(vp)
	var app := APP_SCENE.instantiate() as App
	app.settings_path = ""
	app.allow_tree_quit = false
	app.pause_tree_when_modal = false
	app.cli_args_override = PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"])
	var s := Settings.new("macOS", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("graphics/season_change", "instant")
	app.set_settings_override(s)
	vp.add_child(app)
	assert_true(await _wait_until(func() -> bool: return app.map_scene() != null and app.stack().count() == 0 and not app.is_starting()), "the game is up")
	await get_tree().process_frame
	return {"vp": vp, "app": app}


func test_end_turn_leaves_no_screen_open_and_the_next_season_starts() -> void:
	var env := await _genoa_app()
	var vp := env["vp"] as SubViewport
	var app := env["app"] as App
	var turn := Session.game.turn
	_key(vp, KEY_SPACE)
	assert_true(await _wait_until(func() -> bool: return AppFlowHelpers.season_settled(app, turn)), "the season ends and nothing is open")
	assert_eq(Session.game.turn, turn + 1, "the next season has begun")
	assert_eq(app.stack().count(), 0, "no screen is open")
	assert_false(app.stack().has_screen(&"season_report"), "in particular no season report")
	assert_eq(app.requests().flow.state(), SeasonFlow.State.IDLE)
	assert_true(AppFlowHelpers.has_toast(app, "J: the report"), "a toast says how the season went: " + str(AppFlowHelpers.toasts(app)))
	assert_false(app.hud().date_end().end_button().disabled, "End turn is ready for the next season")


func test_j_opens_the_report_on_demand() -> void:
	var env := await _genoa_app()
	var vp := env["vp"] as SubViewport
	var app := env["app"] as App
	var turn := Session.game.turn
	_key(vp, KEY_SPACE)
	assert_true(await _wait_until(func() -> bool: return AppFlowHelpers.season_settled(app, turn)))
	await _wait_until(func() -> bool: return Time.get_ticks_msec() > app.requests().flow.guard_until, 600)
	_key(vp, KEY_J)
	assert_true(await _wait_until(func() -> bool: return app.stack().top() is SeasonReport), "J opens the report of the season that ended")
	assert_eq(Session.game.turn, turn + 1, "opening it plays nothing")
