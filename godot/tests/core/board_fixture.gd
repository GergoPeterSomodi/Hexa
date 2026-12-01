## The games of the live battle's tests (docs/architecture/battle-board-build-plan.md BB4): north Italy's duel
## (MovesFixture: Savoy the player, at war with Milan), repainted so that every land hex is Milan's, with one battle set
## up: a Savoyard army one plain step from a Milanese one, in the middle of land. A test's state edit; never used by the
## game.
##   scene(home, companies):  {game, attacker (Army), defender (Army), stand, hex, home}. With `home`, one hex beside the
##                            battle hex is Savoy's (its one way home); without, Savoy has no land at all within reach, but
##                            it can still flee over Milan's.
##   slow(game):              the war's numbers changed so that no side breaks: the battle runs to its last day.
##   opened(scene):           the game with the shell hosting battles and the march onto the enemy given: the battle live.
class_name BoardFixture
extends RefCounted

const SAV := MovesFixture.SAVOY
const MLO := MovesFixture.MILAN


static func scene(home: bool = false, companies: int = 2) -> Dictionary:
	var g := MovesFixture.duel()
	for army: Army in g.armies.duplicate():
		Armies.remove(g, army)
	var mlo := ArmyFixture.id_of(g, MLO)
	for i: int in g.map.hex_count():
		if g.map.land[i] == 1:
			g.state.owner[i] = mlo
	g.state.occupier.fill(0)
	g.state.garrison.fill(0)
	var ground := _ground(g)
	var beside: Vector2i = ground["beside"]
	if home:
		g.state.owner[g.map.index_of(beside)] = ArmyFixture.id_of(g, SAV)
	g.war_cache.forget_areas()
	g.war_cache.forget_control()
	var attacker := ArmyFixture.army(g, SAV, ground["stand"], 0, companies)
	var defender := ArmyFixture.army(g, MLO, ground["hex"], 0, companies)
	Sight.refresh(g)
	g.version += 1
	return {"game": g, "attacker": attacker, "defender": defender, "stand": ground["stand"], "hex": ground["hex"],
		"home": beside}


static func slow(g: Game) -> void:
	for field: String in ["morale_per_loss", "front_drain", "reserve_drain", "hunger_drain", "flank_morale",
			"centre_shock", "flee_morale"]:
		g.defs.war.set(field, 0)


static func opened(s: Dictionary) -> Game:
	var g := s["game"] as Game
	slow(g)
	g.hosts_battles = true
	var res := g.act("march", {"army": (s["attacker"] as Army).id, "goal": s["hex"], "tag": SAV})
	assert(bool(res["ok"]) and g.live_battle != null, "the fixture's march opens a battle: %s" % str(res))
	return g


## {hex, stand, beside}: a land hex with six land neighbours, one of them a plain step onto it (`stand`), and another
## neighbour (`beside`) that an army on the hex can walk to.
static func _ground(g: Game) -> Dictionary:
	var m := g.map
	var steps := StepCosts.of(m, g.defs)
	for i: int in m.hex_count():
		var hex := m.hex_of(i)
		if m.land[i] != 1:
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
			if out >= 1 and out <= 6 and back >= 1 and back <= 6:
				open.append(n)
		if land == 6 and open.size() >= 2:
			return {"hex": hex, "stand": open[0], "beside": open[1]}
	return {}
