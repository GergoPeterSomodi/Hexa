## Issue 487: nothing in the tile view's reach, path or hover odds tells a player anything about an undiscovered hex, and a march
## ordered into the unknown plays out on the true map (moves-build-spec.md R38, R57). The twin test: two games that differ only
## on the hexes Savoy has not discovered (land and sea, relief, cover, climate, every edge with an undiscovered side, owners,
## fortresses, garrisons, place names) give equal reaches, march and storm checks, previews, path previews and odds for every
## hex. P: the readers of the true map (PathSearch with Movement.open_mask) do tell the two games apart, so the changes are ones
## a leak would show.
extends GutTest

const SAV := MovesFixture.SAVOY
const MLO := MovesFixture.MILAN
## The march cases of test_walk_fog.gd: (8, 7) and (9, 7) are explored, (10, 6) and (11, 6) are not; the plan from (8, 7) to
## (11, 6) runs (9, 7), (10, 6), (11, 6).
const INNER := Vector2i(8, 7)
const FRONT := Vector2i(9, 7)
const FOG_1 := Vector2i(10, 6)
const DEEP := Vector2i(11, 6)
## Undiscovered and far enough that a walk of one season does not bring it into sight.
const FAR := Vector2i(13, 4)
## The route from INNER to BEYOND runs (9, 7), (10, 7), (11, 7): (11, 7) is the first hex of it Savoy has not discovered.
const BEND := Vector2i(11, 7)
const BEYOND := Vector2i(12, 6)
const SEASONS := 8


## The duel with a map of its own (a test may change it), Savoy thin at radius 2, and a second Savoyard army at the front.
func _scene() -> Game:
	var g := MovesFixture.duel()
	g.map = g.map.duplicate(true) as MapData
	FogFixture.thin(g, SAV, 2)
	ArmyFixture.army(g, SAV, FRONT, 0, 2)
	_settle(g)
	return g


func _settle(g: Game) -> void:
	g.view_cache.clear()
	g.war_cache.clear()
	g.sight.clear()
	Sight.refresh(g)
	g.version += 1


func _unknown(g: Game, i: int) -> bool:
	return not Knowledge.discovered(g, SAV, g.map.hex_of(i))


## Changes every fact of the hexes Savoy has not discovered, in a pattern of the hex index (a hex with an army keeps its land).
func _differ(g: Game) -> void:
	var m := g.map
	var hidden := PackedByteArray()
	hidden.resize(m.hex_count())
	for i: int in m.hex_count():
		hidden[i] = 1 if _unknown(g, i) else 0
	var venice := Countries.by_tag(g, &"VEN").id
	var milan := Countries.by_tag(g, MLO).id
	for i: int in m.hex_count():
		if hidden[i] == 0 or not Armies.at(g, m.hex_of(i)).is_empty():
			continue
		m.land[i] = 0 if i % 3 == 0 else 1
		m.relief[i] = (i * 5) % 7
		m.cover[i] = i % 4
		m.climate[i] = i % 3
		g.state.owner[i] = [0, venice, milan][i % 5 % 3] if m.land[i] == 1 else 0
		g.state.occupier[i] = 0
		if m.land[i] == 1 and i % 7 == 1:
			g.state.main_use[i] = ImproveRules.CASTLE
			g.state.level[i] = 2
			g.state.garrison[i] = 700
		else:
			g.state.garrison[i] = 0
	for i: int in m.hex_count():
		for d: int in MapData.OWNED_EDGES:
			var j := StepCosts.neighbour_index(m.cols, m.rows, i, d)
			if j < 0 or (hidden[i] == 0 and hidden[j] == 0):
				continue
			var e := StepCosts.edge_slot(i, d, j)
			m.crest[e] = 1 if (i + d) % 5 == 0 else 0
			m.pass_edge[e] = 1 if (i + d) % 4 == 0 else 0
			m.river[e] = (i + d) % 5
			m.road[e] = (i + 2 * d) % 4
			m.crossing[e] = (i + d) % 6
	for place: Dictionary in m.places:
		var at: Variant = place.get("hex")
		if at is Vector2i and hidden[m.index_of(at as Vector2i)] == 1:
			place["name"] = "Elsewhere %d" % m.index_of(at as Vector2i)
	StepCosts.clear_all()
	_settle(g)


func _savoy(g: Game) -> Array[Army]:
	return Armies.of_country(g, SAV)


## Everything the tile view reads for an order of `army` to `hex`, as text by name.
func _answers(g: Game, army: Army, hex: Vector2i) -> Dictionary:
	var args := {"army": army.id, "goal": hex, "tag": SAV}
	var stops: Array[Vector2i] = [FOG_1]
	return {"march": str(g.check("march", args)), "storm": str(g.check("storm", args)),
		"preview": str(MovePreview.to(g, SAV, army.id, hex)), "path": str(MovePreview.via(g, SAV, army.id, stops, hex)),
		"odds": str(OddsView.of(g, SAV, army.id, hex)), "storm odds": str(OddsView.of(g, SAV, army.id, hex, true))}


func test_the_unknown_changes_nothing_the_tile_view_reads() -> void:
	var a := _scene()
	var b := _scene()
	_differ(b)
	var found: Array[String] = []
	var unknown := 0
	var armies := _savoy(a)
	for k: int in armies.size():
		var mine := armies[k]
		var other := _savoy(b)[k]
		if str(MovePreview.reach(a, SAV, mine.id)) != str(MovePreview.reach(b, SAV, other.id)):
			found.append("the reach of %s" % mine.name)
		for i: int in a.map.hex_count():
			var hex := a.map.hex_of(i)
			unknown += 1 if _unknown(a, i) else 0
			var one := _answers(a, mine, hex)
			var two := _answers(b, other, hex)
			for key: String in one:
				if one[key] != two[key]:
					found.append("%s of %s to %s:\n  %s\n  %s" % [key, mine.name, str(hex), one[key], two[key]])
	assert_gt(unknown, 100, "the case: much of the map is undiscovered")
	assert_eq(found.slice(0, 6), [] as Array[String], "%d answers differ" % found.size())


## Gives each unexplored hex beside a discovered, held hex a great castle of that hex's holder: its area reaches the known land.
func _castles_beside_the_known(g: Game) -> void:
	for i: int in g.map.hex_count():
		if not _unknown(g, i) or g.map.land[i] == 0:
			continue
		for d: int in 6:
			var j := StepCosts.neighbour_index(g.map.cols, g.map.rows, i, d)
			if j >= 0 and not _unknown(g, j) and g.map.land[j] == 1 and g.state.owner[j] != 0:
				g.state.owner[i] = g.state.owner[j]
				g.state.main_use[i] = ImproveRules.CASTLE
				g.state.level[i] = 3
				g.state.garrison[i] = 700
				break
	_settle(g)


## The hex card and the tile window of every discovered hex, with an unexplored castle beside the known land in one game: the
## castle-area rows and the tile's castle area name nothing of it.
func test_the_castle_rows_name_no_unexplored_castle() -> void:
	var a := _scene()
	var b := _scene()
	_castles_beside_the_known(b)
	var found: Array[String] = []
	var told := 0
	for i: int in a.map.hex_count():
		var hex := a.map.hex_of(i)
		if _unknown(a, i) or a.map.land[i] == 0:
			continue
		if str(AreaLines.held_by(b, hex)) != str(AreaLines.held_by(b, hex, SAV)):
			told += 1
		var one := [HexCard.war_rows_for(a, SAV, hex), TileView.of(a, SAV, hex), HexCard.of(a, hex)]
		var two := [HexCard.war_rows_for(b, SAV, hex), TileView.of(b, SAV, hex), HexCard.of(b, hex)]
		for k: int in one.size():
			if str(one[k]) != str(two[k]):
				found.append("reader %d at %s:\n  %s\n  %s" % [k, str(hex), str(one[k]), str(two[k])])
	assert_gt(told, 0, "P: the true areas hold known hexes for castles Savoy has not discovered")
	assert_eq(found.slice(0, 4), [] as Array[String], "%d answers differ" % found.size())


## P: a reader of the true map tells the two games apart, from the same armies.
func test_the_true_map_would_tell_the_two_games_apart() -> void:
	var a := _scene()
	var b := _scene()
	_differ(b)
	var reaches: Array[String] = []
	for g: Game in [a, b]:
		var army := _savoy(g)[1]
		var found := PathSearch.reach(g.map, StepCosts.of(g.map, g.defs), Movement.open_mask(g, SAV), army.hex,
			4 * Movement.mp_of(g, army), false)
		var keys: Array = found.keys()
		keys.sort()
		reaches.append(str(keys))
	assert_ne(reaches[0], reaches[1])


func test_no_reach_holds_or_crosses_an_undiscovered_hex() -> void:
	var g := _scene()
	var found: Array[String] = []
	var beside := 0
	for army: Army in _savoy(g):
		var reach := MovePreview.reach(g, SAV, army.id)
		assert_gt((reach.next as PackedInt32Array).size(), 1, "the case: %s can walk" % army.name)
		for i: int in reach.next as PackedInt32Array:
			if _unknown(g, i):
				found.append("%s: %s" % [army.name, str(g.map.hex_of(i))])
			for d: int in 6:
				var j := StepCosts.neighbour_index(g.map.cols, g.map.rows, i, d)
				beside += 1 if j >= 0 and _unknown(g, j) else 0
	assert_gt(beside, 0, "the case: the reach runs to the edge of the unknown")
	assert_eq(found, [] as Array[String])


func test_a_preview_into_the_unknown_names_nothing_and_tells_no_supply() -> void:
	var g := _scene()
	var army := _savoy(g)[1]
	var shown := MovePreview.to(g, SAV, army.id, DEEP)
	assert_true(bool(shown.verdict.ok), str(shown.verdict.reason))
	assert_eq(str(shown.title), "(%d, %d)" % [DEEP.x, DEEP.y])
	var lines := str(shown.lines)
	assert_string_contains(lines, MovePreview.SUPPLY_UNKNOWN_TEXT)
	assert_eq(shown.kind, &"go", "an unknown supply is no warning of its own")
	assert_eq(str(MovePreview.to(g, SAV, army.id, FAR).title), "(%d, %d)" % [FAR.x, FAR.y])
	_savoy_march(g, army, FAR)
	assert_false(Knowledge.discovered(g, SAV, FAR), "the case: the goal is still undiscovered")
	var panel := str((ArmyView.panel(g, SAV, army.id).order as Dictionary).text)
	assert_eq(panel, "Marching to (%d, %d)" % [FAR.x, FAR.y], "the order names an undiscovered goal by its coordinates alone")


# --- the march into the unknown, on the true map ------------------------------------------------------------------------------


## Savoy thin with the Milanese armies off and one Savoyard company at `from`.
func _marcher(from: Vector2i) -> Game:
	var g := MovesFixture.duel()
	g.map = g.map.duplicate(true) as MapData
	FogFixture.thin(g, SAV, 2)
	for a: Army in g.armies.duplicate():
		Armies.remove(g, a)
	ArmyFixture.army(g, SAV, from, 0, 1)
	_settle(g)
	g.turn = 2
	return g


func _savoy_march(g: Game, army: Army, goal: Vector2i) -> Dictionary:
	return g.act("march", {"army": army.id, "goal": goal, "tag": SAV})


func _sink(g: Game, hex: Vector2i) -> void:
	g.map.land[g.map.index_of(hex)] = 0
	g.state.owner[g.map.index_of(hex)] = 0
	StepCosts.clear_all()
	_settle(g)


## Venice's land becomes Milan's, the enemy's: open to Savoy, so only the water of a case stands in the way.
func _open_venice(g: Game) -> void:
	var venice := Countries.by_tag(g, &"VEN").id
	var milan := Countries.by_tag(g, MLO).id
	for i: int in g.state.owner.size():
		if g.state.owner[i] == venice:
			g.state.owner[i] = milan
	_settle(g)


## Runs the movement and the sight of a few seasons; the hexes the army stood on.
func _march_on(g: Game, army: Army) -> Array[Vector2i]:
	var stood: Array[Vector2i] = [army.hex]
	for k: int in SEASONS:
		if army.order != Army.ORDER_MARCH:
			break
		Allowance.refill(g)
		MovementPhase.season(g)
		Sight.season(g)
		g.turn += 1
		g.version += 1
		stood.append(army.hex)
	return stood


func test_a_goal_that_proves_to_be_water_is_taken_and_halts_the_march_when_seen() -> void:
	var g := _marcher(FRONT)
	_sink(g, DEEP)
	assert_false(Knowledge.discovered(g, SAV, DEEP), "the case: the water is undiscovered")
	var army := _savoy(g)[0]
	var res := _savoy_march(g, army, DEEP)
	assert_true(bool(res.ok), "P: the order refused for what the country cannot know: %s" % str(res.reason))
	var stood := _march_on(g, army)
	assert_false(stood.has(DEEP), "never on the water")
	assert_eq(army.order, Army.ORDER_NONE)
	assert_eq(army.halt_why, Movement.WHY_NO_WAY)
	assert_eq(army.goal, DEEP, "the goal is kept")
	assert_eq(str((ArmyView.panel(g, SAV, army.id).order as Dictionary).text), "Halted: no way to (%d, %d)" % [DEEP.x, DEEP.y])
	var again := g.check("continue_march", {"army": army.id, "tag": SAV})
	assert_eq(str(again.reason), "armies cannot walk on water", "now seen, Continue says why")


func test_water_on_the_way_is_gone_round_once_it_is_seen() -> void:
	var g := _marcher(INNER)
	_open_venice(g)
	var army := _savoy(g)[0]
	var believed := Movement.plan(g, army, BEYOND).hexes as PackedInt32Array
	assert_true(believed.has(g.map.index_of(BEND)), "the case: the route runs over (11, 7)")
	assert_false(Knowledge.discovered(g, SAV, BEND), "and Savoy has not seen it")
	_sink(g, BEND)
	var after := Movement.plan(g, army, BEYOND).hexes as PackedInt32Array
	assert_eq(after, believed, "P: a route that goes round water nobody has seen")
	assert_true(bool(_savoy_march(g, army, BEYOND).ok))
	var stood := _march_on(g, army)
	assert_false(stood.has(BEND), "never on the water")
	assert_eq(army.hex, BEYOND, "planned again when seen, and arrived: %s" % str(stood))


func test_a_goal_that_proves_to_be_a_neutrals_land_halts_the_march_when_seen() -> void:
	var g := _marcher(FRONT)
	var venice := Countries.by_tag(g, &"VEN").id
	g.state.owner[g.map.index_of(DEEP)] = venice
	_settle(g)
	var army := _savoy(g)[0]
	var res := _savoy_march(g, army, DEEP)
	assert_true(bool(res.ok), "P: the order refused for an owner the country cannot know: %s" % str(res.reason))
	var stood := _march_on(g, army)
	assert_false(stood.has(DEEP), "no step into a country at peace")
	assert_eq(army.halt_why, Movement.WHY_NO_WAY)


## The stored march over water that has come into sight: the picture, the arrival and the reminders use a route planned again;
## the army's own route waits for the army to get there (R18).
func test_a_stored_march_shows_no_path_over_water_it_has_seen() -> void:
	var shut := 0
	var found: Array[String] = []
	for turn: int in [1, 2, 3, 4]:
		var g := _marcher(INNER)
		g.turn = turn
		_open_venice(g)
		_sink(g, BEND)
		var army := _savoy(g)[0]
		assert_true(bool(_savoy_march(g, army, BEYOND).ok))
		for k: int in SEASONS:
			if army.order != Army.ORDER_MARCH:
				break
			if army.route.has(g.map.index_of(BEND)) and Knowledge.discovered(g, SAV, BEND):
				shut += 1
				var stored := MovePreview.stored(g, SAV, army.id)
				var order := ArmyView.panel(g, SAV, army.id).order as Dictionary
				if (stored.hexes as Array).has(BEND) or int(stored.arrives_turn) < 0 or str(order.arrives_text) == "":
					found.append("turn %d: %s, arrives %d" % [g.turn, str(stored.hexes), int(stored.arrives_turn)])
				if str(Reminders.winter_passes(g, SAV).get("text", "")).contains("a pass"):
					found.append("turn %d: %s" % [g.turn, Reminders.winter_passes(g, SAV).text])
			Allowance.refill(g)
			MovementPhase.season(g)
			Sight.season(g)
			g.turn += 1
			g.version += 1
	assert_gt(shut, 0, "P: a stored route that runs over water Savoy sees")
	assert_eq(found, [] as Array[String])


## A slow army on a thin map: a march whose own season estimate fits march_seasons_max is not refused as too far, although its
## planned cost passes march_seasons_max x its move points (the unmapped steps are priced as wades).
func test_a_slow_army_is_not_refused_a_march_whose_seasons_fit() -> void:
	var g := MovesFixture.duel()
	g.turn = 2
	FogFixture.thin(g, SAV, 0)
	for a: Army in g.armies.duplicate():
		Armies.remove(g, a)
	var slow := 0
	for kind: int in g.defs.units.size():
		if g.defs.units[kind].mp < g.defs.units[slow].mp:
			slow = kind
	var army := ArmyFixture.army(g, SAV, INNER, slow, 1)
	_settle(g)
	var seen := MarchKnow.of(g, SAV, Movement.open_mask(g, SAV))
	var mp := Movement.mp_of(g, army)
	assert_lt(mp, g.defs.wade_plan_cost, "the case: an army slower than the price of an unmapped step")
	var wrong: Array[String] = []
	var past_the_old_cap := 0
	for i: int in g.map.hex_count():
		var hex := g.map.hex_of(i)
		var free := PathSearch.route(g.map, seen.steps, seen.mask, army.hex, hex, false, 1 << 29, g.defs.wade_plan_cost)
		if not bool(free.ok) or int(Movement.walk_plan(g, army, free.hexes, g.turn).seasons) > g.defs.march_seasons_max:
			continue
		var verdict := g.check("march", {"army": army.id, "goal": hex, "tag": SAV})
		if str(verdict.reason).begins_with("too far"):
			wrong.append(str(hex))
		elif bool(verdict.ok) and int(free.cost) > g.defs.march_seasons_max * mp:
			past_the_old_cap += 1
	assert_gt(past_the_old_cap, 0, "P: marches a cap of march_seasons_max x move points would refuse")
	assert_eq(wrong, [] as Array[String])


# --- the cost on a large fogged map -------------------------------------------------------------------------------------------


func test_the_known_map_is_made_again_only_when_what_is_known_changes() -> void:
	var g := _scene()
	var open := Movement.open_mask(g, SAV)
	var made := MarchKnow.of(g, SAV, open)
	Sight.refresh(g)
	g.version += 1
	assert_same(MarchKnow.of(g, SAV, open), made, "P: made again for a sight refresh that discovers nothing")
	FogFixture.thin(g, SAV, 3)
	assert_ne(MarchKnow.of(g, SAV, open).mask, made.mask, "more is known: made again")


## A fogged route search runs no second search without a budget (on a large map it covers the whole of it).
func test_a_cut_search_without_explain_answers_too_far_at_once() -> void:
	var g := _scene()
	var from := _savoy(g)[0].hex
	var open := Movement.open_mask(g, SAV).duplicate()
	var goal := FAR
	for d: int in 6:
		var beside := g.map.index_of(g.map.neighbour(goal, d))
		if beside >= 0:
			open[beside] = 0  # the goal is walled off: no budget reaches it
	var steps := StepCosts.of(g.map, g.defs)
	open[g.map.index_of(goal)] = 1
	assert_eq(str(PathSearch.route(g.map, steps, open, from, goal, false, 4, 12).why), "unreachable", "P: the second search")
	assert_eq(str(PathSearch.route(g.map, steps, open, from, goal, false, 4, 12, PackedInt32Array(), false).why), "too_far")

