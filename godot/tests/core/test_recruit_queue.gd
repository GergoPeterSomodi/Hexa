## The queue (docs/design/recruitment-queue.md sections 5 and 6; task RQ6): `raise` queues, `withdraw` gives everything back,
## the muster step trains one company a settlement a season and puts a ready one in an army that may march at once, and the
## waiting rules (a siege, an enemy army, no room) hold the queue and those behind the company in training. A foreign army
## that is no enemy changes nothing. The developer's muster, the replay, and save and load in every waiting state after real
## queuing. A settlement that changes hands loses its queue (RQ7): test_queue_loss; the barracks requirement (RQ8):
## test_barracks_raise.
extends GutTest

const MLO := &"MLO"
const SAV := &"SAV"
const PIKE := 0
const INFO := {"build": "0.3.0", "name": "Queue", "saved_unix": 1700000000, "play_seconds": 5}

var _dirs: Array[String] = []


func after_each() -> void:
	for dir: String in _dirs:
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_dirs.clear()


# ----- helpers ---------------------------------------------------------------------------------------------------------


## The calm 1480 game as Milan, with money and goods to spare (through the logged developer doors).
func _game() -> Game:
	var g := EconomyFixture.game(MLO, false, true, EconomyFixture.SEED, true, false)
	g.dev_money(MLO, 100000)
	for gid: int in g.defs.goods.size():
		g.dev_goods(MLO, gid, 500)
	g.events.clear()
	return g


## A town or larger of Milan whose six neighbours are land Milan owns, the one with the most people; given a barracks (the
## logged developer door).
func _town(g: Game) -> Vector2i:
	var best := Army.NO_HEX
	var most := -1
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		var hex := g.map.hex_of(i)
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT or int(g.state.level[i]) < 3:
			continue
		var ring := true
		for d: int in 6:
			ring = ring and Territory.owner_tag(g, ImproveRules.neighbour(hex, d)) == MLO
		if ring and int(g.state.people[i]) > most:
			most = int(g.state.people[i])
			best = hex
	ArmyFixture.barracks(g, best)
	return best


## Milan declares war on Savoy through the door (a planted War of WarFixture starts before the first season, so a save of it
## does not load).
func _war(g: Game) -> void:
	assert_true(bool(g.act("declare_war", {"target": SAV, "tag": MLO})["ok"]), "Milan declares war on Savoy")


## A settlement of Milan with walls (a fortress: an enemy army there is besieged by the sieges phase), given a barracks.
func _walled(g: Game) -> Vector2i:
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		var hex := g.map.hex_of(i)
		if int(g.state.main_use[i]) == ImproveRules.SETTLEMENT and Occupation.fortress_level(g, hex) > 0:
			ArmyFixture.barracks(g, hex)
			return hex
	return Army.NO_HEX


## A real siege of `hex` by Savoy: its army on the hex, then the sieges phase.
func _besiege(g: Game, hex: Vector2i) -> void:
	ArmyFixture.army(g, SAV, hex, PIKE, 3)
	Season.run_phase(g, &"sieges")
	assert_not_null(Sieges.at(g, hex), "Savoy besieges %s" % str(hex))


func _raise(g: Game, hex: Vector2i, count: int = 1, tag: StringName = MLO) -> Dictionary:
	return g.act("raise", {"hex": hex, "kind": PIKE, "count": count, "tag": tag})


## The companies of `tag` standing on `hex`.
func _standing(g: Game, tag: StringName, hex: Vector2i) -> int:
	return Armies.units_at(g, tag, hex)


func _dir() -> String:
	var dir := "user://test_recruit_queue_%d_%d" % [Time.get_ticks_usec(), _dirs.size()]
	_dirs.append(dir)
	return dir


## Writes the game, reads it back and writes the loaded one: the loaded game (null when refused), and the two files equal.
func _through_a_file(g: Game) -> Array:
	var first := _dir()
	assert_eq(SaveFile.write(g, "3", INFO, {}, first), "")
	var read := SaveFile.read("3", first)
	assert_eq(read["problem"], "", "the save reads")
	var r := Snapshot.restore(read["body"] as Dictionary, g.map, g.defs)
	assert_eq(r["problem"], "", "the save loads")
	var back := r["game"] as Game
	if back == null:
		return [null, false]
	var second := _dir()
	assert_eq(SaveFile.write(back, "3", INFO, {}, second), "")
	return [back, FileAccess.get_file_as_bytes(SaveFile.path_of("3", first)) == FileAccess.get_file_as_bytes(SaveFile.path_of("3", second))]


## The save loads, is byte-equal written again, has the same digest, and plays one season on as the live game does.
func _saves_and_plays_on(g: Game, label: String) -> void:
	var got := _through_a_file(g)
	var back := got[0] as Game
	assert_not_null(back, "%s: loads" % label)
	if back == null:
		return
	assert_true(bool(got[1]), "%s: byte-equal" % label)
	assert_eq(back.digest(), g.digest(), "%s: the same digest" % label)
	Season.run(g)
	Season.run(back)
	assert_eq(back.digest(), g.digest(), "%s: the loaded game plays on as the live one" % label)


# ----- raise and withdraw ------------------------------------------------------------------------------------------------


func test_a_raise_queues_pays_and_levies_now_and_makes_no_army() -> void:
	var g := _game()
	var town := _town(g)
	var c := Countries.by_tag(g, MLO)
	var ducats := c.treasury
	var iron := c.stock[g.defs.good_id(&"iron")]
	var people := g.state.people.duplicate()
	var v := _raise(g, town, 2)
	assert_true(bool(v["ok"]), str(v))
	assert_eq(v["musters"], [1, 2], "one entry a company, ids from 1")
	assert_eq(g.next_muster_id, 3)
	assert_eq([c.treasury, c.stock[g.defs.good_id(&"iron")]], [ducats - 50, iron - 2], "paid now")
	var taken := 0
	for i: int in people.size():
		taken += people[i] - g.state.people[i]
	assert_eq(taken, 1000, "the men left the people now")
	assert_eq(Recruiting.queued_men(g, MLO), 1000, "and are in the queue")
	assert_eq(Armies.of_country(g, MLO).size(), 0, "a queued company is in no army")
	var m := g.musters[0]
	assert_eq([m.tag, m.hex, m.kind, m.queued_turn, m.seasons_left, m.paid, m.paid_goods], [MLO, town, PIKE, g.turn, 1, 25,
		{"iron": 1}])
	assert_eq(v["ready_turn"], g.turn + 1, "the first is ready next season")


func test_queue_then_withdraw_gives_back_the_money_the_goods_and_the_people() -> void:
	var g := _game()
	var town := _town(g)
	g.dev_people(town, 3000)  # a small town: the ring gives most of the men, so the levy has several sources
	var c := Countries.by_tag(g, MLO)
	var before := [c.treasury, c.stock.duplicate(), g.state.people.duplicate()]
	assert_true(bool(_raise(g, town, 3)["ok"]))
	for m: Muster in g.musters:
		var spots := {}
		for source: Array in m.levy:
			assert_gt(int(source[1]), 0, "no zero share")
			assert_false(spots.has(source[0]), "a source at most once an entry")
			spots[source[0]] = true
		assert_eq(Recruiting.men_of(m), 500, "each entry holds its kind's men")
	assert_gt(g.musters[0].levy.size() + g.musters[1].levy.size() + g.musters[2].levy.size(), 3, "the ring gave men")
	for id: int in [2, 1, 3]:
		assert_true(bool(g.act("withdraw", {"muster": id, "tag": MLO})["ok"]), "withdraw %d" % id)
	assert_eq([c.treasury, c.stock, g.state.people], before, "everything back, each man to the hex he came from")
	assert_true(g.musters.is_empty())


func test_a_withdrawn_man_whose_hex_is_no_longer_yours_goes_to_the_settlement() -> void:
	var g := _game()
	var town := _town(g)
	g.dev_people(town, 2000)
	assert_true(bool(_raise(g, town)["ok"]))
	var m := g.musters[0]
	assert_gt(m.levy.size(), 1, "the ring gave men")
	var far: Vector2i = m.levy[1][0]
	var share := int(m.levy[1][1])
	var given: Array[Vector2i] = [far]
	assert_eq(g.dev_transfer(given, Countries.by_tag(g, SAV).id), 1)
	var far_people := int(g.state.people[g.map.index_of(far)])
	var town_people := int(g.state.people[g.map.index_of(town)])
	assert_true(bool(g.act("withdraw", {"muster": m.id, "tag": MLO})["ok"]))
	assert_eq(int(g.state.people[g.map.index_of(far)]), far_people, "the lost hex gets nobody")
	assert_eq(int(g.state.people[g.map.index_of(town)]), town_people + int(m.levy[0][1]) + share, "they go to the settlement")


func test_the_sixth_company_is_refused_and_the_limit_is_data() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town, 3)["ok"]))
	var v := _raise(g, town, 3)
	assert_eq(v["reason"], "%s has room in the queue for 2 more companies" % Military.hex_text(g, town))
	assert_true(bool(_raise(g, town, 2)["ok"]))
	var digest := g.digest()
	v = _raise(g, town)
	assert_false(bool(v["ok"]))
	assert_eq(v["reason"], "%s has its queue full: 5 of 5 companies" % Military.hex_text(g, town))
	assert_eq(g.digest(), digest, "a refusal changes nothing")
	assert_true(str(TileArmy.of(g, MLO, town)["raise"]["head"]).ends_with(" · queue 5 of 5"), "the head counts the queue")
	assert_true(bool(g.act("withdraw", {"muster": g.musters[4].id, "tag": MLO})["ok"]))
	assert_true(bool(_raise(g, town)["ok"]), "a withdrawal makes room")
	var small := _game()
	small.defs = small.defs.duplicate() as GameDefs
	small.defs.recruit_queue_size = 2
	var at := _town(small)
	assert_true(bool(_raise(small, at, 2)["ok"]))
	assert_false(bool(_raise(small, at)["ok"]), "the limit is GameDefs.recruit_queue_size")
	assert_eq(BarracksView.about(small), "Companies are raised here: up to 2 queued, one ready a season.")


func test_the_queue_is_its_owners_a_foreign_entry_reads_as_none() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town)["ok"]))
	var id := g.musters[0].id
	assert_eq(g.check("withdraw", {"muster": id, "tag": SAV})["reason"], "no queued company %d" % id)
	assert_eq(g.check("withdraw", {"muster": 77, "tag": SAV})["reason"], "no queued company 77", "the same words")
	assert_false(bool(g.check("withdraw", {"muster": "1", "tag": MLO})["ok"]), "an id is a number")


# ----- the muster step --------------------------------------------------------------------------------------------------


func test_a_company_is_ready_exactly_one_season_later_and_may_march_at_once() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town)["ok"]))
	var queued_turn := g.turn
	Season.run(g)
	assert_eq(g.turn, queued_turn + 1)
	assert_true(g.musters.is_empty(), "the company left the queue")
	var armies := Armies.of_country(g, MLO)
	assert_eq(armies.size(), 1, "it stands in a new army")
	var a := armies[0]
	assert_eq([a.hex, a.units.size(), a.units[0].men, a.units[0].kind], [town, 1, 500, PIKE])
	assert_eq(a.points, Allowance.full(g, a), "full move points")
	var goal := ImproveRules.neighbour(town, 0)
	assert_true(bool(g.act("march", {"army": a.id, "goal": goal, "tag": MLO})["ok"]), "it marches")
	assert_eq(a.hex, goal, "and walks at once")


func test_companies_queued_together_train_one_a_season_in_turn() -> void:
	var g := _game()
	var town := _town(g)
	var v := _raise(g, town, 3)
	assert_eq(Recruiting.ready_turn(g, g.musters[2]), g.turn + 3, "the third is ready in the third season")
	assert_eq(v["ready_turn"], g.turn + 1)
	var seen: Array[int] = []
	for n: int in 4:
		Season.run(g)
		seen.append(_standing(g, MLO, town))
	assert_eq(seen, [1, 2, 3, 3] as Array[int], "never two a settlement a season")
	assert_eq(Armies.of_country(g, MLO).size(), 1, "each joins the army standing there")


func test_withdrawing_the_company_in_training_puts_the_next_in_training() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town, 2)["ok"]))
	assert_eq(Recruiting.wait_of(g, g.musters[1]), Recruiting.WAIT_TURN, "the second waits its turn")
	assert_true(bool(g.act("withdraw", {"muster": g.musters[0].id, "tag": MLO})["ok"]))
	assert_eq(Recruiting.wait_of(g, g.musters[0]), Recruiting.WAIT_NONE, "now in training")
	Season.run(g)
	assert_eq(_standing(g, MLO, town), 1, "ready at the coming muster step")


func test_settlements_train_side_by_side() -> void:
	var g := _game()
	var town := _town(g)
	var other := Army.NO_HEX
	for hex: Vector2i in AiKnow.settlements(g, MLO):
		if hex == town:
			continue
		ArmyFixture.barracks(g, hex)
		if bool(g.check("raise", {"hex": hex, "kind": PIKE, "count": 1, "tag": MLO})["ok"]):
			other = hex
			break
	assert_true(bool(_raise(g, town)["ok"]) and bool(_raise(g, other)["ok"]))
	Recruiting.season(g)
	assert_eq([_standing(g, MLO, town), _standing(g, MLO, other)], [1, 1], "one a settlement, both in one step")


func test_an_enemy_army_holds_the_queue_and_withdrawing_is_allowed() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town, 2)["ok"]))
	_war(g)
	var enemy := ArmyFixture.army(g, SAV, town, PIKE, 1)
	assert_eq(Recruiting.halt_of(g, MLO, town), Recruiting.WAIT_ENEMY)
	Recruiting.season(g)
	assert_eq([g.musters[0].seasons_left, _standing(g, MLO, town)], [1, 0], "no countdown, nothing ready")
	assert_eq(_raise(g, town)["reason"], "an enemy army stands at %s: nothing can be queued" % Military.hex_text(g, town))
	assert_true(bool(g.check("withdraw", {"muster": g.musters[1].id, "tag": MLO})["ok"]), "withdrawing is allowed")
	Armies.remove(g, enemy)
	Recruiting.season(g)
	assert_eq(_standing(g, MLO, town), 1, "it goes on when the enemy has gone")


func test_a_foreign_army_that_is_no_enemy_changes_nothing() -> void:
	var g := _game()
	var town := _town(g)
	ArmyFixture.army(g, SAV, town, PIKE, 1)
	assert_true(bool(_raise(g, town)["ok"]), "it may be queued")
	assert_eq(Recruiting.halt_of(g, MLO, town), Recruiting.WAIT_NONE)
	Recruiting.season(g)
	assert_eq(_standing(g, MLO, town), 1, "and is ready")


func test_a_siege_holds_the_queue() -> void:
	var g := _game()
	var town := _walled(g)
	assert_true(bool(_raise(g, town)["ok"]))
	_war(g)
	_besiege(g, town)
	assert_eq(Recruiting.halt_of(g, MLO, town), Recruiting.WAIT_SIEGE, "the siege is named first")
	Recruiting.season(g)
	assert_eq([g.musters[0].seasons_left, _standing(g, MLO, town)], [1, 0], "no countdown under siege")
	assert_eq(_raise(g, town)["reason"], "%s is besieged: nothing can be queued" % Military.hex_text(g, town))
	assert_true(bool(g.check("withdraw", {"muster": g.musters[0].id, "tag": MLO})["ok"]), "withdrawing under siege")
	_saves_and_plays_on(g, "under siege")


func test_a_ready_company_with_no_room_holds_its_place_and_those_behind_wait() -> void:
	var g := _game()
	var town := _town(g)
	var full := ArmyFixture.army(g, MLO, town, PIKE, g.defs.stack_limit)
	assert_true(bool(_raise(g, town, 2)["ok"]), "room on the hex is not asked when queuing")
	Recruiting.season(g)
	assert_eq([g.musters[0].seasons_left, g.musters[1].seasons_left], [0, 1], "ready, and the one behind did not train")
	assert_eq(Recruiting.wait_of(g, g.musters[0]), Recruiting.WAIT_ROOM)
	Recruiting.season(g)
	assert_eq([g.musters.size(), g.musters[1].seasons_left], [2, 1], "still held, still not training")
	_saves_and_plays_on(g, "no room")
	var ids := PackedInt32Array([full.units[0].id, full.units[1].id])
	Armies.remove_units(g, full, ids)
	Recruiting.season(g)
	assert_eq([g.musters.size(), g.musters[0].seasons_left], [1, 1], "the ready one stands; the next is in training now")
	Recruiting.season(g)
	assert_true(g.musters.is_empty(), "and stands a season later")


func test_a_company_joins_a_standing_army_not_a_marching_one() -> void:
	var g := _game()
	var town := _town(g)
	var marching := ArmyFixture.army(g, MLO, town, PIKE, 1)
	Armies.set_order(g, marching, Army.ORDER_MARCH, ImproveRules.neighbour(town, 1), PackedInt32Array())
	var storming := ArmyFixture.army(g, MLO, town, PIKE, 1)
	Armies.set_order(g, storming, Army.ORDER_STORM, ImproveRules.neighbour(town, 2), PackedInt32Array())
	var holding := ArmyFixture.army(g, MLO, town, PIKE, 1)
	assert_true(bool(_raise(g, town)["ok"]))
	Recruiting.season(g)
	assert_eq([marching.units.size(), storming.units.size(), holding.units.size()], [1, 1, 2],
		"the first army that neither marches nor storms takes it")


## RQ9 (recruitment-queue.md 5.3): an army that receives a company is not frozen: it marches in the player's next turn.
func test_an_army_that_receives_a_company_marches_at_once() -> void:
	var g := _game()
	var town := _town(g)
	var standing := ArmyFixture.army(g, MLO, town, PIKE, 1)
	assert_true(bool(_raise(g, town)["ok"]))
	Season.run(g)
	assert_eq([standing.units.size(), standing.points], [2, Allowance.full(g, standing)], "it joined, with its points")
	assert_eq(standing.units[1].raised_turn, g.turn - 1)
	var goal := ImproveRules.neighbour(town, 0)
	var res := g.act("march", {"army": standing.id, "goal": goal, "tag": MLO})
	assert_true(bool(res["ok"]), str(res.get("reason", "")))
	assert_eq(standing.hex, goal, "it walks at once")


# ----- the developer's muster, the replay, the saves --------------------------------------------------------------------


func test_the_developers_muster_finishes_now_is_logged_and_replays() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town, 3)["ok"]))
	var placed := g.dev_muster([2, 3, 2, 99] as Array[int])
	assert_eq(placed, [2, 3] as Array[int], "the named ones, once each; an unknown id is skipped")
	assert_eq(g.action_log.back(), {"turn": g.turn, "action": "dev_muster", "args": {"ids": [2, 3]}})
	var a := Armies.of_country(g, MLO)[0]
	assert_eq([a.units.size(), a.points], [2, 0], "no move points this season: it waits")
	assert_eq(g.dev_muster([] as Array[int]), [] as Array[int])
	assert_true(bool(g.act("withdraw", {"muster": 1, "tag": MLO})["ok"]))
	Season.run(g)
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_eq(again.digest(), g.digest(), "the replay gives the same game")


func test_the_developers_muster_stops_an_army_it_joins() -> void:
	var g := _game()
	var town := _town(g)
	var standing := ArmyFixture.army(g, MLO, town, PIKE, 1)
	Armies.set_points(g, standing, Allowance.full(g, standing))
	assert_gt(standing.points, 0)
	assert_true(bool(_raise(g, town)["ok"]))
	g.dev_muster([g.musters[0].id] as Array[int])
	assert_eq([standing.units.size(), standing.points], [2, 0], "it waits this season")


func test_the_developers_muster_leaves_a_company_it_cannot_place() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town)["ok"]))
	var ids := [g.musters[0].id] as Array[int]
	var guest := ArmyFixture.army(g, SAV, town, PIKE, 1)
	assert_eq(g.dev_muster(ids), [] as Array[int], "another country's army on the hex, an enemy or not")
	Armies.remove(g, guest)
	assert_eq(g.dev_muster(ids), ids, "with nothing in the way")


func test_a_played_game_with_queues_replays_equal() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town, 4)["ok"]))
	Season.run(g)
	assert_true(bool(g.act("withdraw", {"muster": 3, "tag": MLO})["ok"]))
	Season.run(g)
	assert_true(bool(_raise(g, town)["ok"]))
	Season.run(g)
	Season.run(g)
	assert_eq(_standing(g, MLO, town), 4)
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_eq(again.digest(), g.digest())


func test_saves_after_real_queuing_load_in_every_waiting_state() -> void:
	var g := _game()
	var town := _town(g)
	assert_true(bool(_raise(g, town, 3)["ok"]))
	_saves_and_plays_on(g, "training and waiting its turn")
	_war(g)
	ArmyFixture.army(g, SAV, town, PIKE, 1)
	assert_eq(Recruiting.halt_of(g, MLO, town), Recruiting.WAIT_ENEMY)
	_saves_and_plays_on(g, "an enemy army")


## Every country queues and withdraws at random for twenty seasons, a queued settlement now and then given to another country
## (its queue is lost, RQ7): every invariant of the soak holds each season (the men identity counts the queue as a third
## place and a lost queue's men, the saves load), no entry stands on land its country does not hold, and every queue that
## does not wait trains.
func test_random_queuing_and_withdrawing_keep_every_invariant() -> void:
	var g := _game()
	var luck := Rng.new()
	luck.seed_with(1480)
	var extra: Array[String] = ["withdraw"]
	var seen := {"raise": 0, "withdraw": 0, "ready": 0, "lost": 0}
	for season: int in 20:
		g.events.clear()
		var before := Invariants.before(g)  # before the acts: the identity covers the queuing and the withdrawals too
		for c: Country in g.countries:
			for _n: int in 12:
				var pick: Dictionary = RandomPlayer.next(g, c.tag, luck, false, false, extra)
				var action := str(pick["action"])
				if (action == "raise" or action == "withdraw") and bool(g.act(action, pick["args"])["ok"]):
					seen[action] = int(seen[action]) + 1
		# A settlement with no army on it: the developer's transfer sends none home, and an army may not stay on closed land.
		var open := g.musters.filter(func(m: Muster) -> bool: return Armies.at(g, m.hex).is_empty())
		if season % 2 == 0 and not open.is_empty():  # often: queues stand at the barracks alone, many with an army (RQ8)
			var taken := open[0] as Muster
			g.dev_transfer([taken.hex] as Array[Vector2i], Countries.by_tag(g, SAV if taken.tag != SAV else MLO).id)
		Season.run(g)
		for e: Dictionary in g.events:
			if str(e.get("kind", "")) == "army_raised":
				seen["ready"] = int(seen["ready"]) + 1
			if str(e.get("kind", "")) == "muster_lost":
				seen["lost"] = int(seen["lost"]) + 1
		var unheld := g.musters.filter(func(m: Muster) -> bool: return not Recruiting.holds(g, m.tag, m.hex))
		assert_eq(unheld.size(), 0, "no entry on land its country does not hold, season %d" % season)
		var lines := Invariants.check(g, before, {"reload": season % 5 == 4})
		assert_eq(lines, PackedStringArray(), "season %d" % season)
		for m: Muster in g.musters:
			if Recruiting.halt_of(g, m.tag, m.hex) == Recruiting.WAIT_NONE and Recruiting.queue_at(g, m.tag, m.hex)[0] == m:
				assert_lte(m.seasons_left, 1, "a queue that does not wait trains: entry %d" % m.id)
	assert_gt(int(seen["raise"]), 10, str(seen))
	assert_gt(int(seen["withdraw"]), 3, str(seen))
	assert_gt(int(seen["ready"]), 10, str(seen))
	assert_gt(int(seen["lost"]), 1, str(seen))


## Queuing and withdrawing tell the owner (the shell refreshes the money and the queue on them; the log and the report) and
## no one else: the owner is the only witness.
func test_queuing_and_withdrawing_send_the_owners_own_events() -> void:
	var g := _game()
	var town := _town(g)
	g.events.clear()
	assert_true(bool(_raise(g, town, 2)["ok"]))
	var queued: Dictionary = g.events.back()
	assert_eq([queued["kind"], queued["tag"], queued["hex"], queued["musters"], queued["count"], queued["men"], queued["ducats"]],
		["muster_queued", MLO, town, [1, 2], 2, 1000, 50])
	assert_eq(queued.get("witnesses"), PackedStringArray(["MLO"]), "no one else is told")
	assert_true(bool(g.act("withdraw", {"muster": 2, "tag": MLO})["ok"]))
	var withdrawn: Dictionary = g.events.back()
	assert_eq([withdrawn["kind"], withdrawn["muster"], withdrawn["men"], withdrawn["ducats"], withdrawn["goods"]],
		["muster_withdrawn", 2, 500, 25, {"iron": 1}])
	assert_eq(withdrawn.get("witnesses"), PackedStringArray(["MLO"]))
