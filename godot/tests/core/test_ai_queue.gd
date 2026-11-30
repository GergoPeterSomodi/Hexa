## The computer and the queue (docs/design/recruitment-queue.md section 7, "Using the queue"; task RQ6): AiForces queues only
## where its queue is shorter than AiDef.queue_depth, counts the companies of the queues that do not wait toward its goal of
## men, its upkeep room and its mix, and passes over a waiting queue and a hex full of its companies. Each step is called alone
## on a game this test builds (Milan's seat, Genoa the player), as test_ai_forces.gd does.
extends GutTest

const SEAT := AiFixture.MILAN

var _g: Game
var _hook: AiTurn


func before_each() -> void:
	_g = ArmyFixture.game()
	_hook = AiFixture.solo(_g, SEAT)


func _brief() -> AiBrief:
	return AiBrief.make(_g, SEAT)


## A copy of the AI numbers that the test may change.
func _ai() -> AiDef:
	_g.defs.ai = _g.defs.ai.duplicate() as AiDef
	return _g.defs.ai


func _rich() -> void:
	var c := Countries.by_tag(_g, SEAT)
	c.treasury = 1000000
	for i: int in c.stock.size():
		c.stock[i] = 1000


## `count` towns (level 3, 20,000 people, each with a barracks) on the seat's land whose six neighbours are its own, not next
## to one another.
func _towns(count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in AiKnow.land_of(_g, SEAT):
		var hex := AiKnow.hex_of(_g, i)
		var fits := _g.map.is_land(hex)
		for d: int in 6:
			var beside := ImproveRules.neighbour(hex, d)
			fits = fits and _g.map.is_land(beside) and AiKnow.owner_of(_g, beside) == SEAT
		for other: Vector2i in out:
			fits = fits and AiKnow.hex_distance(hex, other) > 2
		if fits:
			ArmyFixture.town(_g, hex, 3, 20000)
			ArmyFixture.barracks(_g, hex)
			out.append(hex)
		if out.size() == count:
			break
	assert_eq(out.size(), count, "the seat has room for the towns")
	return out


func _army(hex: Vector2i, count: int = 1, kind: int = 0) -> Army:
	return ArmyFixture.army(_g, SEAT, hex, kind, count)


## The seat's companies, in its armies and in its queue.
func _companies() -> int:
	var n := Recruiting.of_country(_g, SEAT).size()
	for a: Army in AiKnow.own_armies(_g, SEAT):
		n += a.units.size()
	return n


func _forces(brief: AiBrief = null) -> AiBrief:
	var b := brief if brief != null else _brief()
	AiForces.forces(_hook, _g, b, 0)
	return b


func test_it_queues_only_where_its_queue_is_shorter_than_the_depth() -> void:
	var towns := _towns(3)
	_rich()
	WarFixture.at_war(_g, SEAT, AiFixture.VENICE)  # raises_war 4 a turn: more than its towns
	var b := _brief()
	b.goal_men = 100000
	b.army_room = 100000
	_forces(b)
	for hex: Vector2i in AiKnow.settlements(_g, SEAT):
		assert_lte(Recruiting.queue_at(_g, SEAT, hex).size(), _g.defs.ai.queue_depth, "at most queue_depth at %s" % str(hex))
	assert_true(towns.all(func(t: Vector2i) -> bool: return Recruiting.queue_at(_g, SEAT, t).size() <= 1))
	var before := Recruiting.of_country(_g, SEAT).size()
	_forces(b)
	var hexes := {}
	for m: Muster in Recruiting.of_country(_g, SEAT):
		assert_false(hexes.has(m.hex), "a second turn queues only where the queue is empty: %s" % str(m.hex))
		hexes[m.hex] = true
	assert_gte(Recruiting.of_country(_g, SEAT).size(), before)


func test_p_a_deeper_queue_in_the_ai_numbers_queues_more_at_one_place() -> void:
	var ai := _ai()
	ai.queue_depth = 2
	ai.raises_peace = 2
	var towns := _towns(1)
	_rich()
	var b := _brief()
	b.goal_men = 100000
	b.army_room = 100000
	_forces(b)
	assert_eq(Recruiting.queue_at(_g, SEAT, AiForces.place_order(_g, b)[0]).size(), 2, "two at the first place: %s" % str(towns))


func test_the_queued_upkeep_counts_in_the_room() -> void:
	_towns(2)
	_rich()
	var b := _brief()
	b.goal_men = 100000
	_army(AiKnow.settlements(_g, SEAT)[0])
	var one := _g.defs.unit_def(0).upkeep
	b.army_room = AiKnow.army_upkeep(_g, SEAT) + one
	_forces(b)
	assert_eq(_companies(), 2, "one queued fills the room")
	_forces(b)
	assert_eq(_companies(), 2, "the queued company's upkeep counts: no room for another")


func test_a_waiting_queue_does_not_count_and_is_not_queued_at() -> void:
	var towns := _towns(2)
	_rich()
	var b := _brief()
	b.goal_men = 500
	b.army_room = 100000
	_forces(b)
	assert_eq(_companies(), 1)
	var at: Vector2i = Recruiting.of_country(_g, SEAT)[0].hex
	WarFixture.at_war(_g, SEAT, AiFixture.VENICE)
	ArmyFixture.army(_g, AiFixture.VENICE, at, 0, 1)  # an enemy army on the town: its queue waits
	assert_eq(int(AiKnow.queued(_g, SEAT)["men"]), 0, "a waiting queue does not count toward the goal")
	assert_false(AiKnow.may_queue(_g, SEAT, at, 5), "nor is it queued at")
	b = _brief()
	b.goal_men = 500
	b.army_room = 100000
	_forces(b)
	assert_eq(_companies(), 2, "so one more is queued elsewhere")
	assert_eq(Recruiting.queue_at(_g, SEAT, at).size(), 1, "not at the waiting town: %s" % str(towns))


func test_a_queue_waiting_for_room_does_not_count() -> void:
	var towns := _towns(2)
	_rich()
	for at: Vector2i in towns:
		assert_true(bool(_g.act("raise", {"hex": at, "kind": 0, "count": 2, "tag": SEAT})["ok"]))
	var both := AiKnow.queued(_g, SEAT)
	ArmyFixture.army(_g, SEAT, towns[0], 0, _g.defs.stack_limit)
	var one := AiKnow.queued(_g, SEAT)
	assert_eq(Recruiting.wait_of(_g, Recruiting.queue_at(_g, SEAT, towns[0])[0]), Recruiting.WAIT_ROOM)
	assert_gt(int(one["men"]), 0, "the queue with room still counts")
	assert_eq([int(one["men"]) * 2, int(one["upkeep"]) * 2], [int(both["men"]), int(both["upkeep"])],
		"the company waiting for room and the one behind it count no men and no upkeep")


func test_a_hex_with_a_full_stack_is_skipped() -> void:
	_towns(2)
	_rich()
	var b := _brief()
	b.goal_men = 100000
	b.army_room = 100000
	var first := AiForces.place_order(_g, b)[0]
	ArmyFixture.army(_g, SEAT, first, 0, _g.defs.stack_limit)
	assert_false(AiKnow.may_queue(_g, SEAT, first, 1), "a full stack of its companies there")
	_forces(b)
	assert_eq(Recruiting.queue_at(_g, SEAT, first).size(), 0, "a ready company would wait there: passed over")
	assert_gt(Recruiting.of_country(_g, SEAT).size(), 0, "queued elsewhere")
