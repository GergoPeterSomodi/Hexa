## Reminders.winter_passes (docs/architecture/m6-build-spec.md 4.15 and 4.13 (c); L12): in Autumn a march whose walk stops short of
## its goal and waits in Winter at a pass that winter closes is named. Positive: Savoy's army at Turin marching over the Little St
## Bernard (route (5, 8), (4, 7), (3, 7), (3, 8); the Autumn walk reaches (3, 7) and winter holds it there). Planted negatives: a
## march that crosses the pass this season, a march in Summer, a holding army, another country's list.
extends GutTest

const TURIN := Vector2i(5, 9)
const PASS_NEAR := Vector2i(3, 7)
const BEYOND := Vector2i(3, 8)
const SAVOY := &"SAV"


## Ends seasons until the season in play is `season` (at most a year of them).
func _to_season(g: Game, season: int) -> void:
	for _k: int in 4:
		if Calendar.season_of(g.turn) == season:
			return
		Season.run(g)


## Savoy's army at Turin, marching to the far side of the pass along the route the planner finds for it.
func _marching_from_turin(g: Game) -> Army:
	var a := ArmyFixture.army(g, SAVOY, TURIN, 0, 2)
	var route := Movement.replan(g, SAVOY, TURIN, BEYOND, Movement.mp_of(g, a))
	assert_true(bool(route["ok"]), "the planner finds the way over the pass")
	Armies.set_order(g, a, Army.ORDER_MARCH, BEYOND, route["hexes"] as PackedInt32Array)
	g.version += 1
	return a


## Savoy's army at the pass, one step from the far side: the Autumn walk crosses it this season.
func _one_step_from_the_far_side(g: Game) -> Army:
	var a := ArmyFixture.army(g, SAVOY, PASS_NEAR, 0, 2)
	var route := Movement.replan(g, SAVOY, PASS_NEAR, BEYOND, Movement.mp_of(g, a))
	Armies.set_order(g, a, Army.ORDER_MARCH, BEYOND, route["hexes"] as PackedInt32Array)
	g.version += 1
	return a


func _has_pass(g: Game) -> bool:
	return g.map.is_land(PASS_NEAR) and g.map.is_land(BEYOND) and Countries.by_tag(g, SAVOY) != null


func test_a_march_waiting_at_a_closed_pass_is_named_in_autumn() -> void:
	var g := ArmyFixture.game()
	if not _has_pass(g):
		pending("the fixture map has no Little St Bernard at (3, 7)")
		return
	_to_season(g, Calendar.AUTUMN)
	var a := _marching_from_turin(g)
	var line := Reminders.winter_passes(g, SAVOY)
	if line.is_empty():
		fail_test("the wait at the closed pass is not named")
		return
	assert_eq(int(line["severity"]), 1)
	# 2026-12-04 re-pin: the march now takes the shorter route to Mont Cenis (3, 9) (roads no longer count), so it waits there.
	assert_true(str(line["text"]).begins_with("Winter closes the Mont Cenis: the %s waits for spring at " % a.name),
		str(line["text"]))
	assert_eq(line["hex"], Vector2i(3, 9), "the army waits at Mont Cenis (3, 9)")
	assert_eq(line["action"], [&"select_army", a.id], "the action selects the army")


## RQ9 (recruitment-queue.md 5.3): a company raised this season walks as any, so its wait at the pass is named too.
func test_a_march_of_a_company_raised_this_season_is_named_too() -> void:
	var g := ArmyFixture.game()
	if not _has_pass(g):
		pending("the fixture map has no Little St Bernard at (3, 7)")
		return
	_to_season(g, Calendar.AUTUMN)
	var a := _marching_from_turin(g)
	a.units[0].raised_turn = g.turn
	g.version += 1
	assert_false(Reminders.winter_passes(g, SAVOY).is_empty(), "P: an army left out in the season its company was raised")


func test_a_march_that_crosses_this_season_is_not_named() -> void:
	var g := ArmyFixture.game()
	if not _has_pass(g):
		pending("the fixture map has no Little St Bernard at (3, 7)")
		return
	_to_season(g, Calendar.AUTUMN)
	_one_step_from_the_far_side(g)
	assert_true(Reminders.winter_passes(g, SAVOY).is_empty(), "the walk gets over the pass in Autumn: nothing waits")


func test_no_wait_is_named_in_summer() -> void:
	var g := ArmyFixture.game()
	if not _has_pass(g):
		pending("the fixture map has no Little St Bernard at (3, 7)")
		return
	_to_season(g, Calendar.SUMMER)
	_marching_from_turin(g)
	assert_true(Reminders.winter_passes(g, SAVOY).is_empty(), "the reminder is for Autumn only")


func test_a_holding_army_is_not_named() -> void:
	var g := ArmyFixture.game()
	if not _has_pass(g):
		pending("the fixture map has no Little St Bernard at (3, 7)")
		return
	_to_season(g, Calendar.AUTUMN)
	var a := _marching_from_turin(g)
	Armies.set_order(g, a, Army.ORDER_HOLD, Army.NO_HEX, PackedInt32Array())
	g.version += 1
	assert_true(Reminders.winter_passes(g, SAVOY).is_empty(), "an army that holds is not on the march")


func test_another_country_is_not_named() -> void:
	var g := ArmyFixture.game()
	if not _has_pass(g):
		pending("the fixture map has no Little St Bernard at (3, 7)")
		return
	_to_season(g, Calendar.AUTUMN)
	_marching_from_turin(g)
	assert_true(Reminders.winter_passes(g, ArmyFixture.TAG).is_empty(), "the player's own list holds no army of Savoy")


## A march held by a step that no winter closes (here a stored step onto water) names no pass.
func test_a_march_held_by_something_else_than_a_closed_pass_names_none() -> void:
	var g := ArmyFixture.game()
	_to_season(g, Calendar.AUTUMN)
	var shore := Army.NO_HEX
	var sea := Army.NO_HEX
	for i: int in g.map.hex_count():
		var hex := g.map.hex_of(i)
		if shore != Army.NO_HEX or g.map.land[i] != 1 or Territory.owner_tag(g, hex) != SAVOY and Territory.owner_tag(g, hex) != &"GEN":
			continue
		for d: int in 6:
			var beside := g.map.neighbour(hex, d)
			if g.map.index_of(beside) >= 0 and not g.map.is_land(beside):
				shore = hex
				sea = beside
	assert_ne(shore, Army.NO_HEX, "a coast of Savoy or Genoa")
	var owner := Territory.owner_tag(g, shore)
	var a := ArmyFixture.army(g, owner, shore, 0, 1)
	Armies.set_order(g, a, Army.ORDER_MARCH, sea, PackedInt32Array([g.map.index_of(sea)]))
	g.version += 1
	assert_eq(Reminders.winter_passes(g, owner), {}, "P: a pass named where no pass is closed")
