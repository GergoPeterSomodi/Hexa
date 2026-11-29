## The minus / count / plus of one kind of company (recruitment-queue.md section 8, decision 1; task RQ11): the companies of
## the kind queued at the settlement. It changes nothing: a press emits minus_pressed or plus_pressed, and the owner acts
## through Session.act. Whether a button is enabled and what its tooltip says come from the view (QueueView.minus and plus);
## a plus whose kind is locked by the settlement's size shows a lock. Both buttons take the keyboard focus; each carries a
## focus key (TileFocus), so the focus stays on it while the owner draws itself anew.
class_name Stepper
extends HBoxContainer

signal minus_pressed
signal plus_pressed

const MINUS_TEXT := "−"
const PLUS_TEXT := "+"
## A button's side in logical pixels, and in a short window.
const SIDE := 28.0
const TIGHT_SIDE := 22.0
const COUNT_W := 22.0
const LOCK_ICON := &"lock"
## The variations in the tile window's look and in the kit's (the Raise companies window).
const TILE_BUTTON := &"ButtonTileStep"
const KIT_BUTTON := &"ButtonIcon"

var _minus: Button = null
var _plus: Button = null
var _count: Label = null
var _count_box: PanelContainer = null
var _locked := false


## `row` is a raise row of TileArmy.of (kind, name, state, queued, plus, minus); `tile` picks the tile window's look.
static func make(row: Dictionary, tile: bool) -> Stepper:
	var out := Stepper.new()
	out._build(row, tile)
	return out


func minus_button() -> Button:
	return _minus


func plus_button() -> Button:
	return _plus


## The count shown.
func count_text() -> String:
	return _count.text


## The smaller buttons of a short window.
func set_tight(on: bool) -> void:
	var side := TIGHT_SIDE if on else SIDE
	for button: Button in [_minus, _plus]:
		button.custom_minimum_size = Vector2(side, side)


func has_button_focus() -> bool:
	return _minus.has_focus() or _plus.has_focus()


func _ready() -> void:
	if _locked and has_theme_icon(LOCK_ICON, &"Kit"):
		_plus.text = ""
		_plus.icon = get_theme_icon(LOCK_ICON, &"Kit")  # M4 and section 8: a lock, not only a lower contrast


func _build(row: Dictionary, tile: bool) -> void:
	var kind := int(row["kind"])
	var name := str(row.get("name", ""))
	var queued := int(row.get("queued", 0))
	var plus: Dictionary = row.get("plus", {})
	var minus: Dictionary = row.get("minus", {})
	_locked = StringName(str(row.get("state", ""))) == TileArmy.STATE_LOCKED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override(&"separation", 1)
	var variation := TILE_BUTTON if tile else KIT_BUTTON
	_minus = _button(MINUS_TEXT, variation, minus, "Withdraw one company of %s" % name, "minus:%d" % kind)
	_minus.pressed.connect(func() -> void: minus_pressed.emit())
	add_child(_minus)
	_count_box = PanelContainer.new()
	_count_box.theme_type_variation = &"PanelTileStepCount" if tile else &"PanelSlot"
	_count_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_count_box.tooltip_text = "Companies of %s queued here: %d" % [name.to_lower(), queued] if queued > 0 \
		else QueueView.NONE_QUEUED
	_count = PanelKit.label(str(queued), &"TileValue" if tile else &"CompanyCount")
	_count.custom_minimum_size.x = COUNT_W
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_box.add_child(_count)
	add_child(_count_box)
	_plus = _button(PLUS_TEXT, variation, plus, "Queue one company of %s" % name, "plus:%d" % kind)
	_plus.pressed.connect(func() -> void: plus_pressed.emit())
	add_child(_plus)
	set_tight(false)


static func _button(text: String, variation: StringName, data: Dictionary, spoken: String, key: String) -> Button:
	var button := Button.new()
	button.theme_type_variation = variation
	button.text = text
	button.expand_icon = true
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.disabled = not bool(data.get("enabled", false))
	button.tooltip_text = str(data.get("tooltip", ""))
	button.accessibility_name = spoken
	TileFocus.mark(button, key)
	return button
