## The battle window's live mode (docs/architecture/battle-board-build-plan.md BB9 and BB9b; battle-board-build-spec.md
## R29, R31, R33, R36, R37, R41): BoardFixture's battle, opened by Savoy's march through Session, fought in a window on
## a 1280 x 720 screen. Planted faults (P): a Withdraw enabled on round 1 or with no hex to fall back to; a round
## fought without a click or its key; a held key, a second press during the effects or the second click of a double click
## fighting a round; an Esc that leaves the battle live with the window gone; a key reaching past the window; a price
## typed into the hover.
extends GutTest

const SAV := BoardFixture.SAV

var _g: Game = null
var _hex := Vector2i.ZERO
var _harness: UIHarness = null
var _window: BattleWindow = null
var _days: Array[int] = []
var _passed_by: Array[InputEvent] = []


func before_each() -> void:
	_days = []
	Events.battle_day_fought.connect(_on_day)


func after_each() -> void:
	Events.battle_day_fought.disconnect(_on_day)
	Session.end_game()
	await get_tree().process_frame


func _on_day(_at: Vector2i, day: int) -> void:
	_days.append(day)


## The live battle (`home`: Savoy has a hex to fall back to; `slow`: nobody breaks) and the window on it.
func _open(home: bool = true, motion: bool = false, slow: bool = true) -> void:
	var s := BoardFixture.scene(home, 4)
	_g = s["game"] as Game
	_hex = s["hex"]
	if slow:
		BoardFixture.slow(_g)
	Session.start_game(_g)
	var verdict := Session.act("march", {"army": (s["attacker"] as Army).id, "goal": _hex})
	assert_true(bool(verdict["ok"]) and BattleLive.live(_g) != null, "precondition: a live battle")
	_harness = UIHarness.new()
	_harness.settings.set_value("accessibility/reduce_motion", not motion)
	_harness.mount(self)
	_harness.stack.theme = KitTheme.load_for(1.0, &"auto", false)
	_window = ScreenIds.make(&"battle_window") as BattleWindow
	_harness.stack.push(_window)
	assert_true(_window.show_live())
	await _frames()


## The stance orders of a record's list, the plans taken out (step 4: every round records both sides' plan).
func _stances(list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in list:
		var parts: Dictionary = (entry["orders"] as Dictionary).duplicate()
		parts.erase(BattleRecord.ORDER_PLAN)
		if not parts.is_empty():
			out.append({"day": entry["day"], "side": entry["side"], "orders": parts})
	return out


func _frames(n: int = 3) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _push_key(code: Key, shift: bool = false, echo: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.shift_pressed = shift
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = echo and pressed
		_harness.push_input(event)
		await get_tree().process_frame


func _click(control: Control, double: bool = false) -> void:
	var at := (control.get_global_transform() * Rect2(Vector2.ZERO, control.size)).get_center()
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


func _lines(card: Dictionary) -> String:
	return " | ".join((card.get("lines", []) as Array).map(func(l: Array) -> String: return str(l[0])))


func _card_of_withdraw() -> Dictionary:
	_window.point_at(_window.withdraw_button(), true)
	var card := _window.hover_card()
	assert_true(card.visible, "the card is up")
	var words := " | ".join(card.find_children("*", "Label", true, false).map(
		func(n: Node) -> String: return (n as Label).text))
	# A share's sign is joined to its number: read as a plain space.
	var out := {"words": words.replace(char(0x00a0), " ")}
	_window.point_at(_window.withdraw_button(), false)
	return out


func test_it_opens_on_the_line_up_with_withdraw_shut() -> void:
	await _open()
	assert_true(_window.is_live())
	assert_eq([_window.shown_day(), _window.day_count(), _window.header().round_text()], [0, 0, "Line-up"])
	assert_eq([_window.fight_button().text, _window.fight_button().visible, _window.withdraw_button().visible,
		_window.auto_button().visible, _window.done_button().visible, _window.result_card().visible],
		["Fight round 1", true, true, true, false, false])
	var withdraw := _window.withdraw_button()
	assert_true(withdraw.disabled, "P: a Withdraw enabled on round 1")
	assert_eq([withdraw.reason_text(), withdraw.tooltip_text],
		["You can withdraw from the second round.", "You can withdraw from the second round."])
	assert_true(_window.fight_button().has_focus(), "the keyboard starts on Fight round")
	assert_eq(_days, [] as Array[int], "P: a round fought by the opening")
	await _frames(40)
	assert_eq(_days, [] as Array[int], "P: a round that plays by itself")


func test_one_click_fights_one_round_and_the_footer_counts_on() -> void:
	await _open()
	await _click(_window.fight_button())
	assert_eq([_days, _window.shown_day(), _window.header().round_text()], [[1] as Array[int], 1, "Round 1"])
	assert_eq([_window.fight_button().text, _window.withdraw_button().disabled], ["Fight round 2", false])
	assert_eq(_g.live_battle.frames.size(), 1)
	await _click(_window.fight_button(), true)
	assert_eq(_days.size(), 1, "P: the second click of a double click fights a round")
	await _click(_window.fight_button())
	assert_eq(_days, [1, 2] as Array[int])


func test_nothing_is_fought_while_a_rounds_effects_play() -> void:
	await _open(true, true)
	_window.fight_round()
	assert_true(_window.is_playing(), "precondition: effects play")
	assert_eq(_days.size(), 1)
	_window.fight_round()
	assert_eq([_days.size(), _window.is_playing()], [1, false], "P: a second act before the round is over; it ends them")
	_window.fight_round()
	_window.withdraw()
	assert_eq(_days.size(), 2, "P: a withdrawal during the effects")
	_window.fight_round()
	_window.auto()
	assert_true(_window.is_live(), "P: Auto during the effects")
	_window.advance_effects(1.0)
	assert_eq([_window.is_playing(), _window.shown_day()], [false, 3])


func test_enter_and_space_fight_one_round_and_a_held_key_none() -> void:
	await _open()
	await _push_key(KEY_ENTER)
	assert_eq(_days.size(), 1, "Enter on the focused Fight button")
	_window.get_viewport().gui_release_focus()
	await _push_key(KEY_SPACE)
	assert_eq(_days.size(), 2, "Space with no focus")
	await _push_key(KEY_SPACE, false, true)
	await _push_key(KEY_ENTER, false, true)
	assert_eq(_days.size(), 2, "P: a held key skips rounds")
	_window.fight_button().grab_focus()
	await _push_key(KEY_ENTER, false, true)
	assert_eq(_days.size(), 2, "P: a held key on a focused button")


## P: Withdraw's key acting on round 1; the withdrawal not sent; a card that does not name it.
func test_shift_w_is_refused_on_round_one_and_withdraws_from_round_two() -> void:
	await _open()
	await _push_key(KEY_W, true)
	assert_eq(_days.size(), 0, "refused on round 1")
	await _push_key(KEY_ENTER)
	await _push_key(KEY_W, true)
	assert_eq(_days, [1, 2] as Array[int])
	assert_eq([_window.is_live(), BattleLive.live(_g)], [false, null])
	var record := _g.battle_records.back() as BattleRecord
	assert_eq([_window.shown_record(), record.end["how"], _stances(record.orders).size()], [record.id, "withdrew", 1])
	assert_eq(_stances(record.orders)[0]["orders"], {"stance": "withdraw"})
	assert_true(_window.result_card().visible)
	var words := " | ".join(_window.result_card().words())
	assert_string_contains(words, "pulled out")
	assert_string_contains(words, "falls back to")
	assert_eq([_window.withdraw_button().visible, _window.fight_button().visible, _window.done_button().visible,
		_window.again_button().visible], [false, false, true, true])
	var closed: Array[StringName] = []
	_window.finished.connect(func(r: StringName) -> void: closed.append(r))
	await _click(_window.done_button())
	assert_eq(closed, [&"close"] as Array[StringName])


func test_withdraw_is_greyed_with_no_hex_of_its_own() -> void:
	await _open(false)
	_window.fight_round()
	var withdraw := _window.withdraw_button()
	assert_true(withdraw.disabled, "P: a Withdraw with nowhere to go")
	assert_string_contains(withdraw.reason_text(), "No hex of your own to fall back to from ")
	var words := str(_card_of_withdraw()["words"])
	assert_string_contains(words, withdraw.reason_text())
	assert_string_contains(words, "Price:")
	await _click(withdraw)
	await _push_key(KEY_W, true)
	assert_eq(_days.size(), 1)


## P: a price that does not follow a changed war value.
func test_the_withdraw_cards_price_is_the_wars_own() -> void:
	await _open()
	var war := _g.defs.war
	var words := str(_card_of_withdraw()["words"])
	assert_string_contains(words, "5 % of your men are lost (10 % as the attacker)")
	assert_string_contains(words, "morale falls to 25 %")
	war.withdraw_pursuit_attacker_permille = 205
	war.withdraw_morale = 400
	_g.version += 1
	await _frames()
	words = str(_card_of_withdraw()["words"])
	assert_string_contains(words, "20.5 % as the attacker")
	assert_string_contains(words, "morale falls to 40 %")


func test_auto_and_shift_a_fight_the_rest_and_the_card_says_which_rounds() -> void:
	await _open()
	_window.fight_round()
	await _push_key(KEY_A, true)
	assert_eq([_window.is_live(), BattleLive.live(_g)], [false, null])
	var record := _g.battle_records.back() as BattleRecord
	assert_eq([_days.size(), _window.shown_day()], [record.frames.size(), record.frames.size()])
	assert_true(_window.result_card().visible)
	assert_string_contains(" | ".join(_window.result_card().words()), "Auto fought rounds 2 to %d." % record.frames.size())
	assert_eq(_stances(record.orders), [] as Array[Dictionary], "P: Auto withdraws the player's army")


func test_fought_to_the_end_by_clicks_it_ends_on_the_card_and_can_be_watched_again() -> void:
	await _open(true, true)
	var guard := 0
	while _window.is_live() and guard < 40:
		_window.fight_round()
		_window.advance_effects(1.0)
		guard += 1
	var record := _g.battle_records.back() as BattleRecord
	assert_eq([_window.shown_record(), _window.shown_day(), _window.result_card().visible],
		[record.id, record.frames.size(), true])
	assert_false(" ".join(_window.result_card().words()).contains("Auto fought"))
	_window.watch_again()
	assert_eq([_window.shown_day(), _window.withdraw_button().visible, _window.auto_button().visible], [0, false, true])
	_window.fight_round()
	_window.advance_effects(1.0)
	assert_eq([_window.shown_day(), _days.size()], [1, record.frames.size()], "a kept battle is only watched")


## P: an Esc or a close button that leaves the battle live with the window gone.
func test_esc_and_close_ask_and_only_yes_fights_the_rest() -> void:
	await _open()
	for way: String in ["esc", "close"]:
		if way == "esc":
			assert_true(_harness.stack.back(), "the window takes Esc")
		else:
			await _click(_window.close_button())
		await _frames()
		var ask := _window.question()
		assert_not_null(ask, "P: %s asks nothing (or its hover card covers it)" % way)
		assert_eq(_harness.stack.top(), ask)
		await _push_key(KEY_SPACE, true)
		await _push_key(KEY_A, true)
		assert_eq(_days.size(), 0, "P: a battle key under the question")
		_harness.stack.back()  # Esc on the question: No
		await _frames()
		assert_eq([_harness.stack.top(), _window.is_live(), _days.size()], [_window, true, 0], "%s, then No" % way)
	_harness.stack.back()
	await _frames()
	_window.question()._resolve(&"confirm")
	await _frames()
	assert_eq([_window.is_live(), BattleLive.live(_g), _harness.stack.top()], [false, null, _window])
	assert_true(_window.result_card().visible)
	var closed: Array[StringName] = []
	_window.finished.connect(func(r: StringName) -> void: closed.append(r))
	_harness.stack.back()
	assert_eq(_harness.stack.count(), 0, "after the end Esc closes it")


## Ended from outside the window, with its question up: nothing is left to fight or to ask there.
func test_a_battle_ended_from_outside_closes_the_window_and_its_question() -> void:
	await _open()
	_harness.stack.back()
	await _frames()
	assert_eq(_harness.stack.count(), 2, "precondition: the question is up")
	Session.act("battle_auto", {"hex": _hex})
	await _frames()
	assert_eq(_harness.stack.count(), 0, "P: a question left over a battle that is over")


func test_a_new_game_closes_the_live_window() -> void:
	await _open()
	Session.start_game(ArmyFixture.game())
	await _frames()
	assert_eq(_harness.stack.count(), 0)


## A storm of walls with no field army: the garrison fights in the window.
func test_a_lone_garrison_is_fought_in_the_window() -> void:
	var s := BoardFixture.scene(true)
	_g = s["game"] as Game
	Armies.remove(_g, s["defender"] as Army)
	_hex = Army.NO_HEX
	for i: int in _g.war_cache.fortresses(_g):
		var h := _g.map.hex_of(i)
		if _hex == Army.NO_HEX and Armies.at(_g, h).is_empty():
			_hex = h
	assert_ne(_hex, Army.NO_HEX, "precondition: a fortress with no army")
	Occupation.set_garrison(_g, _hex, 200)
	var army := ArmyFixture.army(_g, SAV, _hex, 0, 4, 0)
	Sight.refresh(_g)
	_g.version += 1
	BoardFixture.slow(_g)
	Session.start_game(_g)
	var verdict := Session.act("storm", {"army": army.id, "goal": _hex})
	assert_true(bool(verdict["ok"]) and BattleLive.live(_g) != null, str(verdict.get("reason", "")))
	_harness = UIHarness.new()
	_harness.settings.set_value("accessibility/reduce_motion", true)
	_harness.mount(self)
	_window = ScreenIds.make(&"battle_window") as BattleWindow
	_harness.stack.push(_window)
	assert_true(_window.show_live())
	await _frames()
	assert_eq([_window.shown_day(), _window.withdraw_button().disabled], [0, true])
	_window.fight_round()
	assert_eq([_window.shown_day(), _window.is_live()], [1, true])
	_window.auto()
	assert_false(_window.is_live())
	assert_true(_window.result_card().visible)
