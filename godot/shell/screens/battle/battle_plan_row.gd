## The row of the four plan cards in the battle window's footer, left of the buttons (battle-upgrade-plan.md 6; step 4). The
## cards are in BattlePlanDef.ALL order, so key 1 is Hold the line and key 4 is Bombard. The row shows nothing (hidden) when
## there is no plan to show, and it only shows and reports clicks: BattleWindow decides what a pick does.
class_name BattlePlanRow
extends Control

signal picked(plan: String)

const CARD_W := 118.0
const GAP := 4.0

var cards: Array[BattlePlanCard] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card_h := BattleFooter.HEIGHT - 8.0
	size = Vector2(CARD_W * 4.0 + GAP * 3.0, BattleFooter.HEIGHT)
	for i: int in BattlePlanDef.ALL.size():
		var card := BattlePlanCard.new()
		card.size = Vector2(CARD_W, card_h)
		card.position = Vector2(i * (CARD_W + GAP), (BattleFooter.HEIGHT - card_h) * 0.5)
		card.picked.connect(func(plan: String) -> void: picked.emit(plan))
		add_child(card)
		cards.append(card)


## Shows `data` (four BattlePlans cards) with the cards pickable when `can_pick`; nothing (hidden) for an empty list.
func show_cards(data: Array[Dictionary], can_pick: bool) -> void:
	visible = data.size() == cards.size()
	if not visible:
		return
	for i: int in cards.size():
		cards[i].apply(data[i], can_pick)


## The card of `plan` (null for none).
func card_of(plan: String) -> BattlePlanCard:
	for card: BattlePlanCard in cards:
		if card.plan == plan:
			return card
	return null
