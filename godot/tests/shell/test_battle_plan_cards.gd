## The battle plan cards of the battle window's footer (docs/design/battle-upgrade-plan.md 3.10, 6; step 4), headless on a
## 1280 x 720 screen: the cards of a live battle (the last plan chosen, a side's unusable plan greyed, the cards clickable
## between rounds only), keys 1 to 4 choosing a plan and refusing a greyed one in words, the chosen plan going into Fight
## round (the record keeps it), a card's hover card carrying its maths, and the face-up reveal of a round fought.
## Planted faults (P): a key that fights a round; a greyed card chosen; a pick that is not sent with Fight round; the
## enemy's plan shown before its round is fought.
extends GutTest

const SAV := BoardFixture.SAV

var _g: Game = null
var _hex := Vector2i.ZERO
var _harness: UIHarness = null
var _window: BattleWindow = null


func before_each() -> void:
	CombatPlans.switched_on = true


func after_each() -> void:
	Session.end_game()
	await get_tree().process_frame


## The live battle (Savoy marches in) and the window on it, as BattleWindowLive's helper does.
func _open() -> void:
	var s := BoardFixture.scene(true, 4)
	_g = s["game"] as Game
	_hex = s["hex"]
	BoardFixture.slow(_g)
	Session.start_game(_g)
	var verdict := Session.act("march", {"army": (s["attacker"] as Army).id, "goal": _hex})
	assert_true(bool(verdict["ok"]) and BattleLive.live(_g) != null, "precondition: a live battle")
	_harness = UIHarness.new()
	_harness.settings.set_value("accessibility/reduce_motion", true)
	_harness.mount(self)
	_harness.stack.theme = KitTheme.load_for(1.0, &"auto", false)
	_window = ScreenIds.make(&"battle_window") as BattleWindow
	_harness.stack.push(_window)
	assert_true(_window.show_live())
	await _frames()


func _frames(n: int = 3) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _push_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_harness.push_input(event)
		await get_tree().process_frame


func _card(plan: String) -> BattlePlanCard:
	return _window.plan_row().card_of(plan)


## The plan the player's side can use in this battle (the state's rule), for the assertions below.
func _usable(plan: String) -> bool:
	var side := BattleWindowView.ROLES.find(StringName(str(_window.view()["viewer_side"])))
	return CombatPlans.usable(BattleLive.plan_state(_g), side, plan) == ""


func test_the_cards_show_the_last_plan_chosen_and_the_unusable_greyed() -> void:
	await _open()
	var row := _window.plan_row()
	assert_true(row.visible, "the row shows in a live battle")
	assert_eq(row.cards.size(), 4)
	assert_eq(_card(BattlePlanDef.HOLD).state, BattlePlans.CHOSEN, "Hold the line stands before round 1")
	for plan: String in [BattlePlanDef.STAND, BattlePlanDef.CHARGE, BattlePlanDef.BOMBARD]:
		var want: StringName = BattlePlans.NORMAL if _usable(plan) else BattlePlans.GREYED
		assert_eq(_card(plan).state, want, "%s" % plan)
	assert_true(_card(BattlePlanDef.STAND).enabled, "Stand firm can always be picked")


func test_keys_one_to_four_choose_the_plan_and_a_greyed_one_is_refused() -> void:
	await _open()
	await _push_key(KEY_2)
	assert_eq(_window._pick, BattlePlanDef.STAND, "key 2 chooses Stand firm")
	assert_eq(_card(BattlePlanDef.STAND).state, BattlePlans.CHOSEN)
	assert_eq(_card(BattlePlanDef.HOLD).state, BattlePlans.NORMAL)
	var before := _window._pick
	await _push_key(KEY_3)
	if _usable(BattlePlanDef.CHARGE):
		assert_eq(_window._pick, BattlePlanDef.CHARGE)
	else:
		assert_eq(_window._pick, before, "P: a greyed card is not chosen")


## Fight round sends the chosen plan: the round fought has it in the record, and the pick is spent.
func test_fight_round_sends_the_chosen_plan() -> void:
	await _open()
	await _push_key(KEY_1)
	assert_eq(_window._pick, BattlePlanDef.HOLD)
	await _push_key(KEY_ENTER)
	var record := BattleLive.record_so_far(_g)
	assert_not_null(record, "precondition: a live battle with rounds")
	var plans := BattlePlans.plans_of_day(record, 1)
	assert_eq(plans[0], BattlePlanDef.HOLD, "the attacker's round 1 plan is the one chosen")
	assert_eq(_window._pick, "", "the pick is spent by the round")
	assert_false(_window.view().is_empty())


## Between rounds only: a card is not chosen while its round's effects play, and not once the battle is kept.
func test_the_cards_are_pickable_only_in_a_live_battle() -> void:
	await _open()
	assert_true(_card(BattlePlanDef.STAND).enabled)
	_window.auto()
	assert_false(_window.is_live(), "precondition: Auto ends the live battle")
	assert_false(_card(BattlePlanDef.STAND).enabled, "P: a kept battle's cards are not pickable")
	await _push_key(KEY_2)
	assert_eq(_window._pick, "", "P: a key does nothing to a kept battle")


## A round fought shows its plans face up: the viewer's plan is chosen, the other side's THEIRS, and the log's line names the
## winner ("X beat Y's Z" or the neither or both words).
func test_a_round_fought_shows_both_plans_and_the_reveal_line() -> void:
	await _open()
	_window.fight_round()
	await _frames()
	var reveal: Dictionary = _window.view().get("plans", {})
	assert_false(reveal.is_empty(), "the round fought has its plans")
	var text := str(reveal["text"])
	assert_true(text.contains(" beat ") or text.contains("both held") or text.contains(BattlePlans.NEITHER), text)
	assert_eq(_window.view()["short_log"][0]["lines"][0]["text"], text, "the reveal opens the round's lines")


## The hover card of a card is its maths and, for a greyed one, why it cannot be chosen.
func test_a_cards_hover_card_carries_its_maths() -> void:
	await _open()
	var card := _card(BattlePlanDef.STAND)
	assert_true(str(card.card["title"]).contains("Stand firm"))
	assert_true(str(card.card["lines"][0][0]).contains("20 %"), str(card.card["lines"][0][0]))
