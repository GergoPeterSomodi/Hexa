## Issue 481, through the App: at the whole-map view the map lies in the free area under the top bar (not centred on the
## whole window), in the opening view, after F, past the fit and with the HUD hidden. (P): a camera on the map's middle
## puts the northern edge under the bar.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
## [window, display/ui_scale]: the viewport is the window's logical size.
const SIZES: Array[Array] = [[Vector2i(1920, 1080), "100"], [Vector2i(1280, 720), "100"], [Vector2i(853, 480), "150"]]

var _harness: UIHarness = null
var _app: App = null
var _old: Array = []


func before_each() -> void:
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_fit_view_saves"
	RunLock.path = "user://test_fit_view_running.lock"
	Bindings.reset_defaults()


func after_each() -> void:
	_close()
	RunLock.clear()
	Session.save_dir = _old[0]
	RunLock.path = _old[1]
	Session.ai_enabled = _old[2]
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _open(size: Array) -> void:
	_harness = UIHarness.new(size[0])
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
	s.set_value("display/ui_scale", size[1])
	_app.set_settings_override(s)
	_harness.viewport.add_child(_app)
	for _i: int in 600:
		if _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting():
			break
		await get_tree().process_frame
	_app.map_scene().finish_loading()
	await _harness.wait_frames(self, 4)


func _close() -> void:
	if _app != null:
		_app.free()
		_app = null
		Session.end_game()
		_harness.viewport.queue_free()
	_harness = null


func _press(key: Key) -> void:
	_harness.send_key(key)
	_harness.send_key(key, false)
	await _harness.wait_frames(self, 4)


## The whole map as the screen shows it.
func _map_on_screen() -> Rect2:
	var scene := _app.map_scene()
	var xform := scene.view().get_global_transform_with_canvas()
	return Rect2(xform * Vector2.ZERO, scene.map_size() * scene.zoom())


## The map lies wholly under `top` and inside the window, its middle at the middle of that area.
func _assert_framed(top: float, what: String) -> void:
	var shown := _map_on_screen()
	var free := Rect2(0.0, top, float(_harness.viewport.size.x), float(_harness.viewport.size.y) - top)
	assert_true(free.grow(0.5).encloses(shown), "%s: the map %s lies in %s" % [what, shown, free])
	assert_lt(shown.get_center().distance_to(free.get_center()), 1.0, "%s: centred in the free area" % what)


func test_the_whole_map_view_lies_under_the_top_bar() -> void:
	for size: Array in SIZES:
		await _open(size)
		var bar := Hud.screen_rect(_app.hud().top_bar()).end.y
		assert_gt(bar, 0.0, "the bar shows")
		_app.map_scene().fit()
		await _harness.wait_frames(self, 2)
		_assert_framed(bar, "%s fit" % [size[0]])
		_app.map_scene().camera_rig().zoom_by(4.0)
		await _harness.wait_frames(self, 2)
		await _press(KEY_F)
		_assert_framed(bar, "%s F after a zoom" % [size[0]])
		await _press(KEY_MINUS)
		_assert_framed(bar, "%s past the fit" % [size[0]])
		await _press(KEY_H)
		await _press(KEY_F)
		_assert_framed(0.0, "%s with the HUD hidden" % [size[0]])
		_close()
		await get_tree().process_frame
