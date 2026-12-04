## What a hosted season must not lose when it leaves the computer's attack for its battles phase (battle-board-build-plan.md
## BB2, BB18): a storm left standing on the hex, a storm walking to it, a stopped season asked to finish, "fight all" of one
## season only, and a waiting battle that a peace or a lost army empties. Planted faults (P): a standing storm skipped
## because the waiting battle holds its hex; a walking storm that joins the defence and loses its order; a stopped season
## finished; a hook that stays automatic; a dead battle that stays to be joined; a battle with no attacker fought.
extends GutTest

const SAV := MovesFixture.SAVOY
const MLO := MovesFixture.MILAN
const GEN := &"GEN"


## SAV besieges a Milanese fortress with a standing storm and no points; Milan marches at once onto it. {game, fort, side
## (the Milanese army's hex), besieger, relief, orders}.
func _besieged(relief_companies: int, garrison: int = 30) -> Dictionary:
	var s := SeasonWaitFixture.attacked()
	var g := s["game"] as Game
	for a: Army in g.armies.duplicate():
		Armies.remove(g, a)
	var steps := StepCosts.of(g.map, g.defs)
	var fort := Army.NO_HEX
	var side := Army.NO_HEX
	for i: int in g.war_cache.fortresses(g):
		var h := g.map.hex_of(i)
		if Territory.owner_tag(g, h) != MLO:
			continue
		for d: int in 6:
			var n := g.map.neighbour(h, d)
			var j := g.map.index_of(n)
			if j >= 0 and g.map.is_land(n) and Occupation.fortress_level(g, n) == 0:
				var out := steps.cost(j, Movement.direction(g.map, j, i), false)
				var back := steps.cost(i, d, false)
				if out >= 1 and out <= 4 and back >= 1 and back <= 4:
					fort = h
					side = n
					break
		if fort != Army.NO_HEX:
			break
	assert_ne(fort, Army.NO_HEX, "precondition: a Milanese fortress")
	var home := Army.NO_HEX
	for d: int in 6:
		var n := g.map.neighbour(fort, d)
		if n != side and g.map.index_of(n) >= 0 and g.map.is_land(n) and Occupation.fortress_level(g, n) == 0:
			g.state.owner[g.map.index_of(n)] = ArmyFixture.id_of(g, SAV)
			home = n
			break
	g.war_cache.forget_areas()
	g.war_cache.forget_control()
	Occupation.set_garrison(g, fort, garrison)
	var besieger := ArmyFixture.army(g, SAV, fort, 0, 8)
	var relief := ArmyFixture.army(g, MLO, side, 0, relief_companies)
	Sight.refresh(g)
	Armies.set_points(g, besieger, 0)
	assert_true(bool(g.act("storm", {"army": besieger.id, "goal": fort, "tag": SAV})["ok"]), "precondition: the storm")
	assert_eq(besieger.order, Army.ORDER_STORM, "precondition: it stands")
	var orders := SeasonWaitFixture.Orders.new()
	orders.list = [["march", {"army": relief.id, "goal": fort, "tag": MLO}]]
	g.orders = orders
	return {"game": g, "fort": fort, "home": home, "besieger": besieger, "relief": relief, "orders": orders}


func _said(g: Game) -> Array:
	return g.battle_records.map(func(r: BattleRecord) -> String:
		return "%s>%s %s %s %s" % [r.attacker, r.defender, r.input["assault"], r.end["winner"], r.end["how"]])


## The whole season, each stop fought by Auto; the number of stops.
func _through(g: Game) -> int:
	Season.run(g)
	var stops := 0
	while SeasonBattles.paused(g) and stops < 10:
		if SeasonBattles.waiting(g) != null:
			stops += 1
			assert_true(bool(g.act("battle_auto", {"hex": SeasonBattles.waiting(g).hex, "tag": SAV})["ok"]))
		Season.resume(g)
	assert_false(SeasonBattles.paused(g))
	return stops


## P: the standing storm cancelled by the waiting battle on its hex, stopped or not.
func test_a_standing_storm_starts_when_the_waiting_battle_on_its_hex_is_over() -> void:
	for relief: int in [1, 2]:
		var plain := _besieged(relief)["game"] as Game
		Season.run(plain)
		assert_eq(plain.battle_records.size(), 2, "precondition: the relief, then the storm: %s" % str(_said(plain)))
		for automatic: bool in [true, false]:
			var s := _besieged(relief)
			var g := s["game"] as Game
			var hook := BattleHook.new()
			hook.automatic = automatic
			g.battle_hook = hook
			var stops := _through(g)
			assert_eq(stops, 0 if automatic else 2, "the relief, then the player's own storm")
			assert_eq(_said(g), _said(plain), "relief %d, automatic %s" % [relief, automatic])
			assert_eq(g.digest(), plain.digest(), "relief %d, automatic %s: as with no hook" % [relief, automatic])


## P: a second army's storm that joins the defence, which ends its order.
func test_a_storm_walking_to_a_waiting_battle_does_not_join_the_defence() -> void:
	var s := _besieged(2)
	var g := s["game"] as Game
	var fort: Vector2i = s["fort"]
	var second := ArmyFixture.army(g, SAV, s["home"], 0, 2)
	Sight.refresh(g)
	assert_true(MovesFixture.standing(g, second, fort), "precondition: a way to the fortress")
	second.order = Army.ORDER_STORM
	g.battle_hook = BattleHook.new()
	Season.begin(g)
	Season.run_phase(g, &"ai_orders")
	assert_eq(g.battles.size(), 1, "precondition: the relief waits")
	Season.run_phase(g, &"movement")
	assert_null(Battles.of_army(g, second.id), "P: the walking storm joined the defence")
	assert_eq([second.order, second.goal], [Army.ORDER_STORM, fort], "P: the order is lost")
	# 2026-12-04 re-pin: without road speed the walk makes one step, to (2, 4), still short of the fortress.
	assert_eq(second.hex, Vector2i(2, 4), "it stops before the hex")
	assert_eq(Battles.engage_check(g, {"army": second.id, "hex": fort, "tag": SAV})["ok"], false)


## The computer's two storms on a fortress of the player's: the one at once waits, the standing one starts after it, as
## with no hook. P: the standing storm skipped.
func test_the_computers_standing_storm_starts_after_the_waiting_one() -> void:
	var said: Array = []
	var digests := PackedStringArray()
	for hosted: bool in [false, true]:
		var s := SeasonWaitFixture.attacked()
		var g := s["game"] as Game
		for a: Army in g.armies.duplicate():
			Armies.remove(g, a)
		var fort := Army.NO_HEX
		for i: int in g.war_cache.fortresses(g):
			if Armies.at(g, g.map.hex_of(i)).is_empty():
				fort = g.map.hex_of(i)
				break
		g.state.owner[g.map.index_of(fort)] = ArmyFixture.id_of(g, SAV)
		g.war_cache.forget_areas()
		g.war_cache.forget_control()
		Occupation.set_garrison(g, fort, 400)
		var first := ArmyFixture.army(g, MLO, fort, 0, 1)
		var second := ArmyFixture.army(g, MLO, fort, 0, 6)
		Armies.lose_unit_men(g, first, first.units[0].id, first.units[0].men - 5, &"battle")
		Sight.refresh(g)
		Armies.set_points(g, second, 0)
		assert_true(bool(g.act("storm", {"army": second.id, "goal": fort, "tag": MLO})["ok"]))
		var orders := SeasonWaitFixture.Orders.new()
		orders.list = [["storm", {"army": first.id, "goal": fort, "tag": MLO}]]
		g.orders = orders
		if hosted:
			var hook := BattleHook.new()
			hook.automatic = true
			g.battle_hook = hook
		Season.run(g)
		said.append(_said(g))
		digests.append(g.digest())
	assert_eq((said[0] as Array).size(), 2, "precondition: two storms with no hook")
	assert_eq(said[1], said[0])
	assert_eq(digests[1], digests[0])


## P: a stopped season finished, which loses its battle; a "fight all" that lasts into the next season.
func test_a_stopped_season_is_not_finished_and_fight_all_is_one_seasons() -> void:
	var g := SeasonWaitFixture.field([SAV, GEN])["game"] as Game
	var hook := BattleHook.new()
	g.battle_hook = hook
	var turn := g.turn
	Season.begin(g)
	var stopped := false
	for phase: StringName in Season.PHASES:
		if not Season.run_phase(g, phase):
			stopped = true
	assert_true(stopped, "precondition")
	var version := g.version
	assert_false(Season.finish(g), "P: a stopped season finished")
	assert_eq([SeasonBattles.paused(g), SeasonBattles.waiting(g) != null, g.version, g.turn], [true, true, version, turn])
	hook.automatic = true
	assert_true(bool(g.act("battle_auto", {"hex": SeasonBattles.waiting(g).hex, "tag": SAV})["ok"]))
	assert_true(bool(Season.resume(g)["ok"]))
	assert_eq([g.turn, g.season_wait, hook.automatic], [turn + 1, null, false], "P: the next season would not ask")


## A peace of others that takes the land under a waiting battle sends both armies home: the battle ends at the peace, the
## defender keeps its order, and a later army marches there and joins no dead battle. P: the battle left to be joined.
func test_a_peace_that_empties_a_waiting_battle_ends_it_at_once() -> void:
	var s := SeasonWaitFixture.attacked()
	var g := s["game"] as Game
	var site: Dictionary = s["site"]
	var hex: Vector2i = site["hex"]
	var foe: Army = site["attacker"]
	var mine: Army = site["defender"]
	var orders := SeasonWaitFixture.Orders.new()
	orders.list = [["march", {"army": foe.id, "goal": hex, "tag": MLO}]]
	g.orders = orders
	g.battle_hook = BattleHook.new()
	Season.begin(g)
	Season.run_phase(g, &"ai_orders")
	assert_eq(g.battles.size(), 1, "precondition")
	g.state.occupier[g.map.index_of(hex)] = ArmyFixture.id_of(g, GEN)  # a test's state: Genoa holds the hex
	g.war_cache.forget_control()
	Wars.end_war(g, War.live_between(g.wars, GEN, MLO), &"take", GEN)
	assert_ne(mine.hex, hex, "precondition: the armies are sent home")
	assert_eq(g.battles.size(), 0, "P: a dead battle stays")
	var ended := g.events.filter(func(e: Dictionary) -> bool: return e["kind"] == "battle_ended")
	assert_eq([ended.size(), ended[0]["how"] if not ended.is_empty() else ""], [1, "peace"])
	assert_null(Battles.of_army(g, mine.id))
	assert_true(Season.run_phase(g, &"movement"))
	assert_true(Season.run_phase(g, &"battles"))
	assert_eq(g.battle_records.size(), 0)


## P: a battle whose attacker is gone stops the season or is fought; one whose defender is gone, with no walls to hold.
func test_a_waiting_battle_with_a_side_gone_is_not_fought() -> void:
	for gone: String in ["attacker", "defender"]:
		var s := SeasonWaitFixture.attacked()
		var g := s["game"] as Game
		var foe: Army = s["site"]["attacker"]
		var orders := SeasonWaitFixture.Orders.new()
		orders.list = [["march", {"army": foe.id, "goal": s["site"]["hex"], "tag": MLO}]]
		g.orders = orders
		var hook := SeasonWaitFixture.Asked.new()
		g.battle_hook = hook
		Season.begin(g)
		Season.run_phase(g, &"ai_orders")
		Armies.remove(g, s["site"][gone])
		assert_false(SeasonBattles.stands(g, g.battles[0]), gone)
		assert_true(Season.run_phase(g, &"battles"), gone)
		assert_eq([hook.names.size(), g.battles.size(), g.battle_records.size()], [0, 0, 0], gone)
