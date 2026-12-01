## The armies a peace strands (issue #467; m7-build-spec 4.9): when land changes hands, every army that may no longer stand on
## its hex (Movement.open_to) goes to its own land, a third country's too, in army id order. Venice and Savoy at war with
## Milan; Milan yields to Venice the districts Venice holds, where Savoy's armies stand.
extends GutTest

const MLO := MovesFixture.MILAN
const SAV := MovesFixture.SAVOY
const VEN := &"VEN"
## Two armies of this size do not fit one hex (more than half the company limit), so the room check of the move home counts.
const COMPANIES := 7

var _g: Game


func before_each() -> void:
	Movement.clear_test_hostility()
	_g = ArmyFixture.game()
	assert_gt(2 * COMPANIES, _g.defs.stack_limit, "precondition: two armies do not fit one hex")
	WarFixture.at_war(_g, VEN, MLO)
	WarFixture.at_war(_g, SAV, MLO)


func after_each() -> void:
	Movement.clear_test_hostility()


## `n` districts of Milan, not its capital, with no army, in index order.
func _milanese(n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var milan := Countries.by_tag(_g, MLO)
	for i: int in Territory.districts(_g, milan.id):
		var hex := _g.map.hex_of(i)
		if hex != milan.capital and Armies.at(_g, hex).is_empty() and out.size() < n:
			out.append(hex)
	assert_eq(out.size(), n, "Milan has districts enough")
	return out


## Two armies of Savoy on two districts Venice holds (the second marching), one on a district Milan keeps; Milan yields.
## Returns {on: the three armies' ids, ceded: the two hexes, kept: the third hex}.
func _yield_under_savoy() -> Dictionary:
	var hexes := _milanese(3)
	var ids: Array[int] = []
	for k: int in 3:
		ids.append(ArmyFixture.army(_g, SAV, hexes[k], 0, COMPANIES).id)
	for k: int in 2:
		WarFixture.set_occupier(_g, hexes[k], VEN)
	var home := _g.map.hex_of(Territory.districts(_g, ArmyFixture.id_of(_g, SAV))[0])
	Armies.set_order(_g, Armies.by_id(_g, ids[1]), Army.ORDER_MARCH, home, PackedInt32Array([_g.map.index_of(home)]))
	Sight.refresh(_g)
	_g.events.clear()
	var res := _g.act("make_peace", {"target": VEN, "terms": "yield", "tag": MLO})
	assert_true(bool(res.ok), str(res.reason))
	for k: int in 2:
		assert_eq(Territory.owner_tag(_g, hexes[k]), VEN, "the district is Venice's now")
	return {"on": ids, "ceded": [hexes[0], hexes[1]], "kept": hexes[2]}


func test_a_third_countrys_armies_leave_the_land_that_changed_hands() -> void:
	var scene := _yield_under_savoy()
	var ids: Array = scene.on
	var limit := Military.stack_limit(_g, SAV)
	for k: int in 2:
		var a := Armies.by_id(_g, ids[k])
		assert_not_null(a, "army %d lives" % ids[k])
		assert_ne(a.hex, (scene.ceded as Array)[k], "army %d left the ceded district" % a.id)
		assert_eq(Territory.owner_tag(_g, a.hex), SAV, "for Savoy's own land")
		assert_lte(Armies.units_at(_g, SAV, a.hex), limit)
	assert_eq(Armies.by_id(_g, ids[2]).hex, scene.kept, "the army on land Milan keeps stays: Savoy is at war with Milan still")
	for a: Army in _g.armies:
		assert_true(Movement.open_to(_g, a.tag, a.hex), "army %d of %s may stand on %s" % [a.id, a.tag, str(a.hex)])


func test_a_third_countrys_march_halts_with_the_peace() -> void:
	var scene := _yield_under_savoy()
	var marching := Armies.by_id(_g, (scene.on as Array)[1])
	assert_eq(marching.order, Army.ORDER_NONE)
	assert_eq(marching.halt_why, &"peace")
	var halts: Array[int] = []
	var peace_at := -1
	for k: int in _g.events.size():
		var e: Dictionary = _g.events[k]
		if str(e.get("kind", "")) == "peace_made":
			peace_at = k
		if str(e.get("kind", "")) == "march_halted":
			assert_gt(k, peace_at, "after the peace")
			halts.append(int(e["army"]))
	assert_eq(halts, [marching.id] as Array[int], "one halt, the marching army's")


func test_the_same_peace_moves_the_armies_the_same_way() -> void:
	_yield_under_savoy()
	var first := _g.digest()
	before_each()
	_yield_under_savoy()
	assert_eq(_g.digest(), first)


## A developer transfer that closes land sends its armies home as a peace does (#500): Savoy's armies on a district given
## to Venice, with which it is at peace, leave for Savoy's own land, and the marching one halts.
func test_a_developer_transfer_sends_the_armies_home() -> void:
	var hexes := _milanese(2)
	var ids: Array[int] = []
	for hex: Vector2i in hexes:
		ids.append(ArmyFixture.army(_g, SAV, hex, 0, COMPANIES).id)
	var home := _g.map.hex_of(Territory.districts(_g, ArmyFixture.id_of(_g, SAV))[0])
	Armies.set_order(_g, Armies.by_id(_g, ids[0]), Army.ORDER_MARCH, home, PackedInt32Array([_g.map.index_of(home)]))
	Sight.refresh(_g)
	_g.events.clear()
	assert_eq(_g.dev_transfer(hexes, ArmyFixture.id_of(_g, VEN)), 2, "both districts are Venice's now")
	for id: int in ids:
		var a := Armies.by_id(_g, id)
		assert_eq(Territory.owner_tag(_g, a.hex), SAV, "army %d is on Savoy's land" % id)
	var out := PackedStringArray()
	Invariants._armies(_g, out)
	assert_eq(out, PackedStringArray(), "the armies invariant holds")
	assert_eq(Armies.by_id(_g, ids[0]).halt_why, &"peace", "the march halts as at a peace")
	var halted: Array[int] = []
	for e: Dictionary in _g.events:
		if str(e.get("kind", "")) == "march_halted":
			halted.append(int(e["army"]))
	assert_eq(halted, [ids[0]] as Array[int])


## Venice besieges Milan's fortress at the Cisa pass (a siege stands after the sieges phase).
func _besieged_pass() -> Vector2i:
	var fort := Vector2i(11, 13)
	_g.turn = 3
	for w: War in _g.wars:
		w.start_turn = maxi(w.start_turn, 1)  # a save refuses a war begun in season 0 (WarFixture)
	ArmyFixture.army(_g, VEN, fort, 0, 8)
	Sight.refresh(_g)
	Sieges.season(_g)
	Occupation.flush(_g)
	_g.version += 1
	assert_not_null(Occupation.siege_at(_g, fort), "the siege stands")
	return fort


func _load_problem(g: Game) -> String:
	return str(Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.of(g))), g.map, g.defs)["problem"])


## A developer transfer of a besieged fortress to a country at peace with the besieger, to the besieger itself or to no
## one lifts the siege as a peace does, and the save loads (#500).
func test_a_developer_transfer_of_a_besieged_fortress_lifts_the_siege_and_the_save_loads() -> void:
	for to: StringName in [SAV, VEN, &""]:
		before_each()
		var fort := _besieged_pass()
		_g.events.clear()
		var id := ArmyFixture.id_of(_g, to) if to != &"" else 0
		assert_eq(_g.dev_transfer([fort] as Array[Vector2i], id), 1)
		assert_null(Occupation.siege_at(_g, fort), "to '%s': no siege is left" % to)
		assert_eq(_load_problem(_g), "", "to '%s': the save loads" % to)
		var lifted: Array[String] = []
		for e: Dictionary in _g.events:
			if str(e.get("kind", "")) == Sieges.SIEGE_LIFTED:
				lifted.append(str(e["why"]))
		assert_eq(lifted, ["peace"] as Array[String], "to '%s': lifted once" % to)


## A transfer to a country the besieger is at war with keeps the siege, and the save loads.
func test_a_developer_transfer_to_another_enemy_keeps_the_siege() -> void:
	WarFixture.at_war(_g, VEN, SAV)
	var fort := _besieged_pass()
	assert_eq(_g.dev_transfer([fort] as Array[Vector2i], ArmyFixture.id_of(_g, SAV)), 1)
	assert_not_null(Occupation.siege_at(_g, fort))
	assert_eq(_load_problem(_g), "")


## Genoa as the player with two companies raised through the game's own actions, so the log replays.
func _raised_genoa(player: StringName) -> Game:
	var d := ArmyFixture.defs()
	var g := Game.new_scenario(EconomyFixture.map(), d, d.scenarios[d.scenarios.size() - 1], EconomyFixture.SEED)
	assert_true(bool(g.act("choose_country", {"tag": player})["ok"]))
	var town := Vector2i(8, 13)
	g.dev_money(&"GEN", 5000)
	g.dev_barracks(town)
	var raised := g.act("raise", {"hex": town, "kind": 0, "count": 2, "tag": &"GEN"})
	assert_true(bool(raised["ok"]), str(raised.get("reason", "")))
	var ids: Array[int] = []
	ids.assign(raised["musters"] as Array)
	g.dev_muster(ids)
	assert_eq(Armies.of_country(g, &"GEN").size(), 1, "one army stands")
	return g


func _replayed_digest(g: Game) -> String:
	var again := Replay.run(g.map, g.defs, g.scenario.id, EconomyFixture.SEED, g.action_log)
	return again.digest() if again != null else ""


## A transfer that sends an army home replays to the same game.
func test_a_developer_transfer_that_moves_an_army_replays() -> void:
	var g := _raised_genoa(&"GEN")
	var army: Army = Armies.of_country(g, &"GEN")[0]
	var at := army.hex
	assert_eq(g.dev_transfer([at] as Array[Vector2i], ArmyFixture.id_of(g, SAV)), 1)
	assert_ne(Armies.by_id(g, army.id).hex, at, "the army went home")
	assert_true(bool(Season.run(g)["ok"]))
	assert_eq(_replayed_digest(g), g.digest())


## With no own land left an army disbands: the invariant holds, the save loads and the log replays.
func test_a_developer_transfer_of_all_the_land_disbands_the_army() -> void:
	var g := _raised_genoa(MLO)
	var all: Array[Vector2i] = []
	for i: int in Territory.districts(g, ArmyFixture.id_of(g, &"GEN")):
		all.append(g.map.hex_of(i))
	assert_eq(g.dev_transfer(all, ArmyFixture.id_of(g, SAV)), all.size())
	assert_eq(Armies.of_country(g, &"GEN").size(), 0, "disbanded")
	var out := PackedStringArray()
	Invariants._armies(g, out)
	assert_eq(out, PackedStringArray())
	assert_eq(_load_problem(g), "")
	assert_true(bool(Season.run(g)["ok"]))
	assert_eq(_replayed_digest(g), g.digest())
