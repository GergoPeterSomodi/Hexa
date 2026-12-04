## The 1480 scenario for the economy's tests (docs/architecture/m4-build-spec.md 4.15): "Italy, 1480" on seed 1480 with
## calm weather forced in a copy of the definitions (`weather_odds` 100, 0, 0), as Genoa when asked. The "fixture" of 4.15
## is the same game with (7, 12) made wild before turn 1: the search put a second-stage vineyard there, and the
## mockup's example builds a first one. The map and the committed definitions are loaded once.
class_name EconomyFixture
extends RefCounted

const DEFS_PATH := "res://data/defs/game_defs.tres"
const MAP_PATH := "res://data/maps/north_italy.tres"
const SEED := 1480
const VINEYARD_HEX := Vector2i(7, 12)

static var _map: MapData = null
static var _committed: GameDefs = null


static func map() -> MapData:
	if _map == null:
		_map = ResourceLoader.load(MAP_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as MapData
	return _map


## The committed definitions, shared and read-only (a test that changes a number takes defs()).
static func committed() -> GameDefs:
	if _committed == null:
		_committed = ResourceLoader.load(DEFS_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as GameDefs
	return _committed


## A copy of the definitions that is yours to change; calm weather unless `calm` is false. People never change unless
## `still` is false: M4's and M4.5's numbers are about the economy alone (PeopleFixture.still); a test of the people's
## growth takes PeopleFixture.genoa or passes `still` false.
static func defs(calm: bool = true, still: bool = true) -> GameDefs:
	var out := PeopleFixture.still(committed()) if still else committed().duplicate() as GameDefs
	out.war = war_copy(out.war)
	if calm:
		out.weather_odds = PackedInt32Array([100, 0, 0])
	return out


## A copy of the war that a test may change: every dictionary, array and word of it is copied, so a change to
## `g.defs.war.x` (or to a nested odds word or fight row) never reaches the committed war. Null stays null.
static func war_copy(war: WarDef) -> WarDef:
	if war == null:
		return null
	var out := war.duplicate(true) as WarDef
	var attack: Dictionary[StringName, PackedInt32Array] = {}
	for branch: StringName in war.fight_attack:
		attack[branch] = PackedInt32Array(war.fight_attack[branch])
	out.fight_attack = attack
	var defence: Dictionary[StringName, PackedInt32Array] = {}
	for branch: StringName in war.fight_defence:
		defence[branch] = PackedInt32Array(war.fight_defence[branch])
	out.fight_defence = defence
	var dealt: Dictionary[StringName, int] = {}
	for stance: StringName in war.stance_dealt:
		dealt[stance] = war.stance_dealt[stance]
	out.stance_dealt = dealt
	var taken: Dictionary[StringName, int] = {}
	for stance: StringName in war.stance_taken:
		taken[stance] = war.stance_taken[stance]
	out.stance_taken = taken
	var ground: Dictionary[StringName, int] = {}
	for key: StringName in war.odds_ground:
		ground[key] = war.odds_ground[key]
	out.odds_ground = ground
	var caps: Dictionary[StringName, int] = {}
	for kind: StringName in war.width_caps:
		caps[kind] = war.width_caps[kind]
	out.width_caps = caps
	var words: Array[Dictionary] = []
	for entry: Dictionary in war.odds_words:
		words.append(entry.duplicate())
	out.odds_words = words
	return out


## The 1480 scenario game on seed 1480; `tag` is chosen as the player when given. `fixture` makes (7, 12) wild.
## `pinned` false leaves the goods districts as the generator builds them: a game that Replay.run rebuilds (its record
## is replayed on the unpinned generator) is unpinned, so both sides of the comparison are the same game.
static func game(tag: StringName = &"", fixture: bool = false, calm: bool = true, seed_value: int = SEED,
		still: bool = true, pinned: bool = true) -> Game:
	var g := new_scenario(defs(calm, still), seed_value, pinned)
	if fixture:
		g.improvement.clear(VINEYARD_HEX)
		g.districts.clear()
		g.version += 1
	if tag != &"":
		g.act("choose_country", {"tag": tag})
	return g


## The 1480 scenario on `d` (any copy of the definitions) with the goods districts pinned when the seed is 1480 and
## `pinned` is true. Every direct Game.new_scenario in a test of the economy goes through here; a replay that rebuilds
## the game itself does not (its own run must match its own record, and it is run unpinned).
static func new_scenario(d: GameDefs, seed_value: int = SEED, pinned: bool = true) -> Game:
	var g := Game.new_scenario(map(), d, d.scenarios[d.scenarios.size() - 1], seed_value)
	if pinned and seed_value == SEED:
		pin_goods(g)
	return g


## The goods districts of the 1480 game are those of commit 0943827 (fixtures/economy_districts_1480.gd): the improvement
## search moved with the mine and quarry rule (2026-12-04), and the economy's pinned numbers stand on the old set. Clears
## the goods that differ, then builds and upgrades the pinned ones (the rules hold for the set: they are pairwise).
static func pin_goods(g: Game) -> void:
	var flat := preload("res://tests/fixtures/economy_districts_1480.gd").flat()
	var want := {}
	for k: int in range(0, flat.size(), 3):
		want[flat[k]] = [flat[k + 1], flat[k + 2]]
	for i: int in g.state.main_use.size():
		if int(g.state.main_use[i]) < 3:
			continue  # settlements and castles come from the data
		var kept: Array = want.get(i, [0, 0])
		if int(kept[0]) != int(g.state.main_use[i]) or int(kept[1]) != int(g.state.level[i]):
			g.improvement.clear(g.map.hex_of(i))
	for k: int in range(0, flat.size(), 3):
		var i := flat[k]
		if int(g.state.main_use[i]) == flat[k + 1] and int(g.state.level[i]) == flat[k + 2]:
			continue
		var hex := g.map.hex_of(i)
		if not bool(g.improvement.build_on(hex, flat[k + 1])["ok"]):
			push_error("the pinned goods district at %s does not build" % [hex])
		for _lv: int in range(1, flat[k + 2]):
			if not bool(g.improvement.upgrade(hex)["ok"]):
				push_error("the pinned goods district at %s does not upgrade" % [hex])
	g.districts.clear()
	g.version += 1


## The money lines of a closed ledger as {"why": amount} (a why with several hexes added up).
static func totals(lines: Array) -> Dictionary:
	var out := {}
	for line: Dictionary in lines:
		var key := str(line["why"])
		out[key] = int(out.get(key, 0)) + int(line["amount"])
	return out
