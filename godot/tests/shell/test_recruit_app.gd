## The recruitment queue's controls in the real App (task RQ11, after its review), driven by the mouse and the keys: no
## button of the tile window or the Raise companies window moves under the pointer as companies are queued and withdrawn
## (the owner's decision 34: small windows always show the one-line rows), Space goes on ending the season after the mouse
## was used, and a keyboard's presses never lose the focus, which would give the next Enter to the map. Planted faults:
## a layout that follows the queue's length; a screen that gives a mouse's focus back shown; a focus that falls to the
## plus when the queue empties; a work's Cancel with no fall back.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const GEN := &"GEN"
## [window in pixels, display/ui_scale]: the sizes of the review and of the fit tests.
const SIZES: Array = [[Vector2i(1280, 720), "100"], [Vector2i(1280, 800), "100"], [Vector2i(1366, 768), "100"],
	[Vector2i(1440, 900), "100"], [Vector2i(1600, 900), "100"], [Vector2i(1920, 1080), "100"],
	[Vector2i(1920, 1080), "125"], [Vector2i(1920, 1080), "150"]]

var _old: Array = []
var _vp: SubViewport = null
var _app: App = null


func before_each() -> void:
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_recruit_app_saves"
	RunLock.path = "user://test_recruit_app_running.lock"
	Session.ai_enabled = false
	Bindings.reset_defaults()


func after_each() -> void:
	Session.end_game()
	await get_tree().process_frame
	RunLock.clear()
	Session.save_dir = _old[0]
	RunLock.path = _old[1]
	Session.ai_enabled = _old[2]
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _frames(n: int = 5) -> void:
	for i: int in n:
		await get_tree().process_frame


## A Genoa game in a window of `size` at UI scale `scale`, the seasons ended at once, the capital a rich town.
func _open_app(size: Vector2i = Vector2i(1280, 720), scale: String = "100") -> void:
	var harness := UIHarness.new(Display.logical_size(size, float(scale) / 100.0))
	Session.ai_enabled = false
	harness.mount(self)
	_vp = harness.viewport
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.pause_tree_when_modal = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"])
	var s := Settings.new("macOS", true)
	var wanted := {"state/help_seen": true, "graphics/preload_next_season": false, "game/autosave": "off",
		"graphics/season_change": "instant", "game/season_report": "full", "game/movement": "instant", "display/ui_scale": scale}
	for key: String in wanted:
		s.set_value(key, wanted[key])
	_app.set_settings_override(s)
	_vp.add_child(_app)
	for i: int in 900:
		if _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting():
			break
		await get_tree().process_frame
	_app.map_scene().finish_loading()
	ArmyFixture.rich(Session.game)
	ArmyFixture.town(Session.game, _capital(), 4, 30000)
	await _frames()


func _capital() -> Vector2i:
	return Countries.by_tag(Session.game, GEN).capital


func _win() -> TileWindow:
	return _app.hud().tile_window()


func _tab() -> ArmyTab:
	return _win().tab_node() as ArmyTab


func _queued() -> Array:
	return Recruiting.queue_at(Session.game, GEN, _capital()).map(func(m: Muster) -> int: return m.kind)


## The capital's window, read anew, on its Army tab.
func _open_army() -> void:
	Session.game.version += 1
	_app.map_scene().select_hex(MapScene.NO_HEX)
	await _frames(3)
	_app.map_scene().select_hex(_capital())
	await _frames(3)
	assert_true(_win().show_tab(&"army"), "the Army tab opens")
	await _frames()


func _withdraw_all() -> void:
	for m: Muster in Recruiting.queue_at(Session.game, GEN, _capital()).duplicate():
		Session.act("withdraw", {"muster": m.id})


func _click_at(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_vp.push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_vp.push_input(event)
		await get_tree().process_frame
	await _frames()


func _click(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_vp.push_input(event)
		await get_tree().process_frame
	await _frames()


## Waits out the short guard after a season or a screen, in which End turn is not heard.
func _guard() -> void:
	for i: int in 3000:
		if Time.get_ticks_msec() > _app.requests().flow.guard_until:
			break
		await get_tree().process_frame


## Space on the map: true when a season began (it is then played out).
func _space_ends_the_season() -> bool:
	await _guard()
	var turn := Session.game.turn
	await _key(KEY_SPACE)
	var began := Session.game.turn != turn or _app.requests().flow.state() != SeasonFlow.State.IDLE
	for i: int in 900:
		if not began or Session.game.turn != turn:
			break
		await get_tree().process_frame
	await _frames(10)
	return began


func _close_report() -> void:
	for i: int in 900:
		if _app.stack().top() is SeasonReport:
			break
		await get_tree().process_frame
	await _guard()
	await _key(KEY_SPACE)
	for i: int in 900:
		if _app.stack().count() == 0 and _app.requests().flow.state() == SeasonFlow.State.IDLE:
			break
		await get_tree().process_frame
	await _frames(10)


## True when a season has begun since `turn`, or is running.
func _season_since(turn: int) -> bool:
	return Session.game.turn != turn or _app.requests().flow.state() != SeasonFlow.State.IDLE


# --- no button moves ----------------------------------------------------------------------------------------------------


## Where every stepper button stands now.
func _stepper_places() -> Array:
	var out: Array = []
	for row: CompanyRow in _tab().company_rows():
		out.append([row.minus_button().get_global_rect(), row.plus_button().get_global_rect()])
	return out


## At each size, with 0 to 3 armies: the rows' form is the same with nothing queued and with a full queue, no stepper
## button moves, and the same spot pressed five times queues five, then withdraws five. Small windows take one-line rows
## even with nothing queued; from 900 pixels of height (1440 x 900, 1920 x 1080) they stay tall. The armies are one
## button at every size, with no card (decision 35).
func test_the_same_spot_pressed_again_and_again_queues_and_withdraws_at_every_size() -> void:
	var problems: Array[String] = []
	for size: Array in SIZES:
		await _open_app(size[0], size[1])
		var logical := Display.logical_size(size[0], float(str(size[1])) / 100.0)
		for armies: int in 4:
			if armies > 0:
				ArmyFixture.army(Session.game, GEN, _capital(), 0, 1)
			var where := "%s @%s, %d armies" % [size[0], size[1], armies]
			var forms: Array = []
			await _open_army()
			var button := _tab().armies_short_button()
			var shown := button != null and button.is_visible_in_tree()
			if shown != (armies > 0):
				problems.append("%s: the armies' button shown %s" % [where, shown])
			for kind: int in 4:
				_withdraw_all()
				ArmyFixture.rich(Session.game)
				await _open_army()
				var row := _tab().company_rows()[kind]
				if row.plus_button().disabled:
					continue
				forms.append(row.theme_type_variation)
				var places := _stepper_places()
				var plus := row.plus_button().get_global_rect().get_center()
				var minus := row.minus_button().get_global_rect().get_center()
				for press: int in 5:
					await _click_at(plus)
					forms.append(_tab().company_rows()[kind].theme_type_variation)
					if _stepper_places() != places:
						problems.append("%s: kind %d, a button moved after %d presses of plus" % [where, kind, press + 1])
						break
				var five: Array = [kind, kind, kind, kind, kind]
				if _queued() != five:
					problems.append("%s: five presses on kind %d's plus queued %s" % [where, kind, _queued()])
				for press: int in 5:
					await _click_at(minus)
					if _stepper_places() != places:
						problems.append("%s: kind %d, a button moved after %d presses of minus" % [where, kind, press + 1])
						break
				if not _queued().is_empty():
					problems.append("%s: five presses on kind %d's minus left %s" % [where, kind, _queued()])
			var tight := logical.y < 900
			var want: StringName = CompanyRow.TIGHT_VARIATION if tight else CompanyRow.COMPACT_VARIATION
			var others := forms.filter(func(f: StringName) -> bool: return f != want)
			if forms.is_empty() or not others.is_empty():
				problems.append("%s: rows %s, wanted %s throughout" % [where, others.slice(0, 2), want])
		Session.end_game()
		_vp.queue_free()
		await _frames(3)
	assert_eq(problems.slice(0, 12), [] as Array[String], "%d problems" % problems.size())


## Money running out as companies are queued turns rows red and, at last, says the queue is full: nothing moves, in the
## tile window or in the Raise companies window.
func test_nothing_moves_as_rows_are_refused_and_the_queue_fills() -> void:
	var problems: Array[String] = []
	for size: Array in [[Vector2i(1280, 720), "100"], [Vector2i(1920, 1080), "100"], [Vector2i(1024, 600), "100"]]:
		await _open_app(size[0], size[1])
		for ducats: int in [100000, 60]:
			_withdraw_all()
			ArmyFixture.rich(Session.game)
			Countries.by_tag(Session.game, GEN).treasury = ducats
			await _open_army()
			var places := _stepper_places()
			for press: int in 6:
				await _click(_tab().company_rows()[0].plus_button())
				if _stepper_places() != places:
					problems.append("%s with %d ducats: the tab moved after press %d" % [size[0], ducats, press + 1])
					break
			assert_gt(_queued().size(), 1, "precondition: queued")
		_withdraw_all()
		ArmyFixture.rich(Session.game)
		await _open_army()
		_app.requests().works.open_raise_screen(_capital())
		await _frames()
		var screen := _app.stack().top() as RaiseScreen
		var at: Array = screen.company_rows().map(func(r: CompanyRow) -> Rect2: return r.plus_button().get_global_rect())
		for press: int in 6:
			await _click_at((at[1] as Rect2).get_center())
			var now: Array = screen.company_rows().map(func(r: CompanyRow) -> Rect2: return r.plus_button().get_global_rect())
			if now != at:
				problems.append("%s: the Raise window moved after press %d: %s, was %s" % [size[0], press + 1, now, at])
				break
		assert_eq(_queued(), [1, 1, 1, 1, 1], "%s: five queued at one spot, the sixth refused" % [size[0]])
		Session.end_game()
		_vp.queue_free()
		await _frames(3)
	assert_eq(problems, [] as Array[String])


## The foot with a work and a company is no higher than the room the fit keeps for it.
func test_the_full_foot_is_no_higher_than_the_room_kept_for_it() -> void:
	await _open_app()
	for option: Dictionary in ImprovePreview.options_of(Session.game, GEN, _capital()):
		if bool(Session.act(String(option["action"]), {"hex": _capital(), "family": option["family"]}).get("ok", false)):
			break
	Session.act("raise", {"hex": _capital(), "kind": 0, "count": 1})
	var heights: Array = []
	for high_contrast: bool in [false, true]:
		_win().theme = KitTheme.load_for(1.0, &"auto", high_contrast)
		await _open_army()
		assert_true((_win().get_node("%QueueRow") as Control).is_visible_in_tree(), "precondition: a work")
		heights.append((_win().get_node("%WorkBand") as Control).size.y)
	assert_eq(heights.filter(func(h: float) -> bool: return h > TileWindow.FOOTER_FULL_H), [], str(heights))


# --- Space after the mouse ----------------------------------------------------------------------------------------------


func test_after_a_click_on_the_footer_row_space_ends_season_after_season() -> void:
	await _open_app()
	for i: int in 3:
		Session.act("raise", {"hex": _capital(), "kind": 0, "count": 1})
	await _open_army()
	await _click(_win().get_node("%RecruitRow") as Button)
	var began: Array = [await _space_ends_the_season()]
	await _close_report()
	began.append(await _space_ends_the_season())
	await _close_report()
	began.append(await _space_ends_the_season())
	assert_eq(began, [true, true, true])


func test_after_a_click_on_show_all_and_closing_it_space_ends_the_season() -> void:
	await _open_app()
	await _open_army()
	await _click(_tab().show_all_button())
	assert_true(_app.stack().top() is RaiseScreen, "precondition: the Raise window")
	await _key(KEY_ESCAPE)  # the search box takes the first Esc
	if _app.stack().count() > 0:
		_app.stack().back()
		await _frames()
	assert_eq(_app.stack().count(), 0, "precondition: closed")
	assert_true(await _space_ends_the_season())
	assert_false(_app.stack().top() is RaiseScreen, "and the window did not open again")


func test_after_a_click_on_a_tab_a_screen_and_back_space_ends_the_season() -> void:
	await _open_app()
	await _open_army()
	await _click(_win().get_node("%TabStrip").get_child(0) as Button)
	await _key(KEY_M)
	await _key(KEY_ESCAPE)
	assert_eq(_app.stack().count(), 0, "precondition: closed")
	assert_true(await _space_ends_the_season())


# --- the keyboard never loses its focus ---------------------------------------------------------------------------------


## Enter pressed again and again on a queue row empties the queue and then does nothing.
func test_enter_empties_the_queue_and_then_does_nothing() -> void:
	await _open_app()
	for kind: int in [0, 1]:
		Session.act("raise", {"hex": _capital(), "kind": kind, "count": 1})
	await _open_army()
	await _guard()
	_tab().queue_rows()[0].minus_button().grab_focus()
	var turn := Session.game.turn
	var seen: Array = []
	for i: int in 5:
		await _key(KEY_ENTER)
		seen.append(_queued())
	assert_eq([seen, _season_since(turn)], [[[1], [], [], [], []], false])
	assert_eq(_vp.gui_get_focus_owner(), _tab().company_rows()[1].minus_button(), "the greyed minus holds the focus")


## A second Enter one frame after the first, while the window is still being drawn anew, ends no season either.
func test_a_second_enter_one_frame_after_the_first_ends_no_season() -> void:
	await _open_app()
	await _open_army()
	_tab().company_rows()[0].plus_button().grab_focus()
	await _guard()
	var turn := Session.game.turn
	for press: int in 3:
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_ENTER
			event.physical_keycode = KEY_ENTER
			event.pressed = pressed
			_vp.push_input(event)
		await get_tree().process_frame
	await _frames(20)
	assert_eq([_season_since(turn), _queued().is_empty()], [false, false])


## A focused row whose company becomes ready: the focus goes to a control that does nothing unasked.
func test_a_focused_row_that_becomes_ready_hands_the_focus_to_a_harmless_control() -> void:
	await _open_app()
	var turn := Session.game.turn
	var out: Array = []
	for kinds: Array in [[0], [0, 1], [0, 0]]:
		_withdraw_all()
		for kind: int in kinds:
			Session.act("raise", {"hex": _capital(), "kind": kind, "count": 1})
		await _open_army()
		_tab().queue_rows()[0].minus_button().grab_focus()
		Session.dev_muster([Session.game.musters[0].id] as Array[int])
		await _frames()
		await _guard()
		var left := _queued()
		await _key(KEY_ENTER)
		out.append([_queued() == left, _vp.gui_get_focus_owner() != null, _season_since(turn)])
	assert_eq(out, [[true, true, false], [true, true, false], [true, true, false]])


func test_enter_on_cancel_work_and_again_ends_no_season() -> void:
	await _open_app()
	await _open_army()
	for option: Dictionary in ImprovePreview.options_of(Session.game, GEN, _capital()):
		if bool(Session.act(String(option["action"]), {"hex": _capital(), "family": option["family"]}).get("ok", false)):
			break
	await _frames()
	_win().action_buttons()[0].grab_focus()
	await _guard()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_null(Session.game.state.work_at(_capital()), "precondition: cancelled")
	await _key(KEY_ENTER)
	await _key(KEY_SPACE)
	var focus := _vp.gui_get_focus_owner()
	assert_eq([_season_since(turn), focus != null and _win().is_ancestor_of(focus)], [false, true])


## The no-barracks line, the barracks' tile it lands on, its card and every Enter after: the keyboard stays in the windows.
func test_the_keyboard_through_the_no_barracks_line_and_the_hammers_ends_no_season() -> void:
	await _open_app()
	var other := Army.NO_HEX
	for i: int in Territory.districts(Session.game, Countries.by_tag(Session.game, GEN).id):
		var hex := Session.game.map.hex_of(i)
		if other == Army.NO_HEX and int(Session.game.state.main_use[i]) == ImproveRules.SETTLEMENT and hex != _capital():
			other = hex
	ArmyFixture.town(Session.game, other, 3, 20000)
	Session.game.version += 1
	_app.map_scene().select_hex(other)
	await _frames()
	assert_true(_win().show_tab(&"army"))
	await _frames()
	_tab().barracks_button().grab_focus()
	await _guard()
	var turn := Session.game.turn
	var lost := 0
	for i: int in 6:
		await _key(KEY_ENTER)
		await _frames(20)
		lost += int(_vp.gui_get_focus_owner() == null)
	assert_eq([_season_since(turn), lost], [false, 0])


## Show all from the keyboard, a company queued in the window (the tile window is rebuilt behind it), Esc, Enter.
func test_closing_the_raise_window_gives_the_keyboard_back_to_the_rebuilt_show_all() -> void:
	await _open_app()
	await _open_army()
	_tab().show_all_button().grab_focus()
	await _guard()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	var screen := _app.stack().top() as RaiseScreen
	screen.company_rows()[0].plus_button().grab_focus()
	await _key(KEY_ENTER)
	await _key(KEY_ESCAPE)
	assert_eq([_queued(), _app.stack().count()], [[0], 0], "precondition")
	assert_eq(_vp.gui_get_focus_owner(), _tab().show_all_button())
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _app.stack().top() is RaiseScreen], [false, true])


## Ctrl+] from a control of the tab keeps the keyboard in the window.
func test_the_tab_key_from_a_stepper_keeps_the_focus_in_the_window() -> void:
	await _open_app()
	await _open_army()
	_tab().company_rows()[0].plus_button().grab_focus()
	_win().next_tab(1)
	await _frames()
	var focus := _vp.gui_get_focus_owner()
	assert_true(focus != null and _win().is_ancestor_of(focus), str(focus))
