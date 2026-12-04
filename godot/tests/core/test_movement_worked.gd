## The worked walks of docs/architecture/m6-build-spec.md 4.13 (b) to (d) on "Italy, 1480", seed 1480, as Savoy, with the
## movement phase (task L6). (a), the raising, and (d)'s starvation belong to later tasks. The Vercelli to Aosta route is the
## 15-point one by Turin (4.13 (c) as first written): the 14-point east chain through (7, 9) and (7, 8) is Milan's land, closed
## to Savoy in peace (D13).
## Moves in the month (moves-build-spec.md 8.2, MV4; R5, R18): a march's first leg is walked by the act, so a worked walk's army
## stands on the plan's first stop after the act; the seasons after are the phase's, with the points refilled as ready_units does.
extends GutTest

const SAV := &"SAV"
const TURIN := Vector2i(5, 9)
const VERCELLI := Vector2i(6, 9)
const SUSA := Vector2i(4, 9)
const MONT_CENIS := Vector2i(3, 9)
const SADDLE := Vector2i(3, 7)
const AOSTA := Vector2i(3, 8)
const SPRING_1480 := 1
const SUMMER_1480 := 2
const AUTUMN_1480 := 3
const WINTER_1480 := 4
const SPRING_1481 := 5

var _g: Game


func before_each() -> void:
	_g = ArmyFixture.game()
	Movement.clear_test_hostility()


func after_each() -> void:
	Movement.clear_test_hostility()


func _moved(army_id: int) -> Array:
	var out: Array = []
	for e: Dictionary in _g.events:
		if str(e.get("kind", "")) == "unit_moved" and int(e.get("army", -1)) == army_id:
			out.append(e)
	return out


func test_the_savoy_hexes_of_the_worked_walks_are_its_own() -> void:
	for hex: Vector2i in [TURIN, VERCELLI, SUSA, MONT_CENIS, SADDLE, AOSTA]:
		assert_eq(Territory.owner_tag(_g, hex), SAV, "%s is Savoy's" % str(hex))


## RQ9 (recruitment-queue.md 5.3): the army raised in this very spring walks at once (the spec's season of mustering is gone).
func test_b_across_the_po_on_the_wooden_bridge() -> void:
	var a := ArmyFixture.army(_g, SAV, TURIN, 0, 2, SPRING_1480)
	assert_true(bool(Movement.march(_g, {"army": a.id, "goal": VERCELLI, "tag": SAV}).ok))
	assert_eq(a.hex, VERCELLI, "in spring it walks the bridge, at once")
	var e: Dictionary = _moved(a.id)[0]
	assert_eq(e.path, _path([TURIN, VERCELLI]))
	assert_eq(Array(e.ticks), [1])
	assert_true(bool(e.arrived))
	assert_eq(a.order, Army.ORDER_HOLD, "it holds at Vercelli")


func test_c_across_the_mont_cenis_waits_for_spring() -> void:
	# Without roads the cheapest way to Aosta is by Susa and the Mont Cenis road, so the closed pass is Mont Cenis (see test_army_savoy).
	_g.turn = AUTUMN_1480
	var a := ArmyFixture.army(_g, SAV, VERCELLI, 0, 2, SPRING_1480)
	assert_true(bool(Movement.march(_g, {"army": a.id, "goal": AOSTA, "tag": SAV}).ok))
	# moves in the month (R5): the act walked the route's head; the route is the walk's steps then the stored rest.
	var route: Array[Vector2i] = []
	var walked: Array = _moved(a.id)[0].path
	for h: Variant in walked.slice(1):
		route.append(h as Vector2i)
	for i: int in a.route:
		route.append(_g.map.hex_of(i))
	var expected := _path([TURIN, SUSA, MONT_CENIS, AOSTA])
	assert_eq(route, expected, "the 22-point route by Turin and the Mont Cenis road (no road)")
	# moves in the month (R5): the act walks autumn's leg at once.
	assert_eq(a.hex, SUSA, "autumn walks Turin and Susa; the 9-point step to Mont Cenis waits")
	MovementPhase.season(_g)
	assert_eq(a.hex, SUSA, "moves in the month (R22): the phase of the same season has no step its four points pay")
	_g.turn = WINTER_1480
	Allowance.refill(_g)  # moves in the month: ready_units refills the points
	MovementPhase.season(_g)
	assert_eq(a.hex, MONT_CENIS, "winter: the walk reaches Mont Cenis and stands there; the edge to Aosta is closed by snow")
	_g.turn = SPRING_1481
	Allowance.refill(_g)  # moves in the month: ready_units refills the points
	MovementPhase.season(_g)
	assert_eq(a.hex, AOSTA, "spring 1481 crosses the pass edge")
	assert_eq(a.order, Army.ORDER_HOLD)
	var walk := _moved(a.id)
	assert_eq(walk.size(), 3, "one walk each in autumn, winter and spring")


func test_e_a_winter_march_from_mont_cenis_waits_for_spring() -> void:
	_g.turn = WINTER_1480
	var a := ArmyFixture.army(_g, SAV, MONT_CENIS, 0, 2, SPRING_1480)
	assert_true(bool(Movement.march(_g, {"army": a.id, "goal": AOSTA, "tag": SAV}).ok))
	assert_eq(a.hex, MONT_CENIS, "the closed edge to Aosta is not crossed in winter")
	assert_eq(a.waiting, Movement.WHY_WINTER, "it waits for spring at the closed pass")
	_g.turn = SPRING_1481
	Allowance.refill(_g)  # moves in the month: ready_units refills the points
	MovementPhase.season(_g)
	assert_eq(a.hex, AOSTA, "spring 1481 moves on over the pass")
	assert_eq(a.order, Army.ORDER_HOLD)


func test_d_the_mont_cenis_saddle_is_reached_in_one_season() -> void:
	var a := ArmyFixture.army(_g, SAV, TURIN, 0, 2, SPRING_1480)
	assert_true(bool(Movement.march(_g, {"army": a.id, "goal": MONT_CENIS, "tag": SAV}).ok))
	assert_eq(a.hex, MONT_CENIS, "eleven points: Susa 2, the saddle 9")
	var e: Dictionary = _moved(a.id)[0]
	assert_eq(e.path, _path([TURIN, SUSA, MONT_CENIS]))
	assert_eq(Array(e.ticks), [1, 2])
	assert_true(bool(e.arrived))


func _path(hexes: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for h: Variant in hexes:
		out.append(h as Vector2i)
	return out
