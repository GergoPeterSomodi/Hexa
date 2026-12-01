## The games of the waiting season's tests (docs/architecture/battle-board-build-plan.md BB2, BB18): north Italy's duel
## (MovesFixture: Savoy the player, Milan its enemy) with no computer, every land hex Milan's, Genoa at war with Milan too,
## and as many battle places as asked for, apart from each other and in hex index order. A test's state edit; never used by
## the game.
##   field(attackers, spent):  {game, sites}: one site for each tag, in that order and in hex index order: {tag, hex (a
##                             Milanese army), stand (the attacker's army, one plain step from it), home (a hex beside
##                             `hex` painted the attacker's, so both sides have a way home), attacker (Army), defender
##                             (Army)}. Each attacker has a standing march onto its enemy: the battle opens in the movement
##                             phase; a site whose index is in `spent` has no move points left, so it opens in the End-turn
##                             leg (march_on).
##   attacked(companies):      {game, site}: the Milanese army of one site and a Savoyard army beside it, for the
##                             computer's march at once into the player's army.
##   Orders:                   an orders hook that does the listed acts, one a step.
##   Asked:                    a battle hook that notes each battle it is asked about.
class_name SeasonWaitFixture
extends RefCounted

const SAV := MovesFixture.SAVOY
const MLO := MovesFixture.MILAN
const GEN := &"GEN"
const APART := 6


class Orders extends "res://core/game/orders_hook.gd":
	var list: Array = []  # [action, args]
	var results: Array[Dictionary] = []
	var _at := 0

	func begin(_game: Game) -> void:
		_at = 0

	func step(game: Game) -> bool:
		if _at < list.size():
			results.append(game.act(str(list[_at][0]), list[_at][1] as Dictionary))
			_at += 1
		return _at >= list.size()


class Asked extends BattleHook:
	var names: PackedStringArray = []

	func wants(game: Game, battle: Battle) -> bool:
		names.append(battle.name)
		return super.wants(game, battle)


static func field(attackers: Array[StringName], spent: Array[int] = []) -> Dictionary:
	var g := _bare()
	var sites: Array[Dictionary] = []
	for k: int in attackers.size():
		var tag := attackers[k]
		var site := _place(g, sites)
		assert(not site.is_empty(), "the map has a battle place left")
		site["tag"] = tag
		g.state.owner[g.map.index_of(site["home"])] = ArmyFixture.id_of(g, tag)
		sites.append(site)
	g.war_cache.forget_areas()
	g.war_cache.forget_control()
	for k: int in sites.size():
		var site := sites[k]
		site["attacker"] = ArmyFixture.army(g, site["tag"], site["stand"], 0, 2)
		site["defender"] = ArmyFixture.army(g, MLO, site["hex"], 0, 2)
	Sight.refresh(g)
	for k: int in sites.size():
		var army: Army = sites[k]["attacker"]
		assert(MovesFixture.standing(g, army, sites[k]["hex"]), "a way onto the enemy")
		if spent.has(k):
			Armies.set_points(g, army, 0)
	g.version += 1
	return {"game": g, "sites": sites}


## One site with the Savoyard army standing still: Milan's turn to attack it.
static func attacked(companies: int = 2) -> Dictionary:
	var g := _bare()
	var site := _place(g, [] as Array[Dictionary])
	g.state.owner[g.map.index_of(site["home"])] = ArmyFixture.id_of(g, SAV)
	g.war_cache.forget_areas()
	g.war_cache.forget_control()
	# The Savoyard army stands on `hex` (with a way home beside it); the Milanese one a step away, at `stand`.
	site["tag"] = MLO
	site["attacker"] = ArmyFixture.army(g, MLO, site["stand"], 0, companies)
	site["defender"] = ArmyFixture.army(g, SAV, site["hex"], 0, companies)
	Sight.refresh(g)
	g.version += 1
	return {"game": g, "site": site}


static func _bare() -> Game:
	var g := MovesFixture.duel()
	g.orders = null
	for army: Army in g.armies.duplicate():
		Armies.remove(g, army)
	var mlo := ArmyFixture.id_of(g, MLO)
	for i: int in g.map.hex_count():
		if g.map.land[i] == 1:
			g.state.owner[i] = mlo
	g.state.occupier.fill(0)
	g.state.garrison.fill(0)
	g.turn = 2
	for w: War in g.wars:
		w.start_turn = 1
	WarFixture.at_war(g, GEN, MLO)
	return g


## The next battle place after the last one in hex index order: {hex, stand, home}, APART from every other; {} when none.
static func _place(g: Game, sites: Array[Dictionary]) -> Dictionary:
	var m := g.map
	var steps := StepCosts.of(m, g.defs)
	var from := 0 if sites.is_empty() else m.index_of(sites.back()["hex"]) + 1
	for i: int in range(from, m.hex_count()):
		var hex := m.hex_of(i)
		if m.land[i] != 1 or sites.any(func(s: Dictionary) -> bool: return ImproveRules.hex_distance(s["hex"], hex) < APART):
			continue
		var open: Array[Vector2i] = []
		var land := 0
		for d: int in 6:
			var n := m.neighbour(hex, d)
			if m.index_of(n) < 0 or not m.is_land(n):
				continue
			land += 1
			var out := steps.cost(i, d, false)
			var back := steps.cost(m.index_of(n), Movement.direction(m, m.index_of(n), i), false)
			if out >= 1 and out <= 4 and back >= 1 and back <= 4:
				open.append(n)
		if land == 6 and open.size() >= 2:
			return {"hex": hex, "stand": open[0], "home": open[1]}
	return {}
