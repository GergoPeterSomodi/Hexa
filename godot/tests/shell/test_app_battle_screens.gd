## A live battle and the screens around it, through the real App in the ROOT window, so a modal screen pauses the tree as it
## does for a player (docs/architecture/battle-board-build-plan.md BB9 and BB9b): north Italy's 1480 game as Savoy, a
## passive world, real key events. Planted faults (P): a key that walks from the question, the menu or Help to a battle
## button beneath, which Space then presses; Enter in the developer console fighting a round; a question left over an ended
## battle; a march asked about that the rules refuse; a menu or a quit question the battle's question keeps out; a window
## pushed over Help or Find place; a country panel still shut after the battle; a stacked screen the keyboard cannot use.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const MLO := &"MLO"
## The keys that move a keyboard's focus: [key, Shift].
const NAV: Array = [[KEY_TAB, false], [KEY_TAB, true], [KEY_UP, false], [KEY_DOWN, false], [KEY_LEFT, false],
	[KEY_RIGHT, false]]
const REPEATS := 12

var _app: App = null
var _old: Array = []
var _root_old: Array = []


func before_each() -> void:
	var root := get_tree().root
	_root_old = [root.theme, root.content_scale_factor, root.content_scale_size, root.size, Engine.max_fps,
		get_tree().auto_accept_quit, Session.game]
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_battle_screens_saves"
	RunLock.path = "user://test_battle_screens_running.lock"
	Session.ai_enabled = false
	Bindings.reset_defaults()


func after_each() -> void:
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
		await get_tree().process_frame


func _until(done: Callable, limit: int = 3000) -> bool:
	var frames := 0
	while not bool(done.call()) and frames < limit:
		await get_tree().process_frame
		frames += 1
	return bool(done.call())


func _up(reduce_motion: bool = true, confirm_moves: bool = false) -> bool:
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.use_run_lock = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=SAV", "--seed=1480"])
	var s := Settings.new("Windows", true)
	s.set_value("game/confirm_works", "always")
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("graphics/season_change", "instant")
	s.set_value("game/movement", "slow")
	s.set_value("game/confirm_moves", confirm_moves)
	s.set_value("dev/developer_tools", true)
	s.set_value("accessibility/reduce_motion", reduce_motion)
	_app.set_settings_override(s)
	get_tree().root.add_child(_app)
	var ready := await _until(func() -> bool:
		return _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting())
	assert_true(ready, "the game is up")
	await _frames()
	return ready


## The two fronts (AppFlowHelpers.two_fronts) on the App's map.
func _fronts() -> Array:
	var fronts := AppFlowHelpers.two_fronts()
	assert_eq(fronts.size(), 2, "precondition: an enemy one walk from each army")
	(_app.map_scene().get_node("MapArmies") as MapArmies).sync()
	await _frames()
	return fronts


func _armies() -> MapArmies:
	return _app.map_scene().get_node("MapArmies") as MapArmies


func _march(front: Array) -> void:
	assert_true(_armies().select_army(int(front[0])))
	assert_true(_armies().command(front[1] as Vector2i))
	await _frames(1)


## Marches onto the first front and waits for the live window. Null (and a failure) when none comes.
func _battle() -> BattleWindow:
	var fronts := await _fronts()
	if fronts.is_empty():
		return null
	await _march(fronts[0])
	return await _live_window()


func _live_window() -> BattleWindow:
	var up := await _until(func() -> bool:
		return _window() != null and _window().is_live() and _top() == _window(), 900)
	assert_true(up, "the live window is up")
	await _frames()
	return _window()


func _window() -> BattleWindow:
	return _app.requests().war.window()


func _top() -> Screen:
	return _app.stack().top()


func _top_id() -> StringName:
	return _top().screen_id if _top() != null else &""


func _rounds() -> int:
	return Session.game.live_battle.frames.size() if BattleLive.live(Session.game) != null else -1


func _focus() -> Control:
	return get_tree().root.gui_get_focus_owner()


func _key(keycode: Key, shift: bool = false, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.shift_pressed = shift
		ev.ctrl_pressed = ctrl
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


## The first key of an action as the Bindings have it.
func _press(action: StringName) -> void:
	var base := Bindings.events_for(action)[0] as InputEventKey
	for pressed: bool in [true, false]:
		var ev := base.duplicate() as InputEventKey
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


## Walks the focus with every moving key; the keys after which it stood outside the top screen ([] when none did).
func _walk_out() -> Array[String]:
	var out: Array[String] = []
	var top := _top()
	for step: Array in NAV:
		for i: int in REPEATS:
			await _key(step[0], step[1])
			var owner := _focus()
			if _top() != top or (owner != null and not top.is_ancestor_of(owner)):
				out.append("%s%s #%d" % ["Shift+" if step[1] else "", OS.get_keycode_string(step[0]), i])
				return out
	return out


## No battle button beneath the top screen can be given the focus, and none does anything when it is pressed anyway.
func _assert_window_is_shut(window: BattleWindow, words: String) -> void:
	var buttons: Array[KitButton] = [window.fight_button(), window.withdraw_button(), window.auto_button(),
		window.close_button()]
	var open := buttons.filter(func(b: KitButton) -> bool:
		return b.get_focus_mode_with_override() != Control.FOCUS_NONE)
	assert_eq(open.size(), 0, "%s: no button beneath takes the focus" % words)
	var before := [_rounds(), _app.stack().count()]
	for button: KitButton in buttons:
		button.pressed.emit()
	await _frames()
	assert_eq([_rounds(), _app.stack().count()], before, "%s: P: a battle button heard from under a screen" % words)
	await _key(KEY_W, true)
	await _key(KEY_A, true)
	assert_eq(_rounds(), before[0], "%s: P: a battle key heard from under a screen" % words)


func _close_to(window: BattleWindow) -> void:
	for _i: int in 5:
		if _top() == window:
			return
		await _key(KEY_ESCAPE)


func test_no_key_reaches_the_battle_from_the_question_the_menu_or_help() -> void:
	if not await _up():
		return
	var window := await _battle()
	if window == null:
		return
	assert_true(get_tree().paused, "precondition: the window pauses the tree")
	await _key(KEY_ENTER)
	assert_eq(_rounds(), 1, "precondition: a second round, from which Withdraw is open")
	assert_false(window.withdraw_button().disabled, window.withdraw_button().reason_text())
	for over: StringName in [&"confirm", &"pause_menu", &"help"]:
		window.fight_button().grab_focus()
		if over == &"confirm":
			await _key(KEY_ESCAPE)
		else:
			await _press(&"app_menu" if over == &"pause_menu" else &"app_help")
		assert_eq(_top_id(), over)
		assert_eq(await _walk_out(), [] as Array[String], "%s: P: a key walks into the window beneath" % over)
		await _assert_window_is_shut(window, String(over))
		await _close_to(window)
		assert_eq([_top(), _focus()], [window, window.fight_button()], "%s: the focus comes back" % over)
		assert_eq(_rounds(), 1, String(over))
	# The reviewer's own paths to a button beneath.
	await _press(&"app_menu")
	await _key(KEY_TAB, true)
	await _key(KEY_TAB, true)
	await _key(KEY_SPACE)
	assert_eq(_rounds(), 1, "P: M, Shift+Tab twice, Space")
	await _close_to(window)
	await _press(&"app_help")
	await _key(KEY_DOWN)
	await _key(KEY_SPACE)
	assert_eq(_rounds(), 1, "P: F1, Down, Space")
	await _close_to(window)
	await _key(KEY_ESCAPE)
	await _key(KEY_LEFT)
	await _key(KEY_UP)
	await _key(KEY_ESCAPE)
	assert_eq([_rounds(), _top()], [1, window])
	# And the window hears its keys again.
	await _key(KEY_ENTER)
	assert_ne(_rounds(), 1, "Enter fights the next round")


func test_enter_in_the_developer_console_fights_nothing() -> void:
	if not await _up():
		return
	var window := await _battle()
	if window == null:
		return
	await _press(&"dev_console")
	var console := _app.hud().debug_overlay().console()
	if not console.has_line_focus():
		console.focus_line()
		await _frames()
	assert_true(console.has_line_focus(), "precondition: the console has the cursor")
	assert_eq(_top(), window)
	for press: Array in [[KEY_ENTER, false], [KEY_W, true], [KEY_A, true], [KEY_SPACE, false]]:
		console.focus_line()
		await _key(press[0], press[1])
	assert_eq(_rounds(), 0, "P: a battle key heard while the console is typed in")
	console.focus_line()
	await _key(KEY_ESCAPE)
	assert_eq([console.has_line_focus(), _top()], [false, window], "Esc leaves the console")
	await _key(KEY_ENTER)
	assert_ne(_rounds(), 0, "and Enter is the window's again")


func test_the_menu_and_the_quit_question_come_over_the_battles_question() -> void:
	if not await _up():
		return
	var window := await _battle()
	if window == null:
		return
	await _key(KEY_ESCAPE)
	var question := window.question()
	assert_not_null(question, "Esc asks")
	if question == null:
		return
	await _press(&"app_menu")
	assert_eq(_top_id(), &"pause_menu", "M opens the menu over the question")
	await _press(&"app_menu")
	assert_eq(_top(), question, "M closes it again")
	await _press(&"app_menu")
	await _key(KEY_ESCAPE)
	assert_eq(_top(), question, "Resume gives the question back")
	# The window's close, over the question: the quit question, once.
	assert_gt(Session.unsaved_actions, 0, "precondition: something to lose")
	_app.handle_close_request()
	await _frames()
	var quit := _top() as Confirm
	assert_true(quit != null and quit != question, "P: closing the window does nothing under the question")
	if quit == null or quit == question:
		return
	assert_string_contains(" | ".join(AppFlowHelpers.labels_under(quit)), "Quit to desktop?")
	_app.handle_close_request()
	await _frames()
	assert_eq([_top(), _app.stack().count()], [quit, 3], "a second close asks nothing more")
	await _key(KEY_ESCAPE)
	assert_eq([_top(), _app.quit_count()], [question, 0], "Stay gives the question back")
	_app.handle_close_request()
	await _frames()
	(_top() as Confirm).button_for(&"confirm").pressed.emit()
	await _frames()
	assert_eq(_app.quit_count(), 1)


func test_the_question_goes_with_its_battle() -> void:
	if not await _up():
		return
	var fronts := await _fronts()
	if fronts.is_empty():
		return
	# Ended by an act from outside the window.
	await _march(fronts[0])
	var window := await _live_window()
	await _key(KEY_ESCAPE)
	var question := window.question()
	assert_not_null(question)
	AppFlowHelpers.fight_out()
	assert_true(await _until(func() -> bool: return _app.stack().count() == 0, 120),
		"P: a question left over an ended battle: %s" % _top_id())
	# Ended by the window itself while the question is up.
	await _march(fronts[1])
	window = await _live_window()
	await _key(KEY_ESCAPE)
	question = window.question()
	assert_not_null(question)
	window.auto()
	await _frames()
	assert_eq([window.question(), _top(), window.is_live(), window.result_card().visible], [null, window, false, true])
	await _key(KEY_ESCAPE)
	assert_eq(_app.stack().count(), 0)


func test_yes_fights_the_rest_and_leaves_the_result() -> void:
	if not await _up():
		return
	var window := await _battle()
	if window == null:
		return
	await _key(KEY_ESCAPE)
	var yes := window.question().button_for(&"confirm")
	yes.grab_focus()
	await _key(KEY_ENTER)
	assert_eq([BattleLive.live(Session.game), _top(), _app.stack().count(), window.result_card().visible],
		[null, window, 1, true])
	assert_eq(_focus(), window.field_button(), "the keyboard is on a button that ends nothing")
	await _key(KEY_ESCAPE)
	assert_eq(_app.stack().count(), 0)


func test_a_march_during_a_waiting_battle_asks_nothing_and_says_why() -> void:
	if not await _up(false, true):
		return
	var fronts := await _fronts()
	if fronts.is_empty():
		return
	await _march(fronts[0])
	(_top() as Confirm).button_for(&"confirm").pressed.emit()
	await _frames()
	var battle := BattleLive.live(Session.game)
	assert_true(battle != null and _app.requests().replay.live_active(), "precondition: the walk to a battle plays")
	if battle == null:
		return
	_app.hud().toast_host().clear()
	await _march(fronts[1])
	assert_false(_app.stack().has_screen(&"confirm"), "P: a question about an order the rules refuse")
	assert_true(AppFlowHelpers.has_toast(_app, BattleLive.blocked(Session.game)), str(AppFlowHelpers.toasts(_app)))


func test_the_window_waits_for_help_and_find_place() -> void:
	if not await _up(false):
		return
	var fronts := await _fronts()
	if fronts.is_empty():
		return
	for i: int in 2:
		var over: StringName = [&"help", &"find_place"][i]
		await _march(fronts[i])
		assert_true(_app.requests().replay.live_active(), "precondition: the walk plays")
		await _press([&"app_help", &"ui_find_place"][i])
		assert_eq(_top_id(), over, "opened during the walk")
		assert_true(await _until(func() -> bool: return not _app.requests().replay.live_active()), "the walk ends")
		await _frames(20)
		assert_eq([_window(), _top_id()], [null, over], "P: %s buried under the battle window" % over)
		await _key(KEY_ESCAPE)
		if over == &"find_place":
			await _key(KEY_ESCAPE)  # the first leaves the text field
		var window := await _live_window()
		if window == null:
			return
		await _key(KEY_A, true)
		await _key(KEY_ESCAPE)
		assert_eq(_app.stack().count(), 0)


func test_the_country_panel_opens_again_after_the_battle() -> void:
	if not await _up(false):
		return
	var fronts := await _fronts()
	if fronts.is_empty():
		return
	await _march(fronts[0])
	_app.context().request(&"country", {"tag": MLO})
	await _frames()
	var panel := _app.hud().country_panel()
	assert_eq(panel.shown_tag(), MLO, "opened during the walk")
	var held := BattleLive.blocked(Session.game)
	assert_gt(_held_buttons(panel, held), 0, "precondition: its war buttons are shut while the battle waits")
	await _live_window()
	await _key(KEY_A, true)
	assert_null(BattleLive.live(Session.game))
	await _frames()
	assert_eq(_held_buttons(panel, held), 0, "P: the panel stays shut after the battle")
	var shown := AppFlowHelpers.labels_under(panel.war_section())
	panel.refresh()
	await _frames()
	assert_eq(shown, AppFlowHelpers.labels_under(panel.war_section()), "P: the war score of before the battle")


## The war buttons of the panel that are shut for `reason`.
func _held_buttons(panel: CountryPanel, reason: String) -> int:
	return panel.war_section().find_children("*", "KitButton", true, false).filter(func(n: Node) -> bool:
		var button := n as KitButton
		return button.disabled and button.reason_text().begins_with(reason)).size()


## A hex of the player's whose upgrade the rules allow now.
func _upgradable() -> Vector2i:
	var map := Session.game.map
	for i: int in map.hex_count():
		var row := WorksFlow.upgrade_row(Session.game, Session.player_tag(), map.hex_of(i))
		if not row.is_empty() and bool((row["verdict"] as Dictionary)["ok"]):
			return map.hex_of(i)
	fail_test("precondition: a hex to upgrade")
	return MapScene.NO_HEX


## The other screens that stack, by keyboard alone: the menu, Options and a question over it, Save and its question, the
## works card beside the tile window and the study.
func test_stacked_screens_still_work_by_keyboard() -> void:
	if not await _up():
		return
	await _press(&"app_menu")
	var pause := _top() as PauseMenu
	assert_eq(_focus(), pause.resume_button())
	# Options over the menu.
	pause.options_button().grab_focus()
	await _key(KEY_ENTER)
	var options := _top() as Options
	assert_not_null(options, "Enter opens Options")
	assert_true(_focus() != null and options.is_ancestor_of(_focus()), "Options has the focus")
	var first := _focus()
	await _key(KEY_TAB)
	assert_true(_focus() != first and options.is_ancestor_of(_focus()), "Tab moves in Options")
	assert_eq(await _walk_out(), [] as Array[String])
	await _key(KEY_ESCAPE)
	assert_eq([_top(), _focus()], [pause, pause.options_button()])
	# A question over the menu.
	pause.quit_button().grab_focus()
	Session.unsaved_actions = 1
	await _key(KEY_ENTER)
	assert_eq(_top_id(), &"confirm")
	assert_eq(await _walk_out(), [] as Array[String])
	await _key(KEY_ESCAPE)
	assert_eq([_top(), _focus()], [pause, pause.quit_button()])
	# Save, its row, and the question over a used one.
	pause.save_button().grab_focus()
	await _key(KEY_ENTER)
	var saves := _top() as SaveLoad
	assert_not_null(saves, "Enter opens Save")
	assert_true(_focus() != null and saves.is_ancestor_of(_focus()), "a row has the focus")
	var row := _focus()
	await _key(KEY_DOWN)
	assert_true(_focus() != row and saves.is_ancestor_of(_focus()), "Down moves to the next row")
	await _key(KEY_ENTER)
	await _frames(20)
	if _top() == saves:
		await _key(KEY_ENTER)
		await _frames(5)
	assert_eq(_top_id(), &"confirm", "a used slot asks")
	assert_eq(await _walk_out(), [] as Array[String])
	await _key(KEY_ESCAPE)
	assert_true(_top() == saves and _focus() != null and saves.is_ancestor_of(_focus()), "the focus is back in Save")
	# Saying yes saves over the slot and leaves the focus in Save.
	await _key(KEY_ENTER)
	await _frames(20)
	assert_eq(_top_id(), &"confirm", "the used slot asks again")
	(_top() as Confirm).button_for(&"confirm").grab_focus()
	await _key(KEY_ENTER)
	await _frames(20)
	assert_true(_top() == saves and _focus() != null and saves.is_ancestor_of(_focus()), "saved: the focus stays in Save")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	assert_eq(_app.stack().count(), 0)
	# The works card beside the tile window: it takes the focus, Esc gives the map back.
	_app.map_scene().select_hex(_upgradable())
	await _frames()
	await _press(&"game_upgrade")
	assert_eq(_top_id(), &"works_preview", "U opens the card")
	assert_true(_focus() != null and _top() != null and _top().is_ancestor_of(_focus()), "the card has the focus")
	assert_eq(await _walk_out(), [] as Array[String])
	await _key(KEY_ESCAPE)
	assert_eq(_app.stack().count(), 0, "no card is left")
	# The study.
	await _press(&"game_study")
	var study := _top()
	assert_eq(_top_id(), &"study")
	await _key(KEY_TAB)
	assert_true(_focus() != null and study.is_ancestor_of(_focus()), "the study has the keyboard")
	await _press(&"app_help")
	assert_eq(_top_id(), &"study", "precondition: Help stays out of a screen that hides the map")
	await _key(KEY_ESCAPE)
	assert_eq(_app.stack().count(), 0)
	await _press(&"game_study")
	await _key(KEY_TAB)
	assert_true(_focus() != null and _top().is_ancestor_of(_focus()), "the study opened again has it too")
	await _key(KEY_ESCAPE)
