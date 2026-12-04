## The battle window's parts (battle board build plan 0, BB24 and BB25): the nodes it is built of, their place when it is fitted
## to the screen, the title, and the field's colours and arms. It holds no state of the battle: BattleWindow decides what is
## shown and hands it here, and it connects the signals of the footer and the close button itself.
class_name BattleWindowUi
extends RefCounted

const TITLE_PX := 18
## Where the plan cards start in the footer (after the field toggle).
const PLANS_X := 166.0

var pane: BattleFrame = null
var title: BattleSpot = null
var title_words: Label = null
var ground: BattleFrame.GroundChip = null
var close: KitButton = null
var scroll: ScrollContainer = null
var field_box: Control = null
var board: BattleBoard = null
var header: BattleHeader = null
var result: BattleResultCard = null
var foot: BattleFooter = null
var plans: BattlePlanRow = null
var hover: TileHoverCard = null


## Builds the parts into `window`, in the order they are drawn. The window's signals are connected by the caller.
func build(window: Control) -> void:
	pane = BattleFrame.new()
	pane.size = Vector2(BattleWindow.WIDTH, BattleWindow.HEIGHT)
	window.add_child(pane)
	var inner := pane.inner
	title = BattleSpot.new()
	title_words = PanelKit.label("", &"TitlePanel")
	title_words.uppercase = true
	title_words.add_theme_font_size_override(&"font_size", TITLE_PX)
	title_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_words.clip_text = true
	title_words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.add_child(title_words)
	inner.add_child(title)
	ground = BattleFrame.GroundChip.new()
	inner.add_child(ground)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.position = Vector2(0.0, BattleWindow.TITLE_H)
	inner.add_child(scroll)
	field_box = Control.new()
	field_box.custom_minimum_size = BattleWindow.FIELD
	field_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(field_box)
	board = BattleBoard.new()
	board.size = Vector2(BattleWindow.INNER_W, BattleWindow.FIELD.y)
	header = BattleHeader.new()
	field_box.add_child(header)
	field_box.add_child(board)
	foot = BattleFooter.new()
	inner.add_child(foot)
	plans = BattlePlanRow.new()
	inner.add_child(plans)
	close = KitButton.new()
	close.kind = KitButton.Kind.ICON
	close.focus_mode = Control.FOCUS_ALL
	close.icon_name = &"close"
	close.accessibility_name = "Close"
	close.custom_minimum_size = Vector2(28.0, 28.0)
	close.position = Vector2(BattleWindow.INNER_W - 34.0, 4.0)
	close.set_meta(BattleFooter.BUTTON_ID, &"close")
	inner.add_child(close)
	result = BattleResultCard.new()
	result.visible = false
	inner.add_child(result)
	hover = TileHoverCard.new()
	hover.visible = false
	window.add_child(hover)


## Centres the window in `area` (the window's size). A screen too short for it scrolls the field between the title and the
## footer; one a little too narrow shrinks it to fit.
func fit(area: Vector2) -> void:
	if pane == null or area.x <= 0.0 or area.y <= 0.0:
		return
	var edge := BattleWindow.EDGE
	var shrink := minf(1.0, (area.x - edge * 2.0) / BattleWindow.WIDTH)
	var height := minf(BattleWindow.HEIGHT, floorf((area.y - edge * 2.0) / shrink))
	pane.scale = Vector2(shrink, shrink)
	pane.size = Vector2(BattleWindow.WIDTH, height)
	pane.position = ((area - pane.size * shrink) * 0.5).max(Vector2.ZERO).floor()
	var inner_h := height - BattleWindow.BORDER * 2.0
	pane.inner.size = Vector2(BattleWindow.INNER_W, inner_h)
	scroll.size = Vector2(BattleWindow.INNER_W, inner_h - BattleWindow.TITLE_H - BattleWindow.FOOT_H)
	foot.position = Vector2(0.0, inner_h - BattleWindow.FOOT_H)
	foot.place(BattleWindow.INNER_W)
	plans.position = Vector2(PLANS_X, inner_h - BattleWindow.FOOT_H + (BattleWindow.FOOT_H - plans.size.y) * 0.5)
	pane.queue_redraw()
	if result.visible:
		result._fit()


## Shows the name, place and year of `view` on the title, and its ground. Returns the name (the window's accessible name).
func show_title(view: Dictionary, high: bool) -> String:
	var short := BattleWindowView.short_name(str(view.get("name", "")))
	title_words.text = short
	title.high_contrast = high
	title.set_card(BattleWords.card(short, [str(view.get("place", "")), str(view.get("year", ""))]))
	var soil: Dictionary = view.get("ground", {})
	ground.visible = not soil.is_empty()
	var half := 300.0
	if ground.visible:
		ground.high_contrast = high
		ground.show_words(str(soil.get("text", "")))
		ground.position = Vector2(BattleWindow.INNER_W - 40.0 - ground.size.x, 5.0)
		ground.set_card(BattleWords.of_width(view))
		half = minf(half, ground.position.x - 8.0 - BattleBoard.MIDDLE_X)
	title.position = Vector2(BattleBoard.MIDDLE_X - half, 0.0)
	title.size = Vector2(half * 2.0, BattleWindow.TITLE_H)
	return short


## The header and the board: the middle of the header reads `view`, the armies' numbers `numbers`, the tiles `rows`, in the
## sides' `colours` and with their `arms`.
func show_field(view: Dictionary, numbers: Dictionary, rows: Dictionary, side_colours: Array[Color],
		side_arms: Array[Dictionary]) -> void:
	var high := pane.high_contrast
	board.high_contrast = high
	header.high_contrast = high
	result.visible = false
	board.show_rows(view, rows, side_colours)
	header.show_view(view, numbers, side_colours, side_arms, board.bottom_side())


## The country colour of each side (the colour-blind set when `blind`), neutral for one the viewer does not know.
static func colours(game: Game, view: Dictionary, blind: bool) -> Array[Color]:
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
static func arms(game: Game, view: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for role: StringName in BattleWindowView.ROLES:
		var side: Dictionary = (view["sides"] as Dictionary)[role]
		var card := CountryCard.of(game, StringName(str(side.get("arms", "")))) if game != null else {}
		out.append(card.get("arms", {}) as Dictionary)
	return out
