## A company row: one kind of company the player may raise (tile-window spec R21, R27; the approved mockups, Appendix B;
## recruitment-queue.md section 8, task RQ11). Two forms share one row dictionary, the raise row of TileArmy.of (kind, name,
## figure, era_text, men, parts, cost_text, upkeep, can_raise, state, reason, reason_shared, queued, plus, minus, and attack
## when a later milestone adds it):
##   COMPACT  (the Army tab, mockup v4's small card): the figure on a wooden icon tile, the name with its age badge, one small
##            line (men and cost; or the refusal's reason in red, unless the row says `reason_shared`: the tab then says it
##            once under its head), and the stepper (minus, the companies of the kind queued here, plus). `set_tight` puts it
##            all on one line, for a short window.
##   TALL     (the Raise companies window): a portrait, the name and badge, the men and upkeep line, the cost one part a line,
##            "can raise N", and the stepper. A refusal that is not shared shows its reason under the row.
## The row changes nothing. The stepper's buttons emit plus_pressed(kind) and minus_pressed(kind) and the owner acts through
## Session.act. Each button is enabled only as the row's `plus` and `minus` say (the rules' checks). hovered(kind) and
## unhovered tell the owner the pointer or the keyboard is on the row, so it can show the company card.
class_name CompanyRow
extends PanelContainer

const COMPACT := 0
const TALL := 1

signal plus_pressed(kind: int)
signal minus_pressed(kind: int)
signal hovered(kind: int)
signal unhovered

## Sizes of the two forms in logical pixels, from the mockups: the compact figure (and in a short window), the tall portrait.
const COMPACT_ICON_PX := 28
const TIGHT_ICON_PX := 22
const TALL_PORTRAIT := Vector2(42, 46)
const ROW_VARIATION := &"PanelSlot"
const COMPACT_VARIATION := &"PanelTileUnit"
const TIGHT_VARIATION := &"PanelTileUnitTight"
## The compact form's text and number variations (the tile window's look, mockup v4); the tall form keeps the kit's.
const COMPACT_TEXT := {&"CompanyName": &"TileName", &"CompanyMeta": &"TileHint", &"CompanyCount": &"TileValueMuted",
	&"CompanyEra": &"TileEra", &"Hint": &"TileHint", &"HintBad": &"TileHintBad"}
## The compact form's mark over a figure whose silhouette is close to another's at the card's size (L4): pikemen carry a long
## pike across the tile, crossbowmen a crossbow.
const FIGURE_MARKS := {&"fig_infantry": TileGlyph.PIKE, &"fig_missile": TileGlyph.CROSSBOW}
## The tall form's count when none can be raised (the compact form shows nothing then: its small line says why).
const NO_COUNT := "-"

var kind: int = -1
var layout: int = COMPACT
var _figure: TextureRect = null
var _tile_box: PanelContainer = null
var _mark: Control = null
var _text: BoxContainer = null
var _stepper: Stepper = null
var _count: Label = null
var _name: String = ""
var _figure_name: StringName = &""


## A row of `form` for one raise row of TileArmy.of. Built once; a new row is a new node.
static func make(row: Dictionary, layout_value: int) -> CompanyRow:
	var out := CompanyRow.new()
	out.layout = layout_value
	out.setup(row)
	return out


## The stepper's plus (for the tests and the keyboard path).
func plus_button() -> Button:
	return _stepper.plus_button()


## The stepper's minus.
func minus_button() -> Button:
	return _stepper.minus_button()


## The companies of the kind queued, as the stepper shows them.
func queued_text() -> String:
	return _stepper.count_text()


## The "can raise N" text, or the dash.
func count_text() -> String:
	return _count.text if _count != null else ""


## The compact form on one line (a short window): the name and the small line side by side (the small line ends in an
## ellipsis where it has no room; the company card says it whole), a smaller figure and smaller buttons.
func set_tight(on: bool) -> void:
	if layout != COMPACT:
		return
	theme_type_variation = TIGHT_VARIATION if on else COMPACT_VARIATION
	_tile_box.theme_type_variation = &"PanelTileIconTight" if on else &"PanelTileIcon"
	var side := TIGHT_ICON_PX if on else COMPACT_ICON_PX
	_figure.custom_minimum_size = Vector2(side, side)
	if _mark != null:
		_mark.custom_minimum_size = Vector2(side, side)
	_text.vertical = not on
	_text.add_theme_constant_override(&"separation", Tokens.S2 if on else 0)
	_stepper.set_tight(on)


func _ready() -> void:
	if _figure != null and has_theme_icon(_figure_name, &"Kit"):
		_figure.texture = get_theme_icon(_figure_name, &"Kit")


## Builds the row's nodes from the row dictionary.
func setup(row: Dictionary) -> void:
	kind = int(row["kind"])
	_name = str(row["name"])
	_figure_name = StringName(str(row.get("figure", "")))
	var state := StringName(str(row.get("state", "")))
	var reason := str(row.get("reason", ""))
	theme_type_variation = COMPACT_VARIATION if layout == COMPACT else ROW_VARIATION
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := HBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", Tokens.S2 + (2 if layout == COMPACT else 0))
	add_child(body)
	if layout == COMPACT:
		_tile_box = PanelContainer.new()
		_tile_box.theme_type_variation = &"PanelTileIcon"
		_tile_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tile_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_tile_box.add_child(_figure_node())
		if FIGURE_MARKS.has(_figure_name):
			_mark = TileGlyph.make(FIGURE_MARKS[_figure_name], float(COMPACT_ICON_PX))
			_mark.name = &"FigureMark"
			_tile_box.add_child(_mark)
		body.add_child(_tile_box)
	else:
		body.add_child(_figure_node())
	_text = BoxContainer.new()
	_text.vertical = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_text.add_theme_constant_override(&"separation", 0)
	_text.add_child(_name_line(row))
	_fill_text(_text, row, state, reason)
	body.add_child(_text)
	if layout == TALL:
		body.add_child(_cost_column(row))
	body.add_child(_count_column(row, state))
	_stepper = Stepper.make(row, layout == COMPACT)
	_stepper.plus_pressed.connect(func() -> void: plus_pressed.emit(kind))
	_stepper.minus_pressed.connect(func() -> void: minus_pressed.emit(kind))
	body.add_child(_stepper)
	mouse_entered.connect(_on_entered)
	mouse_exited.connect(_on_exited)
	for button: Button in [_stepper.minus_button(), _stepper.plus_button()]:
		button.mouse_entered.connect(_on_entered)
		button.mouse_exited.connect(_on_exited)
		button.focus_entered.connect(_on_entered)
		button.focus_exited.connect(_on_exited)


func _figure_node() -> TextureRect:
	_figure = TextureRect.new()
	var side := TALL_PORTRAIT if layout == TALL else Vector2(COMPACT_ICON_PX, COMPACT_ICON_PX)
	_figure.custom_minimum_size = side
	_figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return _figure


## The name, then the age badge (I, II, III) in its own variation.
func _name_line(row: Dictionary) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", 6)
	var title := PanelKit.label(_name, _v(&"CompanyName"))
	line.add_child(title)
	var era := str(row.get("era_text", ""))
	if era != "":
		line.add_child(PanelKit.label(era, _v(&"CompanyEra")))
	return line


## The small line under the name: the compact form shows the refusal's reason instead when the row is not ready and the
## reason is not shared; the tall form shows men and upkeep, and keeps a line under it for such a reason (blank without
## one). A row is as high in every state, so no button moves as the queue changes.
func _fill_text(text: BoxContainer, row: Dictionary, state: StringName, reason: String) -> void:
	var own_reason := state != TileArmy.STATE_READY and reason != "" and not bool(row.get("reason_shared", false))
	if layout == COMPACT and own_reason:
		_add_line(text, _reason_label(state, reason, layout))
		return
	var meta := PanelKit.label(_meta_text(row), _v(&"CompanyMeta"))
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_line(text, meta)
	if layout == TALL:
		_add_line(text, _reason_label(state, reason if own_reason else " ", layout))


## One line of the text column: it never wraps, and ends in an ellipsis where it has no room (the company card and the
## plus's tooltip say a long reason whole).
func _add_line(text: BoxContainer, line: Label) -> void:
	line.clip_text = true
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(line)


## "500 men · 30 ducats + 1 iron" in the compact form (issue 436 round 3, H3: one line at 15 px; the upkeep is in the hover card);
## "500 men · upkeep 6" in the tall one (its costs are lines of their own). An attack figure is added when the row carries one.
func _meta_text(row: Dictionary) -> String:
	var men := Words.men(int(row.get("men", 0)))
	var upkeep := "upkeep %d" % int(row.get("upkeep", 0))
	var parts: Array[String] = [men]
	if layout == COMPACT:
		parts.append(str(row.get("cost_text", "")))
	if row.has("attack"):
		parts.append("attack %d" % int(row["attack"]))
	if layout == TALL:
		parts.append(upkeep)
	return " · ".join(parts)


## A locked row's reason is a quiet line (the era is not open yet); a refused or short row's reason is in the bad tone. The compact
## form uses the tile window's 15 px secondary text.
static func _reason_label(state: StringName, reason: String, form: int) -> Label:
	var variation := &"Hint" if state == TileArmy.STATE_LOCKED else &"HintBad"
	if form == COMPACT:
		variation = COMPACT_TEXT[variation]
	return PanelKit.label(reason, variation)


## The tall form's costs, one part a line: "30 ducats", "1 iron".
func _cost_column(row: Dictionary) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	for part: Dictionary in row.get("parts", []):
		column.add_child(PanelKit.label("%d %s" % [int(part["amount"]), str(part["name"])], &"CompanyMeta"))
	return column


## The tall form: "can raise N" (the tabular count), or the dash when none can be raised. The compact form: "×N", or nothing
## (the column hides) when none can be raised: its small line or the tab's head says why.
func _count_column(row: Dictionary, state: StringName) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var n := int(row.get("can_raise", 0))
	var ready := n > 0 and state == TileArmy.STATE_READY
	var text := "can raise %d" % n if ready else NO_COUNT
	if layout == COMPACT:
		text = "×%d" % n if ready else ""
		column.visible = false  # mockup v4's card has no count: the company card on hover says how many
	_count = PanelKit.label(text, _v(&"CompanyCount"))
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_count)
	return column


## A variation in this row's form: the compact form's tile-window variation, or the kit's own in the tall form.
func _v(kit: StringName) -> StringName:
	return COMPACT_TEXT.get(kit, kit) if layout == COMPACT else kit


func _on_entered() -> void:
	hovered.emit(kind)


## The pointer may move from the row onto a button (which takes the pointer too): the exit is checked a frame later.
func _on_exited() -> void:
	_leave.call_deferred()


func _leave() -> void:
	if not is_inside_tree():
		return
	if get_global_rect().has_point(get_global_mouse_position()) or _stepper.has_button_focus():
		return
	unhovered.emit()
