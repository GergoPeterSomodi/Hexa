## The battle window (docs/design/battle-window-plan.md; battle board build plan 0, BB24 and BB25): one battle, round by
## round, centred over the shaded map as a MODAL screen. It opens on the line-up; Fight round (Enter, Space) shows the
## next round of the kept record, with a pulse on the tiles that struck (about 0.6 s; none under reduce motion), Auto
## shows the end at once, and the result card names it. Esc (the ScreenStack's) and the close button close it; at the
## end the footer has Watch again in Fight's place and Close in Auto's, so a repeated click never closes it. Its only
## model is BattleWindowView.of: the fog and a witness's rules are the view's. It changes nothing in the game.
class_name BattleWindow
extends Screen

const WIDTH := 860.0
const HEIGHT := 578.0
## The inside of the frame, in which every place below is given.
const BORDER := 2.0
const INNER_W := WIDTH - BORDER * 2.0
const TITLE_H := 36.0
const FOOT_H := 54.0
## The header and the board between the title bar and the footer: as tall as the board's last strip needs, so a screen of
## 576 logical pixels (1280 x 720 at 1.25) shows it all.
const FIELD := Vector2(842.0, 476.0)
## The window keeps this far from the screen's edges.
const EDGE := 2.0
const NO_RECORD := -1
const BUTTON_PX := 17
const BUTTON_TALL := 38.0
const MAIN_W := 210.0
const SIDE_W := 150.0
const TITLE_PX := 18
## The meta of a button that names its hover card.
const BUTTON_ID := &"battle_button"

var _record := NO_RECORD
var _view: Dictionary = {}
## True while a round's effects play: the board still shows the dawn.
var _playing := false
var _auto_from := 0
var _card_up := true
## True when the mouse press the footer's Close last took was the second of a double click.
var _doubled := false
var _version := -1
var _pointed: Array[Control] = []

var _pane: Pane = null
var _title: BattleSpot = null
var _title_words: Label = null
var _ground: GroundChip = null
var _close: KitButton = null
var _scroll: ScrollContainer = null
var _field_box: Control = null
var _board: BattleBoard = null
var _header: BattleHeader = null
var _result: BattleResultCard = null
var _foot: HBoxContainer = null
var _fight: KitButton = null
var _auto: KitButton = null
var _done: KitButton = null
var _again: KitButton = null
var _field: KitButton = null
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


## Esc is the ScreenStack's: the window does not consume it, so the stack pops it.
func back() -> bool:
	return false


## Enter and Space play the next round, unless a button of the window holds a keyboard's focus: then they are that
## button's. A focus a mouse click left behind shows nothing and keeps nothing. The window takes both keys, so they never
## reach the map behind it, where they end the season. With a modifier they are not the window's (Alt+Enter is the App's
## fullscreen).
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not key.is_action(&"ui_accept", true) or not _owns_keys():
		return
	var focused := get_viewport().gui_get_focus_owner() as BaseButton
	if focused != null and is_ancestor_of(focused) and focused.has_focus(true):
		return
	get_viewport().set_input_as_handled()
	if not key.echo:
		fight_round()


func _process(delta: float) -> void:
	if _playing and not _board.effects.advance(SimClock.delta(delta)):
		_finish_effects()
	if _record != NO_RECORD and (Session.game == null or Session.game.version != _version):
		_reload()
	if _hover.visible:
		_place_hover()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and _record != NO_RECORD and is_node_ready():
		_reload.call_deferred()


# ----- what it shows ------------------------------------------------------------------------------------------------------


## Opens the battle `record_id` on its line-up (round 1 for a record that cannot show one). False, and the window is left
## as it was, when the viewer may not see it or there is no game.
func show_record(record_id: int) -> bool:
	_ensure_ui()
	var view := _read(record_id, 0)
	if view.is_empty():
		return false
	_record = record_id
	_auto_from = 0
	_card_up = true
	_apply(view)
	if is_inside_tree():
		_set_default_focus()
		var target := get_node_or_null(default_focus) as Control
		if target != null and target.is_visible_in_tree():
			target.grab_focus()
	return true


## Shows the next round, with its effects unless motion is reduced. Effects still playing end first. Nothing at the end.
func fight_round() -> void:
	_finish_effects()
	if not _kept() or _at_end():
		return
	var from := _view
	var view := _read(_record, 1 if bool(from["line_up"]) else int(from["day"]) + 1)
	if view.is_empty():
		return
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


## Shows the end of the battle at once.
func auto() -> void:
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


## The record shown (NO_RECORD for none).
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
	return _fight


func auto_button() -> KitButton:
	return _auto


## The footer's Close, after the end.
func done_button() -> KitButton:
	return _done


func again_button() -> KitButton:
	return _again


func field_button() -> KitButton:
	return _field


# ----- showing ------------------------------------------------------------------------------------------------------------


func _read(record_id: int, day: int) -> Dictionary:
	var game := Session.game
	return BattleWindowView.of(game, Session.player_tag(), record_id, day) if game != null else {}


func _kept() -> bool:
	return not _view.is_empty() and bool(_view.get("kept", false))


## True when the last round is shown (its effects may still play).
func _at_end() -> bool:
	return _kept() and not (_view.get("card", {}) as Dictionary).is_empty()


## The same round read again (the game or the theme changed). The window closes when there is nothing left to show.
func _reload() -> void:
	if _record == NO_RECORD:
		return
	var day := -1 if _at_end() else shown_day()
	var view := _read(_record, day)
	if view.is_empty():
		_record = NO_RECORD
		finished.emit(&"gone")
		return
	_apply(view)


## Shows `view` at rest: the title, the field or the totals, the card and the footer.
func _apply(view: Dictionary) -> void:
	_stop_effects()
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
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var held := focused != null and (focused == _field or _foot.is_ancestor_of(focused))
	var seen := held and focused.has_focus(true)
	var kept := _kept()
	var over := _at_end() and not _playing
	for button: Control in [_fight, _auto]:
		button.visible = kept and not over
	_done.visible = over or not kept
	_again.visible = over
	_field.visible = over
	if kept:
		_fight.text = "Fight round %d" % _next_round()
		_field.text = "Show the field" if _card_up else "Show the result"
		# The toggle's card follows its words.
		_field.set_meta(BUTTON_ID, &"field" if _card_up else &"result")
	# A card the pointer or the focus still asks for says the new words.
	_show_hover()
	if held and not (focused as Control).is_visible_in_tree():
		# The button went: the keyboard goes to one that does no harm when pressed again.
		var target := _field if over else _fight if kept else _done
		target.grab_focus(not seen)


## The round Fight round names: the one after the round shown, never one past the battle's last (while the last round's
## effects play, the button has no further round to name).
func _next_round() -> int:
	if not _kept() or bool(_view["line_up"]):
		return 1
	return mini(int(_view["day"]) + 1, int(_view["days"]))


func _set_default_focus() -> void:
	if not is_inside_tree():
		return
	var target: Control = _fight if _kept() and not _at_end() else _field if _at_end() else _done
	default_focus = get_path_to(target)


func _owns_keys() -> bool:
	if not is_visible_in_tree() or _record == NO_RECORD:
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
	return BattleWords.of_button(StringName(str(control.get_meta(BUTTON_ID, ""))), _next_round())


## The card beside its spot, toward the middle of the screen; over a button of the footer.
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
	elif area.get_center().x > size.x * 0.5:
		at.x = area.position.x - card.x - 10.0
	_hover.position = at.clamp(Vector2.ONE * 6.0, (size - card - Vector2.ONE * 6.0).max(Vector2.ONE * 6.0)).round()


# ----- building -----------------------------------------------------------------------------------------------------------


func _ensure_ui() -> void:
	if _pane != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pane = Pane.new()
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
	_ground = GroundChip.new()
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
	_build_footer(inner)
	_close = _button("", KitButton.Kind.ICON, &"close", _on_close_pressed)
	_close.icon_name = &"close"
	_close.accessibility_name = "Close"
	_close.custom_minimum_size = Vector2(28.0, 28.0)
	_close.position = Vector2(INNER_W - 34.0, 4.0)
	inner.add_child(_close)
	_result = BattleResultCard.new()
	_result.visible = false
	inner.add_child(_result)
	_hover = TileHoverCard.new()
	_hover.visible = false
	add_child(_hover)


func _build_footer(inner: Control) -> void:
	_foot = HBoxContainer.new()
	_foot.alignment = BoxContainer.ALIGNMENT_CENTER
	_foot.add_theme_constant_override(&"separation", Tokens.S4)
	_foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(_foot)
	# In the row's order: during the battle Fight and Auto, after it Watch again and Close, each of the same width.
	_fight = _button("Fight round 1", KitButton.Kind.PRIMARY, &"fight", fight_round)
	_fight.custom_minimum_size.x = MAIN_W
	_foot.add_child(_fight)
	_again = _button("Watch again", KitButton.Kind.PRIMARY, &"again", watch_again)
	_again.custom_minimum_size.x = MAIN_W
	_foot.add_child(_again)
	_auto = _button("Auto", KitButton.Kind.SECONDARY, &"auto", auto)
	_foot.add_child(_auto)
	_done = _button("Close", KitButton.Kind.SECONDARY, &"close", _on_done_pressed)
	_done.gui_input.connect(_on_done_input)
	_foot.add_child(_done)
	_field = _button("Show the field", KitButton.Kind.SECONDARY, &"field", toggle_field)
	inner.add_child(_field)
	# It stands left of the pair, so Tab reaches it before them.
	inner.move_child(_field, _foot.get_index())


func _button(text: String, button_kind: KitButton.Kind, id: StringName, pressed: Callable) -> KitButton:
	var button := KitButton.new()
	button.kind = button_kind
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override(&"font_size", BUTTON_PX)
	button.custom_minimum_size = Vector2(SIDE_W, BUTTON_TALL)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.set_meta(BUTTON_ID, id)
	button.pressed.connect(pressed)
	button.mouse_entered.connect(_on_button_pointed.bind(button, true))
	button.mouse_exited.connect(_on_button_pointed.bind(button, false))
	return button


func _on_close_pressed() -> void:
	finished.emit(&"close")


func _on_done_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		_doubled = click.double_click
	elif event is InputEventKey:
		_doubled = false


## The footer's Close. The second click of a double click on Auto lands on it: that one closes nothing.
func _on_done_pressed() -> void:
	if _doubled:
		_doubled = false
		return
	_on_close_pressed()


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
	_foot.size = Vector2(INNER_W, FOOT_H)
	# The card's toggle stands apart at the footer's left: the middle pair keeps Fight's and Auto's places.
	_field.size = _field.custom_minimum_size
	_field.position = Vector2(Tokens.S4, inner_h - FOOT_H + floorf((FOOT_H - _field.size.y) * 0.5))
	_pane.queue_redraw()
	if _result.visible:
		_result._fit()


func _setting_on(key: String) -> bool:
	return ctx != null and ctx.settings != null and bool(ctx.settings.get_value(key))


func _reduce_motion() -> bool:
	return _setting_on("accessibility/reduce_motion")


## The window's frame: the walnut ground in its brass rim, and the wooden bands of the title and the footer.
class Pane:
	extends Control

	var high_contrast := false
	var inner: Control = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		inner = Control.new()
		inner.position = Vector2.ONE * BattleWindow.BORDER
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(inner)

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		var ink := func(token: StringName) -> Color: return BattleTokens.colour(token, high_contrast)
		BattleDraw.box(self, area.grow(1.0), 6.0, ink.call(&"INK"), Color.TRANSPARENT)
		BattleDraw.box(self, area, 5.0, ink.call(&"PANEL_BG"), ink.call(&"BRASS"), 2.0)
		var wide := size.x - BattleWindow.BORDER * 2.0
		var title := Rect2(BattleWindow.BORDER, BattleWindow.BORDER, wide, BattleWindow.TITLE_H)
		draw_rect(title, ink.call(&"PANEL_HEAD"))
		draw_line(Vector2(title.position.x, title.end.y), Vector2(title.end.x, title.end.y), ink.call(&"BRASS_LO"), 1.0)
		var foot := Rect2(BattleWindow.BORDER, size.y - BattleWindow.BORDER - BattleWindow.FOOT_H, wide,
			BattleWindow.FOOT_H)
		draw_rect(foot, ink.call(&"PANEL_HEAD"))
		draw_line(foot.position, Vector2(foot.end.x, foot.position.y), ink.call(&"BRASS_LO"), 1.0)


## The ground and the width of the front, in the title bar.
class GroundChip:
	extends BattleSpot

	var _words: Label = null

	func _init() -> void:
		super()
		_words = PanelKit.label("", &"TileValue")
		_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_words.position = Vector2(10.0, 0.0)
		add_child(_words)

	func show_words(text_words: String) -> void:
		_words.text = text_words
		var width := _words.get_combined_minimum_size().x
		_words.size = Vector2(width, 26.0)
		size = Vector2(width + 20.0, 26.0)

	func text() -> String:
		return _words.text

	func paint() -> void:
		BattleDraw.box(self, Rect2(Vector2.ZERO, size), 13.0, ink(&"SLOT"), ink(&"LINE"))
