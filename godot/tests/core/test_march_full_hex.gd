## Issue 514: a standing march whose goal hex stays full of the country's companies did not move and did not stop: the stack
## limit sent the army back every season and the order stood. The phase's room now gives the march up (a blocked halt that says
## why), and a march that has room still walks. North Italy, the 1480 game (ArmyFixture).
extends GutTest

const SAV := &"SAV"
const VERCELLI := Vector2i(6, 9)
const AOSTA := Vector2i(3, 8)
const AUTUMN_1480 := 3

var _g: Game


func before_each() -> void:
	_g = ArmyFixture.game()
	Movement.clear_test_hostility()
	_g.turn = AUTUMN_1480


func after_each() -> void:
	Movement.clear_test_hostility()


## A marching army on VERCELLI to its first step on the way to AOSTA, with a friendly army of `held` companies standing there.
func _scene(held: int) -> Array:
	var a := ArmyFixture.army(_g, SAV, VERCELLI, 0, 2, 0)
	var hex := _g.map.hex_of((Movement.plan(_g, a, AOSTA).hexes as PackedInt32Array)[0])
	ArmyFixture.army(_g, SAV, hex, 0, held, 0)
	assert_true(MovesFixture.standing(_g, a, hex), "the march to the neighbour is ordered")
	return [a, hex]


func test_a_march_onto_a_full_hex_is_given_up_not_repeated() -> void:
	_g.defs.stack_limit = 4
	var s := _scene(3)
	var a: Army = s[0]
	MovementPhase.season(_g)
	assert_eq(a.hex, VERCELLI, "no room: it stands where it was")
	assert_eq(a.order, Army.ORDER_NONE, "the order is given up, not left to repeat")
	assert_eq(a.halt_why, Movement.WHY_BLOCKED)
	assert_true(a.halt_text.begins_with("no room"), a.halt_text)
	assert_eq(a.goal, s[1], "the goal is kept for a Continue")


func test_a_march_onto_a_hex_with_room_still_walks() -> void:
	_g.defs.stack_limit = 5
	var s := _scene(3)
	var a: Army = s[0]
	MovementPhase.season(_g)
	assert_eq(a.hex, s[1], "two and three companies fit a limit of five")
