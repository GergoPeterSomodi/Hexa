## A place of the battle window that explains itself: the pointer over it, or a keyboard's focus on it, asks the nearest
## ancestor with `point_at` to show its card (a TileHoverCard card: title, subtitle, lines). It draws what `paint` draws and,
## under a keyboard's focus, a ring. Every tile, sign and number of the window is one of these or stands in one.
class_name BattleSpot
extends Control

## The method of the window that shows and takes away a spot's card.
const HOST := &"point_at"
const RING_PX := 2.0

## The card shown while the spot is pointed at ({} for none).
var card: Dictionary = {}
## True for the high-contrast colours (the window sets it with the card).
var high_contrast := false
var _over := false
var _keyed := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_HELP
	mouse_entered.connect(_set_over.bind(true))
	mouse_exited.connect(_set_over.bind(false))
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	visibility_changed.connect(_on_visibility_changed)


## Sets the card and what a screen reader says of the spot.
func set_card(new_card: Dictionary) -> void:
	card = new_card
	var words := PackedStringArray()
	if not new_card.is_empty():
		words.append(str(new_card.get("title", "")))
		if str(new_card.get("subtitle", "")) != "":
			words.append(str(new_card["subtitle"]))
		for line: Variant in new_card.get("lines", []) as Array:
			words.append(str((line as Array)[0]))
	accessibility_name = ". ".join(words)
	if _over or _keyed:
		_tell(true)
	queue_redraw()


## A colour of the window (BattleTokens), in the set in use.
func ink(token: StringName) -> Color:
	return BattleTokens.colour(token, high_contrast)


## Virtual: the spot's own drawing.
func paint() -> void:
	pass


func _draw() -> void:
	paint()
	if has_focus(true):
		draw_rect(Rect2(Vector2.ONE * -RING_PX, size + Vector2.ONE * RING_PX * 2.0),
			ink(&"INFO") if high_contrast else ink(&"BRASS_HI"), false, RING_PX)


func _set_over(on: bool) -> void:
	_over = on
	_tell(on or _keyed)


func _on_focus_entered() -> void:
	_keyed = has_focus(true)
	if _keyed:
		_tell(true)
	queue_redraw()


func _on_focus_exited() -> void:
	_keyed = false
	_tell(_over)
	queue_redraw()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree() and (_over or _keyed):
		_over = false
		_keyed = false
		_tell(false)


func _tell(on: bool) -> void:
	var host := get_parent()
	while host != null and not host.has_method(HOST):
		host = host.get_parent()
	if host != null:
		host.call(HOST, self, on and not card.is_empty())
