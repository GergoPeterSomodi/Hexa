## The men properties (docs/architecture/m6-build-spec.md 9, done-when 4 and 6; 5.0 R1): 40 seasons of the 1480 scenario with the
## RandomPlayer for every country (raises, marches, halts, splits, merges, disbands) and weather drawn. Every season, every
## country: the change of its people plus its men under arms plus its garrisons equals its closed flows other than raised,
## returned and garrisoned, less the men lost by armies (starved, battle) and the garrison men a capture books lost (M7 4.11,
## 4.20), less a lost queue's men who left the country (to another's land, or nowhere) and plus those another country's lost
## queue brought to its land (RQ7); the men under arms move by the raised people less the returned ones that were its own,
## less the army and queue losses. A season in which a peace
## moved an owner's land checks the world only (its people moved with the land). The world's change is the sum of the countries'. Each walk spends no more move points than its
## slowest unit has (or is a single step), crosses no closed pass or blocked edge, and enters only land open to its
## country; at a season's end no army is over the stack limit, no hex holds another country's army, no store is below zero,
## no company or army is empty, and fed is never over its full 1,000.
extends GutTest

const SEASONS := 40
const SEED := 1480
const PLAYER_TURNS := 10
## The actions added to the random player's list (issue 497): withdrawals are picked too, so the walks of a retreat are seen.
const EXTRA_ACTIONS: Array[String] = ["withdraw"]

var _luck: Rng = null
var _seen := {}
## The countries that raised companies this season (a window's raised people then are not a refill's alone).
var _raised_tags := {}
## The countries that fought a battle this season: a defending garrison's killed men are in the defender side's killed count
## (not the armies' alone), so only the total identity holds for them.
var _fought := {}
## The walks made at once (inside a door call), each judged for open land when it was made (see _door).
var _at_once: Array[Dictionary] = []


func before_each() -> void:
	_luck = Rng.new()
	_luck.seed_with(SEED)
	_seen = {"raised": 0, "disbanded": 0, "marched": 0, "walks": 0, "starved": 0, "split": 0, "merged": 0,
		"continued": 0, "refused": 0, "single_steps": 0, "refill_windows": 0}
	_raised_tags = {}


## Each country's people on its land, its men under arms with those of its queue (RQ6: queued men are in neither the people
## nor an army; the raised flow takes them from the people at queuing, the muster step moves them into an army) and its
## garrisons: {tag: [people, men, garrison]}.
func _census(g: Game) -> Dictionary:
	var out := {}
	for c: Country in g.countries:
		var people := 0
		var garrison := 0
		for i: int in Territory.districts(g, c.id):
			people += int(g.state.people[i])
			garrison += int(g.state.garrison[i])
		out[c.tag] = [people, Armies.men_of_country(g, c.tag) + Recruiting.queued_men(g, c.tag), garrison]
	return out


## The season's hunger: {tag: the men its armies lost (army_starved)}. Counts the events.
func _starved(g: Game) -> Dictionary:
	var out := {}
	for e: Dictionary in g.events:
		if str(e.get("kind", "")) == "army_starved":
			_seen["starved"] = int(_seen.get("starved", 0)) + 1
			var tag := StringName(str(e["tag"]))
			out[tag] = int(out.get(tag, 0)) + int(e["lost"])
	return out


## Adds the season's battle losses to `lost` (by tag): each side's killed and wounded men, less the wounded who came back
## (to the side of the company that fought, a company gone since included). Counts the battles.
func _battle_losses(g: Game, season: int, lost: Dictionary) -> void:
	for r: BattleRecord in g.battle_records:
		if r.turn != season:
			continue
		_seen["battles"] = int(_seen.get("battles", 0)) + 1
		var sides: Array[StringName] = [r.attacker, r.defender]
		_fought[r.attacker] = true
		_fought[r.defender] = true
		var back := r.returned_by_side()
		for side: int in 2:
			var men := int(r.end["killed"][side]) + int(r.end["wounded_total"][side]) - back[side]
			lost[sides[side]] = int(lost.get(sides[side], 0)) + men


## The season's war events: counts of the declarations, peaces and battles, and the garrison men each owner's captures booked
## lost (the district_captured events, by the owner).
func _war_events(g: Game) -> Dictionary:
	var out := {}
	for e: Dictionary in g.events:
		var kind := str(e.get("kind", ""))
		if kind == "war_declared" or kind == "peace_made":
			_seen[kind] = int(_seen.get(kind, 0)) + 1
		if kind == "district_captured":
			var t := StringName(str(e.get("owner", "")))
			out[t] = int(out.get(t, 0)) + int(e.get("garrison_lost", 0))
	return out


## The season's lost queues (muster_lost): {gone: {tag: its men who left the country, to another's land or nowhere},
## came: {tag: the men another country's lost queue brought to its land}}.
func _queue_losses(g: Game) -> Dictionary:
	var gone := {}
	var came := {}
	for e: Dictionary in g.events:
		if str(e.get("kind", "")) != "muster_lost":
			continue
		var t := StringName(str(e["tag"]))
		var left := int(e["lost"])
		var abroad: Dictionary = e["abroad"]
		for other: Variant in abroad:
			var to := StringName(str(other))
			left += int(abroad[other])
			came[to] = int(came.get(to, 0)) + int(abroad[other])
		gone[t] = int(gone.get(t, 0)) + left
	return {"gone": gone, "came": came}


## A few random actions for every country (the player's first), as the door takes them.
func _act_all(g: Game) -> void:
	for c: Country in g.countries:
		for _t: int in PLAYER_TURNS:
			var pick: Dictionary = RandomPlayer.next(g, c.tag, _luck, false, false, EXTRA_ACTIONS)
			var action: String = str(pick["action"])
			var logged := g.action_log.size()
			var verdict: Dictionary = _door(g, action, pick["args"])
			if not bool(verdict["ok"]):
				_seen["refused"] += 1
				continue
			assert_gt(g.action_log.size(), logged, "an accepted action is logged")
			if action == "raise":
				_raised_tags[StringName(str(pick["args"]["tag"]))] = true
			_count(action)


## One door call of the test. A walk the call makes at once (a march, a continue, a storm: moves in the month) is judged for
## open land now, when it is made: a peace made later in the season shuts the land only after the walk. The walk is then
## marked, and the season's check does not judge it again (_check_walks).
func _door(g: Game, action: String, args: Dictionary) -> Dictionary:
	var first := g.events.size()
	var verdict: Dictionary = g.act(action, args)
	for k: int in range(first, g.events.size()):
		var e: Dictionary = g.events[k]
		if str(e.get("kind", "")) != "unit_moved" or str(e.get("why", "")) == "retreat":
			continue
		var tag := StringName(str(e["tag"]))
		var path: Array = e["path"]
		for h: int in range(1, path.size()):
			assert_true(Movement.open_to(g, tag, path[h] as Vector2i),
				"the land is open to the country as the walk is made, army %d" % int(e["army"]))
		_at_once.append(e)
	return verdict


func _count(action: String) -> void:
	match action:
		"raise":
			_seen["raised"] += 1
		"disband":
			_seen["disbanded"] += 1
		"march":
			_seen["marched"] += 1
		"split_army":
			_seen["split"] += 1
		"merge_armies":
			_seen["merged"] += 1
		"continue_march":
			_seen["continued"] += 1


## The walks of this season (its unit_moved events) against the rules of their kind (_walk_faults): each walk has no fault.
func _check_walks(g: Game, budgets: Dictionary, season: int, winter: bool) -> void:
	var steps := StepCosts.of(g.map, g.defs)
	for e: Dictionary in g.events:
		if str(e.get("kind", "")) != "unit_moved":
			continue
		_seen["walks"] += 1
		var label := "army %d, season %d" % [int(e["army"]), season]
		if str(e.get("why", "")) == "retreat":
			_seen["retreats"] = int(_seen.get("retreats", 0)) + 1
		elif (e["path"] as Array).size() == 2:
			_seen["single_steps"] += 1  # the first step may cost more than the points (walk_season): one step only
		var faults := _walk_faults(g, e, budgets, steps, season, winter)
		assert_true(faults.is_empty(), "%s: %s" % [label, ", ".join(faults)])


## What is wrong with one walk of the season, by the rules of its kind; empty when it is right. A march: no closed or blocked
## edge; the land entered is open to its country (unless a peace later in the season shut it, or the walk was judged when it
## was made, _door); a wade is a leg's first step only; the move points cover it (unless it is one step). The End-turn leg
## (moves-build-spec.md R22a) walks in the next season's rules (its ticks pass NEXT_LEG_TICK). A retreat: _retreat_faults.
func _walk_faults(g: Game, e: Dictionary, budgets: Dictionary, steps: StepCosts, season: int, winter: bool) -> PackedStringArray:
	if str(e.get("why", "")) == "retreat":  # a beaten side's walk is no march (4.6, the end): its own rules
		return _retreat_faults(g, e, steps, season)
	var faults := PackedStringArray()
	var path: Array = e["path"]
	var army_id := int(e["army"])
	var tag := StringName(str(e["tag"]))
	var ticks := e.get("ticks", PackedInt32Array()) as PackedInt32Array
	var rules := Calendar.is_winter(season + 1) if not ticks.is_empty() and ticks[0] > MovementPhase.NEXT_LEG_TICK else winter
	var spent := 0
	for k: int in path.size() - 1:
		var here := path[k] as Vector2i
		var there := path[k + 1] as Vector2i
		var d := Movement.direction(g.map, g.map.index_of(here), g.map.index_of(there))
		if d == -1:
			faults.append("the path does not step to a neighbour")
			continue
		var cost := steps.cost(g.map.index_of(here), d, rules)
		if cost == StepCosts.CLOSED:
			faults.append("a closed pass is crossed")
		if cost == StepCosts.BLOCKED:
			faults.append("a blocked edge is crossed")
		if not _judged_at_once(e) and not _peace_after(g, e, tag, Territory.owner_tag(g, there)):
			if not Movement.open_to(g, tag, there):
				faults.append("the land is not open to the country")
		if cost == StepCosts.WADE:
			if k != 0:
				faults.append("a wade is not the leg's first step")
		else:
			spent += cost
	if path.size() > 2 and spent > int(budgets.get(army_id, 0)):
		faults.append("more move points than the slowest unit has")
	return faults


## What is wrong with a retreat (battle_end's walk) against m7 4.6 (the end): at most retreat_range steps; no blocked, closed or
## wade edge at any step (a fleeing army does not wade a large river, in either season); it ends on land open to its country
## (a peace later in the season shuts it again, as for a march). The move points and the wade-first rule are a march's, not a
## retreat's, and the steps need not be open land (a side trapped at home walks through neutral land). The rules are the
## season's: the battles of a season are fought before the calendar moves the turn on (BattleRetreat reads game.turn then).
func _retreat_faults(g: Game, walk: Dictionary, steps: StepCosts, season: int) -> PackedStringArray:
	var faults := PackedStringArray()
	var path: Array = walk["path"]
	var tag := StringName(str(walk["tag"]))
	var war: WarDef = g.defs.war
	var winter := Calendar.is_winter(season)
	if path.size() - 1 > war.retreat_range:
		faults.append("more than retreat_range steps")
	for k: int in path.size() - 1:
		var here := path[k] as Vector2i
		var there := path[k + 1] as Vector2i
		var d := Movement.direction(g.map, g.map.index_of(here), g.map.index_of(there))
		if d == -1:
			faults.append("the retreat does not step to a neighbour")
			continue
		var cost := steps.cost(g.map.index_of(here), d, winter)
		if cost == StepCosts.CLOSED:
			faults.append("a retreat crosses a closed pass")
		if cost == StepCosts.BLOCKED:
			faults.append("a retreat crosses a blocked edge")
		if cost == StepCosts.WADE:
			faults.append("a retreat wades a river")
	var end := path.back() as Vector2i
	if not _peace_after(g, walk, tag, Territory.owner_tag(g, end)) and not Movement.open_to(g, tag, end):
		faults.append("a retreat ends on land not open to its country")
	return faults


## Whether the walk was made at once (judged by _door when it was made).
func _judged_at_once(walk: Dictionary) -> bool:
	for x: Dictionary in _at_once:
		if is_same(x, walk):
			return true
	return false


## Whether the season's events hold a peace between the two countries after the walk (the walks are checked at the season's
## end: land a country entered while at war is closed to it once the peace is made).
func _peace_after(g: Game, walk: Dictionary, a: StringName, b: StringName) -> bool:
	var seen := false
	for x: Dictionary in g.events:
		if is_same(x, walk):
			seen = true
		elif seen and str(x.get("kind", "")) == "peace_made":
			var pair := [StringName(str(x.get("tag", ""))), StringName(str(x.get("target", "")))]
			if a in pair and b in pair:
				return true
	return false


## The identity and the state at the end of a season. `pre` is the census before the actions, `post` after the season,
## `lost` the men each country lost to hunger and in battle this season, `queues` the lost queues' men (_queue_losses),
## `planted` a person added behind the door (P only).
func _check_season(g: Game, season: int, pre: Dictionary, post: Dictionary, lost: Dictionary, garrison_lost: Dictionary,
		queues: Dictionary, moved: bool, open_before: Dictionary, open_after: Dictionary) -> void:
	var world_change := 0
	var world_flows := 0
	for c: Country in g.countries:
		var label := "%s, season %d" % [c.tag, season]
		var closed := c.people_closed["flows"] as PackedInt32Array
		assert_eq(int(c.people_closed["turn"]), season, "the closed flows are of this season, " + label)
		# The season's window: what closed at its stats phase, less what was open before its actions (booked after the
		# last close: the refill of the season before, in its ready_units), plus what is open after the season (this
		# season's refill and vision). The refill runs after the calendar, so its flows close with the next season.
		var window := PackedInt32Array()
		var before: PackedInt32Array = open_before[c.tag]
		var after: PackedInt32Array = open_after[c.tag]
		for f: int in closed.size():
			window.append(closed[f] - before[f] + after[f])
		var raised := int(window[People.FLOWS.find(&"raised")])
		var returned := int(window[People.FLOWS.find(&"returned")])
		var garrisoned := int(window[People.FLOWS.find(&"garrisoned")])
		var rest := 0
		for f: int in window:
			rest += f
		rest -= raised + returned + garrisoned  # moves between people, men and garrisons: none leaves the country
		var men_lost := int(lost.get(c.tag, 0))  # the armies' losses: starved and in battle
		var fort_lost := int(garrison_lost.get(c.tag, 0))  # a capture books its garrison's men lost
		var queue_lost := int((queues["gone"] as Dictionary).get(c.tag, 0))  # its lost queues' men who left the country
		var arrived := int((queues["came"] as Dictionary).get(c.tag, 0))  # booked `returned` here, from another's queue
		var dp := int(post[c.tag][0]) - int(pre[c.tag][0])
		var dm := int(post[c.tag][1]) - int(pre[c.tag][1])
		var dg := int(post[c.tag][2]) - int(pre[c.tag][2])
		if not moved:
			assert_eq(dp + dm + dg, rest - men_lost - fort_lost - queue_lost + arrived,
				"people, men and garrisons change by the flows less the losses, " + label)
			# The men-under-arms split holds where no garrison moved and no battle was fought (a garrison's levy or regrowth is
			# not a flow of the men; the total above holds in every season).
			if not _fought.has(c.tag) and dg == 0:
				assert_eq(dm, -(raised + returned - arrived) - men_lost - queue_lost,
					"the men under arms move by the raised and returned people, less losses, " + label)
		world_change += dp + dm + dg
		world_flows += rest - men_lost - fort_lost - queue_lost + arrived
		for stock: int in c.stock:
			assert_gte(stock, 0, "no store below zero, " + label)
		assert_lte(c.food_fed, 1000, "fed is never over the full, " + label)
	assert_eq(world_change, world_flows, "the world's change is the sum over the countries, season %d" % season)
	for a: Army in g.armies:
		var label := "army %d, season %d" % [a.id, season]
		assert_gt(a.units.size(), 0, "no empty army, " + label)
		for u: Unit in a.units:
			assert_gt(u.men, 0, "no company without men, " + label)
		assert_lte(Armies.units_at(g, a.tag, a.hex), Military.stack_limit(g, a.tag), "no army over the stack limit, " + label)
		for other: Army in Armies.at(g, a.hex):
			assert_eq(other.tag, a.tag, "no hex shared with another country's army, " + label)


## Each country's open people flows now (what the season has booked since its last close): {tag: PackedInt32Array}.
func _open_flows(g: Game) -> Dictionary:
	var out := {}
	for c: Country in g.countries:
		out[c.tag] = c.people_flows.duplicate()
	return out


## Every halted march (no order, its goal kept) is told to go on, through the door; a refusal is taken as it is. Fair warning
## (moves-build-spec.md R73) changed the run, and the random player's own picks no longer hit a halted army in these seasons.
func _continue_halted(g: Game) -> void:
	for a: Army in g.armies.duplicate():
		if a.order != Army.ORDER_NONE or a.goal == Army.NO_HEX or Armies.by_id(g, a.id) == null:
			continue
		if bool(_door(g, "continue_march", {"army": a.id, "tag": a.tag})["ok"]):
			_count("continue_march")


## Every army that holds (it arrived, or never marched) is sent to a land hex of its country two to three hexes off, now
## and then (the order goes through the door; a refusal is taken as it is).
func _remarch(g: Game) -> void:
	for a: Army in g.armies.duplicate():
		if a.order != Army.ORDER_HOLD and a.order != Army.ORDER_NONE:
			continue
		if _luck.randi_range(0, 1) != 0:
			continue
		var land := Territory.districts(g, Countries.by_tag(g, a.tag).id)
		for _t: int in 6:
			if land.is_empty():
				break
			var goal := g.map.hex_of(land[_luck.randi_range(0, land.size() - 1)])
			var d := ImproveRules.hex_distance(goal, a.hex)
			if d < 2 or d > 3:
				continue
			if bool(_door(g, "march", {"army": a.id, "goal": goal, "tag": a.tag})["ok"]):
				_seen["marched"] += 1
				break


func _run(g: Game) -> void:
	for season: int in SEASONS:
		var pre := _census(g)
		var owners_before := g.state.owner.duplicate()
		var open_before := _open_flows(g)
		_raised_tags.clear()
		_fought.clear()
		# Moves in the month (moves-build-spec.md R1, R17; MV4): a march walks (and may fight) in its act, so the season's events
		# are gathered from before the actions: the at-once walks are checked with the phase's.
		g.events.clear()
		_at_once.clear()
		var budgets_before := {}
		for a: Army in g.armies:
			budgets_before[a.id] = Movement.mp_of(g, a)
		_act_all(g)
		if not g.wars.is_empty():
			_seen["war_seasons"] = int(_seen.get("war_seasons", 0)) + 1
		_continue_halted(g)
		_remarch(g)
		# Every third season the country's food is gone before the supply phase (which runs before production): its armies
		# on its land go hungry (a rig through the door, logged; a dev transfer, like the rest of the tests' rigs).
		if season % 3 == 2:
			for good: String in ["grain", "fish"]:
				var id := g.defs.good_id(StringName(good))
				g.dev_goods(ArmyFixture.TAG, id, -Countries.by_tag(g, ArmyFixture.TAG).stock[id])
		# The walk budget is the slowest unit's move points as the phase will read them: after the actions.
		var budgets := budgets_before.duplicate()  # moves in the month: an army that walked in its act may be merged or split since
		for a: Army in g.armies:
			budgets[a.id] = maxi(int(budgets.get(a.id, 0)), Movement.mp_of(g, a))
		var ended := g.turn
		var winter := Movement.winter_now(g)  # read before the season: the calendar moves the turn on
		assert_true(bool(Season.run(g)["ok"]), "the season ends")
		var lost := _starved(g)
		_battle_losses(g, ended, lost)
		_check_walks(g, budgets, ended, winter)
		var moved := g.state.owner != owners_before
		_check_season(g, ended, pre, _census(g), lost, _war_events(g), _queue_losses(g), moved, open_before, _open_flows(g))
		for c: Country in g.countries:
			var closed := c.people_closed["flows"] as PackedInt32Array
			var window_raised := int(closed[People.FLOWS.find(&"raised")]) - int(open_before[c.tag][People.FLOWS.find(&"raised")]) + int(_open_flows(g)[c.tag][People.FLOWS.find(&"raised")])
			if window_raised < 0 and not _raised_tags.has(c.tag):
				_seen["refill_windows"] += 1


## The 1480 game as Genoa with real weather and people, and three armies of its own to start with (the raises of the
## random player are rare on random hexes): two on one town (a split and a merge can be made there), one on other land.
## Their companies are damaged (a rig before the first census: 300 men lost to nothing, not a flow), so the ready_units
## refill has men to bring back from the people of the town.
func _seeded_game() -> Game:
	var g := EconomyFixture.game(&"GEN", false, false, SEED, false)
	var town := ArmyFixture.find_town(g)
	ArmyFixture.town(g, town)
	var first := ArmyFixture.army(g, ArmyFixture.TAG, town, 0, 3)
	var second := ArmyFixture.army(g, ArmyFixture.TAG, town, 0, 2)
	var far := ArmyFixture.army(g, ArmyFixture.TAG, g.map.hex_of(Territory.districts(g, ArmyFixture.id_of(g, ArmyFixture.TAG))[0]), 0, 2)
	for a: Army in [first, second, far]:
		Armies.lose_men(g, a, 300, &"rig")
	return g


func test_forty_seasons_every_country_conserves_its_men_and_its_people() -> void:
	var g := _seeded_game()
	_run(g)
	assert_eq(g.turn, SEASONS + 1)
	# The random players make wars in the forty seasons (M7 B13): the identity below covers them. No battle is fought here yet:
	# the random player orders no attack (its war actions are B12's); the battle rows wait for that.
	assert_gt(int(_seen.get("war_seasons", 0)), 0, "a war stood in some season: %s" % str(_seen))
	assert_gt(int(_seen["raised"]), 3, "companies were queued: %s" % str(_seen))
	assert_gt(int(_seen["marched"]), 3, "armies were ordered on the march")
	assert_gt(int(_seen["walks"]), 3, "armies walked")
	assert_gt(int(_seen["disbanded"]), 0, "armies were disbanded")
	assert_gt(int(_seen["split"]) + int(_seen["merged"]), 0, "armies were split or merged")
	assert_gt(int(_seen["continued"]), 0, "a halted march continued (a player halt keeps its goal)")
	assert_gt(int(_seen.get("retreats", 0)), 0, "a beaten side retreated: its walk met the retreat rules")
	# The refill is pinned by the deterministic tests below (a fixed seed, no random actions): this counter depends on the
	# random stream, and a country that raised companies that season is not counted.
	assert_gt(int(_seen["starved"]), 0, "an army went hungry with its country's stores empty")


func test_p_one_person_from_nowhere_breaks_the_identity() -> void:
	# The identity is exact: a person added behind the door is seen in the census (the check's own proof).
	var g := EconomyFixture.game(&"GEN", false, true, SEED, false)
	var c := Countries.by_tag(g, &"GEN")
	var pre := _census(g)
	var land := Territory.districts(g, c.id)
	g.state.people[land[0]] += 1
	Season.run(g)
	var closed := c.people_closed["flows"] as PackedInt32Array
	var rest := 0
	for f: int in closed:
		rest += f
	rest -= int(closed[People.FLOWS.find(&"raised")]) + int(closed[People.FLOWS.find(&"returned")])
	var post := _census(g)
	var change: int = int(post[c.tag][0]) + int(post[c.tag][1]) - int(pre[c.tag][0]) - int(pre[c.tag][1])
	assert_ne(change, rest, "one person from nowhere is seen: the change is not the flows")


## The identity's queue terms on a case the random seasons do not reach: a settlement taken while one of its queue's source
## hexes is another country's. Genoa's men on that land are its loss and that country's gain.
func test_a_lost_queue_with_men_on_foreign_land_keeps_the_identity() -> void:
	var g := EconomyFixture.game(&"GEN", false, true, SEED, false)
	var standing := Occupation.standing(g)
	var town := Army.NO_HEX
	for i: int in Territory.districts(g, ArmyFixture.id_of(g, ArmyFixture.TAG)):
		if Occupation.area_state(g, g.map.hex_of(i), standing) == &"open":
			town = g.map.hex_of(i)
			break
	assert_ne(town, Army.NO_HEX, "precondition: land a walk-in may take")
	ArmyFixture.town(g, town, 2, 1000)  # few people: the ring gives men too
	ArmyFixture.barracks(g, town)
	assert_true(bool(g.act("raise", {"hex": town, "kind": 0, "count": 2, "tag": ArmyFixture.TAG})["ok"]))
	var sources: Array[Vector2i] = []
	for source: Array in g.musters[0].levy + g.musters[1].levy:
		if source[0] != town:
			sources.append(source[0])
	assert_gt(sources.size(), 0, "precondition: the ring gave men")
	var enemy := WarFixture.neighbour_of(g, ArmyFixture.TAG)
	assert_eq(g.dev_transfer([sources[0]] as Array[Vector2i], ArmyFixture.id_of(g, enemy)), 1)
	WarFixture.at_war(g, enemy, ArmyFixture.TAG)
	ArmyFixture.army(g, enemy, town, 0, 2)
	g.events.clear()
	var pre := _census(g)
	var open_before := _open_flows(g)
	var ended := g.turn
	assert_true(bool(Season.run(g)["ok"]), "the season ends")
	var queues := _queue_losses(g)
	assert_gt(int((queues["came"] as Dictionary).get(enemy, 0)), 0, "precondition: men came to the enemy's land")
	var lost := _starved(g)  # the enemy's army goes hungry on its way: an army loss like any other
	_battle_losses(g, ended, lost)
	_check_season(g, ended, pre, _census(g), lost, _war_events(g), queues, false, open_before, _open_flows(g))


## The walk check's own proof (issue 497): a planted walk into land at peace is a fault (the land is not open to the
## country), and a walk over its own land is not.
func test_p_a_walk_into_closed_land_is_a_fault_and_one_over_own_land_is_not() -> void:
	var g := EconomyFixture.game(&"GEN", false, false, SEED, false)
	var steps := StepCosts.of(g.map, g.defs)
	var enemy := WarFixture.neighbour_of(g, ArmyFixture.TAG)
	var enemy_land := Territory.districts(g, Countries.by_tag(g, enemy).id)
	assert_gt(enemy_land.size(), 0, "precondition: the neighbour has land")
	var there := g.map.hex_of(enemy_land[0])
	var here := Vector2i(-1, -1)
	for d: int in 6:
		var n := g.map.neighbour(there, d)
		if g.map.is_land(n):
			here = n
			break
	assert_ne(here, Vector2i(-1, -1), "precondition: the planted hex has a land neighbour")
	assert_false(Movement.open_to(g, ArmyFixture.TAG, there), "precondition: the land is at peace, closed to the walker")
	var walk := {"kind": "unit_moved", "tag": String(ArmyFixture.TAG), "army": 0, "path": [here, there],
		"ticks": PackedInt32Array([1]), "why": "march"}
	var faults := _walk_faults(g, walk, {}, steps, g.turn, false)
	assert_true(faults.has("the land is not open to the country"), "a walk into closed land is a fault: %s" % str(faults))
	var own := Territory.districts(g, ArmyFixture.id_of(g, ArmyFixture.TAG))
	var pair: Array = []
	for i: int in own:
		var from := g.map.hex_of(i)
		for d: int in 6:
			var n := g.map.neighbour(from, d)
			if g.map.is_land(n) and Movement.open_to(g, ArmyFixture.TAG, n) and Movement.open_to(g, ArmyFixture.TAG, from):
				pair = [from, n]
				break
		if not pair.is_empty():
			break
	assert_false(pair.is_empty(), "precondition: two land hexes of the walker's own")
	var own_walk := {"kind": "unit_moved", "tag": String(ArmyFixture.TAG), "army": 0, "path": pair,
		"ticks": PackedInt32Array([1]), "why": "march"}
	assert_false(_walk_faults(g, own_walk, {}, steps, g.turn, false).has("the land is not open to the country"),
		"a walk over own land is no fault")


func _men_and_people(g: Game, tag: StringName) -> Array:
	var people := 0
	for i: int in Territory.districts(g, Countries.by_tag(g, tag).id):
		people += int(g.state.people[i])
	return [Armies.men_of_country(g, tag), people]


func test_a_damaged_company_refills_from_its_people_on_a_fixed_seed() -> void:
	var g := _seeded_game()
	var before := _men_and_people(g, ArmyFixture.TAG)
	for _k: int in 3:
		assert_true(bool(Season.run(g)["ok"]), "the season ends")
	var after := _men_and_people(g, ArmyFixture.TAG)
	assert_gt(int(after[0]), int(before[0]), "the men under arms rose: the refill brought men back")


func test_a_refill_in_a_war_draws_on_an_own_home_and_stops_on_an_occupied_one() -> void:
	var g := _seeded_game()
	var enemy := WarFixture.neighbour_of(g, ArmyFixture.TAG)
	WarFixture.at_war(g, ArmyFixture.TAG, enemy)
	var home := g.armies[0].hex
	assert_eq(Territory.owner_tag(g, home), ArmyFixture.TAG, "the army stands on its own land")
	_damage_all(g, 200)
	var damaged := Armies.men_of_country(g, ArmyFixture.TAG)
	Military.refill(g)
	assert_gt(Armies.men_of_country(g, ArmyFixture.TAG), damaged, "an own unoccupied home refills during the war")
	_damage_all(g, 200)
	WarFixture.set_occupier(g, home, enemy)
	var on_home := _men_on(g, home)
	Military.refill(g)
	assert_eq(_men_on(g, home), on_home, "the armies on an occupied home take no levy")


## The men of the player's armies standing on hex.
func _men_on(g: Game, hex: Vector2i) -> int:
	var n := 0
	for a: Army in g.armies:
		if a.tag == ArmyFixture.TAG and a.hex == hex:
			for u: Unit in a.units:
				n += u.men
	return n


## Takes `men` from every company of every army of the player's country (a test's rig, before any census).
func _damage_all(g: Game, men: int) -> void:
	for a: Army in g.armies:
		if a.tag != ArmyFixture.TAG:
			continue
		for u: Unit in a.units:
			u.men = maxi(1, u.men - men)
