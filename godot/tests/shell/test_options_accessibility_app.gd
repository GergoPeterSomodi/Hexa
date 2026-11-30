## Issue 482, through the App: the Accessibility page has a row for the name size of the zoomed-out map and one for high
## contrast, and both apply at once, with the game open behind. (P): a row left to a later milestone is missing, and a
## report written in the parchment's dark inks cannot be read on the high-contrast black.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const TEXT := "accessibility/text_size"
const CONTRAST := "accessibility/high_contrast"

var _harness: UIHarness = null
var _app: App = null
var _old: Array = []


func before_each() -> void:
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_accessibility_saves"
	RunLock.path = "user://test_accessibility_running.lock"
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


## A Genoa game in a window of `size` at UI scale `scale`, its map loaded.
func _open(size: Vector2i = Vector2i(1280, 720), scale: String = "100") -> void:
	_harness = UIHarness.new(size)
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
	s.set_value("display/ui_scale", scale)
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


func _accessibility_page() -> Options:
	_app.context().request(&"open_screen", {"id": &"options"})
	await _frames(3)
	var options := _app.stack().top() as Options
	_harness.send_click(options.nav_list().button_for(&"accessibility").get_global_rect().get_center())
	await _frames(3)
	assert_eq(options.current_page(), &"accessibility")
	return options


func _click_switch(options: Options) -> void:
	var control := options.option_row(CONTRAST).control()
	_harness.send_click(control.get_global_rect().get_center())
	await _frames(3)


func _assert_shown(options: Options, key: String, label: String) -> void:
	var row := options.option_row(key)
	assert_not_null(row, "%s has a row" % key)
	if row == null:
		return
	assert_eq((row.get_node("MainRow/Label") as Label).text, label)
	assert_true(row.is_visible_in_tree(), "%s shows" % key)
	var inside := options.frame().get_global_rect().intersection(Rect2(Vector2.ZERO, Vector2(_harness.viewport.size)))
	assert_true(inside.grow(0.5).encloses(row.get_global_rect()),
		"%s at %s: the row %s is inside the frame, on screen" % [key, _harness.viewport.size, row.get_global_rect()])


func test_both_rows_show_on_screen() -> void:
	for run: Array in [[Vector2i(1280, 720), "100"], [Vector2i(853, 480), "150"]]:
		await _open(run[0], run[1])
		var options := await _accessibility_page()
		_assert_shown(options, TEXT, "Map name size, zoomed out")
		_assert_shown(options, CONTRAST, "High contrast")
		_app.free()
		_app = null
		Session.end_game()
		_harness.viewport.queue_free()
		await get_tree().process_frame


func test_the_name_size_applies_at_once_to_the_zoomed_out_map() -> void:
	await _open()
	var options := await _accessibility_page()
	var names := _app.map_scene().parchment_names()
	assert_eq(names._text_scale, 1.0)
	var slider := options.option_row(TEXT).control() as KitSlider
	slider.slider().grab_focus()
	_harness.send_key(KEY_END)
	_harness.send_key(KEY_END, false)
	await _frames(3)
	assert_eq(_harness.settings.get_value(TEXT), 150)
	assert_eq(names._text_scale, 1.5, "the names grow while Options is up")


func test_high_contrast_applies_at_once_to_the_open_screens_and_the_map() -> void:
	await _open()
	var options := await _accessibility_page()
	var frame := options.frame().panel()
	assert_true(frame.get_theme_stylebox(&"panel") is StyleBoxTexture)
	await _click_switch(options)
	assert_eq(_harness.settings.get_value(CONTRAST), true)
	assert_true(frame.get_theme_stylebox(&"panel") is StyleBoxFlat, "the open screen is flat black")
	assert_true(_app.hud().top_bar().get_theme_stylebox(&"panel") is StyleBoxFlat, "the top bar too")
	assert_true(_app.map_scene().parchment_names()._high_contrast, "and the zoomed-out map")
	await _click_switch(options)
	assert_true(frame.get_theme_stylebox(&"panel") is StyleBoxTexture, "and back")
	assert_false(_app.map_scene().parchment_names()._high_contrast)
