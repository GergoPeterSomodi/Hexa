## The multiple selection in the whole App (root window, the shell's fixed clock): Shift+click on tokens builds a group, the Army
## panel shows the group with Merge, the key Shift+M merges (with its toast), Ctrl+Z leaves the merged army alone, Shift+X splits
## in half, the orders refuse with the hint, and Escape lets the armies go. The map scene's own tests are test_army_multiselect.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const GENOA := &"GEN"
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
	Session.save_dir = "user://test_multiselect_saves"
	RunLock.path = "user://test_multiselect_running.lock"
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


func _up() -> bool:
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.use_run_lock = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"])
	var s := Settings.new("Windows", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("game/season_report", "off")
	s.set_value("graphics/season_change", "instant")
	s.set_value("game/movement", "instant")
	s.set_value("game/confirm_moves", false)
	s.set_value("accessibility/reduce_motion", true)
	_app.set_settings_override(s)
	get_tree().root.add_child(_app)
	var ready := await _until(func() -> bool:
		return _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting())
	await _frames()
	return ready


func _armies() -> MapArmies:
	return _app.map_scene().get_node("MapArmies") as MapArmies


## An army of Genoa's on `hex` with `count` companies of `kind`.
func _army(hex: Vector2i, kind: int, count: int) -> Army:
	var game := Session.game
	var a := Armies.create(game, GENOA, hex, "Army of Genoa")
	Armies.add_units(game, a, kind, count, game.turn - 1, hex)
	Armies.set_points(game, a, Allowance.full(game, a))
	game.version += 1
	return a


func _token_at(hex: Vector2i) -> Vector2:
	_armies().sync()
	return _armies().tokens().token_at(hex, GENOA).get_global_transform_with_canvas() * Vector2(0.0, -25.0)


func _click(at: Vector2, shift: bool) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = pressed
		ev.shift_pressed = shift
		get_tree().root.push_input(ev)
	await _frames(2)


func _key(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var ev := Bindings.events_for(action)[0].duplicate() as InputEventKey
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


func _beside(hex: Vector2i) -> Vector2i:
	for d: int in 6:
		var next := ImproveRules.neighbour(hex, d)  # on the left: the dock covers the right of the window
		if Session.game.map.has(next) and Session.game.map.is_land(next) and next.x < hex.x:
			return next
	return hex


func test_the_group_merges_and_splits_through_the_whole_app() -> void:
	assert_true(await _up(), "the game is up")
	var game := Session.game
	var capital := Countries.by_tag(game, GENOA).capital
	var near := _beside(capital)
	var a := _army(capital, 0, 2)
	var b := _army(capital, 2, 2)
	var c := _army(near, 0, 1)
	_app.map_scene().camera_rig().look_at(_app.map_scene().view().centre_of(capital), 2.0, true)
	await _frames(3)
	var panel := _app.hud().army_panel()

	await _click(_token_at(capital), false)
	assert_eq(_armies().selected_army(), a.id, "a click on the stack selects its first army")
	assert_true(panel.visible, "its panel shows")
	assert_not_null(panel.action_button("split_half"), "with Split in half beside Split off")
	await _click(_token_at(capital), true)
	assert_eq(_armies().group().ids(), PackedInt32Array([a.id, b.id]), "Shift+click adds the stack's second army")
	assert_eq(panel.cartouche_title, "2 armies selected", "the panel shows the group")
	assert_false(panel.action_button("merge_group").disabled)

	var before := Session.unsaved_actions
	await _key(&"army_merge")
	assert_true(AppFlowHelpers.has_toast(_app, "Merged 2 armies"), "the key merges, and a toast says so")
	assert_eq(Armies.by_id(game, a.id).units.size(), 4)
	assert_null(Armies.by_id(game, b.id))
	assert_eq(Session.unsaved_actions - before, 1, "one unsaved action")
	assert_eq(panel.shown_army(), a.id, "the merged army is shown alone")
	assert_null(panel.action_button("merge_group"))
	await _key(&"game_undo_work")
	assert_eq(Armies.by_id(game, a.id).units.size(), 4, "Ctrl+Z does not undo an army action: the army stays merged")

	await _click(_token_at(near), true)
	assert_eq(_armies().group().ids(), PackedInt32Array([a.id, c.id]), "an army on another hex joins the selection too")
	assert_true(panel.action_button("merge_group").disabled, "but they cannot merge")
	await _key(&"map_command_key")
	assert_true(AppFlowHelpers.has_toast(_app, ArmyGroup.HINT), "an order says to merge or select one")
	await _key(&"army_merge")
	assert_true(AppFlowHelpers.has_toast(_app, "different hexes"), "Merge says why not")

	await _key(&"app_back")
	await _frames(3)
	assert_eq(_armies().selected_army(), -1, "Escape lets every army go")
	assert_false(panel.visible, "and the panel closes")

	_armies().select_army(a.id)
	await _frames(2)
	await _key(&"army_split_half")
	assert_true(AppFlowHelpers.has_toast(_app, "in half"), "the split key says what it did")
	assert_eq(Armies.by_id(game, a.id).units.size(), 2)
	assert_eq(_armies().selected_army(), a.id, "the original stays selected")
