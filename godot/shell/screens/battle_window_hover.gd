## The hover cards of the battle window (battle board build plan 0, BB24): the last control that asked for its card (a spot of
## the board or the title, or a button) shows it, beside the spot toward the middle of the screen; over a button of the
## footer, above it, or below it when that is too high (the close button, which the card must not cover). The window says
## which card a control has (`card_of`); this only keeps the asking and the placing.
class_name BattleWindowHover
extends RefCounted

var _window: Control = null
var _card: TileHoverCard = null
var _card_of: Callable = Callable()
## The controls that asked for their card, the last asked for last.
var _pointed: Array[Control] = []


func _init(window: Control, card: TileHoverCard, card_of: Callable) -> void:
	_window = window
	_card = card
	_card_of = card_of


## A spot or a button asks for its card (BattleSpot.HOST), or gives it up. The last one asked for is shown.
func point(spot: Control, on: bool) -> void:
	_pointed.erase(spot)
	if on:
		_pointed.append(spot)
	show_card()


## Forgets every control that asked, and hides the card.
func clear() -> void:
	_pointed.clear()
	_card.clear()


## Shows the card of the last control still asking (none for none), placed beside it.
func show_card() -> void:
	var last := _last_pointed()
	var card: Dictionary = _card_of.call(last) if last != null else {}
	_card.show_card(card)
	if not card.is_empty():
		place()


## Places the card beside the last control asking for it.
func place() -> void:
	var count := _pointed.size()
	var spot := _last_pointed()
	if spot == null or count != _pointed.size():
		show_card()
		return
	var to_screen := _window.get_global_transform().affine_inverse() * spot.get_global_transform()
	var area := to_screen * Rect2(Vector2.ZERO, spot.size)
	var card := Vector2(TileHoverCard.WIDTH, _card.get_combined_minimum_size().y)
	_card.size = card
	var at := Vector2(area.end.x + 10.0, area.position.y)
	if spot is BaseButton:
		at = Vector2(area.get_center().x - card.x * 0.5, area.position.y - card.y - 10.0)
		if at.y < 6.0:
			at.y = area.end.y + 10.0
	elif area.get_center().x > _window.size.x * 0.5:
		at.x = area.position.x - card.x - 10.0
	_card.position = at.clamp(Vector2.ONE * 6.0, (_window.size - card - Vector2.ONE * 6.0).max(Vector2.ONE * 6.0)).round()


## The last pointed control still on screen (null for none); those that went are forgotten.
func _last_pointed() -> Control:
	while not _pointed.is_empty():
		var saved: Variant = _pointed.back()
		if is_instance_valid(saved) and (saved as Control).is_visible_in_tree():
			return saved as Control
		_pointed.pop_back()
	return null
