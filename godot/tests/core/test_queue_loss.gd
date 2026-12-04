## The loss of a queue (docs/design/recruitment-queue.md decisions 5 and 7, 4.3, 5.4, 5.6; task RQ7): the moment a country
## no longer holds a settlement (storm in the player's turn, siege, walk-in, a transfer, the developer's door, a settlement
## gone) its queue there ends. The men go home to their sources whoever holds them now, else to the settlement, else they
## are lost; the ducats and goods are gone; one muster_lost tells its country alone. Each way saves, loads byte-equal and
## plays on; the logged ones replay equal; the men identity of the soak holds.
extends GutTest

const MLO := &"MLO"
const SAV := &"SAV"
const PIKE := 0
const QUEUED := 3
const INFO := {"build": "0.3.0", "name": "Loss", "saved_unix": 1700000000, "play_seconds": 5}

var _dirs: Array[String] = []


func before_each() -> void:
	MovementPhase.end_turn_leg = true  # these tests keep the R22a End-turn leg (switched off for the game by issue 524)


func after_each() -> void:
	MovementPhase.end_turn_leg = false
	for dir: String in _dirs:
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()


# ----- helpers ---------------------------------------------------------------------------------------------------------


## The calm 1480 game with Milan (or `player`) chosen, Milan and Savoy with money and goods to spare (the logged doors).
func _game(player: StringName = MLO) -> Game:
	var g := EconomyFixture.game(player, false, true, EconomyFixture.SEED, true, false)
	for tag: StringName in [MLO, SAV]:
		g.dev_money(tag, 100000)
		for gid: int in g.defs.goods.size():
			g.dev_goods(tag, gid, 500)
	g.events.clear()
	return g


## Milan's settlement, walled or open (open: one a walk-in may take, no standing castle area holds it): the one with the
## most neighbours on Milan's own land, then the most people.
func _town(g: Game, walled: bool) -> Vector2i:
	var best := Army.NO_HEX
	var most := -1
	var standing := Occupation.standing(g)
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		var hex := g.map.hex_of(i)
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT or (Occupation.fortress_level(g, hex) > 0) != walled:
			continue
		if not walled and Occupation.area_state(g, hex, standing) == &"held":
			continue
		var own := 0
		for d: int in 6:
			own += 1 if Territory.owner_tag(g, ImproveRules.neighbour(hex, d)) == MLO else 0
		var score := own * People.PEOPLE_MAX * 10 + int(g.state.people[i])
		if own > 0 and score > most:
			most = score
			best = hex
	return best


## `QUEUED` pikemen companies queued at `town` (given a barracks first: the logged developer door), its people few enough
## that the ring gives men too; the entries.
func _queue(g: Game, town: Vector2i) -> Array[Muster]:
	assert_ne(town, Army.NO_HEX, "precondition: such a settlement exists")
	ArmyFixture.barracks(g, town)
	assert_true(g.dev_people(town, 3000))
	var v := g.act("raise", {"hex": town, "kind": PIKE, "count": QUEUED, "tag": MLO})
	assert_true(bool(v["ok"]), str(v))
	var out := Recruiting.queue_at(g, MLO, town)
	var sources := {}
	for m: Muster in out:
		for source: Array in m.levy:
			sources[source[0]] = true
	assert_gt(sources.size(), 1, "precondition: the ring gave men")
	g.events.clear()
	return out


## War between Milan and Savoy declared through the door by Milan, so Savoy's armies may enter this season.
func _war(g: Game) -> void:
	assert_true(bool(g.act("declare_war", {"target": SAV, "tag": MLO})["ok"]), "Milan declares war on Savoy")
	g.events.clear()


func _events(g: Game, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in g.events:
		if str(e.get("kind", "")) == kind:
			out.append(e)
	return out


## hex -> the men the entries levied there.
func _levied(queue: Array[Muster]) -> Dictionary:
	var out := {}
	for m: Muster in queue:
		for source: Array in m.levy:
			out[source[0]] = int(out.get(source[0], 0)) + int(source[1])
	return out


func _people(g: Game, hex: Vector2i) -> int:
	return int(g.state.people[g.map.index_of(hex)])


## What a country holds that a loss must not give back: [ducats, stores].
func _purse(g: Game, tag: StringName = MLO) -> Array:
	var c := Countries.by_tag(g, tag)
	return [c.treasury, c.stock.duplicate()]


## The one muster_lost of the whole queue of `QUEUED` companies at `town`, or {} (and a failure) when there is not one.
func _lost_event(g: Game, town: Vector2i, ids: Array[int]) -> Dictionary:
	var found := _events(g, "muster_lost")
	assert_eq(found.size(), 1, "one muster_lost")
	if found.size() != 1:
		return {}
	var e := found[0]
	assert_eq([e["tag"], e["hex"], e["musters"], e["count"], e["men"], e["ducats"], e["goods"]],
		[MLO, town, ids, QUEUED, QUEUED * 500, QUEUED * 25, {"iron": QUEUED}])
	assert_eq(e.get("witnesses"), PackedStringArray(["MLO"]), "no one else is told")
	assert_true(g.musters.filter(func(m: Muster) -> bool: return m.hex == town and m.tag == MLO).is_empty(), "queue gone")
	assert_eq(g.chronicle.entries.filter(func(c: Dictionary) -> bool: return str(c.get("kind", "")) == "muster_lost").size(),
		1, "chronicled once, for its country's log")
	return e


func _ids(queue: Array[Muster]) -> Array[int]:
	var out: Array[int] = []
	for m: Muster in queue:
		out.append(m.id)
	return out


func _dir() -> String:
	var dir := "user://test_queue_loss_%d_%d" % [Time.get_ticks_usec(), _dirs.size()]
	_dirs.append(dir)
	return dir


## The save loads, is byte-equal written again, has the same digest, and plays one season on as the live game does.
func _saves_and_plays_on(g: Game, label: String) -> void:
	var first := _dir()
	assert_eq(SaveFile.write(g, "3", INFO, {}, first), "")
	var read := SaveFile.read("3", first)
	assert_eq(read["problem"], "", "%s: the save reads" % label)
	var r := Snapshot.restore(read["body"] as Dictionary, g.map, g.defs)
	assert_eq(r["problem"], "", "%s: the save loads" % label)
	var back := r["game"] as Game
	if back == null:
		return
	var second := _dir()
	assert_eq(SaveFile.write(back, "3", INFO, {}, second), "")
	assert_true(FileAccess.get_file_as_bytes(SaveFile.path_of("3", first))
		== FileAccess.get_file_as_bytes(SaveFile.path_of("3", second)), "%s: byte-equal" % label)
	assert_eq(back.digest(), g.digest(), "%s: the same digest" % label)
	Season.run(g)
	Season.run(back)
	assert_eq(back.digest(), g.digest(), "%s: the loaded game plays on as the live one" % label)


func _replays(g: Game, label: String) -> void:
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_not_null(again, label)
	assert_eq(again.digest(), g.digest(), "%s: the replay gives the same game" % label)


# ----- taken by force -----------------------------------------------------------------------------------------------------


func test_a_walk_in_loses_the_queue_and_every_man_goes_home() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var ids := _ids(queue)
	var levied := _levied(queue)
	_war(g)
	ArmyFixture.army(g, SAV, town, PIKE, 2)
	var before := {}
	for hex: Vector2i in levied:
		before[hex] = _people(g, hex)
	var purse := _purse(g)
	Season.run_phase(g, &"sieges")
	assert_eq(_events(g, "district_captured").map(func(e: Dictionary) -> StringName: return e["by"]), [&"walk"])
	var e := _lost_event(g, town, ids)
	var short: Array[Vector2i] = []
	for hex: Vector2i in levied:
		if _people(g, hex) != int(before[hex]) + int(levied[hex]):
			short.append(hex)
	assert_eq(short, [] as Array[Vector2i], "each man to the hex he came from")
	assert_eq([e.get("abroad"), e.get("lost")], [{}, 0], "occupied land is still its owner's")
	assert_eq(_purse(g), purse, "the ducats and goods are gone")
	_saves_and_plays_on(g, "walk-in")


func test_a_siege_holds_the_queue_until_the_fall_loses_it() -> void:
	var g := _game()
	var town := _town(g, true)
	var ids := _ids(_queue(g, town))
	_war(g)
	ArmyFixture.army(g, SAV, town, PIKE, g.defs.stack_limit)
	Occupation.set_garrison(g, town, 100)  # a test's rig: a weak garrison, so the meters fill soon
	Season.run_phase(g, &"sieges")
	assert_not_null(Sieges.at(g, town), "precondition: a siege")
	assert_eq(g.musters.size(), QUEUED, "the queue waits under the siege")
	var returned := 0
	for _n: int in 30:
		if Occupation.is_occupied(g, town):
			break
		g.events.clear()
		returned = Countries.by_tag(g, MLO).people_flows[People.FLOWS.find(&"returned")]
		Season.run_phase(g, &"sieges")
	assert_eq(_events(g, "district_captured").map(func(e: Dictionary) -> StringName: return e["by"]), [&"siege"])
	var e := _lost_event(g, town, ids)
	assert_eq([e.get("abroad"), e.get("lost")], [{}, 0])
	assert_eq(Countries.by_tag(g, MLO).people_flows[People.FLOWS.find(&"returned")] - returned, QUEUED * 500)
	_saves_and_plays_on(g, "siege")


func test_a_storm_in_the_players_turn_loses_the_queue_at_once() -> void:
	var g := _game(SAV)
	var town := _town(g, true)
	var ids := _ids(_queue(g, town))
	_war(g)
	Occupation.set_garrison(g, town, 100)  # a test's rig: the storm succeeds
	var a := ArmyFixture.army(g, SAV, ImproveRules.neighbour(town, 0), PIKE, g.defs.stack_limit)
	var turn := g.turn
	var v := g.act("storm", {"army": a.id, "goal": town, "tag": SAV})
	assert_true(bool(v["ok"]), str(v))
	assert_eq(g.turn, turn, "no season ended")
	assert_eq(_events(g, "district_captured").map(func(e: Dictionary) -> StringName: return e["by"]), [&"storm"])
	var e := _lost_event(g, town, ids)
	assert_eq([e.get("abroad"), e.get("lost")], [{}, 0])
	assert_eq(Countries.by_tag(g, MLO).people_flows[People.FLOWS.find(&"returned")], QUEUED * 500)
	_saves_and_plays_on(g, "storm")


func test_a_retaken_settlement_starts_with_an_empty_queue_and_its_new_queue_stays() -> void:
	var g := _game()
	var town := _town(g, false)
	_queue(g, town)
	_war(g)
	Occupation.capture(g, town, SAV, &"walk", {})
	assert_true(g.musters.is_empty())
	g.events.clear()
	Occupation.capture(g, town, MLO, &"retaken", {})
	assert_true(bool(g.act("raise", {"hex": town, "kind": PIKE, "count": 1, "tag": MLO})["ok"]), "it queues again")
	assert_eq([g.musters.size(), _events(g, "muster_lost").size()], [1, 0], "the new queue stays")


## The sack takes its share after the queued men are lost to their homes, so two games that differ only in the town's queue
## tell the attacker the same.
func test_a_storm_tells_the_attacker_nothing_of_the_queue_it_lost() -> void:
	var seen: Array = []
	for queued: bool in [true, false]:
		var g := _game(SAV)
		var town := _town(g, true)
		if queued:
			_queue(g, town)
		else:
			assert_true(g.dev_people(town, 3000))
		_war(g)
		Occupation.set_garrison(g, town, 100)  # a test's rig: the storm succeeds
		var a := ArmyFixture.army(g, SAV, ImproveRules.neighbour(town, 0), PIKE, g.defs.stack_limit)
		assert_true(bool(g.act("storm", {"army": a.id, "goal": town, "tag": SAV})["ok"]))
		var people: Array[int] = [_people(g, town)]
		for d: int in 6:
			people.append(_people(g, ImproveRules.neighbour(town, d)))
		seen.append([int(g.battle_records.back().end["sacked"]), people])
	assert_gt(int(seen[0][0]), 0, "precondition: the town was sacked")
	assert_eq(seen[0], seen[1])


# ----- ceded and transferred ----------------------------------------------------------------------------------------------


func test_a_peace_cedes_a_settlement_whose_queue_was_lost_at_the_capture() -> void:
	var g := _game(SAV)
	var town := _town(g, false)
	var ids := _ids(_queue(g, town))
	_war(g)
	ArmyFixture.army(g, SAV, town, PIKE, g.defs.stack_limit)
	Season.run_phase(g, &"sieges")
	_lost_event(g, town, ids)
	g.events.clear()
	var v := g.act("make_peace", {"target": MLO, "terms": &"take", "tag": SAV})
	assert_true(bool(v["ok"]), str(v))
	assert_eq(Territory.owner_tag(g, town), SAV, "ceded")
	assert_eq(_events(g, "muster_lost").size(), 0, "nothing left to lose")
	assert_true(g.dev_people(town, 20000))
	assert_true(bool(g.act("raise", {"hex": town, "kind": PIKE, "count": 1, "tag": SAV})["ok"]), "the new owner queues")
	_saves_and_plays_on(g, "ceded")


## Territory.transfer is the door of a peace and of later diplomacy (decision 7: every change of owner).
func test_a_transfer_of_an_unoccupied_settlement_loses_its_queue_and_the_men_land_where_the_transfer_left_them() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var ids := _ids(queue)
	var levied := _levied(queue)
	var far: Vector2i = levied.keys()[1]
	var before := {}
	for hex: Vector2i in levied:
		before[hex] = _people(g, hex)
	var purse := _purse(g)
	# The town and one source change owner in one transfer: both are written before the men go home.
	assert_eq(Territory.transfer(g, [far, town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 2)
	var e := _lost_event(g, town, ids)
	assert_eq(e.get("abroad"), {SAV: int(levied[town]) + int(levied[far])})
	var short: Array[Vector2i] = []
	for hex: Vector2i in levied:
		if _people(g, hex) != int(before[hex]) + int(levied[hex]):
			short.append(hex)
	assert_eq(short, [] as Array[Vector2i], "each man to his hex, whoever holds it")
	assert_eq(_purse(g), purse)
	_saves_and_plays_on(g, "transfer")


func test_the_developers_transfer_loses_the_queue_and_replays() -> void:
	var g := _game()
	var town := _town(g, false)
	var ids := _ids(_queue(g, town))
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	_lost_event(g, town, ids)
	assert_true(g.dev_people(town, 20000))
	assert_true(bool(g.act("raise", {"hex": town, "kind": PIKE, "count": 1, "tag": SAV})["ok"]), "the new owner queues")
	_replays(g, "developer's transfer")
	_saves_and_plays_on(g, "developer's transfer")
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, MLO).id), 1)
	assert_true(g.musters.filter(func(m: Muster) -> bool: return m.hex == town).is_empty(), "nothing comes back")


func test_a_transfer_of_a_source_alone_keeps_the_queue() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var far: Vector2i = _levied(queue).keys()[1]
	assert_eq(g.dev_transfer([far] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	assert_eq([g.musters.size(), _events(g, "muster_lost").size()], [QUEUED, 0])
	_saves_and_plays_on(g, "a source given away")


func test_only_the_queue_of_the_settlement_taken_is_lost() -> void:
	var g := _game()
	var town := _town(g, false)
	var other := _town(g, true)
	_queue(g, town)
	_queue(g, other)
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	assert_eq(g.musters.map(func(m: Muster) -> Vector2i: return m.hex), [other, other, other])


func test_one_transfer_of_two_queued_settlements_loses_both_queues() -> void:
	var g := _game()
	var town := _town(g, false)
	var other := _town(g, true)
	_queue(g, town)
	_queue(g, other)
	assert_eq(g.dev_transfer([town, other] as Array[Vector2i], Countries.by_tag(g, SAV).id), 2)
	assert_eq(g.musters.size(), 0)
	assert_eq(_events(g, "muster_lost").map(func(e: Dictionary) -> Vector2i: return e["hex"]), [town, other])


# ----- men who cannot go home ---------------------------------------------------------------------------------------------


func test_what_a_full_source_cannot_take_goes_to_the_settlement() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var ids := _ids(queue)
	var levied := _levied(queue)
	var far: Vector2i = levied.keys()[1]
	assert_true(g.dev_people(far, People.PEOPLE_MAX - 100))
	var there := _people(g, town)
	g.events.clear()
	var before := Invariants.before(g)
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var e := _lost_event(g, town, ids)
	assert_eq(_people(g, far), People.PEOPLE_MAX, "the source takes what it can")
	var others := 0
	for hex: Vector2i in levied:
		if hex != town and hex != far:
			others += int(levied[hex])
	var to_town := int(levied[town]) + int(levied[far]) - 100
	assert_eq(_people(g, town), there + to_town, "the rest to the settlement")
	assert_eq([e.get("abroad"), e.get("lost")], [{SAV: to_town}, 0])
	assert_eq(QUEUED * 500, to_town + 100 + others)
	Season.run(g)
	assert_eq(Invariants.check(g, before), PackedStringArray(), "the men identity holds")
	_replays(g, "a full source")


func test_men_no_hex_can_take_are_lost_and_counted() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var ids := _ids(queue)
	var levied := _levied(queue)
	var far: Vector2i = levied.keys()[1]
	assert_true(g.dev_people(far, People.PEOPLE_MAX) and g.dev_people(town, People.PEOPLE_MAX))
	g.events.clear()
	var before := Invariants.before(g)
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var e := _lost_event(g, town, ids)
	assert_eq([e.get("abroad"), e.get("lost")], [{}, int(levied[town]) + int(levied[far])])
	Season.run(g)
	assert_eq(Invariants.check(g, before), PackedStringArray(), "the men identity counts them as lost")
	_saves_and_plays_on(g, "men lost")


## The developer frees land (no country holds it): its men have no hex there. Land of no country breaks other invariants,
## so only the men are asked here.
func test_a_settlement_freed_by_the_developer_loses_the_men_who_have_nowhere_to_go() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var ids := _ids(queue)
	var here := int(_levied(queue)[town])
	assert_eq(g.dev_transfer([town] as Array[Vector2i], 0), 1)
	var e := _lost_event(g, town, ids)
	assert_eq([e.get("abroad"), e.get("lost")], [{}, here])
	_replays(g, "freed land")
	_saves_and_plays_on(g, "freed land")


## Owners stay as they are in the season, so the identity is checked country by country: Milan's men on Savoy's hex are
## Milan's loss and Savoy's gain.
func test_men_who_land_on_foreign_land_keep_each_countrys_identity() -> void:
	var g := _game()
	var town := _town(g, false)
	var queue := _queue(g, town)
	var levied := _levied(queue)
	var far: Vector2i = levied.keys()[1]
	assert_eq(g.dev_transfer([far] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	_war(g)
	ArmyFixture.army(g, SAV, town, PIKE, 2)
	var before := Invariants.before(g)
	Season.run(g)
	var found := _events(g, "muster_lost")
	assert_eq(found.size(), 1, "precondition: the walk-in")
	if found.size() == 1:
		assert_eq(found[0]["abroad"], {SAV: int(levied[far])})
	assert_eq(g.state.owner, before["owner"], "precondition: no owner moved, each country is checked")
	assert_eq(Invariants.check(g, before), PackedStringArray())


# ----- a settlement gone --------------------------------------------------------------------------------------------------


## Open point of the design: no rule of the game pulls a settlement of the map down, so this one is made by the test on a
## hex that is no place of the map.
func test_a_settlement_that_is_gone_loses_its_queue() -> void:
	var g := _game()
	var hex := Army.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		var spot := g.map.hex_of(i)
		if Improve.place_of(g.map, spot).is_empty() and int(g.state.main_use[i]) == ImproveRules.NONE:
			hex = spot
			break
	assert_ne(hex, Army.NO_HEX, "precondition: a wild hex of Milan")
	g.improvement.put_piece(hex, ImproveRules.SETTLEMENT, 3)
	g.districts.clear()
	var ids := _ids(_queue(g, hex))
	var purse := _purse(g)
	var returned: int = Countries.by_tag(g, MLO).people_flows[People.FLOWS.find(&"returned")]
	var v := Improve.clear(g, {"hex": hex, "tag": MLO})
	assert_true(bool(v["ok"]), str(v))
	var e := _lost_event(g, hex, ids)
	assert_eq([e.get("abroad"), e.get("lost")], [{}, 0])
	assert_eq(Countries.by_tag(g, MLO).people_flows[People.FLOWS.find(&"returned")] - returned, QUEUED * 500)
	assert_eq(_purse(g), purse)
	_saves_and_plays_on(g, "pulled down")


func test_a_town_that_shrinks_keeps_its_queue() -> void:
	var g := _game()
	var town := _town(g, false)
	g.state.level[g.map.index_of(town)] = 3
	_queue(g, town)
	assert_true(bool(Improve.lower(g, {"hex": town})["ok"]), "it falls to a village")
	assert_eq([g.musters.size(), _events(g, "muster_lost").size()], [QUEUED, 0])


# ----- the whole way through the logged actions ---------------------------------------------------------------------------


## The nearest pair [Savoy's settlement, Milan's settlement walled or open] by hex distance; Milan's may be walked into.
func _front(g: Game, walled: bool) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var best := 1000
	var standing := Occupation.standing(g)
	for to: Vector2i in AiKnow.settlements(g, MLO):
		if (Occupation.fortress_level(g, to) > 0) != walled:
			continue
		if not walled and Occupation.area_state(g, to, standing) == &"held":
			continue
		for from: Vector2i in AiKnow.settlements(g, SAV):
			var d := ImproveRules.hex_distance(from, to)
			if d < best:
				best = d
				out = [from, to]
	return out


## Savoy raises a full army through the door and the logged muster, declares war and goes for the settlement with `order`
## (march or storm). Each season Milan queues there, and takes the queue back unless Savoy's army ends its order on the
## settlement or beside it, so that a queue stands when the settlement is taken. Returns how it was taken
## (district_captured's `by`), or &"" when it never was.
func _campaign(g: Game, walled: bool, order: String) -> StringName:
	var pair := _front(g, walled)
	assert_eq(pair.size(), 2, "precondition: a front")
	var home: Vector2i = pair[0]
	var town: Vector2i = pair[1]
	ArmyFixture.barracks(g, town)  # Milan queues there (the logged developer door)
	assert_true(g.dev_people(home, 100000))
	for count: int in [5, 5, g.defs.stack_limit - 10]:  # a raise asks a queue's room (5) at most
		var raised := ArmyFixture.raise_now(g, {"hex": home, "kind": PIKE, "count": count, "tag": SAV})
		assert_true(bool(raised["ok"]), str(raised))
	var army := Armies.of_country(g, SAV)[0].id
	assert_true(bool(g.act("declare_war", {"target": MLO, "tag": SAV})["ok"]))
	Season.run(g)
	for _n: int in 20:
		g.events.clear()
		if Armies.by_id(g, army) == null:
			break
		if Recruiting.queue_at(g, MLO, town).is_empty():
			g.act("raise", {"hex": town, "kind": PIKE, "count": 2, "tag": MLO})
		var queued := Recruiting.queue_at(g, MLO, town).size()
		g.act(order, {"army": army, "goal": town, "tag": SAV})
		if not Occupation.is_occupied(g, town):
			var a := Armies.by_id(g, army)
			if a == null or ImproveRules.hex_distance(a.hex, town) > 1:
				for m: Muster in Recruiting.queue_at(g, MLO, town):
					assert_true(bool(g.act("withdraw", {"muster": m.id, "tag": MLO})["ok"]))
			queued = Recruiting.queue_at(g, MLO, town).size()
			Season.run(g)
		if Occupation.is_occupied(g, town):
			assert_gt(queued, 0, "precondition: a queue stood there")
			assert_eq(_events(g, "muster_lost").map(func(e: Dictionary) -> int: return e["count"]), [queued], "the queue is lost")
			assert_true(Recruiting.queue_at(g, MLO, town).is_empty())
			for e: Dictionary in _events(g, "district_captured"):
				if e["hex"] == town:
					return e["by"]
			return &""
	return &""


func test_a_walk_in_of_logged_actions_replays_and_saves() -> void:
	var g := _game(SAV)
	assert_eq(_campaign(g, false, "march"), &"walk")
	_replays(g, "walk-in")
	_saves_and_plays_on(g, "walk-in")


func test_a_siege_of_logged_actions_replays_and_saves() -> void:
	var g := _game(SAV)
	assert_eq(_campaign(g, true, "march"), &"siege")
	_replays(g, "siege")
	_saves_and_plays_on(g, "siege")


func test_a_storm_of_logged_actions_replays_and_saves() -> void:
	var g := _game(SAV)
	assert_eq(_campaign(g, true, "storm"), &"storm")
	_replays(g, "storm")
	_saves_and_plays_on(g, "storm")
