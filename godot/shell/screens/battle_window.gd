## The battle window (docs/design/battle-window-plan.md; battle board build plan 0, BB24, BB25, BB9 and BB9b): one
## battle, round by round, centred over the shaded map as a MODAL screen. Fight round (Enter, Space) shows the next
## round, with a pulse on the tiles that struck (about 0.6 s; none under reduce motion); the result card names the end;
## then the footer has Watch again in Fight's place and Close, so a repeated click never closes it.
## A KEPT battle (show_record) is only shown: it opens on the line-up, Auto shows the end at once, Esc and the close
## button close it, and nothing in the game changes. Its model is BattleWindowView.of.
## A LIVE battle (show_live; opened by the App while one is held) is fought here: each click of Fight round acts
## battle_day, Withdraw (Shift+W, from the second round, greyed with the rules' reason, its price in its hover) acts it
## with the withdrawal, Auto (Shift+A) acts battle_auto; one act a click, none while a round's effects play and none by a
## held key. It cannot be left undecided: Esc and the close button ask whether to fight the rest automatically. Its model
## is BattleWindowView.of_live; at the battle's end it goes on as the kept battle's window, on the result.
## The fog and a witness's rules are the views'. The parts (nodes, fit, title, field) are BattleWindowUi's, the hover
## cards BattleWindowHover's, the keys and focus BattleWindowKeys'.
class_name BattleWindow
extends Screen

## The window's sizes are BattleLook's (the look of battle-upgrade-plan section 6). The inside of the frame is the place below.
const WIDTH := BattleLook.WIDTH
const HEIGHT := BattleLook.HEIGHT
const BORDER := BattleLook.BORDER
const INNER_W := BattleLook.INNER_W
const TITLE_H := BattleLook.TITLE_H
const FOOT_H := BattleFooter.HEIGHT
## The header, the field and the log between the title bar and the footer. A screen of 576 logical pixels (1280 x 720 at 1.25)
## shows the window scaled down to fit (BattleWindowUi.fit).
const FIELD := Vector2(BattleLook.FIELD_W, BattleLook.FIELD_H)
## The window keeps this far from the screen's edges.
const EDGE := 2.0
const NO_RECORD := -1
## The meta of a button that names its hover card.
const BUTTON_ID := BattleFooter.BUTTON_ID
const ACTION_WITHDRAW := &"battle_withdraw"
const ACTION_AUTO := &"battle_auto"

var _record := NO_RECORD
var _view: Dictionary = {}
## True while a round's effects play: the board still shows the dawn.
var _playing := false
var _auto_from := 0
var _card_up := true
var _version := -1
## The plan the player has chosen for the coming round (BattlePlanDef's name), "" for none: the last plan stands.
var _pick := ""
## The live battle, when one is shown (show_live): `_play.on`.
var _play := BattleLivePlay.new()
var _ui := BattleWindowUi.new()
var _pointer: BattleWindowHover = null


func _init() -> void:
	kind = Screen.Kind.MODAL
	screen_id = &"battle_window"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_ensure_ui()
	resized.connect(_fit)
	_fit()


func on_enter() -> void:
	_ensure_ui()
	_fit()
	_set_default_focus()


func on_exit() -> void:
	_stop_effects()
	_pointer.clear()


## The plan a key names (1 to 4 without a modifier: BattlePlanDef.ALL's index), -1 for none.
static func _plan_key(key: InputEventKey) -> int:
	if key.ctrl_pressed or key.alt_pressed or key.shift_pressed or key.meta_pressed:
		return -1
	var index := key.keycode - KEY_1
	return index if index >= 0 and index < BattlePlanDef.ALL.size() else -1


## Esc is the ScreenStack's: the window does not consume it, so the stack pops it. A live battle is not left: Esc asks
## whether to fight the rest automatically.
func back() -> bool:
	if _play.on:
		_ask_rest()
		return true
	return false


## Enter and Space play the next round, unless a button of the window holds a keyboard's focus: then they are that
## button's. A focus a mouse click left behind shows nothing and keeps nothing. Shift+W withdraws and Shift+A is Auto.
## The window takes these keys, so they never reach the map behind it, where Enter and Space end the season. A key held
## down does nothing. With another modifier they are not the window's (Alt+Enter is the App's fullscreen).
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not _owns_keys():
		return
	for pair: Array in [[ACTION_WITHDRAW, withdraw], [ACTION_AUTO, auto]]:
		if InputMap.has_action(pair[0]) and key.is_action(pair[0], true):
			get_viewport().set_input_as_handled()
			if not key.echo:
				(pair[1] as Callable).call()
			return
	var slot := _plan_key(key)
	if slot >= 0 and _play.on:
		get_viewport().set_input_as_handled()
		if not key.echo:
			_choose_plan(BattlePlanDef.ALL[slot])
		return
	if not key.is_action(&"ui_accept", true):
		return
	var focused := get_viewport().gui_get_focus_owner() as BaseButton
	if not key.echo and focused != null and is_ancestor_of(focused) and focused.has_focus(true):
		return
	get_viewport().set_input_as_handled()
	if not key.echo:
		fight_round()


func _process(delta: float) -> void:
	if _playing and not _ui.board.effects.advance(SimClock.delta(delta)):
		_finish_effects()
	if _showing() and (Session.game == null or Session.game.version != _version):
		_reload()
	if _ui.hover.visible:
		_pointer.place()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _showing() and is_node_ready():
		_reload.call_deferred()


# ----- what it shows ------------------------------------------------------------------------------------------------------


## Opens the battle `record_id` on its line-up (round 1 for a record that cannot show one). False, and the window is left
## as it was, when the viewer may not see it or there is no game.
func show_record(record_id: int) -> bool:
	_ensure_ui()
	var view := _read(record_id, 0)
	if view.is_empty():
		return false
	_play.on = false
	_record = record_id
	_auto_from = 0
	_pick = ""
	_card_up = true
	_apply(view)
	_focus_default()
	return true


## Opens the live battle where it stands (the line-up before round 1). False, and the window is left as it was, when
## there is none the viewer is a side of.
func show_live() -> bool:
	_ensure_ui()
	var view := _play.open()
	if view.is_empty():
		return false
	_record = NO_RECORD
	_auto_from = 0
	_card_up = true
	_pick = ""
	_apply(view)
	_focus_default()
	return true


## True while a live battle is shown: it is not decided, and the window cannot be left.
func is_live() -> bool:
	return _play.on


## Fight round. A kept battle: shows the next round, effects still playing ending first; nothing at the end. A live one:
## fights it (battle_day); while a round's effects play, the press only ends them.
func fight_round() -> void:
	if _play.on:
		_fight_live(false)
		return
	_finish_effects()
	if not _kept() or _at_end():
		return
	var from := _view
	var view := _read(_record, 1 if bool(from["line_up"]) else int(from["day"]) + 1)
	if view.is_empty():
		return
	_show_round(view, from)


## Withdraw: fights one more round of the live battle and leaves at its end. Nothing for a kept battle; a refusal says
## the rules' reason.
func withdraw() -> void:
	if _play.on:
		_fight_live(true)


## Auto. A kept battle: shows its end at once. A live one: fights every round left (battle_auto); while a round's effects
## play, the press only ends them.
func auto() -> void:
	if _play.on:
		_auto_live()
		return
	_finish_effects()
	if not _kept() or _at_end():
		return
	var from := 1 if bool(_view["line_up"]) else int(_view["day"]) + 1
	var view := _read(_record, -1)
	if view.is_empty():
		return
	_auto_from = from
	_card_up = true
	_apply(view)


## Back to the line-up. A keyboard's focus goes on to Fight round, a mouse's stays unseen.
func watch_again() -> void:
	_finish_effects()
	if _record == NO_RECORD:
		return
	var view := _read(_record, 0)
	if view.is_empty():
		return
	_auto_from = 0
	_card_up = true
	_apply(view)


## Puts the result card away to read the board, or brings it back.
func toggle_field() -> void:
	_finish_effects()
	if not _at_end():
		return
	_card_up = not _card_up
	_apply(_view)


## The record shown (NO_RECORD for none, and while the battle is live).
func shown_record() -> int:
	return _record


## The round shown: 0 the line-up, else 1 to the battle's rounds.
func shown_day() -> int:
	return int(_view.get("day", 0))


## The battle's rounds (0 when nothing is shown or the record is no longer kept).
func day_count() -> int:
	return int(_view.get("days", 0)) if _kept() else 0


## The hex the shown battle was fought on (Army.NO_HEX when nothing is shown).
func shown_hex() -> Vector2i:
	return _view.get("hex", Army.NO_HEX) as Vector2i


## The model shown (BattleWindowView.of).
func view() -> Dictionary:
	return _view


func is_playing() -> bool:
	return _playing


## Moves a playing round's effects on by `seconds` (the window's clock does the same every frame; the pictures and the
## tests step it by hand).
func advance_effects(seconds: float) -> void:
	if _playing and not _ui.board.effects.advance(seconds):
		_finish_effects()


func board() -> BattleBoard:
	return _ui.board


func header() -> BattleHeader:
	return _ui.header


func result_card() -> BattleResultCard:
	return _ui.result


## The frame of the window, as placed on the screen.
func pane() -> Control:
	return _ui.pane


func field_scroll() -> ScrollContainer:
	return _ui.scroll


func hover_card() -> TileHoverCard:
	return _ui.hover


func title_text() -> String:
	return _ui.title_words.text


func ground_text() -> String:
	return _ui.ground.text() if _ui.ground.visible else ""


func close_button() -> KitButton:
	return _ui.close


func fight_button() -> KitButton:
	return _ui.foot.fight


func withdraw_button() -> KitButton:
	return _ui.foot.withdraw


func auto_button() -> KitButton:
	return _ui.foot.auto


## The footer's Close, after the end.
func done_button() -> KitButton:
	return _ui.foot.done


func again_button() -> KitButton:
	return _ui.foot.again


## The plan cards of the footer (BattlePlanRow).
func plan_row() -> BattlePlanRow:
	return _ui.plans


func field_button() -> KitButton:
	return _ui.foot.field


## The question about the rest of a live battle while it is up, else null.
func question() -> Confirm:
	return _play.question()


# ----- the live battle ----------------------------------------------------------------------------------------------------


## One round of the live battle, with the withdrawal or without. While a round's effects play, the press only ends them.
func _fight_live(leave: bool) -> void:
	if _playing:
		_finish_effects()
		return
	var from := _view
	var verdict := _play.fight(leave, _pick)
	if bool(verdict.get("ok", false)):
		_pick = ""
	var view := _after_act(verdict)
	if not view.is_empty():
		_show_round(view, from)


func _auto_live() -> void:
	if _playing:
		_finish_effects()
		return
	var from := 1 if bool(_view.get("line_up", true)) else int(_view["day"]) + 1
	_pick = ""
	var view := _after_act(_play.fight_rest())
	if view.is_empty():
		return
	_auto_from = from
	_apply(view)


## The model after the rounds an act fought: the live battle's, or, when they ended it, the kept record's (the window is
## then a kept battle's). {} when the act was refused (the reason is said), or when there is nothing left to show (the
## window closes).
func _after_act(verdict: Dictionary) -> Dictionary:
	if not bool(verdict.get("ok", false)):
		_refused(str(verdict.get("reason", "")))
		return {}
	_card_up = true
	if bool(verdict.get("ended", false)):
		_play.on = false
		_record = int(verdict.get("record", NO_RECORD))
	var view := _play.read() if _play.on else _read(_record, -1)
	if view.is_empty():
		_gone()
		return view
	if not _play.on:
		_play.drop_question(ctx)
	_version = Session.game.version
	return view


## Esc and the close button while the battle is live: the question. Yes fights the rest.
func _ask_rest() -> void:
	_play.ask(ctx, func() -> void:
		_finish_effects()
		auto())


func _refused(reason: String) -> void:
	if ctx != null and reason != "":
		ctx.toast(BattleLivePlay.sentence(reason), &"warn")


# ----- showing ------------------------------------------------------------------------------------------------------------


func _read(record_id: int, day: int) -> Dictionary:
	var game := Session.game
	return BattleWindowView.of(game, Session.player_tag(), record_id, day) if game != null else {}


## A battle is shown: a live one, or a kept record.
func _showing() -> bool:
	return _play.on or _record != NO_RECORD


func _kept() -> bool:
	return not _view.is_empty() and bool(_view.get("kept", false))


## True when the last round is shown (its effects may still play).
func _at_end() -> bool:
	return _kept() and not (_view.get("card", {}) as Dictionary).is_empty()


## The same round read again (the game or the theme changed). The window closes when there is nothing left to show: the
## record is gone, or the live battle is (ended from outside the window, or with its game).
func _reload() -> void:
	if not _showing():
		return
	var view: Dictionary = {}
	if _play.on:
		view = _play.read()
	else:
		view = _read(_record, -1 if _at_end() else shown_day())
	if view.is_empty():
		_gone()
		return
	_apply(view)


func _gone() -> void:
	_stop_effects()
	_record = NO_RECORD
	_play.on = false
	_play.drop_question(ctx)
	finished.emit(&"gone")


## A round just shown or fought: its effects over the board of its dawn, then the round at rest (at once with reduce
## motion, or with no dawn to start from).
func _show_round(view: Dictionary, from: Dictionary) -> void:
	if _reduce_motion() or (view.get("dawn", {}) as Dictionary).is_empty():
		_apply(view)
		return
	_view = view
	_playing = true
	_draw_field(view, from, view["dawn"] as Dictionary)
	_ui.board.play_round()
	_sync_footer()
	if not _ui.board.effects.is_running():
		_finish_effects()


## Shows `view` at rest: the title, the field or the totals, the card and the footer.
func _apply(view: Dictionary) -> void:
	_stop_effects()
	# The pause menu opens over a live battle, which Esc does not leave, and over its result while the season waits.
	menu_over = _play.on or Session.battle_wait()
	_view = view
	_version = Session.game.version if Session.game != null else -1
	var high := _setting_on("accessibility/high_contrast")
	_ui.pane.high_contrast = high
	_ui.pane.queue_redraw()
	accessibility_name = _ui.show_title(view, high)
	var kept := bool(view.get("kept", false))
	_ui.scroll.visible = kept
	_ui.result.high_contrast = high
	if kept:
		_draw_field(view, view, view["sides"] as Dictionary)
		var card_shown := _at_end() and _card_up
		_ui.result.visible = card_shown
		if card_shown:
			_ui.result.show_card(view, _arms(view), _ui.board.bottom_side(), _auto_from)
	else:
		_ui.result.visible = true
		_ui.result.show_totals(view)
	_sync_footer()


## The header and the board: the middle of the header reads `view`, the armies' numbers `numbers`, the tiles `rows`.
func _draw_field(view: Dictionary, numbers: Dictionary, rows: Dictionary) -> void:
	_ui.show_field(view, numbers, rows, _colours(view), _arms(view))


## The country colour of each side (the colour-blind set when that is asked for).
func _colours(view: Dictionary) -> Array[Color]:
	var blind := ctx != null and ctx.settings != null \
		and str(ctx.settings.get_value("accessibility/country_colours")) == "colour_blind"
	return BattleWindowUi.colours(Session.game, view, blind)


## Each side's arms.
func _arms(view: Dictionary) -> Array[Dictionary]:
	return BattleWindowUi.arms(Session.game, view)


# ----- effects ------------------------------------------------------------------------------------------------------------


## Ends a playing round: the board and the numbers as the round left them.
func _finish_effects() -> void:
	if _playing:
		_apply(_view)


func _stop_effects() -> void:
	_playing = false
	if _ui.board != null and _ui.board.effects != null:
		_ui.board.effects.stop()


# ----- footer and focus ---------------------------------------------------------------------------------------------------


func _sync_footer() -> void:
	var over := _at_end() and not _playing
	var state := {"kept": _kept(), "over": over, "live": _play.on, "card_up": _card_up, "next": _next_round()}
	if _play.on:
		state["withdraw"] = _play.withdraw_verdict()
	elif _playing:
		# The last round of a battle just fought live still plays: the row keeps its places.
		state["live"] = _ui.foot.withdraw.visible
		state["withdraw"] = {"ok": false, "reason": "The battle is over."}
	_ui.foot.sync(state)
	_refresh_plans()
	# A card the pointer or the focus still asks for says the new words.
	_pointer.show_card()


## The plan cards of the footer: a live battle's cards for the player's side (chosen: the pick, else the last plan; greyed
## what the side cannot use; clickable only between rounds), or the cards of the round shown, face up, for a kept battle
## whose round had plans. Hidden when there are none (a witness, the line-up, a record from before the plans).
func _refresh_plans() -> void:
	var game := Session.game
	var side := _side_index()
	var cards: Array[Dictionary] = []
	var can_pick := false
	if _play.on and game != null and side >= 0:
		var st := BattleLive.plan_state(game)
		var war := game.defs.war
		for plan: String in BattlePlanDef.ALL:
			cards.append(BattlePlans.card(war, st, side, plan, _pick))
		can_pick = not _playing
	elif _kept() and game != null and not (_view.get("plans", {}) as Dictionary).is_empty():
		var shown := _view["plans"] as Dictionary
		var plans := PackedStringArray([str(shown["attacker"]), str(shown["defender"])])
		cards = BattlePlans.shown(game.defs.war, plans, side)
	_ui.plans.show_cards(cards, can_pick)


## The side the viewer plays in the shown battle: 0 attacker, 1 defender, -1 for none (a witness or no battle).
func _side_index() -> int:
	var role := str(_view.get("viewer_side", ""))
	return BattleWindowView.ROLES.find(StringName(role)) if role != "" else -1


## Chooses the plan of the coming round (a card's click or its key): only between the rounds of a live battle, and only a
## plan the side can use. A refused one says why, as a toast.
func _choose_plan(plan: String) -> void:
	if not _play.on or _playing or Session.game == null:
		return
	var side := _side_index()
	if side < 0:
		return
	var verdict := BattlePlans.card(Session.game.defs.war, BattleLive.plan_state(Session.game), side, plan, "")
	if not bool(verdict["usable"]):
		_refused(str(verdict["reason"]))
		return
	_pick = plan
	_refresh_plans()
	_pointer.show_card()


## The round Fight round names: the one after the round shown, never one past the battle's last (while the last round's
## effects play, the button has no further round to name; a live battle's last is the most it may last).
func _next_round() -> int:
	if not _kept() or bool(_view["line_up"]):
		return 1
	return mini(int(_view["day"]) + 1, int(_view["days_max"] if _play.on else _view["days"]))


func _set_default_focus() -> void:
	var foot := _ui.foot
	var target: Control = foot.fight if _kept() and not _at_end() else foot.field if _at_end() else foot.done
	BattleWindowKeys.set_default(self, target)


## The default focus is set and taken at once: the window that is already up shows another battle.
func _focus_default() -> void:
	_set_default_focus()
	BattleWindowKeys.take_default(self)


func _owns_keys() -> bool:
	return BattleWindowKeys.owns_keys(self, _showing())


## No screen is over the window: under one, neither its keys nor its buttons do anything.
func _in_front() -> bool:
	return BattleWindowKeys.in_front(self)


# ----- hover cards --------------------------------------------------------------------------------------------------------


## A spot or a button asks for its card (BattleSpot.HOST), or gives it up. The last one asked for is shown.
func point_at(spot: Control, on: bool) -> void:
	_pointer.point(spot, on)


## The card a control asks for: a spot's own, or a button's words (the withdrawal's price, the next round's).
func _card_of(control: Control) -> Dictionary:
	if control is BattleSpot:
		return (control as BattleSpot).card
	var id := StringName(str(control.get_meta(BUTTON_ID, "")))
	if id == &"withdraw":
		var prices: Dictionary = _view.get("prices", {})
		return BattleWords.of_withdraw(prices, _ui.foot.withdraw.reason_text()) if not prices.is_empty() else {}
	return BattleWords.of_button(id, _next_round(), _play.on)


# ----- building and the handlers ------------------------------------------------------------------------------------------


func _ensure_ui() -> void:
	if _ui.pane != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.build(self)
	_ui.foot.chosen.connect(_on_footer_chosen)
	_ui.plans.picked.connect(_choose_plan)
	_ui.foot.pointed.connect(_on_button_pointed)
	_ui.close.pressed.connect(_on_close_pressed)
	_ui.close.mouse_entered.connect(_on_button_pointed.bind(_ui.close, true))
	_ui.close.mouse_exited.connect(_on_button_pointed.bind(_ui.close, false))
	_pointer = BattleWindowHover.new(self, _ui.hover, _card_of)


func _on_close_pressed() -> void:
	if not _in_front():
		return
	if _play.on:
		_ask_rest()
		return
	finished.emit(&"close")


## A footer button. The second press of a double click does nothing it was not asked twice for: it closes nothing (the
## second click of a double click on Auto lands on Close), and in a live battle it fights no second round.
func _on_footer_chosen(id: StringName) -> void:
	var doubled := _ui.foot.take_double()
	if not _in_front():
		return
	if doubled and (id == &"close" or (_play.on and id != &"field")):
		_finish_effects()
		return
	match id:
		&"fight":
			fight_round()
		&"withdraw":
			withdraw()
		&"auto":
			auto()
		&"again":
			watch_again()
		&"close":
			_on_close_pressed()
		&"field":
			toggle_field()


func _on_button_pointed(button: KitButton, on: bool) -> void:
	point_at(button, on)


## Centres the window (BattleWindowUi.fit). A screen too short for it scrolls the field between the title and the footer.
func _fit() -> void:
	_ui.fit(size)


func _setting_on(key: String) -> bool:
	return ctx != null and ctx.settings != null and bool(ctx.settings.get_value(key))


func _reduce_motion() -> bool:
	return _setting_on("accessibility/reduce_motion")
