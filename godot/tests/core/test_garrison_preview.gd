## The garrisons in the economy preview (GitHub issue 507): while a garrison regrows, the preview takes the men levied into it
## out of the people, as the sieges phase does, so the previewed people, goods, needs and money equal the whole played season;
## and it levies nothing, or less, where play does (a siege, a hostile army, a captured fortress, few people, a full garrison).
extends GutTest

@warning_ignore_start("integer_division")

const MILAN := &"MLO"
## Milan's fortress of the issue.
const FORT := Vector2i(11, 13)


## The 1480 scenario with calm weather and people who grow, eight seasons on seed 1480.
func _game() -> Game:
	return EconomyFixture.game(&"GEN", false, true, EconomyFixture.SEED, false)


func _set_garrison(g: Game, hex: Vector2i, men: int) -> void:
	g.state.garrison[g.map.index_of(hex)] = men
	g.version += 1


## A test's own piece on a hex (a state write, not a rule).
func _set_piece(g: Game, hex: Vector2i, pair: Vector2i) -> void:
	var i := g.map.index_of(hex)
	g.state.main_use[i] = pair.x
	g.state.level[i] = pair.y
	g.districts.clear()
	g.districts.reset_open()
	g.war_cache.clear()
	g.version += 1


func _ring(g: Game, hex: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [hex]
	for d: int in 6:
		var near := g.map.neighbour(hex, d)
		if g.map.is_land(near):
			out.append(near)
	return out


func _flow(c: Country, why: StringName, sign_of: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k: int in c.stock.size():
		out.append(Stores.flow(c, k, why, true) * sign_of)
	return out


func _lines_of(lines: Array) -> Dictionary:
	var out := {}
	for line: Dictionary in lines:
		if Treasury.SPENDING.has(line["why"]) or line["why"] == &"dev":
			continue
		var key := "%s|%d,%d" % [line["why"], (line["hex"] as Vector2i).x, (line["hex"] as Vector2i).y]
		out[key] = int(line["amount"])
	return out


## The men the season just closed moved into the country's garrisons (positive).
func _garrisoned(c: Country) -> int:
	var flow := People.FLOWS.find(&"garrisoned")
	return -int((c.people_closed["flows"] as PackedInt32Array)[flow])


## Plays `count` whole seasons of `real` and checks the previews of `seen` (`real` itself when null) with `change` laid over
## them, made before `real` moved, for the countries `tags`. Returns the men levied in each season, all `tags` summed.
func _check(real: Game, tags: Array, count: int, label: String, change: Dictionary = {}, seen: Game = null) -> PackedInt32Array:
	var source := real if seen == null else seen
	var previews := {}
	for tag: StringName in tags:
		previews[tag] = EconomyPreview.with(source, tag, change, count)["seasons"]
	var levied := PackedInt32Array()
	for k: int in count:
		assert_true(bool(Season.run(real)["ok"]))
		var men := 0
		for tag: StringName in tags:
			var c := Countries.by_tag(real, tag)
			var p: Dictionary = (previews[tag] as Array)[k]
			var where := "%s %s season %d" % [label, String(tag), k + 1]
			# What the preview's people count: the land the country controls, none of it under a siege.
			var counts := EconomySeason.counts_of(real, StateView.of(real.state), c.id)
			assert_eq(int(p["people"]), int(counts["town"]) + int(counts["rest"]), where + " people")
			assert_eq(int(p["towns"]), int(counts["town"]), where + " towns")
			assert_eq(int(p["fed"]), c.food_fed, where + " fed")
			assert_eq(p["made"], _flow(c, &"made", 1), where + " made")
			assert_eq(p["used"], _flow(c, &"used", -1), where + " used")
			assert_eq(p["sold"], _flow(c, &"sold", -1), where + " sold")
			assert_eq(p["stock"], c.stock, where + " stock")
			assert_eq(_lines_of(p["lines"] as Array), _lines_of(c.ledger_closed["lines"] as Array), where + " money lines")
			var closed: Array[Dictionary] = []
			closed.assign(c.ledger_closed["lines"] as Array)
			assert_eq(int(p["net"]), Treasury.left_over(closed), where + " net")
			men += _garrisoned(c)
		levied.append(men)
	return levied


func _sum(values: PackedInt32Array) -> int:
	var total := 0
	for v: int in values:
		total += v
	return total


func test_an_empty_garrison_regrows_in_the_preview_as_in_play() -> void:
	var g := _game()
	assert_gt(Occupation.garrison_full(g, FORT), 0, "a fortress")
	_set_garrison(g, FORT, 0)
	var levied := _check(g, [MILAN], 8, "empty")
	assert_gt(levied[0], 0, "the first season levies")
	assert_eq(_sum(levied), Occupation.garrison_of(g, FORT), "every man levied is in the garrison")
	assert_eq(Occupation.garrison_of(g, FORT), Occupation.garrison_full(g, FORT), "full within the window")
	assert_eq(levied[7], 0, "a full garrison levies nothing")


func test_every_country_with_its_garrisons_empty_or_half_and_works_equals_play() -> void:
	var g := _game()
	var tags: Array = []
	var n := 0
	for f: int in g.war_cache.fortresses(g):
		g.state.garrison[f] = 0 if n % 2 == 0 else g.state.garrison[f] / 2
		n += 1
	assert_gt(n, 5, "fortresses")
	var rng := RandomNumberGenerator.new()
	rng.seed = 507
	for c: Country in g.countries:
		tags.append(c.tag)
		g.dev_money(c.tag, 5000)
		for k: int in 6:
			var districts := Territory.districts(g, c.id)
			if districts.is_empty():
				break
			var hex := g.map.hex_of(districts[rng.randi_range(0, districts.size() - 1)])
			for row: Dictionary in ImprovePreview.options_of(g, c.tag, hex):
				if bool(row["verdict"]["ok"]):
					g.act(String(row["action"]), {"hex": hex, "family": row["family"], "tag": c.tag})
					break
	g.version += 1
	assert_gt(_sum(_check(g, tags, 8, "all")), 1000, "men were levied")


## A castle work that lands in the window: the new walls take their garrison from the season after.
func test_a_castle_built_in_the_window_regrows_from_the_season_after_it_lands() -> void:
	var g := _game()
	g.dev_money(MILAN, 20000)
	var site := ArmyFixture.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, MILAN).id):
		var hex := g.map.hex_of(i)
		if bool(g.act("build", {"hex": hex, "family": ImproveRules.CASTLE, "tag": MILAN})["ok"]):
			site = hex
			break
	assert_true(site != ArmyFixture.NO_HEX, "a castle was begun")
	var landing := g.state.work_at(site).seasons_left  # the season (counted from 0) whose works phase lays the walls
	assert_lt(landing, 7, "it lands in the window")
	var levied := _check(g, [MILAN], 8, "castle")
	assert_eq(_sum(levied.slice(0, landing + 1)), 0, "nothing before the walls stand")
	assert_gt(levied[landing + 1], 0, "then the garrison is raised")
	assert_gt(Occupation.garrison_of(g, site), 0)


## The works card's "if it stood" piece is no real fortress (m7-build-spec.md 4.3): it takes no men for a garrison.
func test_a_what_if_castle_takes_no_men_for_a_garrison() -> void:
	var g := _game()
	var site := ArmyFixture.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, MILAN).id):
		if g.state.main_use[i] == 0 and g.state.people[i] > 1000:
			site = g.map.hex_of(i)
			break
	assert_true(site != ArmyFixture.NO_HEX, "a land hex with no piece")
	var plain: Array = EconomyPreview.with(g, MILAN, {}, 4)["seasons"]
	var change := {"hexes": {g.map.index_of(site): Vector2i(ImproveRules.CASTLE, 2)}}
	var ahead: Array = EconomyPreview.with(g, MILAN, change, 4)["seasons"]
	for k: int in 4:
		assert_eq(int(ahead[k]["people"]), int(plain[k]["people"]), "season %d" % (k + 1))


## The hex panel's Worth (the season in play) reads the people the levy leaves, as the first of the seasons ahead does.
func test_the_worth_of_the_season_in_play_counts_the_levy() -> void:
	var full := _game()
	var g := _game()
	for game: Game in [full, g]:
		for hex: Vector2i in _ring(game, FORT):
			game.state.people[game.map.index_of(hex)] = 5000
		game.districts.clear()
		game.version += 1
	_set_garrison(g, FORT, 0)
	var before := EconomyPreview.worth_of(full, MILAN, FORT)
	var now := EconomyPreview.worth_of(g, MILAN, FORT)
	assert_lt(int(now["worth"]), int(before["worth"]), "the town pays less while its men go to the walls")
	var ahead := EconomyPreview.worth_seasons(g, MILAN, 1)
	var hexes: PackedInt32Array = ahead["hexes"]
	for row: Dictionary in EconomyPreview.worth_by_hex(g, MILAN):
		var h := hexes.find(g.map.index_of(row["hex"]))
		assert_eq(int(row["worth"]), (ahead["worth"] as PackedInt32Array)[h], "hex %s" % str(row["hex"]))
	assert_eq(int(now["worth"]), (ahead["worth"] as PackedInt32Array)[hexes.find(g.map.index_of(FORT))])


func test_few_people_cap_the_levy_in_the_preview_as_in_play() -> void:
	var g := _game()
	_set_garrison(g, FORT, 0)
	for hex: Vector2i in _ring(g, FORT):
		g.state.people[g.map.index_of(hex)] = 55
	g.districts.clear()
	g.districts.reset_open()
	g.version += 1
	var levied := _check(g, [MILAN], 6, "few people")
	var want := g.defs.war.garrison_regen_per_level * Occupation.fortress_level(g, FORT)
	assert_between(levied[0], 1, want - 1, "fewer men than a full levy")


func test_a_captured_fortress_levies_nothing() -> void:
	var g := _game()
	var taker := WarFixture.neighbour_of(g, MILAN)
	WarFixture.at_war(g, MILAN, taker)
	_set_garrison(g, FORT, 0)
	WarFixture.set_occupier(g, FORT, taker)
	g.war_cache.clear()
	g.districts.clear()
	g.districts.reset_open()
	# An army of the taker keeps the hex supported (D18): no freeing inside the window.
	WarFixture.army_at(g, taker, FORT, 2)
	var levied := _check(g, [MILAN], 6, "captured")
	assert_eq(_sum(levied), 0, "nothing for it, and Milan's other garrisons are full")
	assert_eq(Occupation.garrison_of(g, FORT), 0, "no garrison in a captured fortress")


## Occupied ring land gives no men: the levy takes less from the rest, in the preview as in play.
func test_occupied_ring_land_gives_no_men() -> void:
	var g := _game()
	var taker := WarFixture.neighbour_of(g, MILAN)
	WarFixture.at_war(g, MILAN, taker)
	_set_garrison(g, FORT, 0)
	var ring := _ring(g, FORT)
	for hex: Vector2i in _ring(g, FORT):
		g.state.people[g.map.index_of(hex)] = 300
	for hex: Vector2i in ring.slice(1, 4):
		if Occupation.fortress_level(g, hex) == 0:
			WarFixture.set_occupier(g, hex, taker)
			WarFixture.army_at(g, taker, hex, 1)
	g.war_cache.clear()
	g.districts.clear()
	g.districts.reset_open()
	g.version += 1
	assert_gt(_sum(_check(g, [MILAN], 4, "occupied ring")), 0)


## A hostile army on the fortress stops the regrowth, with a siege (the besieger stays and the walls hold) and the people
## the preview counts leave the besieged hex out.
func test_a_besieged_fortress_levies_nothing() -> void:
	var g := _game()
	var besieger := WarFixture.neighbour_of(g, MILAN)
	WarFixture.at_war(g, MILAN, besieger)
	_set_garrison(g, FORT, 400)
	var siege := Siege.new()
	siege.hex = FORT
	siege.besieger = besieger
	siege.started_turn = g.turn
	g.sieges.append(siege)
	var army := WarFixture.army_at(g, besieger, FORT, 2)
	g.war_cache.clear()
	g.version += 1
	assert_true(Occupation.besieged(g, FORT))
	var levied := _check(g, [MILAN], 1, "besieged")
	assert_not_null(Armies.by_id(g, army.id), "the besieger still stands")
	assert_not_null(Occupation.siege_at(g, FORT), "the siege still runs")
	assert_eq(_sum(levied), 0, "a siege stops the levy")
	assert_eq(Occupation.garrison_of(g, FORT), 400)
	var rec: Dictionary = EconomyPreview.baseline(g, MILAN, 2, Countries.by_tag(g, MILAN).tax)[0]
	assert_true((rec["levy"] as Dictionary).is_empty(), "and none is foreseen")


## A neighbouring fortress under siege still gives its men to this one's levy (only occupied land refuses), and its people
## count for nothing in the preview as in the season.
func test_a_levy_from_besieged_ring_land_counts_as_in_play() -> void:
	var g := _game()
	var besieger := WarFixture.neighbour_of(g, MILAN)
	WarFixture.at_war(g, MILAN, besieger)
	_set_garrison(g, FORT, 0)
	var id := Countries.by_tag(g, MILAN).id
	var beside := ArmyFixture.NO_HEX
	for hex: Vector2i in _ring(g, FORT).slice(1):
		if int(g.state.owner[g.map.index_of(hex)]) == id and Occupation.fortress_level(g, hex) == 0 \
				and g.state.main_use[g.map.index_of(hex)] != Economy.SETTLEMENTS:
			beside = hex
			break
	assert_true(beside != ArmyFixture.NO_HEX, "land beside the fortress")
	# The fortress's own people are few, so the levy goes on to the ring.
	g.state.people[g.map.index_of(FORT)] = 100
	_set_piece(g, beside, Vector2i(ImproveRules.CASTLE, 1))
	_set_garrison(g, beside, 400)
	var siege := Siege.new()
	siege.hex = beside
	siege.besieger = besieger
	siege.started_turn = g.turn
	g.sieges.append(siege)
	WarFixture.army_at(g, besieger, beside, 2)
	g.war_cache.clear()
	g.version += 1
	var before := g.state.people[g.map.index_of(beside)]
	_check(g, [MILAN], 1, "besieged ring")
	assert_not_null(Occupation.siege_at(g, beside), "the siege still runs")
	assert_lt(g.state.people[g.map.index_of(beside)], before, "the besieged land gave men")


func test_a_hostile_army_on_the_fortress_stops_the_levy() -> void:
	var g := _game()
	var enemy := WarFixture.neighbour_of(g, MILAN)
	WarFixture.at_war(g, MILAN, enemy)
	_set_garrison(g, FORT, 0)
	WarFixture.army_at(g, enemy, FORT, 1)
	g.war_cache.clear()
	g.version += 1
	var rec: Dictionary = EconomyPreview.baseline(g, MILAN, 2, Countries.by_tag(g, MILAN).tax)[0]
	assert_true((rec["levy"] as Dictionary).is_empty(), "none is foreseen")
	var copy := StateView.of(g.state)
	assert_true(Occupation.levy_plan(g, copy, g.map.index_of(FORT), 0).is_empty())


func test_full_garrisons_foresee_no_levy() -> void:
	var g := _game()
	for rec: Dictionary in EconomyPreview.baseline(g, MILAN, 4, 1).slice(0, 4):
		assert_true((rec["levy"] as Dictionary).is_empty())
		assert_true((rec["garrison_next"] as Dictionary).is_empty())


## Armies that forage a regrowing fortress's ring: the run's own levy takes its share of the people they leave.
func test_armies_foraging_round_an_empty_garrison_equal_play() -> void:
	var g := _game()
	g.defs.supply_reach = 0
	g.defs.depot_min_level = 9  # only the fortresses are depots: the armies on the ring live off the land
	_set_garrison(g, FORT, 0)
	var ring := _ring(g, FORT)
	for hex: Vector2i in ring:
		g.state.people[g.map.index_of(hex)] = 3000
	g.districts.clear()
	g.districts.reset_open()
	var id := Countries.by_tag(g, MILAN).id
	var armies := 0
	for hex: Vector2i in ring:
		if int(g.state.owner[g.map.index_of(hex)]) == id and armies < 3:
			ArmyFixture.army(g, MILAN, hex, 0, 1)
			armies += 1
	g.version += 1
	assert_gt(_sum(_check(g, [MILAN], 6, "armies")), 0)
	var flows: PackedInt32Array = Countries.by_tag(g, MILAN).people_closed["flows"]
	assert_lt(flows[People.FLOWS.find(&"foraged")], 0, "they foraged")


## A works card's change beside a regrowing fortress whose levy the people cap: the run's levy follows its own people.
func test_a_what_if_piece_beside_a_regrowing_fortress_equals_play() -> void:
	var g := _game()
	var real := _game()
	var id := Countries.by_tag(g, MILAN).id
	var beside := ArmyFixture.NO_HEX
	for hex: Vector2i in _ring(g, FORT).slice(1):
		var i := g.map.index_of(hex)
		if int(g.state.owner[i]) == id and Occupation.fortress_level(g, hex) == 0:
			beside = hex
			break
	assert_true(beside != ArmyFixture.NO_HEX, "land beside the fortress")
	for game: Game in [g, real]:
		_set_garrison(game, FORT, 0)
		for hex: Vector2i in _ring(game, FORT):
			game.state.people[game.map.index_of(hex)] = 900
		game.districts.clear()
		game.districts.reset_open()
		game.version += 1
	var pair := Vector2i(Economy.SETTLEMENTS, 2)
	_set_piece(real, beside, pair)
	assert_gt(_sum(_check(real, [MILAN], 8, "what-if beside", {"hexes": {g.map.index_of(beside): pair}}, g)), 0)


func test_a_preview_with_a_regrowing_garrison_changes_nothing() -> void:
	var g := _game()
	_set_garrison(g, FORT, 0)
	var people := g.state.people.duplicate()
	var garrison := g.state.garrison.duplicate()
	var luck := g.luck.to_dict()
	EconomyPreview.with(g, MILAN, {"hexes": {g.map.index_of(FORT): Vector2i.ZERO}}, 8)
	EconomyPreview.with(g, MILAN, {}, 8)
	assert_eq(g.state.people, people)
	assert_eq(g.state.garrison, garrison)
	assert_eq(g.luck.to_dict(), luck, "no luck drawn")
