## The battle window (battle board build plan 0, BB24 and BB25): a kept battle on the window's board, round by round, in
## a 1280 x 720 screen with the Studiolo theme. Records are fought or hand-made by BattleSample on the small test game
## (Genoa the player). Planted faults (P): a witness's tile with a key or a back row; a spot with nothing to say; words
## under 15 px; a tile outside the window on 3, 5 or 7 lanes or on a small screen; a pulse on crossbows or guns; effects
## under reduce motion; a repeated or held key that skips rounds; Enter taken from a focused button; Alt+Enter fighting
## a
## round; a repeated click closing the window; a country's name cut off; an old hover card; the captured counted twice.
@warning_ignore_start("integer_division")
extends GutTest

const GEN := &"GEN"
const SAV := &"SAV"
const MLO := &"MLO"

var _g: Game = null
var _hex := Vector2i.ZERO
var _harness: UIHarness = null
var _window: BattleWindow = null


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	Session.start_game(_g)


func after_each() -> void:
	Session.end_game()
	await get_tree().process_frame


## A window on a screen of `view_size`, its theme the given one.
func _open_screen(view_size: Vector2i = Vector2i(1280, 720), motion: bool = false, high: bool = false) -> void:
	_harness = UIHarness.new(view_size)
	_harness.settings.set_value("accessibility/reduce_motion", not motion)
	_harness.settings.set_value("accessibility/high_contrast", high)
	_harness.mount(self)
	_harness.stack.theme = KitTheme.load_for(1.0, &"auto", high)
	_window = ScreenIds.make(&"battle_window") as BattleWindow
	_harness.stack.push(_window)
	await _frames()


func _frames(n: int = 3) -> void:
	for _i: int in n:
		await get_tree().process_frame


## Genoa attacks Savoy with horse, pikes, crossbows and guns, three lanes, five rounds, fought and replayable.
func _fought(attacker: StringName = GEN, defender: StringName = SAV,
		witnesses: PackedStringArray = PackedStringArray()) -> BattleRecord:
	return BattleSample.fought(_g, BattleSample.long_input(_g), _hex, attacker, defender, BattleSample.LONG_SEED,
		witnesses)


func _wide(width: int, per_side: Array[String], days: int = 8) -> BattleRecord:
	return BattleSample.wide(_g, width, per_side, per_side, days, _hex, GEN, SAV)


func _shown(record: BattleRecord) -> void:
	assert_true(_window.show_record(record.id), "precondition: the window shows the battle")
	await _frames()


func _push_key(code: Key, echo: bool = false, alt: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.alt_pressed = alt
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = echo and pressed
		_harness.push_input(event)
		await get_tree().process_frame


## A mouse click in the middle of `rect` (the harness's screen), the second of a double click with `double`.
func _click_at(rect: Rect2, double: bool = false) -> void:
	var at := rect.get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_harness.push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		event.double_click = double and pressed
		_harness.push_input(event)
		await get_tree().process_frame
	await _frames()


## Every visible Label under the window (the hover card's too).
func _labels() -> Array[Label]:
	var out: Array[Label] = []
	for node: Node in _window.find_children("*", "Label", true, false):
		if (node as Label).is_visible_in_tree() and (node as Label).text != "":
			out.append(node as Label)
	return out


func _spots() -> Array[BattleSpot]:
	var out: Array[BattleSpot] = []
	for node: Node in _window.find_children("*", "Control", true, false):
		if node is BattleSpot and (node as BattleSpot).is_visible_in_tree():
			out.append(node as BattleSpot)
	return out


## The rectangle of a control in the window's frame, in the frame's own coordinates.
func _in_pane(control: Control) -> Rect2:
	var to_pane := _window.pane().get_global_transform().affine_inverse() * control.get_global_transform()
	return to_pane * Rect2(Vector2.ZERO, control.size)


## What is wrong with the board: a tile outside the frame, two lane tiles over each other.
func _layout_faults() -> Array[String]:
	var out: Array[String] = []
	var frame := Rect2(Vector2.ZERO, _window.pane().size).grow(0.5)
	var lanes: Array[Rect2] = []
	for spot: BattleSpot in _spots():
		var area := _in_pane(spot)
		if not frame.encloses(area):
			out.append("outside the frame: %s %s" % [spot.accessibility_name, area])
		var tile := spot as BattleCompanyTile
		if tile != null and (tile.row == &"front" or tile.row == &"back"):
			for other: Rect2 in lanes:
				if other.intersects(area):
					out.append("two tiles over each other at %s" % area)
			lanes.append(area)
	return out


# ----- rounds -------------------------------------------------------------------------------------------------------------


func test_it_opens_on_the_line_up_and_fight_round_steps_one_day() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	assert_eq([_window.shown_record(), _window.shown_day(), _window.day_count()], [r.id, 0, r.frames.size()])
	assert_eq([_window.title_text(), _window.header().round_text()], ["Battle of Cerano", "Line-up"])
	assert_eq(_window.fight_button().text, "Fight round 1")
	assert_eq([_window.fight_button().visible, _window.auto_button().visible, _window.done_button().visible,
		_window.result_card().visible], [true, true, false, false])
	await _frames()
	var fight := _in_pane(_window.fight_button())
	var auto := _in_pane(_window.auto_button())
	# Step 4: the buttons sit right of the plan cards, centred in that place (BattleFooter.ROW_LEFT to the footer's edge).
	var place := BattleWindow.BORDER + BattleFooter.ROW_LEFT + (BattleWindow.INNER_W - BattleFooter.ROW_LEFT) * 0.5
	assert_almost_eq((fight.position.x + auto.end.x) * 0.5, place, 1.0, "the pair is centred in the buttons' place")
	assert_almost_eq(auto.position.x - fight.end.x, float(Tokens.S4), 0.5, "P: an empty place between them")
	_window.fight_button().pressed.emit()
	assert_eq([_window.shown_day(), _window.header().round_text()], [1, "Round 1"])
	assert_eq(_window.fight_button().text, "Fight round 2")
	assert_eq(_window.header().die_at(0).roll, int(r.frames[0]["rolls"][0]), "the attacker, Genoa, is at the left")
	var shown := _window.board().tile_at(&"front", 0, 1)
	assert_eq(int(shown.tile["men"]), int(r.frames[0]["men"][int(shown.tile["key"])]))


func test_auto_shows_the_end_and_the_card_can_be_put_away_and_the_battle_watched_again() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	_window.fight_round()
	_window.auto()
	assert_eq(_window.shown_day(), r.frames.size())
	assert_true(_window.result_card().visible)
	var words := " | ".join(_window.result_card().words())
	assert_true(words.contains("Men lost") and words.contains("Men left"), words)
	assert_true(words.contains("Auto fought rounds 2 to %d." % r.frames.size()), words)
	assert_eq([_window.fight_button().visible, _window.auto_button().visible, _window.done_button().visible,
		_window.again_button().visible, _window.field_button().text], [false, false, true, true, "Show the field"])
	_window.toggle_field()
	assert_eq([_window.result_card().visible, _window.field_button().text], [false, "Show the result"])
	_window.toggle_field()
	assert_true(_window.result_card().visible)
	_window.again_button().grab_focus()
	_window.again_button().pressed.emit()
	assert_eq([_window.shown_day(), _window.result_card().visible, _window.fight_button().visible], [0, false, true])
	assert_true(_window.fight_button().has_focus(true), "the keyboard goes on to Fight round")


func test_the_last_round_brings_the_card_and_more_clicks_change_nothing() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	for i: int in r.frames.size() + 3:
		_window.fight_round()
	assert_eq([_window.shown_day(), _window.result_card().visible], [r.frames.size(), true])
	assert_false(" ".join(_window.result_card().words()).contains("Auto fought"))
	_window.auto()
	assert_eq(_window.shown_day(), r.frames.size())


func test_esc_and_the_close_buttons_close_it() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	assert_false(_window.back(), "Esc is the stack's")
	_harness.stack.back()
	assert_eq(_harness.stack.count(), 0)
	await _open_screen()
	await _shown(r)
	_window.close_button().pressed.emit()
	assert_eq(_harness.stack.count(), 0)
	await _open_screen()
	await _shown(r)
	_window.auto()
	_window.done_button().pressed.emit()
	assert_eq(_harness.stack.count(), 0)


func test_enter_and_space_play_a_round_and_a_held_key_or_a_focused_button_keeps_them() -> void:
	await _open_screen()
	await _shown(_fought())
	assert_true(_window.fight_button().has_focus(true), "the window opens on Fight round")
	await _push_key(KEY_ENTER)
	await _push_key(KEY_SPACE)
	assert_eq(_window.shown_day(), 2, "P: one round a press")
	await _push_key(KEY_ENTER, true)
	assert_eq(_window.shown_day(), 2, "P: a held key plays nothing")
	var tile := _window.board().tile_at(&"front", 0, 1)
	tile.grab_focus()
	await _push_key(KEY_ENTER)
	assert_eq(_window.shown_day(), 3, "a tile under the keyboard keeps no key from Fight round")
	_window.fight_button().grab_focus(true)  # a focus a mouse left: it does not show
	await _push_key(KEY_KP_ENTER)
	assert_eq(_window.shown_day(), 4)
	await _push_key(KEY_ENTER, false, true)
	assert_eq(_window.shown_day(), 4, "P: Alt+Enter is not the window's: it is the App's fullscreen")
	_window.close_button().grab_focus()
	await _push_key(KEY_ENTER)
	assert_eq(_harness.stack.count(), 0, "P: Enter on the focused Close is Close's")


func test_a_click_repeated_on_fight_or_auto_never_closes_the_window() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	var fight := _window.fight_button().get_global_rect()
	var auto := _window.auto_button().get_global_rect()
	for i: int in r.frames.size() + 4:
		await _click_at(fight)
	assert_eq(_harness.stack.count(), 1, "P: a repeated click on Fight round closed the window")
	assert_eq(_window.again_button().get_global_rect().end.y, fight.end.y)
	assert_eq(_window.done_button().get_global_rect(), auto, "Close takes Auto's place at the right end")
	assert_false(_window.done_button().get_global_rect().intersects(fight))
	assert_false(_window.field_button().get_global_rect().intersects(auto))
	for other: Control in [_window.again_button(), _window.field_button()]:
		assert_false(other.get_global_rect().intersects(_window.done_button().get_global_rect()))
	_window.watch_again()
	await _frames()
	assert_eq(_window.fight_button().get_global_rect(), fight)
	_window.auto()
	await _frames()
	assert_eq(_window.again_button().get_global_rect(), fight, "Watch again takes Fight's place")
	_window.watch_again()
	await _frames()
	await _click_at(auto)
	assert_eq(_window.shown_day(), r.frames.size(), "precondition: the click is Auto's")
	await _click_at(auto, true)
	assert_eq([_window.shown_day(), _harness.stack.count()], [r.frames.size(), 1], "P: a double click on Auto closed it")
	await _click_at(auto)
	assert_eq(_harness.stack.count(), 0, "a click on Close closes it")


func test_the_footers_hover_card_follows_the_footer() -> void:
	await _open_screen(Vector2i(1280, 720), true)
	var r := _fought()
	await _shown(r)
	_window.set_process(false)
	_window.fight_button().mouse_entered.emit()
	assert_eq(_window.hover_card().title_text(), "Fight round 1")
	_window.fight_button().pressed.emit()
	assert_eq(_window.hover_card().title_text(), "Fight round 2", "P: the old words after a click")
	for day: int in range(2, r.frames.size() + 1):
		_window.fight_round()
	assert_true(_window.is_playing() and _window.fight_button().visible, "precondition: the last round plays")
	var last := "Fight round %d" % r.frames.size()
	assert_eq([_window.fight_button().text, _window.hover_card().title_text()], [last, last],
		"P: a round past the end")
	_window.fight_button().mouse_exited.emit()
	_window.advance_effects(1.0)
	_window.field_button().mouse_entered.emit()
	assert_eq(_window.hover_card().title_text(), "Show the field")
	_window.field_button().pressed.emit()
	assert_eq(_window.hover_card().title_text(), "Show the result", "P: the toggle's old words")


# ----- effects ------------------------------------------------------------------------------------------------------------


func test_a_round_pulses_the_strikers_and_cannons_have_no_effect() -> void:
	await _open_screen(Vector2i(1280, 720), true)
	var r := _fought()
	await _shown(r)
	var met_gun := false
	var met_pulse := false
	for day: int in range(1, r.frames.size() + 1):
		_window.fight_round()
		_window.set_process(false)
		met_gun = met_gun or (_window.view()["strikes"] as Array).any(
			func(s: Dictionary) -> bool: return s["from"]["family"] == &"guns")
		var effects := _window.board().effects
		for tile: BattleCompanyTile in effects.striker_tiles():
			assert_true(tile.family() != &"shot" and tile.family() != &"guns", "P: nothing for crossbows or guns")
			assert_true(bool(tile.tile["struck"]))
			met_pulse = true
		assert_eq(_window.board().find_children("*Effects*", "", true, false), [] as Array[Node],
			"nothing is drawn over the tiles")
		var strikers := effects.striker_tiles()
		if strikers.is_empty():
			_window.set_process(true)
			continue
		assert_true(_window.is_playing(), "round %d plays its pulse" % day)
		assert_false(_window.result_card().visible, "the card waits for the effects")
		var home := strikers[0].position
		_window.advance_effects(0.15)
		assert_ne(strikers[0].position, home, "a striker steps toward the enemy")
		_window.advance_effects(0.4)
		assert_true(_window.is_playing(), "still playing just under 0.6 s")
		_window.advance_effects(0.06)
		assert_false(_window.is_playing(), "about 0.6 s a round")
		assert_eq(effects.striker_tiles().size(), 0)
		for side: int in 2:
			for tile: BattleCompanyTile in _window.board().company_tiles(side):
				assert_eq(tile.glow, 0.0)
		_window.set_process(true)
	assert_true(met_gun and met_pulse, "precondition: the battle had gun fire and blows")
	assert_true(_window.result_card().visible)


func test_the_clock_ends_the_effects_and_a_new_click_cuts_them_short() -> void:
	await _open_screen(Vector2i(1280, 720), true)
	await _shown(_fought())
	var old := SimClock.step_s
	SimClock.step_s = 0.1
	_window.fight_round()
	assert_true(_window.is_playing())
	var frames := 0
	while _window.is_playing() and frames < 30:
		await get_tree().process_frame
		frames += 1
	SimClock.step_s = old
	assert_between(frames, 4, 8, "0.6 s of the shell's clock")
	_window.set_process(false)
	_window.fight_round()
	_window.fight_round()
	assert_eq(_window.shown_day(), 3, "a second click ends the first round's effects and plays the next")
	_window.auto()
	assert_false(_window.is_playing())
	assert_true(_window.result_card().visible)


func test_reduce_motion_has_no_effects() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	for day: int in r.frames.size():
		_window.fight_round()
		assert_false(_window.is_playing())
		assert_eq(_window.board().effects.striker_tiles().size(), 0)


func test_a_blow_from_the_side_draws_its_arrow_across_the_line() -> void:
	await _open_screen()
	var input := BattleSample.input_of(_g, ["knights", "knights"], ["pikemen", "pikemen", "pikemen"])
	await _shown(BattleSample.fought(_g, input, _hex, GEN, SAV))
	assert_eq(_window.board().flank_arrows().size(), 0, "none at the line-up")
	var met := 0
	for day: int in _window.day_count():
		_window.fight_round()
		var blows: Array = (_window.view()["strikes"] as Array).filter(
			func(s: Dictionary) -> bool: return s["phase"] == CombatHit.PHASE_FLANK)
		assert_eq(_window.board().flank_arrows().size(), blows.size(), "round %d" % _window.shown_day())
		for arrow: PackedVector2Array in _window.board().flank_arrows():
			assert_ne(signf(arrow[0].y - BattleBoard.LINE_Y), signf(arrow[1].y - BattleBoard.LINE_Y), "across the line")
		met += blows.size()
	assert_gt(met, 0, "precondition: a blow from the side")


## On 7 lanes up to three companies strike the centre from one side: each arrow ends on its own spot of the tile, the
## farther the lane the farther out. P: one end for every arrow of a side.
func test_arrows_from_one_side_onto_one_company_end_apart() -> void:
	await _open_screen()
	await _shown(_wide(7, BattleSample.TWELVE))
	var strikes: Array = []
	for lane: int in [2, 0, 1, 5]:
		strikes.append({"phase": CombatHit.PHASE_FLANK, "from": {"side": BattleWindowView.ROLES[0], "lane": lane},
			"to": {"side": BattleWindowView.ROLES[1], "lane": 3}})
	_window.board()._show_flanks(strikes)
	var arrows := _window.board().flank_arrows()
	assert_eq(arrows.size(), 4)
	var middle := _window.board().lane_x(3) + _window.board().tile_width() * 0.5
	var ends: Array = arrows.map(func(a: PackedVector2Array) -> float: return a[1].x - middle)
	assert_eq(ends, [-14.0, -38.0, -26.0, 14.0])
	assert_lt(38.0, _window.board().tile_width() * 0.5, "inside the tile")


# ----- fronts, sizes ------------------------------------------------------------------------------------------------------


func test_fronts_of_three_five_and_seven_lanes_stand_inside_the_window() -> void:
	await _open_screen()
	for setup: Array in [[3, BattleSample.EIGHT, 168.0], [5, BattleSample.EIGHT, 128.0], [7, BattleSample.TWELVE, 96.0]]:
		var per_side: Array[String] = []
		per_side.assign(setup[1])
		await _shown(_wide(setup[0], per_side))
		for i: int in 8:
			await _frames(2)
			assert_eq(_window.board().lanes(), setup[0])
			assert_eq(_window.board().tile_width(), setup[2])
			assert_eq(_layout_faults(), [] as Array[String], "%d lanes, round %d" % [setup[0], _window.shown_day()])
			_window.fight_round()
		assert_eq(_window.pane().size, Vector2(1200, 660))
		assert_eq(_window.pane().position, Vector2(40, 30))
		assert_false(_window.field_scroll().get_v_scroll_bar().visible, "the whole field shows at 1280 x 720")
	assert_true(_window.result_card().visible)


## A fought battle of seven lanes, with its signs and arrows (a hand-made record has none).
func test_a_fought_front_of_seven_lanes_stands_inside_the_window() -> void:
	await _open_screen()
	var input := BattleSample.front_input(_g, BattleSample.TWELVE, BattleSample.TWELVE)
	await _shown(BattleSample.fought(_g, input, _hex, GEN, SAV, 1476))
	var arrows := 0
	var signs := 0
	for day: int in _window.day_count() + 1:
		await _frames(2)
		assert_eq([_window.board().lanes(), bool(_window.view()["replayed"])], [7, true])
		assert_eq(_layout_faults(), [] as Array[String], "round %d" % _window.shown_day())
		arrows += _window.board().flank_arrows().size()
		signs += (_window.view()["signs"] as Array).size()
		_window.fight_round()
	assert_true(arrows > 0 and signs > 0, "precondition: arrows %d, signs %d" % [arrows, signs])
	assert_true(_window.result_card().visible)
	assert_eq(_window.pane().size, Vector2(1200, 660))


func test_a_lone_garrison_and_an_empty_lane() -> void:
	await _open_screen()
	var input := CombatFixture.assault_input(_g.defs.war, BattleSample.fighters(_g, ["pikemen", "pikemen"], []), 800, 2)
	await _shown(BattleSample.fought(_g, input, _hex, GEN, SAV))
	var garrison := _window.board().tile_at(&"front", 1, 1)
	assert_true(garrison.is_company())
	assert_true(str(garrison.card["title"]).begins_with("The garrison"), str(garrison.card["title"]))
	assert_eq(_window.board().tile_at(&"front", 1, 0).words(), PackedStringArray(["Empty"]))
	assert_eq(_window.board().column_of(1).waiting_text(), "none waiting")
	assert_eq(_window.board().column_of(1).ran_text(), "")
	assert_eq(_layout_faults(), [] as Array[String])


func test_a_long_reserve_stays_in_its_strip_and_runners_are_counted() -> void:
	await _open_screen()
	var many: Array[String] = []
	for i: int in 30:
		many.append("pikemen")
	await _shown(_wide(3, many, 8))
	var strip := _window.board().column_of(0)
	assert_eq(strip.waiting_text(), "Waiting 24", "30, less 3 in front and 3 behind")
	for day: int in 4:
		_window.fight_round()
	assert_eq(strip.ran_text(), "Ran 1")
	_window.auto()
	assert_eq(strip.ran_text(), "Ran 2")
	var inside := Rect2(Vector2.ZERO, strip.size)
	for chip: BattleCompanyTile in strip.chips():
		assert_true(inside.encloses(Rect2(chip.position, chip.size)), "chip at %s" % chip.position)
	assert_eq(_layout_faults(), [] as Array[String])


func test_long_country_names_fit_their_block_and_the_card() -> void:
	await _open_screen()
	var def := Countries.def_of(_g, SAV)
	var kept := def.long_name
	def.long_name = "The Most Serene and Illustrious Republic of the Savoyard Valleys and Mountains"
	var r := _fought(GEN, SAV)
	_g.view_cache.clear()
	await _shown(r)
	_window.auto()
	await _frames()
	var block := _window.header().block(1)
	assert_true(block.name_label().text.contains("Savoyard"))
	assert_true(_in_pane(block.name_label()).end.x <= BattleWindow.INNER_W + BattleWindow.BORDER + 0.5, str(_in_pane(block.name_label())))
	assert_true(block.name_label().position.x + block.name_label().size.x <= BattleSideBlock.SIZE.x + 0.5)
	var total := Rect2(block.total_label().position, block.total_label().size)
	assert_false(total.intersects(Rect2(block.name_label().position, block.name_label().size)), "name and men apart")
	assert_true(_window.result_card().size.x <= 440.5, str(_window.result_card().size))
	assert_true(_in_pane(_window.result_card()).end.y <= _window.pane().size.y, str(_in_pane(_window.result_card())))
	def.long_name = kept


func test_every_countrys_full_name_shows_on_the_result_card() -> void:
	await _open_screen()
	var def := Countries.def_of(_g, SAV)
	var kept := def.long_name
	var names := PackedStringArray()
	for file: String in DirAccess.get_files_at("res://data/defs/countries"):
		var country := load("res://data/defs/countries/%s" % file.trim_suffix(".remap")) as CountryDef
		if country != null:
			names.append(country.long_name)
	assert_gte(names.size(), 13, "precondition: the countries' names")
	var r := _fought(GEN, SAV)
	var faults := PackedStringArray()
	for full: String in names:
		def.long_name = full
		_g.view_cache.clear()
		await _shown(r)
		_window.auto()
		await _frames()
		var card := _window.result_card()
		var heads: Array = card.find_children("*", "Label", true, false).filter(
			func(l: Label) -> bool: return l.theme_type_variation == &"SectionHead" and l.text != "")
		assert_eq(heads.size(), 2, "the two armies' names")
		for head: Label in heads:
			var font := head.get_theme_font(&"font")
			var px := head.get_theme_font_size(&"font_size")
			var wide := font.get_string_size(head.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			if wide > head.size.x and head.autowrap_mode == TextServer.AUTOWRAP_OFF:
				faults.append("cut off: %s" % head.text)
			for word: String in head.text.split(" "):
				if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > head.size.x:
					faults.append("a word broken: %s" % word)
			if head.get_visible_line_count() < head.get_line_count() \
					or head.size.y < head.get_line_count() * head.get_line_height():
				faults.append("lines hidden: %s" % head.text)
		if not Rect2(Vector2.ZERO, _window.pane().size).encloses(_in_pane(card)) \
				or _in_pane(card).end.y > _in_pane(_window.fight_button().get_parent() as Control).position.y:
			faults.append("the card over the edge or the footer: %s %s" % [full, _in_pane(card)])
	assert_eq(faults, PackedStringArray())
	def.long_name = kept


func test_after_a_surrender_the_hovers_count_the_captured_once() -> void:
	await _open_screen()
	var r := _fought()
	var last: Dictionary = r.frames[r.frames.size() - 1]["men"]
	var taken := PackedInt32Array()
	var held := 0
	for key: int in range(201, 209):
		if int(last[key]) > 0:
			taken.append(key)
			held += int(last[key])
	assert_gt(held, 0, "precondition: men to take")
	var killed: PackedInt32Array = r.end["killed"]
	var fell := killed[1]
	killed[1] += held
	r.end["killed"] = killed
	r.end["surrendered"] = taken
	r.end["how"] = "surrendered"
	r.end["winner"] = 0
	r.end["retreat"] = {}
	_g.view_cache.clear()
	await _shown(r)
	_window.auto()
	var wounded := int((r.end["wounded_total"] as PackedInt32Array)[1])
	var told := "%s killed, %s wounded" % [Words.number(fell), Words.number(wounded)]
	var caught := "%s captured" % Words.number(held)
	var total := ("The whole battle: %s, %s" % [told, caught])
	var header := BattleWords.of_lost((_window.view()["sides"] as Dictionary)[&"defender"], false)
	assert_eq(str(header["lines"][1][0]), total, "P: the captured told as killed in the header")
	var spots := _window.result_card().spots().filter(
		func(s: BattleSpot) -> bool: return str(s.card["title"]).contains("Savoy"))
	assert_gt(spots.size(), 0)
	var lines: Array = (spots[0].card["lines"] as Array).map(func(l: Array) -> String: return l[0])
	assert_eq(lines[0], told, "P: the captured counted twice on the card")
	assert_eq(lines.count(caught), 1)


func test_small_screens_keep_the_footer_and_scroll_the_field() -> void:
	for screen: Vector2i in [Vector2i(1024, 576), Vector2i(853, 480), Vector2i(1024, 600), Vector2i(1536, 864)]:
		await _open_screen(screen)
		await _shown(_wide(7, BattleSample.TWELVE))
		await _frames()
		var inside := Rect2(Vector2.ZERO, Vector2(screen))
		var pane := Rect2(_window.pane().position, _window.pane().size * _window.pane().scale)
		assert_true(inside.encloses(pane), "%s: the window %s" % [screen, pane])
		for button: Button in [_window.fight_button(), _window.auto_button(), _window.close_button()]:
			assert_true(inside.encloses(button.get_global_rect()), "%s: %s stays on screen" % [screen, button.text])
		var scrolls := _window.field_scroll().get_v_scroll_bar().visible
		# The window keeps its size and shrinks to the screen's width; it scrolls only when it is still too tall.
		var shrink := minf(1.0, (screen.x - 4.0) / BattleWindow.WIDTH)
		assert_eq(scrolls, screen.y - 4.0 < BattleWindow.HEIGHT * shrink, "%s: the field scrolls only where it must" % screen)
		_window.auto()
		await _frames()
		var card := _in_pane(_window.result_card())
		assert_true(Rect2(Vector2.ZERO, _window.pane().size).encloses(card), "%s: the card %s" % [screen, card])
		_harness.stack.clear()
		_harness.viewport.queue_free()
		await _frames()


# ----- who reads what -----------------------------------------------------------------------------------------------------


func test_a_witness_reads_the_lines_without_back_rows_arms_or_keys() -> void:
	await _open_screen()
	var r := _fought(SAV, MLO, PackedStringArray([String(GEN)]))
	await _shown(r)
	for day: int in r.frames.size():
		_window.fight_round()
	_window.watch_again()
	_window.fight_round()
	await _frames()
	for side: int in 2:
		for lane: int in 3:
			assert_false(_window.board().tile_at(&"back", side, lane).visible, "P: no back row")
		assert_false(_window.board().row_label(&"back", side).visible)
		assert_true(_window.board().column_of(side).chips().size() <= 2, "one tile for the reserve, one for the ran")
		for tile: BattleCompanyTile in _window.board().company_tiles(side):
			assert_false(tile.tile.has("key"), "P: no company id")
		assert_true(_window.board().column_of(side).waiting_text() in ["Waiting", "none waiting"], "no count of the reserve")
	for at: int in 2:
		for spot: BattleSpot in _window.header().block(at).spots():
			assert_false(spot is BattleSideBlock.TypeCount, "P: no make-up of an army")
	for label: Label in _labels():
		assert_false(label.text.contains("SAV") or label.text.contains("MLO"), "P: no tag in '%s'" % label.text)
	assert_eq(_window.header().block(0).words()[1], "Attacker")
	_window.auto()
	var said := PackedStringArray(_window.result_card().words())
	for spot: BattleSpot in _window.result_card().spots():
		said.append(spot.accessibility_name)
	assert_false(" ".join(said).contains("-1"), "P: a number the witness is not told: %s" % " ".join(said))


func test_the_viewer_stands_at_the_foot_and_at_the_left() -> void:
	await _open_screen()
	await _shown(_fought(SAV, GEN))
	assert_eq(_window.board().bottom_side(), 1)
	assert_eq(_window.header().block(0).words()[1], "You · defender")
	assert_gt(_window.board().tile_at(&"front", 1, 0).position.y, _window.board().tile_at(&"front", 0, 0).position.y)
	assert_false(_window.header().block(0).general_place().visible, "the general's place is empty and hidden")


func test_a_battle_not_seen_shows_nothing_and_one_no_longer_kept_its_totals() -> void:
	await _open_screen()
	var hidden := _fought(SAV, MLO)
	assert_false(_window.show_record(hidden.id), "P: an unseen battle")
	assert_false(_window.show_record(9999))
	assert_eq(_window.shown_record(), BattleWindow.NO_RECORD)
	var r := _fought(GEN, SAV)
	_g.battle_records.erase(r)
	_g.chronicle.entries.append({"kind": "battle_ended", "turn": _g.turn, "tag": "GEN", "attacker": "GEN",
		"defender": "SAV", "winner": "SAV", "how": "broke", "cause": "centre", "days": 2, "record": r.id,
		"name": "Battle of Test, 1480", "year": 1480, "hex": _hex, "killed": {"GEN": 40, "SAV": 7},
		"wounded": {"GEN": 31, "SAV": 6}, "witnesses": PackedStringArray(["GEN"])})
	_g.view_cache.clear()
	await _shown(r)
	var words := " | ".join(_window.result_card().words())
	assert_true(words.contains(BattleView.GONE_NOTE) and words.contains("40") and words.contains("6"), words)
	assert_eq([_window.title_text(), _window.field_scroll().visible, _window.fight_button().visible,
		_window.done_button().visible, _window.again_button().visible], ["Battle of Test", false, false, true, false])
	assert_eq(_window.day_count(), 0)
	await _push_key(KEY_ENTER)
	assert_eq(_harness.stack.count(), 0, "Enter is the focused Close's")


func test_a_record_that_does_not_replay_opens_on_round_one_without_signs() -> void:
	await _open_screen(Vector2i(1280, 720), true)
	await _shown(_wide(5, BattleSample.EIGHT))
	assert_eq([_window.shown_day(), _window.header().sign_chips().size(), _window.fight_button().text],
		[1, 0, "Fight round 2"])
	_window.fight_round()
	assert_eq([_window.shown_day(), _window.is_playing()], [2, false])


func test_the_window_closes_when_its_battle_is_gone() -> void:
	await _open_screen()
	await _shown(_fought())
	_g.battle_records.clear()
	_g.version += 1
	await _frames()
	assert_eq(_harness.stack.count(), 0)


# ----- words, looks -------------------------------------------------------------------------------------------------------


func test_every_tile_sign_and_number_explains_itself() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	var met_signs := false
	for day: int in r.frames.size() + 1:
		await _frames(2)
		assert_lte(_window.header().sign_chips().size(), 3)
		for chip: BattleHeader.SignChip in _window.header().sign_chips():
			met_signs = true
			assert_ne(chip.text(), "")
		for spot: BattleSpot in _spots():
			assert_false(spot.card.is_empty(), "P: round %d: a spot with nothing to say at %s" % [day, _in_pane(spot)])
			assert_ne(str(spot.card.get("title", "")), "")
		_window.fight_round()
	assert_true(met_signs)
	var tile := _window.board().tile_at(&"front", 0, 1)
	_window.toggle_field()
	tile.grab_focus()
	await _frames()
	assert_true(_window.hover_card().visible, "a keyboard's focus shows the card")
	assert_eq(_window.hover_card().title_text(), str(tile.card["title"]))
	assert_true(Rect2(Vector2.ZERO, _window.size).encloses(
		Rect2(_window.hover_card().position, _window.hover_card().size)), "the card stays on screen")
	tile.release_focus()
	tile.mouse_entered.emit()
	assert_true(_window.hover_card().visible)
	tile.mouse_exited.emit()
	assert_false(_window.hover_card().visible)
	_window.close_button().mouse_entered.emit()
	assert_eq(_window.hover_card().title_text(), "Close")
	_window.close_button().mouse_exited.emit()


func test_no_words_are_under_fifteen_pixels() -> void:
	await _open_screen()
	await _shown(_fought())
	_window.fight_round()
	_window.board().tile_at(&"front", 0, 1).grab_focus()
	for step: int in 2:
		await _frames()
		for label: Label in _labels():
			assert_gte(label.get_theme_font_size(&"font_size"), 15, "P: '%s'" % label.text)
		for node: Node in _window.find_children("*", "Button", true, false):
			var button := node as Button
			if button.is_visible_in_tree() and button.text != "":
				assert_gte(button.get_theme_font_size(&"font_size"), 15, "P: '%s'" % button.text)
		_window.auto()


func test_country_colours_follow_the_colour_blind_setting_and_high_contrast_the_theme() -> void:
	await _open_screen()
	var r := _fought()
	await _shown(r)
	var id := Countries.by_tag(_g, GEN).id
	assert_eq(_window.board().tile_at(&"front", 0, 1).ground, MapModes.palette(_g, false)[id])
	_harness.settings.set_value("accessibility/country_colours", "colour_blind")
	await _shown(r)
	assert_eq(_window.board().tile_at(&"front", 0, 1).ground, MapModes.palette(_g, true)[id])
	_harness.settings.set_value("accessibility/high_contrast", true)
	await _shown(r)
	var tile := _window.board().tile_at(&"front", 0, 1)
	assert_true(tile.high_contrast)
	assert_eq(tile.ink(&"TILE"), BattleTokens.HIGH_CONTRAST["TILE"])
	for colour: Color in MapModes.palette(_g, false) + MapModes.palette(_g, true):
		var ground := BattleDraw.ground_of(colour)
		assert_true(Tokens.contrast_ratio(ground, tile.ink(&"GLYPH")) >= 3.0, "the glyph reads on %s" % colour)
	assert_eq(tile.ink(&"LINE"), Tokens.HIGH_CONTRAST["LINE"])
