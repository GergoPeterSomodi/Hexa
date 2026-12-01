## Issue 505, through the App: the Options screen refuses a key that an action of another group would take first, the
## refused action keeps its keys, a free key still binds and works on the map, and the tile window steps its tabs with the
## keys bound to study_tab_prev and study_tab_next. (P): a clash looked for within one group only takes both keys.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")

var _harness: UIHarness = null
var _app: App = null
var _old: Array = []


func before_each() -> void:
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_rebind_clash_saves"
	RunLock.path = "user://test_rebind_clash_running.lock"
	Bindings.reset_defaults()


func after_each() -> void:
	if _app != null:
		_app.free()
		_app = null
		Session.end_game()
	_harness = null
	RunLock.clear()
	Session.save_dir = _old[0]
	RunLock.path = _old[1]
	Session.ai_enabled = _old[2]
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


## A Genoa game with `overrides` stored as the player's keys, its map loaded.
func _open(overrides: Dictionary = {}) -> void:
	_harness = UIHarness.new()
	_harness.mount(self)
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.pause_tree_when_modal = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"])
	var s := Settings.new("Windows", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("accessibility/reduce_motion", true)
	for action: String in overrides:
		s.set_key_override(action, str(overrides[action]))
	_app.set_settings_override(s)
	_harness.settings = s
	_harness.viewport.add_child(_app)
	for _i: int in 600:
		if _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting():
			break
		await get_tree().process_frame
	_app.map_scene().finish_loading()
	await _frames(4)


func _frames(count: int) -> void:
	await _harness.wait_frames(self, count)


func _press(key: Key, ctrl: bool = false, shift: bool = false) -> void:
	_harness.send_key(key, true, ctrl, shift)
	_harness.send_key(key, false, ctrl, shift)
	await _frames(2)


func _options() -> Options:
	_app.context().request(&"open_screen", {"id": &"options"})
	await _frames(3)
	var options := _app.stack().top() as Options
	options.select_page(&"controls")
	await _frames(3)
	return options


## Clicks the row's Rebind button (scrolled into view), then presses the key.
func _rebind(options: Options, action: StringName, key: Key, ctrl: bool = false, shift: bool = false) -> void:
	var button := options.rebind_button_for(action)
	var scroll := button.get_parent().get_parent().get_parent() as ScrollContainer
	scroll.ensure_control_visible(button)
	await _frames(2)
	_harness.send_click(button.get_global_rect().get_center())
	await _frames(1)
	assert_eq(options.capturing_action(), action, "the click starts the capture of %s" % action)
	await _press(key, ctrl, shift)


func _cap(options: Options, action: StringName) -> String:
	return options.key_caps_for_action(action)[0].label().text


func test_a_key_another_group_takes_first_is_refused() -> void:
	await _open()
	var options := await _options()
	for run: Array in [[&"view_mode_3", KEY_F5, false, false, "3", "Quicksave"],
			[&"view_grid", KEY_Z, true, false, "G", "Cancel work"],
			[&"view_names", KEY_EQUAL, false, true, "N", "Zoom in"],
			[&"game_report", KEY_F, false, false, "J", "Fit whole map"]]:
		await _rebind(options, run[0], run[1], run[2], run[3])
		var hint := options.keys_hint_label().text
		assert_true(hint.contains("conflicts with %s" % run[5]), "%s is refused: %s" % [run[0], hint])
		assert_eq(_cap(options, run[0]), run[4], "%s keeps its key" % run[0])
		assert_false(_harness.settings.get_key_overrides().has(String(run[0])), "%s stores nothing" % run[0])
	await _rebind(options, &"view_grid", KEY_K)
	assert_eq(_harness.settings.get_key_overrides().get("view_grid"), "K", "a free key binds")
	_app.stack().clear()
	await _frames(3)
	var before := bool(_harness.settings.get_value("map/grid"))
	await _press(KEY_K)
	assert_ne(bool(_harness.settings.get_value("map/grid")), before, "and the new key works on the map")


func test_a_battle_action_on_an_accept_key_is_refused_with_the_hint() -> void:
	await _open()
	var options := await _options()
	for run: Array in [[&"battle_withdraw", KEY_ENTER], [&"battle_auto", KEY_SPACE]]:
		await _rebind(options, run[0], run[1])
		var hint := options.keys_hint_label().text
		assert_true(hint.contains("conflicts with Fight round"), "%s is refused: %s" % [run[0], hint])
		assert_false(_harness.settings.get_key_overrides().has(String(run[0])), "%s stores nothing" % run[0])


func test_shift_with_a_pan_key_is_refused() -> void:
	await _open()
	var options := await _options()
	await _rebind(options, &"view_grid", KEY_W, false, true)
	assert_true(options.keys_hint_label().text.contains("conflicts with Pan up"), options.keys_hint_label().text)
	assert_eq(_cap(options, &"view_grid"), "G")


func test_the_key_of_a_screen_this_build_lacks_binds() -> void:
	await _open()
	var options := await _options()
	await _rebind(options, &"view_grid", KEY_T)
	assert_eq(_harness.settings.get_key_overrides().get("view_grid"), "T", options.keys_hint_label().text)


func test_a_camera_chord_is_refused_with_the_hint() -> void:
	await _open()
	var options := await _options()
	for run: Array in [[&"cam_pan_left", KEY_K, "Pan left"], [&"cam_zoom_in", KEY_J, "Zoom in"],
			[&"cam_fit", KEY_K, "Fit whole map"]]:
		await _rebind(options, run[0], run[1], true)
		var hint := options.keys_hint_label().text
		assert_true(hint.contains("cannot be used: %s takes no Ctrl" % run[2]), hint)
		assert_false(_harness.settings.get_key_overrides().has(String(run[0])), "%s stores nothing" % run[0])


## A file written before the check holds keys that are refused: they are erased, the player is told once, a later rebind
## brings none of them back, and a binding to the key its action shows again is accepted.
func test_a_stored_clash_is_erased_and_told_once() -> void:
	await _open({"view_mode_3": "F5", "game_upgrade": "G"})
	assert_eq(_harness.settings.get_key_overrides(), {}, "both are erased")
	assert_eq(_dropped_toasts(), ["Back to the default keys: Map mode 3, Upgrade hex."])
	assert_eq(str(_harness.settings.get_value(Bindings.DROPPED_SETTING)), "")
	_app.hud().toast_host().clear()
	_app.game_started.emit()
	assert_eq(_dropped_toasts(), [], "told once")
	var options := await _options()
	await _rebind(options, &"game_quicksave", KEY_K)
	assert_eq(_cap(options, &"view_mode_3"), "3", "the freed F5 does not come back")
	assert_eq(Bindings.key_caps_for(&"view_mode_3", "Windows"), ["3"] as Array[String])
	await _rebind(options, &"view_grid", KEY_G)
	assert_eq(_harness.settings.get_key_overrides().get("view_grid"), "G", options.keys_hint_label().text)


func _dropped_toasts() -> Array:
	return _app.hud().toast_host().messages().filter(func(text: String) -> bool: return text.contains("default keys"))


func test_the_tile_window_steps_its_tabs_with_the_bound_keys() -> void:
	await _open({"study_tab_next": "Ctrl+K"})
	var map := Session.game.map
	for i: int in map.hex_count():
		if str(Improve.place_of(map, map.hex_of(i)).get("name", "")) == "Genoa":
			_app.map_scene().select_hex(map.hex_of(i))
	await _frames(4)
	var window := _app.hud().tile_window()
	var start := window.tab_open()
	await _press(KEY_BRACKETRIGHT, true)
	assert_eq(window.tab_open(), start, "Ctrl+] is no longer the tab key")
	await _press(KEY_K, true)
	assert_ne(window.tab_open(), start, "the bound key steps the tabs")
