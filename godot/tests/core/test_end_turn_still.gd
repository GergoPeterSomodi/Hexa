## Issue 524 (owner playtest): after End turn the new season opens with every army standing still. The End-turn leg (R22a) is off:
## an army that spent its points at once does not walk into the new season; a standing march walks in the movement phase of an
## End turn with the points it has left, once, and the next End turn walks the next leg. North Italy's 1480 game (Genoa the
## player, a Savoyard army at Vercelli).
extends GutTest

const SAV := &"SAV"
const VERCELLI := Vector2i(6, 9)
const SUMMER_1480 := 2
const NO_HEX := Vector2i(-1, -1)

var _g: Game


func before_each() -> void:
	_g = ArmyFixture.game()
	_g.turn = SUMMER_1480
	Movement.clear_test_hostility()


func after_each() -> void:
	Movement.clear_test_hostility()


func _goal_far(a: Army) -> Vector2i:
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		var d := ImproveRules.hex_distance(a.hex, hex)
		if d < 6 or d > 20 or not _g.map.is_land(hex):
			continue
		if not bool(Movement.march_check(_g, {"army": a.id, "goal": hex, "tag": a.tag}).ok):
			continue
		var plan := Movement.plan(_g, a, hex)
		if int(Movement.walk_plan(_g, a, plan.hexes as PackedInt32Array, _g.turn).seasons) >= 3:
			return hex
	return NO_HEX


func _walks_of(army_id: int) -> int:
	var n := 0
	for e: Dictionary in _g.events:
		if str(e.get("kind", "")) == "unit_moved" and int(e.get("army", -1)) == army_id:
			n += 1
	return n


func test_the_leg_is_off_by_default() -> void:
	assert_false(MovementPhase.end_turn_leg, "the new season opens with the armies standing still")


func test_an_army_that_walked_at_the_click_stands_still_through_end_turn() -> void:
	var a := ArmyFixture.army(_g, SAV, VERCELLI, 0, 2)
	var goal := _goal_far(a)
	assert_ne(goal, NO_HEX)
	assert_true(bool(_g.act("march", {"army": a.id, "goal": goal, "tag": SAV}).ok))
	var after_click := a.hex
	assert_ne(after_click, VERCELLI, "the first leg walks at the click")
	assert_true(bool(Season.run(_g).ok))
	assert_eq(a.hex, after_click, "#524: the new season opens with the army where it stood")
	assert_eq(a.points, Allowance.full(_g, a), "and with its whole season's points")
	assert_eq(a.order, Army.ORDER_MARCH, "the route still stands, to be shown as the path")
	assert_eq(_walks_of(a.id), 1, "only the click's walk was recorded")


func test_a_standing_march_walks_once_per_end_turn() -> void:
	var a := ArmyFixture.army(_g, SAV, VERCELLI, 0, 2)
	var goal := _goal_far(a)
	assert_ne(goal, NO_HEX)
	assert_true(MovesFixture.standing(_g, a, goal), "a standing march with all its points")
	assert_true(bool(Season.run(_g).ok))
	var first := a.hex
	assert_ne(first, VERCELLI, "End turn walks the stored march")
	assert_eq(_walks_of(a.id), 1, "one walk")
	assert_true(bool(Season.run(_g).ok))
	assert_ne(a.hex, first, "the next End turn walks the next leg")
	assert_eq(_walks_of(a.id), 2, "once per End turn, not doubled and not lost")
