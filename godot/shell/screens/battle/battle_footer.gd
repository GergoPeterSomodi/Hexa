## The battle window's footer (battle board build plan 0, BB24, BB9 and BB9b): Fight round, Withdraw and Auto while a
## round can still be played (Withdraw only in a battle fought live), Watch again and Close after the end, and the
## result card's toggle at the left. It only shows what it is told (`sync`) and says which button was pressed: the window
## decides what a press does. A press that is the second of a double click is marked (`doubled`), so that the window can
## keep it from doing anything the player did not ask twice for.
class_name BattleFooter
extends Control

## A button was pressed: &"fight", &"withdraw", &"auto", &"again", &"close" or &"field".
signal chosen(id: StringName)
## The pointer came over a button, or left it.
signal pointed(button: KitButton, on: bool)

const HEIGHT := 54.0
const BUTTON_PX := 17
const BUTTON_TALL := 38.0
const MAIN_W := 210.0
const SIDE_W := 150.0
## Where the footer's buttons start: the plan cards (BattlePlanRow) sit between the field toggle and them.
const ROW_LEFT := 654.0
## The meta of a button that names its hover card.
const BUTTON_ID := &"battle_button"

var fight: KitButton = null
var withdraw: KitButton = null
var auto: KitButton = null
var again: KitButton = null
var done: KitButton = null
var field: KitButton = null

## True when the mouse press the last button took was the second of a double click.
var _doubled := false
var _row: HBoxContainer = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The card's toggle comes first, so Tab reaches it before the pair.
	field = _button("Show the field", KitButton.Kind.SECONDARY, &"field")
	add_child(field)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override(&"separation", Tokens.S4)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	# In the row's order: during the battle Fight, Withdraw and Auto, after it Watch again and Close.
	fight = _button("Fight round 1", KitButton.Kind.PRIMARY, &"fight")
	fight.custom_minimum_size.x = MAIN_W
	again = _button("Watch again", KitButton.Kind.PRIMARY, &"again")
	again.custom_minimum_size.x = MAIN_W
	withdraw = _button("Withdraw", KitButton.Kind.SECONDARY, &"withdraw")
	withdraw.visible = false
	auto = _button("Auto", KitButton.Kind.SECONDARY, &"auto")
	done = _button("Close", KitButton.Kind.SECONDARY, &"close")
	for button: KitButton in [fight, again, withdraw, auto, done]:
		_row.add_child(button)
	# Hidden until sync says otherwise: the row's minimum width (which the cards' row leaves room for) counts only the
	# buttons on show when it is first placed.
	again.visible = false
	done.visible = false


## Places the footer in a frame `wide` wide, its row in the middle.
func place(wide: float) -> void:
	size = Vector2(wide, HEIGHT)
	_row.position = Vector2(ROW_LEFT, 0.0)
	_row.size = Vector2(wide - ROW_LEFT, HEIGHT)
	# The card's toggle stands apart at the footer's left: the middle row keeps Fight's and Auto's places.
	field.size = field.custom_minimum_size
	field.position = Vector2(Tokens.S4, floorf((HEIGHT - field.size.y) * 0.5))


## Shows the footer's state: {kept (rounds can be shown), over (the end is shown and nothing plays), end (the end is
## shown, its effects perhaps still playing), live (a battle fought now: Withdraw shows), next (the round Fight names),
## card_up (the result card is up), withdraw ({ok, reason} of a withdrawal)}.
func sync(state: Dictionary) -> void:
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var held := focused != null and is_ancestor_of(focused)
	var seen := held and focused.has_focus(true)
	var kept := bool(state["kept"])
	var over := bool(state["over"])
	for button: Control in [fight, auto]:
		button.visible = kept and not over
	withdraw.visible = kept and not over and bool(state.get("live", false))
	if withdraw.visible:
		withdraw.set_verdict(state.get("withdraw", {"ok": true}) as Dictionary)
	done.visible = over or not kept
	again.visible = over
	field.visible = over
	if kept:
		fight.text = "Fight round %d" % int(state["next"])
		field.text = "Show the field" if bool(state["card_up"]) else "Show the result"
		# The toggle's card follows its words.
		field.set_meta(BUTTON_ID, &"field" if bool(state["card_up"]) else &"result")
	if held and not (focused as Control).is_visible_in_tree():
		# The button went: the keyboard goes to one that does no harm when pressed again.
		var target := field if over else fight if kept else done
		target.grab_focus(not seen)


## True once for a press that was the second of a double click.
func take_double() -> bool:
	var was := _doubled
	_doubled = false
	return was


func _button(text: String, button_kind: KitButton.Kind, id: StringName) -> KitButton:
	var button := KitButton.new()
	button.kind = button_kind
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override(&"font_size", BUTTON_PX)
	button.custom_minimum_size = Vector2(SIDE_W, BUTTON_TALL)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.set_meta(BUTTON_ID, id)
	button.pressed.connect(func() -> void: chosen.emit(id))
	button.gui_input.connect(_on_button_input)
	button.mouse_entered.connect(func() -> void: pointed.emit(button, true))
	button.mouse_exited.connect(func() -> void: pointed.emit(button, false))
	return button


func _on_button_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		_doubled = click.double_click
	elif event is InputEventKey:
		_doubled = false
