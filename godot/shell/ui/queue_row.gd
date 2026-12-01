## One line of the Army tab's queue list (recruitment-queue.md section 8; task RQ11): the place in the queue, the figure, the
## kind's name, its state ("in training: ready Summer 1481", "waiting: under siege", ...; a waiting one in the bad tone) and
## a minus that withdraws this company. It changes nothing: the press emits withdraw_pressed(id) and the owner acts through
## Session.act. The row's tooltip and the minus's say what withdrawing returns, or why it is refused (QueueView.rows).
class_name QueueRow
extends PanelContainer

signal withdraw_pressed(id: int)

const VARIATION := &"PanelTileQueueRow"
const TIGHT_VARIATION := &"PanelTileQueueTight"
## The figure's side and the minus's in logical pixels, and in a short window.
const ICON_PX := 24.0
const TIGHT_ICON_PX := 20.0
const BUTTON_SIDE := 24.0
const TIGHT_BUTTON_SIDE := 22.0

var id: int = -1
var kind: int = -1
var _figure: TextureRect = null
var _figure_name: StringName = &""
var _state: Label = null
var _minus: Button = null


## A row for one row of QueueView.rows. `pressed_keys` are the focus keys to try once the player's press of the minus took
## the row away, `gone_keys` those when it goes on its own (TileFocus).
static func make(row: Dictionary, pressed_keys: Array, gone_keys: Array) -> QueueRow:
	var out := QueueRow.new()
	out._build(row, pressed_keys, gone_keys)
	return out


## The focus key of the minus of the queued company `muster_id`.
static func focus_key(muster_id: int) -> String:
	return "queue:%d" % muster_id


func minus_button() -> Button:
	return _minus


func state_text() -> String:
	return _state.text


func is_bad() -> bool:
	return _state.theme_type_variation == &"TileHintBad"


## The thinner line of a short window.
func set_tight(on: bool) -> void:
	theme_type_variation = TIGHT_VARIATION if on else VARIATION
	var icon := TIGHT_ICON_PX if on else ICON_PX
	_figure.custom_minimum_size = Vector2(icon, icon)
	var side := TIGHT_BUTTON_SIDE if on else BUTTON_SIDE
	_minus.custom_minimum_size = Vector2(side, side)


func _ready() -> void:
	if has_theme_icon(_figure_name, &"Kit"):
		_figure.texture = get_theme_icon(_figure_name, &"Kit")


func _build(row: Dictionary, pressed_keys: Array, gone_keys: Array) -> void:
	id = int(row["id"])
	kind = int(row["kind"])
	_figure_name = StringName(str(row.get("figure", "")))
	var name_text := str(row["name"])
	var state := str(row["state"])
	var words := str(row.get("tooltip", ""))
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = "%d. %s, %s\n%s" % [int(row["no"]), name_text, state, words]
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", Tokens.S2)
	add_child(line)
	var number := PanelKit.label(str(int(row["no"])), &"TileHint")
	number.custom_minimum_size.x = 12.0
	line.add_child(number)
	_figure = TextureRect.new()
	_figure.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	_figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tile := PanelContainer.new()  # the mockup's small wooden tile under the figure (UR4)
	tile.theme_type_variation = &"PanelTileIconTight"
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(_figure)
	line.add_child(tile)
	line.add_child(PanelKit.label(name_text, &"TileName"))
	_state = PanelKit.label("· %s" % state, &"TileHintBad" if bool(row.get("bad", false)) else &"TileHint")
	_state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state.clip_text = true
	_state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(_state)
	_minus = Button.new()
	_minus.theme_type_variation = &"ButtonTileWithdraw"
	_minus.text = Stepper.MINUS_TEXT
	_minus.focus_mode = Control.FOCUS_ALL
	_minus.mouse_filter = Control.MOUSE_FILTER_STOP
	_minus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_minus.custom_minimum_size = Vector2(BUTTON_SIDE, BUTTON_SIDE)
	_minus.disabled = not bool(row.get("enabled", false))
	_minus.tooltip_text = words
	_minus.accessibility_name = "Withdraw company %d, %s" % [int(row["no"]), name_text]
	TileFocus.mark(_minus, focus_key(id), gone_keys)
	_minus.pressed.connect(func() -> void:
		TileFocus.mark(_minus, focus_key(id), pressed_keys)
		withdraw_pressed.emit(id))
	line.add_child(_minus)
