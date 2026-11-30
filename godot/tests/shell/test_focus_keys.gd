## Enter and Space with a button of the HUD focused, in the real App with the mouse and the keys (issue 503): a button
## with a keyboard's focus (one that shows) keeps both and no season ends; a mouse leaves no focus that takes them, so
## Space ends the season from anywhere and presses nothing; the army panel, the country panel and the battle dock keep the
## keyboard on a button they draw anew; End turn by key works from the map, after a screen and after a button has gone.
## A screen that owns the keyboard (the country pick, the help) keeps its focus through a click; "Select army" by key
## hands the keyboard to the army panel; a works card opened by the mouse confirms with Space.
## Planted faults: MapInput without its _input or _shortcut_input (the one rule); a mouse press that keeps the keyboard's
## focus; a hidden focus that keeps Enter and Space; a panel that rebuilds with no focus given back; a battle dock that
## counts a mouse's focus as a button's; the one rule applied to a screen that owns the keyboard.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const GEN := &"GEN"

var _old: Array = []
var _vp: SubViewport = null
var _app: App = null


func before_each() -> void:
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_focus_keys_saves"
	RunLock.path = "user://test_focus_keys_running.lock"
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


## A new game from the command line `args`, 1600 x 900, the seasons ended at once with no report, once `up` says it is
## there. Popups are drawn inside the window, as in the game, so the hex menu gets the keys as it does there.
func _boot(args: PackedStringArray, up: Callable) -> void:
	var harness := UIHarness.new(Vector2i(1600, 900))
	Session.ai_enabled = false
	harness.mount(self)
	_vp = harness.viewport
	_vp.gui_embed_subwindows = true
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.pause_tree_when_modal = false
	_app.cli_args_override = args
	var s := Settings.new("macOS", true)
	var wanted := {"state/help_seen": true, "graphics/preload_next_season": false, "game/autosave": "off",
		"graphics/season_change": "instant", "game/season_report": "off", "game/movement": "instant"}
	for key: String in wanted:
		s.set_value(key, wanted[key])
	_app.set_settings_override(s)
	_vp.add_child(_app)
	for i: int in 900:
		if _app.map_scene() != null and not _app.is_starting() and bool(up.call()):
			break
		await get_tree().process_frame
	_app.map_scene().finish_loading()


## A Genoa game on the map, the capital a rich town.
func _open_app() -> void:
	await _boot(PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"]),
		func() -> bool: return _app.stack().count() == 0)
	ArmyFixture.rich(Session.game)
	ArmyFixture.town(Session.game, _capital(), 4, 30000)
	await _frames()


func _capital() -> Vector2i:
	return Countries.by_tag(Session.game, GEN).capital


func _panel() -> ArmyPanel:
	return _app.hud().army_panel()


## An army of `count` companies at the capital, its panel shown.
func _show_army(count: int = 2) -> Army:
	var army := ArmyFixture.army(Session.game, GEN, _capital(), 0, count)
	Session.game.version += 1
	_panel().show_army(army.id)
	await _frames()
	return army


## The check boxes of the army panel's companies, in order.
func _boxes() -> Array[CheckBox]:
	var out: Array[CheckBox] = []
	out.assign(_panel().body().find_children("*", "CheckBox", true, false))
	return out


func _focus() -> Control:
	return _vp.gui_get_focus_owner()


## The focus shows and is `control`'s.
func _keyboard_is_on(control: Control) -> bool:
	return control != null and _focus() == control and control.has_focus(true)


func _push_mouse(at: Vector2, button: MouseButton) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_vp.push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_vp.push_input(event)
		await get_tree().process_frame
	await _frames()


func _click(control: Control) -> void:
	assert_true(control != null and control.is_visible_in_tree(), "precondition: something to click")
	await _push_mouse(control.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _push_key(code: Key, pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	_vp.push_input(event)


## Waits out the short guard after a season or a screen, in which End turn is not heard: a key that ends no season then
## did not do so because of the guard.
func _guard() -> void:
	for i: int in 3000:
		if Time.get_ticks_msec() > _app.requests().flow.guard_until:
			break
		await get_tree().process_frame


func _key(code: Key) -> void:
	await _guard()
	for pressed: bool in [true, false]:
		_push_key(code, pressed)
		await get_tree().process_frame
	await _frames()


## True when a season has begun since `turn`, or is running.
func _season_since(turn: int) -> bool:
	return Session.game.turn != turn or _app.requests().flow.state() != SeasonFlow.State.IDLE


## `code` on the map: true when a season began (it is then played out).
func _ends_the_season(code: Key = KEY_SPACE) -> bool:
	var turn := Session.game.turn
	await _key(code)
	var began := _season_since(turn)
	for i: int in 900:
		if not began or (Session.game.turn != turn and _app.requests().flow.state() == SeasonFlow.State.IDLE):
			break
		await get_tree().process_frame
	await _frames(10)
	return began


## A keyboard's focus on the first company's box, then `button` pressed on the mouse at `control` (null: at `at`), a
## screen that click opened closed by Esc, then Space: [a season began, the box got ticked, a focus showed before Space].
func _stale_focus_then(control: Control, at: Vector2 = Vector2.ZERO, button: MouseButton = MOUSE_BUTTON_LEFT) -> Array:
	var box := _boxes()[0]
	box.grab_focus()
	if control != null:
		assert_true(control.is_visible_in_tree(), "precondition: something to click")
		at = control.get_global_rect().get_center()
	await _push_mouse(at, button)
	if _app.stack().count() > 0:
		await _key(KEY_ESCAPE)
		assert_eq(_app.stack().count(), 0, "precondition: closed")
	var shows := _focus() != null and _focus().has_focus(true)
	var began := await _ends_the_season()
	return [began, not _panel().ticked_units().is_empty(), shows]


# --- from the map -------------------------------------------------------------------------------------------------------


func test_space_and_enter_on_the_map_end_the_season() -> void:
	await _open_app()
	assert_eq([await _ends_the_season(KEY_SPACE), await _ends_the_season(KEY_ENTER)], [true, true])


func test_after_a_screen_opened_by_key_closes_space_ends_the_season() -> void:
	await _open_app()
	await _key(KEY_M)
	assert_eq(_app.stack().count(), 1, "precondition: the pause menu")
	await _key(KEY_ESCAPE)
	assert_true(await _ends_the_season())


# --- the army panel -----------------------------------------------------------------------------------------------------


func test_space_and_enter_on_a_focused_disband_ask_and_end_no_season() -> void:
	await _open_app()
	await _show_army()
	var turn := Session.game.turn
	var seen: Array = []
	for code: Key in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER]:
		_panel().action_button("disband").grab_focus()
		await _key(code)
		seen.append([_app.stack().top() is Confirm, _season_since(turn)])
		_app.stack().back()
		await _frames()
	assert_eq(seen, [[true, false], [true, false], [true, false]])
	assert_true(_keyboard_is_on(_panel().action_button("disband")), "the keyboard is back on Disband")


func test_space_on_a_focused_company_box_ticks_it_and_ends_no_season() -> void:
	await _open_app()
	await _show_army()
	_boxes()[0].grab_focus()
	var turn := Session.game.turn
	var seen: Array = []
	for i: int in 3:
		await _key(KEY_SPACE)
		seen.append(_panel().ticked_units().size())
	assert_eq([seen, _season_since(turn)], [[1, 0, 1], false])


func test_a_greyed_army_button_keeps_enter_and_space() -> void:
	await _open_app()
	await _show_army()
	var button := _panel().action_button("continue_march")
	assert_true(button.disabled, "precondition: nothing to continue")
	button.grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	await _key(KEY_SPACE)
	assert_eq([_season_since(turn), _keyboard_is_on(button)], [false, true])


func test_a_held_space_on_a_focused_army_button_ends_no_season() -> void:
	await _open_app()
	await _show_army()
	_boxes()[0].grab_focus()
	await _guard()
	var turn := Session.game.turn
	_push_key(KEY_SPACE, true)
	for i: int in 5:
		await get_tree().process_frame
		_push_key(KEY_SPACE, true, true)
	_push_key(KEY_SPACE, false)
	await _frames()
	assert_eq([_season_since(turn), _panel().ticked_units().size()], [false, 1])


## The standing's order draws the panel anew: the next press is on the same button, one frame later too.
func test_enter_again_on_a_button_the_panel_draws_anew_ends_no_season() -> void:
	await _open_app()
	var army := await _show_army()
	var war := _panel().body().find_children("*", "ArmyWar", true, false)[0] as ArmyWar
	war.standing_segment().button_for("withdraw").grab_focus()
	await _guard()
	var turn := Session.game.turn
	for press: int in 3:
		for pressed: bool in [true, false]:
			_push_key(KEY_ENTER, pressed)
		await get_tree().process_frame
	await _frames(10)
	var now := _panel().body().find_children("*", "ArmyWar", true, false)[0] as ArmyWar
	assert_eq([_season_since(turn), army.standing, _keyboard_is_on(now.standing_segment().button_for("withdraw"))],
		[false, Army.STANDING_WITHDRAW, true])


## Part of an army disbanded through the Confirm by the keys: the panel is drawn anew behind it and the keyboard comes back
## to the new Disband.
func test_after_a_confirmed_disband_the_keyboard_is_on_the_new_disband() -> void:
	await _open_app()
	var army := await _show_army(3)
	_panel().set_ticked(army.units[0].id, true)
	var old := _panel().action_button("disband")
	old.grab_focus()
	await _key(KEY_ENTER)
	var confirm := _app.stack().top() as Confirm
	(confirm.find_child("ConfirmButton", true, false) as Button).grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_eq([_app.stack().count(), army.units.size()], [0, 2], "precondition: one company gone")
	var button := _panel().action_button("disband")
	assert_eq([button != old, _keyboard_is_on(button)], [true, true])
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _app.stack().top() is Confirm], [false, true])


func test_when_the_whole_army_is_gone_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	_panel().action_button("disband").grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	var confirm := _app.stack().top() as Confirm
	(confirm.find_child("ConfirmButton", true, false) as Button).grab_focus()
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _panel().visible, _focus() == null], [false, false, true])
	assert_true(await _ends_the_season())


## Join: the panel goes to the army joined, which has no Join of its own, so the keyboard goes to the close button.
func test_enter_after_a_join_stays_in_the_panel() -> void:
	await _open_app()
	var other := ArmyFixture.army(Session.game, GEN, _capital(), 0, 1)
	await _show_army(1)
	_panel().action_button("merge_armies").grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_eq(_panel().shown_army(), other.id, "precondition: joined")
	assert_true(_keyboard_is_on(_panel().close_button()))
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _panel().visible], [false, false])
	assert_true(await _ends_the_season(), "the panel gone, Space is the map's")


func test_after_a_click_on_a_company_box_space_ends_the_season_and_ticks_nothing_more() -> void:
	await _open_app()
	await _show_army()
	await _click(_boxes()[0])
	assert_eq(_panel().ticked_units().size(), 1, "precondition: ticked by the mouse")
	var began := await _ends_the_season()
	assert_eq([began, _panel().ticked_units().size()], [true, 1])


func test_after_a_click_on_disband_and_back_space_ends_the_season_and_asks_nothing() -> void:
	await _open_app()
	await _show_army(1)
	await _click(_panel().action_button("disband"))
	assert_true(_app.stack().top() is Confirm, "precondition: asked")
	await _key(KEY_ESCAPE)
	var began := await _ends_the_season()
	assert_eq([began, _app.stack().count()], [true, 0])


# --- the country panel and the war --------------------------------------------------------------------------------------


func _country(tag: StringName) -> CountryPanel:
	_app.hud().country_requested.emit(tag)
	await _frames()
	var panel := _app.hud().country_panel()
	assert_eq(panel.shown_tag(), tag, "precondition: the country panel")
	return panel


func test_enter_on_open_the_study_opens_it_and_ends_no_season() -> void:
	await _open_app()
	var panel := await _country(GEN)
	var study := panel.find_child("OpenStudy", true, false) as Button
	study.grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _app.stack().top() is Study], [false, true])
	await _key(KEY_ESCAPE)
	assert_eq([_app.stack().count(), _keyboard_is_on(study)], [0, true])


## Declare war by the keys: the section is drawn anew behind the Confirm, the keyboard lands on the close button, whose
## Space closes the panel; the Space after that is the map's.
func test_after_a_declaration_by_the_keys_the_keyboard_stays_in_the_panel() -> void:
	await _open_app()
	var enemy := WarFixture.neighbour_of(Session.game, GEN)
	var panel := await _country(enemy)
	var war := panel.find_children("*", "CountryWar", true, false)[0] as CountryWar
	war.action_button("declare_war").grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	var confirm := _app.stack().top() as Confirm
	assert_not_null(confirm, "precondition: asked")
	(confirm.find_child("ConfirmButton", true, false) as Button).grab_focus()
	await _key(KEY_ENTER)
	assert_eq([_app.stack().count(), war.state()], [0, &"war"], "precondition: declared")
	assert_true(_keyboard_is_on(panel.close_button()))
	await _key(KEY_SPACE)
	assert_eq([_season_since(turn), panel.visible], [false, false])
	assert_true(await _ends_the_season())


## A war button of your own card goes to the other country's card, where it is not: the keyboard stays in the panel.
func test_enter_on_a_war_of_yours_keeps_the_keyboard_in_the_panel() -> void:
	await _open_app()
	var enemy := WarFixture.neighbour_of(Session.game, GEN)
	WarFixture.at_war(Session.game, GEN, enemy)
	Session.game.version += 1
	var panel := await _country(GEN)
	var war := panel.find_children("*", "CountryWar", true, false)[0] as CountryWar
	var links := war.find_children("*", "KitButton", true, false)
	assert_eq(links.size(), 1, "precondition: one war")
	(links[0] as Button).grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), panel.shown_tag(), _keyboard_is_on(panel.close_button())], [false, enemy, true])


func test_after_a_click_on_open_the_study_and_back_space_ends_the_season() -> void:
	await _open_app()
	var panel := await _country(GEN)
	await _click(panel.find_child("OpenStudy", true, false) as Button)
	assert_true(_app.stack().top() is Study, "precondition: the study")
	await _key(KEY_ESCAPE)
	var began := await _ends_the_season()
	assert_eq([began, _app.stack().count()], [true, 0])


# --- the battle dock ----------------------------------------------------------------------------------------------------


## A battle Genoa saw, kept in the game, open in the dock at day 1.
func _open_battle() -> BattleDock:
	var g := Session.game
	var war := CombatFixture.war()
	var fighters := [CombatFixture.pikemen(101, 0), CombatFixture.pikemen(102, 0), CombatFixture.pikemen(201, 1),
		CombatFixture.knights(202, 1)]
	var input := CombatFixture.input_of(war, fighters, 0, false, false)
	for f: Dictionary in fighters:
		for ud: UnitDef in g.defs.units:
			if String(ud.branch) == str(f["branch"]):
				f["kind"] = ud.id
				break
		f["army"] = 1 if int(f["side"]) == 0 else 2
	var enemy := WarFixture.neighbour_of(g, GEN)
	input["attacker"] = String(GEN)
	input["defender"] = String(enemy)
	var rng := Rng.new()
	rng.seed_with(1480)
	var record := BattleRecord.new()
	record.luck_before = rng.get_state()
	var out: Dictionary = Combat.fight(war, input, rng)
	record.id = g.next_record_id
	g.next_record_id += 1
	record.turn = g.turn
	record.hex = _capital()
	record.name = "Battle of Test, 1480"
	record.year = 1480
	record.attacker = GEN
	record.defender = enemy
	record.input = input.duplicate(true)
	record.frames.assign(out["frames"])
	record.end = out["end"]
	record.witnesses = PackedStringArray([String(GEN)])
	g.battle_records.append(record)
	g.version += 1
	assert_true(_app.requests().war.open_battle(record.id), "precondition: the dock opens")
	await _frames()
	var dock := _app.requests().war.dock()
	dock.go_to_day(1)
	await _frames()
	assert_gt(dock.day_count(), 2, "precondition: days to step")
	return dock


func _dock_button(dock: BattleDock, text: String) -> Button:
	for node: Node in dock.find_children("*", "KitButton", true, false):
		if (node as Button).text == text:
			return node as Button
	return null


func test_space_on_a_focused_dock_button_the_dock_draws_anew_ends_no_season() -> void:
	await _open_app()
	var dock := await _open_battle()
	var old := _dock_button(dock, "Show the place")
	old.grab_focus()
	var turn := Session.game.turn
	await _key(KEY_SPACE)
	dock.step_day(1)  # the body is drawn anew
	await _frames()
	var now := _dock_button(dock, "Show the place")
	assert_eq([now != old, _keyboard_is_on(now)], [true, true])
	await _key(KEY_SPACE)
	assert_false(_season_since(turn))


func test_after_a_click_in_the_dock_enter_plays_and_space_ends_the_season() -> void:
	await _open_app()
	var dock := await _open_battle()
	await _click(_dock_button(dock, ">"))
	assert_eq(dock.shown_day(), 2, "precondition: stepped by the mouse")
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	# Under reduce motion a play jumps to the last day.
	var played := dock.is_playing() or dock.shown_day() == dock.day_count()
	assert_eq([_season_since(turn), played], [false, true], "Enter plays the days")
	dock.stop()
	await _click(_dock_button(dock, "<"))
	var day := dock.shown_day()
	var began := await _ends_the_season()
	assert_eq([began, dock.shown_day()], [true, day])


# --- a click elsewhere on the HUD, and the map --------------------------------------------------------------------------


func test_after_a_click_on_the_top_bar_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	assert_eq(await _stale_focus_then(_app.hud().top_bar().layers_button()), [true, false, false])


func test_after_a_click_on_a_resource_chip_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	assert_eq(await _stale_focus_then(_app.hud().top_bar().chips().army_chip()), [true, false, false])


func test_after_a_click_on_the_zoom_buttons_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	var zoom := _app.hud().zoom_control().find_child("ZoomInButton", true, false) as Button
	assert_eq(await _stale_focus_then(zoom), [true, false, false])


func test_after_a_click_on_the_minimap_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	assert_eq(await _stale_focus_then(_app.hud().minimap()), [true, false, false])


func test_after_a_click_on_a_layer_switch_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	await _click(_app.hud().top_bar().layers_button())
	var popover := _app.hud().layers_popover()
	assert_true(popover.visible, "precondition: the layers")
	assert_eq(await _stale_focus_then(popover.grid_switch()), [true, false, false])


func test_after_a_click_on_the_task_flag_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	var flag := _app.hud().task_flag()
	assert_true(flag.is_visible_in_tree(), "precondition: something to do")
	assert_eq(await _stale_focus_then(flag), [true, false, false])


func test_after_a_click_on_a_notification_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	var cards := _app.hud().notifications()
	cards.add_line({"notify": true, "text": "A test notice.", "turn": Session.game.turn})
	await _frames()
	var close: Button = null
	for node: Node in cards.find_children("*", "Button", true, false):
		if (node as Button).text == "Close":
			close = node as Button
	assert_eq(await _stale_focus_then(close), [true, false, false])


func test_after_a_click_on_the_map_space_ends_the_season() -> void:
	await _open_app()
	await _show_army()
	assert_eq(await _stale_focus_then(null, Vector2(500, 450), MOUSE_BUTTON_MIDDLE), [true, false, false])


## The hex menu takes the keys while it is up (Space ends no season); once it is gone, Space is the map's, not the button's
## the keyboard was on before the right click.
func test_the_hex_menu_keeps_space_and_leaves_no_button_focused() -> void:
	await _open_app()
	await _show_army()
	var scene := _app.map_scene()
	scene.frame_at(scene.view().centre_of(_capital()), 1.0)
	await _frames()
	_boxes()[0].grab_focus()
	var at := scene.view().get_global_transform_with_canvas() * scene.view().centre_of(_capital())
	await _push_mouse(at, MOUSE_BUTTON_RIGHT)
	var menu := (scene.get_node("MapArmies") as MapArmies).hex_menu()
	assert_true(menu.visible, "precondition: the hex menu")
	var turn := Session.game.turn
	await _key(KEY_SPACE)
	await _key(KEY_ENTER)
	assert_false(_season_since(turn))
	await _key(KEY_ESCAPE)
	assert_false(menu.visible, "precondition: closed")
	var began := await _ends_the_season()
	assert_eq([began, _panel().ticked_units().is_empty()], [true, true])


## A tile window stepper pressed by the mouse queues one company; Space then ends the season and queues no second one.
func test_after_a_click_on_a_stepper_space_ends_the_season_and_queues_nothing_more() -> void:
	await _open_app()
	_app.map_scene().select_hex(_capital())
	await _frames()
	var window := _app.hud().tile_window()
	assert_true(window.show_tab(&"army"), "precondition: the Army tab")
	await _frames()
	var tab := window.tab_node() as ArmyTab
	await _click(tab.company_rows()[0].plus_button())
	assert_eq(Recruiting.queue_at(Session.game, GEN, _capital()).size(), 1, "precondition: queued")
	var queued := Session.game.next_muster_id
	var began := await _ends_the_season()
	assert_eq([began, Session.game.next_muster_id], [true, queued])


# --- screens that own the keyboard --------------------------------------------------------------------------------------


## A new game with no country chosen: the pick is up.
func _open_pick() -> CountryPick:
	await _boot(PackedStringArray(["--new-game", "--seed=1480"]),
		func() -> bool: return _app.stack().has_screen(&"country_pick"))
	await _frames(20)
	return _app.stack().top() as CountryPick


## True when a toast on the HUD says to choose a country first: a key of the pick reached the map.
func _told_to_choose() -> bool:
	for node: Node in _app.hud().find_children("*", "Label", true, false):
		var label := node as Label
		if label.is_visible_in_tree() and label.text.to_lower().contains("choose your country"):
			return true
	return false


func test_in_the_pick_a_click_on_a_row_then_enter_or_space_plays_it() -> void:
	var seen: Array = []
	for code: Key in [KEY_ENTER, KEY_SPACE]:
		var pick := await _open_pick()
		var tag := pick.row_tags()[1]
		await _click(pick.row_button(tag))
		assert_eq([pick.shown_tag(), Session.player_tag()], [tag, &""], "precondition: shown by the click")
		await _key(code)
		seen.append([Session.player_tag() == tag, _told_to_choose()])
		Session.end_game()
		_vp.queue_free()
		await _frames(3)
	assert_eq(seen, [[true, false], [true, false]])


## A click on the map leaves the list its keyboard: Down moves and shows, Enter plays.
func test_in_the_pick_after_a_map_click_the_arrows_and_enter_work_the_list() -> void:
	var pick := await _open_pick()
	assert_eq(_focus(), pick.row_button(pick.row_tags()[0]), "precondition: the first row")
	await _push_mouse(Vector2(900, 450), MOUSE_BUTTON_LEFT)
	var tag := pick.row_tags()[1]
	await _key(KEY_DOWN)
	assert_eq([pick.shown_tag(), _focus() == pick.row_button(tag)], [tag, true], "Down moves in the list")
	await _push_mouse(Vector2(900, 450), MOUSE_BUTTON_MIDDLE)
	await _key(KEY_ENTER)
	assert_eq([Session.player_tag() == tag, _told_to_choose()], [true, false])


## The help's Close has the keyboard while the help is up: a click on its page keeps it, and Enter closes the help.
func test_after_a_click_on_the_help_enter_closes_it_and_ends_no_season() -> void:
	await _open_app()
	await _key(KEY_F1)
	var help := _app.stack().top() as HelpOverlay
	assert_not_null(help, "precondition: the help")
	await _push_mouse(help.close_button().get_global_rect().position - Vector2(200, 100), MOUSE_BUTTON_LEFT)
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _app.stack().count()], [false, 0])


# --- Select army and the works card -------------------------------------------------------------------------------------


## The capital's Army tab with one army on the hex; its "Select army" button.
func _select_army_button() -> Button:
	ArmyFixture.army(Session.game, GEN, _capital(), 0, 1)
	Session.game.version += 1
	_app.map_scene().select_hex(_capital())
	await _frames()
	var window := _app.hud().tile_window()
	assert_true(window.show_tab(&"army"), "precondition: the Army tab")
	await _frames()
	return (window.tab_node() as ArmyTab).armies_short_button()


## "Select army" by the keys closes the tile window: the keyboard goes to the army panel's close button, so a second
## Enter closes that panel instead of ending the season.
func test_select_army_by_the_keyboard_hands_it_to_the_army_panel() -> void:
	await _open_app()
	(await _select_army_button()).grab_focus()
	var turn := Session.game.turn
	await _key(KEY_ENTER)
	assert_eq([_panel().visible, _keyboard_is_on(_panel().close_button())], [true, true])
	await _key(KEY_ENTER)
	assert_eq([_season_since(turn), _panel().visible], [false, false])
	assert_true(await _ends_the_season())


func test_select_army_by_the_mouse_leaves_space_to_the_map() -> void:
	await _open_app()
	await _click(await _select_army_button())
	assert_true(_panel().visible, "precondition: the army panel")
	assert_true(await _ends_the_season())


## The owner's decision: a works card the player opened with the mouse (a building's hammer) keeps Space on its Begin, as
## a confirmation.
func test_space_on_a_works_card_opened_by_the_mouse_begins_the_work_and_ends_no_season() -> void:
	await _open_app()
	_app.settings().set_value("game/confirm_works", "always")
	_app.map_scene().select_hex(_capital())
	await _frames()
	var hammer: Button = null
	for row: BuildingRow in _app.hud().tile_window().building_rows():
		if hammer == null and row.hammer() != null and row.hammer().is_visible_in_tree() and not row.hammer().disabled:
			hammer = row.hammer()
	await _click(hammer)
	var card := _app.stack().top() as WorksPreview
	assert_not_null(card, "precondition: the card")
	assert_true(_keyboard_is_on(card.card().begin_button()), "precondition: Begin holds the keyboard")
	var turn := Session.game.turn
	var done := Session.game.action_log.size()
	await _key(KEY_SPACE)
	assert_eq([_season_since(turn), Session.game.action_log.size() - done, _app.stack().count()], [false, 1, 0])
