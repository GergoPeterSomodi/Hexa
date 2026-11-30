## The recruitment queue in the tile window and the Raise companies window (docs/design/recruitment-queue.md section 8, task
## RQ11): the stepper, the queue list, the footer's row, the line of a missing barracks, the Raise window's head and stepper,
## the toasts, and the keyboard for every one of them. Planted faults: a stepper that acts on a hover or a focus; a minus
## that withdraws another company than its own; a footer row on another country's tile; a focus lost after a press.
extends GutTest

const WINDOW := "res://shell/panels/tile_window.tscn"
const TAG := ArmyFixture.TAG
const SIZE := Vector2i(1280, 720)

var _g: Game
var _hex := Vector2i(-1, -1)
var _vp: SubViewport = null
var _win: TileWindow = null
var _toasts: Array = []


func before_each() -> void:
	Bindings.reset_defaults()
	Bindings.ensure()
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	ArmyFixture.town(_g, _hex)
	ArmyFixture.barracks(_g, _hex)
	ArmyFixture.rich(_g)
	Session.start_game(_g)
	_toasts = []


func after_each() -> void:
	Session.end_game()
	Bindings.reset_defaults()
	await get_tree().process_frame


func _frames(n: int = 4) -> void:
	for i: int in n:
		await get_tree().process_frame


## The window on `hex` with the Army tab open (or the tab the window picks when `army_tab` is false).
func _open(hex: Vector2i, army_tab: bool = true) -> TileWindow:
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.gui_disable_input = false
	add_child_autofree(_vp)
	_win = (load(WINDOW) as PackedScene).instantiate() as TileWindow
	_vp.add_child(_win)
	_win.theme = KitTheme.load_for(1.0)
	_win.position = Vector2(float(SIZE.x - Tokens.TILE_WINDOW_W), 64.0)
	_win.toast_requested.connect(func(text: String, tone: StringName) -> void: _toasts.append([text, tone]))
	Session.drain()
	_win.show_hex(hex)
	if army_tab:
		assert_true(_win.show_tab(&"army"), "the Army tab opens")
	await _frames()
	return _win


func _tab() -> ArmyTab:
	return _win.tab_node() as ArmyTab


func _row(kind: int) -> CompanyRow:
	for row: CompanyRow in _tab().company_rows():
		if row.kind == kind:
			return row
	return null


func _recruit() -> RecruitLine:
	return _win.get_node("%RecruitRow") as RecruitLine


func _queued_kinds() -> Array:
	return Recruiting.queue_at(_g, TAG, _hex).map(func(m: Muster) -> int: return m.kind)


func _queue(kinds: Array) -> void:
	for kind: int in kinds:
		assert_true(bool(Session.act("raise", {"hex": _hex, "kind": kind, "count": 1}).get("ok", false)), "queued %d" % kind)


## A left click in the middle of a control of the window.
func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	_move(at)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		_vp.push_input(event)
	await _frames()


func _move(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_vp.push_input(motion)


## A key pressed and let go in the window's viewport.
func _key(code: Key, shift: bool = false, vp: SubViewport = null) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.shift_pressed = shift
		event.pressed = pressed
		(vp if vp != null else _vp).push_input(event)
	await _frames()


func _focused() -> Control:
	return _vp.gui_get_focus_owner()


## Every label's and button's words and every tooltip under `node` that shows.
func _words(node: Node, out: PackedStringArray) -> PackedStringArray:
	var control := node as Control
	if control != null:
		if not control.visible:
			return out
		if control.tooltip_text != "":
			out.append("tip " + control.tooltip_text)
		if control is Label:
			out.append((control as Label).text)
		elif control is Button:
			out.append((control as Button).text)
	for child: Node in node.get_children():
		_words(child, out)
	return out


# --- the stepper --------------------------------------------------------------------------------------------------------


func test_a_click_on_plus_queues_one_and_the_stepper_counts_it() -> void:
	await _open(_hex)
	assert_eq([_row(0).queued_text(), _row(0).minus_button().disabled, _row(0).minus_button().tooltip_text],
		["0", true, "None queued"])
	await _click(_row(0).plus_button())
	await _click(_row(0).plus_button())
	assert_eq([_queued_kinds(), _row(0).queued_text(), _row(0).minus_button().disabled], [[0, 0], "2", false])
	assert_eq(_toasts.size(), 2)
	assert_eq(_toasts[0], ["Queued 1 company of pikemen at %s: −25 ducats, −1 iron. Ready %s." % [
		Military.hex_text(_g, _hex), Calendar.date_text(_g.turn + 1, _g.start_year)], &"plain"])


## Decision 3: a withdrawal gives everything back, with no confirm box; the minus takes the newest of its kind.
func test_a_click_on_minus_withdraws_the_newest_of_the_kind_and_gives_everything_back() -> void:
	var country := Countries.by_tag(_g, TAG)
	_queue([0, 1])
	var ducats := country.treasury
	var stock := country.stock.duplicate()
	var people := _g.state.people.duplicate()
	_queue([0])
	var ids: Array = [_g.musters[0].id, _g.musters[1].id]
	await _open(_hex)
	await _click(_row(0).minus_button())
	assert_eq([_g.musters.map(func(m: Muster) -> int: return m.id), country.treasury, country.stock, _g.state.people],
		[ids, ducats, stock, people])
	assert_eq(_toasts, [["Withdrawn: 1 company of pikemen at %s: +25 ducats, +1 iron, 500 men go home." %
		Military.hex_text(_g, _hex), &"plain"]])


func test_a_refused_plus_and_an_empty_minus_do_nothing_when_clicked() -> void:
	Countries.by_tag(_g, TAG).treasury = 0
	await _open(_hex)
	var before := [_g.digest(), Session.unsaved_actions]
	await _click(_row(0).plus_button())
	await _click(_row(0).minus_button())
	assert_eq([_g.digest(), Session.unsaved_actions, _toasts], [before[0], before[1], []])


func test_a_locked_kind_shows_a_lock_on_its_plus() -> void:
	ArmyFixture.town(_g, _hex, 2)
	await _open(_hex)
	var bombards := _g.defs.units.filter(func(u: UnitDef) -> bool: return u.key == &"bombards")[0] as UnitDef
	var locked := _row(bombards.id).plus_button()
	assert_eq([locked.disabled, locked.text, locked.icon != null, locked.tooltip_text],
		[true, "", true, "Bombards are raised in a town or larger"])
	assert_eq([_row(0).plus_button().text, _row(0).plus_button().icon == null], ["+", true])


# --- the queue's list ---------------------------------------------------------------------------------------------------


func test_no_queue_shows_no_heading_and_no_footer_row() -> void:
	await _open(_hex)
	assert_eq([_tab().queue_rows().size(), _words(_tab(), PackedStringArray()).has("Queued"), _recruit().visible],
		[0, false, false])
	assert_true((_win.get_node("%QueueNote") as Label).is_visible_in_tree(), "the idle line")


func test_a_queue_rows_minus_withdraws_that_company() -> void:
	_queue([0, 1, 0])
	await _open(_hex)
	var rows := _tab().queue_rows()
	assert_eq([rows.size(), _words(_tab(), PackedStringArray()).has("Queued")], [3, true])
	assert_true(rows[0].state_text().contains("in training: ready "), rows[0].state_text())
	var keep: Array = [_g.musters[1].id, _g.musters[2].id]
	await _click(rows[0].minus_button())
	assert_eq(_g.musters.map(func(m: Muster) -> int: return m.id), keep, "the first row's company, not another")
	assert_eq(_tab().queue_rows().size(), 2)
	assert_true(_tab().queue_rows()[0].state_text().contains("in training: ready "), "the next is in training")


func test_a_waiting_queue_is_in_the_bad_tone_and_can_still_be_withdrawn() -> void:
	_queue([0, 0])
	ArmyFixture.army(_g, TAG, _hex, 0, _g.defs.stack_limit)
	_g.version += 1
	await _open(_hex)
	var rows := _tab().queue_rows()
	assert_eq([rows[0].state_text(), rows[0].is_bad(), rows[1].state_text(), rows[1].is_bad()],
		["· waiting: no room (12 of 12)", true, "· waiting its turn", true])
	assert_eq([_recruit().theme_type_variation, _recruit().text],
		[&"ButtonTileRecruitBad", "Pikemen · waiting: no room (12 of 12)"])
	await _click(rows[1].minus_button())
	assert_eq(_g.musters.size(), 1)


# --- the footer ---------------------------------------------------------------------------------------------------------


func test_the_footer_shows_the_company_in_training_on_every_tab_and_opens_the_army_tab() -> void:
	_queue([1, 0])
	await _open(_hex, false)
	assert_true(_win.show_tab(&"town"))
	await _frames()
	var line := _recruit()
	var head := (_win.get_node("%QueueTitle") as Control).get_parent() as Control
	assert_eq([line.is_visible_in_tree(), line.text, head.visible],
		[true, "Crossbowmen · ready %s" % Calendar.date_text(_g.turn + 1, _g.start_year), false],
		"one row, and no idle line beside it")
	var before := _g.digest()
	await _click(line)
	assert_eq([_win.tab_open(), _g.digest()], [&"army", before], "the click opens the tab and acts on nothing")


func test_with_a_work_under_way_the_footer_keeps_its_row_above_the_company() -> void:
	_queue([0])
	var started := false
	for option: Dictionary in ImprovePreview.options_of(_g, TAG, _hex):
		if not started:
			var args := {"hex": _hex, "family": option["family"]}
			started = bool(Session.act(String(option["action"]), args).get("ok", false))
	assert_true(started, "precondition: a work can begin on the town")
	await _open(_hex)
	var work := _win.get_node("%QueueRow") as Control
	assert_true(work.is_visible_in_tree() and _recruit().is_visible_in_tree(), "both rows")
	assert_lt(work.global_position.y, _recruit().global_position.y, "the work above the company")


func test_the_footer_row_goes_with_the_last_company() -> void:
	_queue([0])
	await _open(_hex)
	await _click(_tab().queue_rows()[0].minus_button())
	assert_eq([_recruit().visible, (_win.get_node("%QueueNote") as Label).is_visible_in_tree()], [false, true])


## Section 6, fog: two games that differ only in another country's queue look alike on its tile: no row, list or footer.
func test_another_countrys_queue_changes_nothing_the_window_shows() -> void:
	var theirs := ArmyFixture.NO_HEX
	var other := &""
	Sight.refresh(_g)
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		var owner := Territory.owner_tag(_g, hex)
		if owner != &"" and owner != TAG and int(_g.state.main_use[i]) == ImproveRules.SETTLEMENT \
				and Knowledge.sees(_g, TAG, hex):
			theirs = hex
			other = owner
			break
	assert_ne(theirs, ArmyFixture.NO_HEX, "precondition: a foreign settlement in sight")
	ArmyFixture.barracks(_g, theirs)
	ArmyFixture.army(_g, other, theirs, 0, 1)  # so that the Army tab is live there
	_g.version += 1
	await _open(theirs, false)
	var plain: Array = []
	for id: StringName in _win.live_tab_ids():
		_win.show_tab(id)
		await _frames()
		plain.append_array(_words(_win, PackedStringArray()))
	var m := Muster.new()
	m.id = _g.next_muster_id
	_g.next_muster_id += 1
	m.tag = other
	m.hex = theirs
	m.kind = 0
	m.queued_turn = _g.turn
	m.seasons_left = 1
	m.paid = 25
	m.levy.assign([[theirs, 500]])
	_g.musters.append(m)
	_g.version += 1
	_win.refresh()
	await _frames()
	var queued: Array = []
	for id: StringName in _win.live_tab_ids():
		_win.show_tab(id)
		await _frames()
		queued.append_array(_words(_win, PackedStringArray()))
	assert_gt(plain.size(), 10, "precondition: the window has words")
	assert_eq(queued, plain)
	assert_true(_win.show_tab(&"army"))
	await _frames()
	assert_eq([_recruit().visible, _tab().company_rows().size(), _tab().queue_rows().size()], [false, 0, 0])


# --- the line of a missing barracks --------------------------------------------------------------------------------------


func _bare() -> void:
	_g.state.barracks[_g.map.index_of(_hex)] = 0
	_g.version += 1


func test_a_click_on_the_no_barracks_line_opens_the_town_tab() -> void:
	_bare()
	await _open(_hex)
	var before := _g.digest()
	await _click(_tab().barracks_button())
	assert_eq([_win.tab_open(), _g.digest()], [&"town", before])


func test_the_keyboard_on_the_no_barracks_line_lands_on_the_barracks_tile() -> void:
	_bare()
	await _open(_hex)
	_tab().barracks_button().grab_focus()
	await _key(KEY_ENTER)
	assert_eq(_win.tab_open(), &"town")
	var barracks: Array = _win.building_rows().filter(func(r: BuildingRow) -> bool:
		return (r.data().get("option", {}) as Dictionary).get("action", &"") == Works.BARRACKS)
	assert_eq(barracks.size(), 1, "precondition: the town offers a barracks")
	assert_eq(_focused(), (barracks[0] as BuildingRow).hammer())


# --- the keyboard -------------------------------------------------------------------------------------------------------


## Plus and minus work from the keyboard, and the focus stays on its button while the window draws itself anew.
func test_enter_on_plus_queues_again_and_again_and_shift_tab_reaches_the_minus() -> void:
	await _open(_hex)
	_row(1).plus_button().grab_focus()
	await _key(KEY_ENTER)
	assert_eq(_focused(), _row(1).plus_button(), "the focus stays on the plus")
	await _key(KEY_ENTER)
	await _key(KEY_SPACE)
	assert_eq(_queued_kinds(), [1, 1, 1])
	await _key(KEY_TAB, true)
	assert_eq(_focused(), _row(1).minus_button(), "Shift+Tab goes to the minus")
	await _key(KEY_ENTER)
	assert_eq([_queued_kinds(), _focused()], [[1, 1], _row(1).minus_button()])
	await _key(KEY_TAB)
	assert_eq(_focused(), _row(1).plus_button(), "Tab goes back to the plus")


func test_enter_on_a_queue_rows_minus_moves_the_focus_to_the_row_that_takes_its_place() -> void:
	_queue([0, 1, 2])
	await _open(_hex)
	var ids: Array = _g.musters.map(func(m: Muster) -> int: return m.id)
	_tab().queue_rows()[1].minus_button().grab_focus()
	await _key(KEY_ENTER)
	assert_eq(_queued_kinds(), [0, 2])
	assert_eq(_focused(), _tab().queue_rows()[1].minus_button(), "the third company's, now second (%s)" % str(ids))
	await _key(KEY_ENTER)
	assert_eq([_queued_kinds(), _focused()], [[0], _tab().queue_rows()[0].minus_button()], "the last row's: the one before")
	await _key(KEY_ENTER)
	assert_eq([_queued_kinds(), _focused()], [[], _row(0).minus_button()], "the list gone: the kind's greyed minus")
	await _key(KEY_ENTER)
	assert_eq([_queued_kinds(), _row(0).minus_button().disabled], [[], true], "where Enter does nothing")


func test_enter_on_the_footer_row_opens_the_army_tab() -> void:
	_queue([0])
	await _open(_hex, false)
	_win.show_tab(&"town")
	await _frames()
	_recruit().grab_focus()
	await _key(KEY_ENTER)
	assert_eq([_win.tab_open(), _focused()], [&"army", _recruit()])


func test_tab_walks_through_every_button_of_the_army_tab_and_the_footer() -> void:
	_queue([0, 1])
	ArmyFixture.army(_g, TAG, _hex, 0, 1)
	_g.version += 1
	await _open(_hex)
	var want: Array[Control] = [_tab().show_all_button(), _recruit()]
	assert_true(_tab().armies_short_button().is_visible_in_tree(), "precondition: the armies' button")
	want.append(_tab().armies_short_button())
	for row: CompanyRow in _tab().company_rows():
		for button: Button in [row.minus_button(), row.plus_button()]:
			if not button.disabled:
				want.append(button)
	for line: QueueRow in _tab().queue_rows():
		want.append(line.minus_button())
	var seen := {}
	_tab().show_all_button().grab_focus()
	for step: int in 60:
		seen[_focused()] = true
		await _key(KEY_TAB)
	var missed: Array = want.filter(func(c: Control) -> bool: return not seen.has(c)).map(
		func(c: Control) -> String: return str(c.get_path()))
	assert_eq(missed, [])


## No action without a press: opening, hovering, focusing and walking over every control leaves the game as it was.
func test_hovering_and_focusing_the_controls_queues_and_withdraws_nothing() -> void:
	_queue([0, 1])
	var before := [_g.digest(), Session.unsaved_actions]
	await _open(_hex)
	var buttons: Array[Control] = [_tab().show_all_button(), _recruit()]
	for row: CompanyRow in _tab().company_rows():
		buttons.append_array([row, row.minus_button(), row.plus_button()])
	for line: QueueRow in _tab().queue_rows():
		buttons.append_array([line, line.minus_button()])
	for control: Control in buttons:
		_move(control.get_global_rect().get_center())
		if control is Button:
			control.grab_focus()
		await get_tree().process_frame
	for step: int in 30:
		await _key(KEY_TAB)
	_win.refresh()
	await _frames()
	assert_eq([_g.digest(), Session.unsaved_actions, _toasts], [before[0], before[1], []])


## A press of the mouse leaves no focus behind on the new rows (no hover card stays up once the pointer has gone).
func test_a_mouse_press_leaves_no_focus_behind() -> void:
	await _open(_hex)
	await _click(_row(0).plus_button())
	assert_null(_focused())


## In the App, Enter and Space are also "End turn": on a focused control of the window or of the Raise window, a greyed one
## too, they press it and the season does not end.
func test_in_the_app_the_keys_on_the_queues_controls_never_end_the_season() -> void:
	var old: Array = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.end_game()
	Session.save_dir = "user://test_recruit_window_saves"
	RunLock.path = "user://test_recruit_window_running.lock"
	var harness := UIHarness.new()
	harness.mount(self)
	var app := preload("res://shell/app/app.tscn").instantiate() as App
	app.settings_path = ""
	app.allow_tree_quit = false
	app.pause_tree_when_modal = false
	app.cli_args_override = PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"])
	var s := Settings.new("macOS", true)
	s.set_value("state/help_seen", true)
	s.set_value("game/autosave", "off")
	app.set_settings_override(s)
	harness.viewport.add_child(app)
	for i: int in 600:
		if app.map_scene() != null and app.stack().count() == 0 and not app.is_starting():
			break
		await get_tree().process_frame
	app.map_scene().finish_loading()
	_vp = harness.viewport
	_g = Session.game
	ArmyFixture.rich(_g)
	_hex = Countries.by_tag(_g, TAG).capital
	app.map_scene().select_hex(_hex)
	await _frames()
	_win = app.hud().tile_window()
	assert_true(_win.show_tab(&"army"))
	await _frames()
	var ran := 0  # presses after which a season was running or had ended
	_row(0).plus_button().grab_focus()
	for code: Key in [KEY_ENTER, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ENTER, KEY_ENTER, KEY_SPACE]:
		await _key(code)
		ran += int(app.requests().flow.state() != SeasonFlow.State.IDLE)
	assert_eq([ran, _g.turn, _queued_kinds().size(), _row(0).plus_button().disabled], [0, 1, 5, true],
		"five queued, then the greyed plus")
	for pick: Callable in [func() -> Control: return _tab().queue_rows()[0].minus_button(),
			func() -> Control: return _recruit(), func() -> Control: return _tab().show_all_button()]:
		(pick.call() as Control).grab_focus()
		await _key(KEY_ENTER)
		ran += int(app.requests().flow.state() != SeasonFlow.State.IDLE)
	assert_true(app.stack().top() is RaiseScreen, "Show all opened the Raise window from the keyboard")
	var screen := app.stack().top() as RaiseScreen
	await _frames()
	screen.company_rows()[0].plus_button().grab_focus()
	for code: Key in [KEY_ENTER, KEY_SPACE, KEY_ENTER]:
		await _key(code)
		ran += int(app.requests().flow.state() != SeasonFlow.State.IDLE)
	assert_eq([ran, _g.turn, _queued_kinds().size()], [0, 1, 5], "one withdrawn, one queued back, the rest greyed")
	screen.frame().closed.emit()
	await _frames()
	app.map_scene().select_hex(_hex)
	await _frames()
	_vp.gui_release_focus()
	await _click(_recruit())  # a mouse's focus stays on the footer's row, unseen: the key is still "End turn"
	assert_eq(app.requests().flow.state(), SeasonFlow.State.IDLE, "the click itself ends nothing")
	await _key(KEY_SPACE)
	assert_ne(app.requests().flow.state(), SeasonFlow.State.IDLE, "Space after a click ends the season, as before")
	Session.end_game()
	harness.dispose()
	await _frames(2)
	RunLock.clear()
	Session.save_dir = old[0]
	RunLock.path = old[1]
	Session.ai_enabled = old[2]
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


# --- the armies' button --------------------------------------------------------------------------------------------------


func test_the_armies_button_selects_the_first_army() -> void:
	var army := ArmyFixture.army(_g, TAG, _hex, 0, 1)
	ArmyFixture.army(_g, TAG, _hex, 1, 1)
	ArmyFixture.army(_g, TAG, _hex, 0, 1)
	_queue([0, 1, 2, 0, 1])
	await _open(_hex)
	var button := _tab().armies_short_button()
	assert_eq([button.is_visible_in_tree(), button.text], [true, "Select army (3)"], "precondition: three armies")
	var asked: Array = []
	_win.app_requested.connect(func(what: StringName, args: Dictionary) -> void: asked.append([what, int(args["army"])]))
	button.grab_focus()
	await _key(KEY_ENTER)
	assert_eq(asked, [[&"select_army", army.id]])


# --- the Raise companies window -----------------------------------------------------------------------------------------


func _raise_window(harness: UIHarness) -> RaiseScreen:
	harness.mount(self)
	harness.stack.theme = KitTheme.load_for(1.0)
	var screen := ScreenIds.make(&"raise_screen") as RaiseScreen
	harness.stack.push(screen)
	screen.open_for(_hex)
	await _frames()
	return screen


func test_the_raise_window_has_the_head_the_stepper_and_the_shared_refusal_once() -> void:
	_queue([0, 0])
	var harness := UIHarness.new()
	var screen := await _raise_window(harness)
	assert_eq(screen.head_label().text, "%s · Men to levy %s · queue 2 of 5" % [Military.hex_text(_g, _hex),
		Words.number(Military.men_at_hand(_g, TAG, _hex))])
	assert_eq([screen.company_rows()[0].queued_text(), screen.refusal_text()], ["2", ""])
	screen.company_rows()[0].minus_button().pressed.emit()
	await _frames()
	assert_eq([_queued_kinds(), screen.company_rows()[0].queued_text()], [[0], "1"])
	_queue([1, 1, 1, 1])
	await _frames()
	var words := "Queue full: 5 of 5. Withdraw one to change it."
	var said := Array(_words(screen, PackedStringArray())).count(words)
	assert_eq([screen.refusal_text(), said], [words, 1], "once under the head, not again on a row")
	harness.stack.clear()


func test_the_raise_windows_stepper_works_from_the_keyboard() -> void:
	var harness := UIHarness.new()
	var screen := await _raise_window(harness)
	screen.company_rows()[0].plus_button().grab_focus()
	await _key(KEY_ENTER, false, harness.viewport)
	await _key(KEY_ENTER, false, harness.viewport)
	assert_eq(_queued_kinds(), [0, 0])
	assert_eq(harness.viewport.gui_get_focus_owner(), screen.company_rows()[0].plus_button())
	await _key(KEY_TAB, true, harness.viewport)
	assert_eq(harness.viewport.gui_get_focus_owner(), screen.company_rows()[0].minus_button())
	await _key(KEY_ENTER, false, harness.viewport)
	assert_eq(_queued_kinds(), [0])
	harness.stack.clear()
