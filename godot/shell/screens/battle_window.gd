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
## The fog and a witness's rules are the views'.
class_name BattleWindow
extends Screen

const WIDTH := 860.0
const HEIGHT := 578.0
## The inside of the frame, in which every place below is given.
const BORDER := 2.0
const INNER_W := WIDTH - BORDER * 2.0
const TITLE_H := 36.0
const FOOT_H := BattleFooter.HEIGHT
## The header and the board between the title bar and the footer: as tall as the board's last strip needs, so a screen of
## 576 logical pixels (1280 x 720 at 1.25) shows it all.
const FIELD := Vector2(842.0, 476.0)
## The window keeps this far from the screen's edges.
const EDGE := 2.0
const NO_RECORD := -1
const TITLE_PX := 18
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
## The live battle, when one is shown (show_live): `_play.on`.
var _play := BattleLivePlay.new()
var _pointed: Array[Control] = []

var _pane: BattleFrame = null
var _title: BattleSpot = null
var _title_words: Label = null
var _ground: BattleFrame.GroundChip = null
var _close: KitButton = null
var _scroll: ScrollContainer = null
var _field_box: Control = null
var _board: BattleBoard = null
var _header: BattleHeader = null
var _result: BattleResultCard = null
var _foot: BattleFooter = null
var _hover: TileHoverCard = null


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
	_pointed.clear()
	_hover.clear()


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
	if not key.is_action(&"ui_accept", true):
		return
	var focused := get_viewport().gui_get_focus_owner() as BaseButton
	if not key.echo and focused != null and is_ancestor_of(focused) and focused.has_focus(true):
		return
	get_viewport().set_input_as_handled()
	if not key.echo:
		fight_round()


func _process(delta: float) -> void:
	if _playing and not _board.effects.advance(SimClock.delta(delta)):
		_finish_effects()
	if _showing() and (Session.game == null or Session.game.version != _version):
		_reload()
	if _hover.visible:
		_place_hover()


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
	if _playing and not _board.effects.advance(seconds):
		_finish_effects()


func board() -> BattleBoard:
	return _board


func header() -> BattleHeader:
	return _header


func result_card() -> BattleResultCard:
	return _result


## The frame of the window, as placed on the screen.
func pane() -> Control:
	return _pane


func field_scroll() -> ScrollContainer:
	return _scroll


func hover_card() -> TileHoverCard:
	return _hover


func title_text() -> String:
	return _title_words.text


func ground_text() -> String:
	return _ground.text() if _ground.visible else ""


func close_button() -> KitButton:
	return _close


func fight_button() -> KitButton:
	return _foot.fight


func withdraw_button() -> KitButton:
	return _foot.withdraw


func auto_button() -> KitButton:
	return _foot.auto


## The footer's Close, after the end.
func done_button() -> KitButton:
	return _foot.done


func again_button() -> KitButton:
	return _foot.again


func field_button() -> KitButton:
	return _foot.field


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
	var view := _after_act(_play.fight(leave))
	if not view.is_empty():
		_show_round(view, from)


func _auto_live() -> void:
	if _playing:
		_finish_effects()
		return
	var from := 1 if bool(_view.get("line_up", true)) else int(_view["day"]) + 1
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
	_board.play_round()
	_sync_footer()
	if not _board.effects.is_running():
		_finish_effects()


## Shows `view` at rest: the title, the field or the totals, the card and the footer.
func _apply(view: Dictionary) -> void:
	_stop_effects()
	# The pause menu opens over a live battle, which Esc does not leave, and over its result while the season waits.
	menu_over = _play.on or Session.battle_wait()
	_view = view
	_version = Session.game.version if Session.game != null else -1
	var high := _setting_on("accessibility/high_contrast")
	_pane.high_contrast = high
	_pane.queue_redraw()
	_show_title(view, high)
	var kept := bool(view.get("kept", false))
	_scroll.visible = kept
	_result.high_contrast = high
	if kept:
		_draw_field(view, view, view["sides"] as Dictionary)
		var card_shown := _at_end() and _card_up
		_result.visible = card_shown
		if card_shown:
			_result.show_card(view, _arms(view), _board.bottom_side(), _auto_from)
	else:
		_result.visible = true
		_result.show_totals(view)
	_sync_footer()


## The header and the board: the middle of the header reads `view`, the armies' numbers `numbers`, the tiles `rows`.
func _draw_field(view: Dictionary, numbers: Dictionary, rows: Dictionary) -> void:
	var colours := _colours(view)
	_board.high_contrast = _pane.high_contrast
	_header.high_contrast = _pane.high_contrast
	_result.visible = false
	_board.show_rows(view, rows, colours)
	_header.show_view(view, numbers, colours, _arms(view), _board.bottom_side())


func _show_title(view: Dictionary, high: bool) -> void:
	var short := BattleWindowView.short_name(str(view.get("name", "")))
	_title_words.text = short
	accessibility_name = short
	_title.high_contrast = high
	_title.set_card(BattleWords.card(short, [str(view.get("place", "")), str(view.get("year", ""))]))
	var ground: Dictionary = view.get("ground", {})
	_ground.visible = not ground.is_empty()
	var half := 300.0
	if _ground.visible:
		_ground.high_contrast = high
		_ground.show_words(str(ground.get("text", "")))
		_ground.position = Vector2(INNER_W - 40.0 - _ground.size.x, 5.0)
		_ground.set_card(BattleWords.of_width(view))
		half = minf(half, _ground.position.x - 8.0 - BattleBoard.MIDDLE_X)
	_title.position = Vector2(BattleBoard.MIDDLE_X - half, 0.0)
	_title.size = Vector2(half * 2.0, TITLE_H)


## The country colour of each side (the colour-blind set when that is asked for), neutral for one the viewer does not know.
func _colours(view: Dictionary) -> Array[Color]:
	var game := Session.game
	var blind := ctx != null and ctx.settings != null \
		and str(ctx.settings.get_value("accessibility/country_colours")) == "colour_blind"
	var palette := MapModes.palette(game, blind) if game != null and game.has_countries() else PackedColorArray()
	var out: Array[Color] = []
	for role: StringName in BattleWindowView.ROLES:
		var side: Dictionary = (view["sides"] as Dictionary)[role]
		var country := Countries.by_tag(game, StringName(str(side.get("tag", "")))) if game != null else null
		if country == null or country.id < 0 or country.id >= palette.size():
			out.append(BattleTokens.colour(&"SIGN_NEUTRAL"))
		else:
			out.append(palette[country.id])
	return out


## Each side's arms ({} for a country the viewer does not know).
func _arms(view: Dictionary) -> Array[Dictionary]:
	var game := Session.game
	var out: Array[Dictionary] = []
	for role: StringName in BattleWindowView.ROLES:
		var side: Dictionary = (view["sides"] as Dictionary)[role]
		var card := CountryCard.of(game, StringName(str(side.get("arms", "")))) if game != null else {}
		out.append(card.get("arms", {}) as Dictionary)
	return out


# ----- effects ------------------------------------------------------------------------------------------------------------


## Ends a playing round: the board and the numbers as the round left them.
func _finish_effects() -> void:
	if _playing:
		_apply(_view)


func _stop_effects() -> void:
	_playing = false
	if _board != null and _board.effects != null:
		_board.effects.stop()


# ----- footer and focus ---------------------------------------------------------------------------------------------------


func _sync_footer() -> void:
	var over := _at_end() and not _playing
	var state := {"kept": _kept(), "over": over, "live": _play.on, "card_up": _card_up, "next": _next_round()}
	if _play.on:
		state["withdraw"] = _play.withdraw_verdict()
	elif _playing:
		# The last round of a battle just fought live still plays: the row keeps its places.
		state["live"] = _foot.withdraw.visible
		state["withdraw"] = {"ok": false, "reason": "The battle is over."}
	_foot.sync(state)
	# A card the pointer or the focus still asks for says the new words.
	_show_hover()


## The round Fight round names: the one after the round shown, never one past the battle's last (while the last round's
## effects play, the button has no further round to name; a live battle's last is the most it may last).
func _next_round() -> int:
	if not _kept() or bool(_view["line_up"]):
		return 1
	return mini(int(_view["day"]) + 1, int(_view["days_max"] if _play.on else _view["days"]))


func _set_default_focus() -> void:
	if not is_inside_tree():
		return
	var target: Control = _foot.fight if _kept() and not _at_end() else _foot.field if _at_end() else _foot.done
	default_focus = get_path_to(target)


## The default focus is set and taken at once: the window that is already up shows another battle.
func _focus_default() -> void:
	if not is_inside_tree():
		return
	_set_default_focus()
	var target := get_node_or_null(default_focus) as Control
	if target != null and target.is_visible_in_tree() and _in_front():
		target.grab_focus()


## The window's keys are its own while it is in front and no text field (the developer console's) has the cursor.
func _owns_keys() -> bool:
	if not _showing() or not _in_front():
		return false
	var focused := get_viewport().gui_get_focus_owner()
	return not (focused is LineEdit or focused is TextEdit)


## No screen is over the window: under one, neither its keys nor its buttons do anything.
func _in_front() -> bool:
	if not is_visible_in_tree():
		return false
	if ctx != null and ctx.stack != null and ctx.stack.has_method(&"top"):
		return ctx.stack.call(&"top") == self
	return true


# ----- hover cards --------------------------------------------------------------------------------------------------------


## A spot or a button asks for its card (BattleSpot.HOST), or gives it up. The last one asked for is shown.
func point_at(spot: Control, on: bool) -> void:
	_pointed.erase(spot)
	if on:
		_pointed.append(spot)
	_show_hover()


func _show_hover() -> void:
	var last := _last_pointed()
	var card: Dictionary = _card_of(last) if last != null else {}
	_hover.show_card(card)
	if not card.is_empty():
		_place_hover()


## The last pointed control still on screen (null for none); those that went are forgotten.
func _last_pointed() -> Control:
	while not _pointed.is_empty():
		var saved: Variant = _pointed.back()
		if is_instance_valid(saved) and (saved as Control).is_visible_in_tree():
			return saved as Control
		_pointed.pop_back()
	return null


func _card_of(control: Control) -> Dictionary:
	if control is BattleSpot:
		return (control as BattleSpot).card
	var id := StringName(str(control.get_meta(BUTTON_ID, "")))
	if id == &"withdraw":
		var prices: Dictionary = _view.get("prices", {})
		return BattleWords.of_withdraw(prices, _foot.withdraw.reason_text()) if not prices.is_empty() else {}
	return BattleWords.of_button(id, _next_round(), _play.on)


## The card beside its spot, toward the middle of the screen; over a button of the footer, under one too high for that
## (the close button, which the card must not cover).
func _place_hover() -> void:
	var count := _pointed.size()
	var spot := _last_pointed()
	if spot == null or count != _pointed.size():
		_show_hover()
		return
	var to_screen := get_global_transform().affine_inverse() * spot.get_global_transform()
	var area := to_screen * Rect2(Vector2.ZERO, spot.size)
	var card := Vector2(TileHoverCard.WIDTH, _hover.get_combined_minimum_size().y)
	_hover.size = card
	var at := Vector2(area.end.x + 10.0, area.position.y)
	if spot is BaseButton:
		at = Vector2(area.get_center().x - card.x * 0.5, area.position.y - card.y - 10.0)
		if at.y < 6.0:
			at.y = area.end.y + 10.0
	elif area.get_center().x > size.x * 0.5:
		at.x = area.position.x - card.x - 10.0
	_hover.position = at.clamp(Vector2.ONE * 6.0, (size - card - Vector2.ONE * 6.0).max(Vector2.ONE * 6.0)).round()


# ----- building -----------------------------------------------------------------------------------------------------------


func _ensure_ui() -> void:
	if _pane != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane = BattleFrame.new()
	_pane.size = Vector2(WIDTH, HEIGHT)
	add_child(_pane)
	var inner := _pane.inner
	_title = BattleSpot.new()
	_title_words = PanelKit.label("", &"TitlePanel")
	_title_words.uppercase = true
	_title_words.add_theme_font_size_override(&"font_size", TITLE_PX)
	_title_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_words.clip_text = true
	_title_words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.add_child(_title_words)
	inner.add_child(_title)
	_ground = BattleFrame.GroundChip.new()
	inner.add_child(_ground)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.position = Vector2(0.0, TITLE_H)
	inner.add_child(_scroll)
	_field_box = Control.new()
	_field_box.custom_minimum_size = FIELD
	_field_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_field_box)
	_board = BattleBoard.new()
	_board.size = Vector2(INNER_W, FIELD.y)
	_header = BattleHeader.new()
	_field_box.add_child(_header)
	_field_box.add_child(_board)
	_foot = BattleFooter.new()
	_foot.chosen.connect(_on_footer_chosen)
	_foot.pointed.connect(_on_button_pointed)
	inner.add_child(_foot)
	_close = KitButton.new()
	_close.kind = KitButton.Kind.ICON
	_close.focus_mode = Control.FOCUS_ALL
	_close.icon_name = &"close"
	_close.accessibility_name = "Close"
	_close.custom_minimum_size = Vector2(28.0, 28.0)
	_close.position = Vector2(INNER_W - 34.0, 4.0)
	_close.set_meta(BUTTON_ID, &"close")
	_close.pressed.connect(_on_close_pressed)
	_close.mouse_entered.connect(_on_button_pointed.bind(_close, true))
	_close.mouse_exited.connect(_on_button_pointed.bind(_close, false))
	inner.add_child(_close)
	_result = BattleResultCard.new()
	_result.visible = false
	inner.add_child(_result)
	_hover = TileHoverCard.new()
	_hover.visible = false
	add_child(_hover)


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
	var doubled := _foot.take_double()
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


## Centres the window. A screen too short for it scrolls the field between the title and the footer; one a little too
## narrow shrinks it to fit.
func _fit() -> void:
	if _pane == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var shrink := minf(1.0, (size.x - EDGE * 2.0) / WIDTH)
	var height := minf(HEIGHT, floorf((size.y - EDGE * 2.0) / shrink))
	_pane.scale = Vector2(shrink, shrink)
	_pane.size = Vector2(WIDTH, height)
	_pane.position = ((size - _pane.size * shrink) * 0.5).max(Vector2.ZERO).floor()
	var inner_h := height - BORDER * 2.0
	_pane.inner.size = Vector2(INNER_W, inner_h)
	_scroll.size = Vector2(INNER_W, inner_h - TITLE_H - FOOT_H)
	_foot.position = Vector2(0.0, inner_h - FOOT_H)
	_foot.place(INNER_W)
	_pane.queue_redraw()
	if _result.visible:
		_result._fit()


func _setting_on(key: String) -> bool:
	return ctx != null and ctx.settings != null and bool(ctx.settings.get_value(key))


func _reduce_motion() -> bool:
	return _setting_on("accessibility/reduce_motion")
