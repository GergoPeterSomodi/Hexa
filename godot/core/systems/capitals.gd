## Capitals (docs/design/recruitment-queue.md 4.4, decisions 26 to 30): the one writer of Country.capital after Countries
## made the countries. Every country has a capital: the scenario's when it lies on the map, else (an outside power) its
## settlement with the most people (setup). The capital moves the moment its country no longer holds it (another country
## controls it, or it changed owner): to the country's settlement with the most people that nobody occupies (equal: the first
## in map order). With every settlement occupied it stays where it is while the country still owns it, and moves as soon as
## one is free again (follow runs after every change of control or owner); a capital whose owner changed and that has
## nowhere free goes to the country's largest settlement, occupied or not; a country with no settlement has none until it
## owns one. A larger town elsewhere moves nothing, and a retaken old capital does not call it back. Each move emits
## capital_moved for its owner alone (no witnesses). The capital raises companies with or without a barracks (Recruiting).
## Reads the owners, the occupiers, the pieces and the people; writes Country.capital and nothing else.
class_name Capitals
extends RefCounted

## The field of Country this system writes (Countries owns the list of countries).
const OWNS: Array[String] = ["capital"]
const MOVED := "capital_moved"
const NO_HEX := Country.NO_HEX


## A new scenario game: every capital off the map (NO_HEX after Countries.setup) goes to the country's settlement with the
## most people (4.4 Start). Runs once the people are set up and nobody occupies anything. No event.
static func setup(game: Game) -> void:
	if game == null or not game.has_countries() or game.state == null:
		return
	for c: Country in game.countries:
		if c != null and c.capital == NO_HEX:
			c.capital = _largest(game, c, false)


## The current capital of `tag`, NO_HEX when it has none (no settlement) or is unknown.
static func of(game: Game, tag: StringName) -> Vector2i:
	var c := Countries.by_tag(game, tag)
	return c.capital if c != null else NO_HEX


## The tag whose current capital stands on `hex`, &"" for none. A capital is always on its own country's land.
static func seat_at(game: Game, hex: Vector2i) -> StringName:
	if game == null or game.map == null or game.state == null or not game.has_countries():
		return &""
	var c := Countries.by_id(game, Territory.owner_id(game, hex))
	return c.tag if c != null and c.capital == hex and hex != NO_HEX else &""


## True when `hex` is the current capital of its owner.
static func is_seat(game: Game, hex: Vector2i) -> bool:
	return seat_at(game, hex) != &""


## True when country `c` holds `hex` as a capital needs it: a settlement it owns that nobody occupies.
static func held(game: Game, c: Country, hex: Vector2i) -> bool:
	var i := game.map.index_of(hex)
	return i >= 0 and _owned_settlement(game, c, i) and int(game.state.occupier[i]) == 0


## Moves every capital its country no longer holds (4.4 When it moves, Nowhere to go), in country id order. Called after each
## write of an owner or an occupier (Occupation.capture and release, Territory.transfer), so a capital is never left on land
## another country holds while its country holds a free settlement.
static func follow(game: Game) -> void:
	if game == null or not game.has_countries() or game.state == null or game.state.occupier.size() != game.map.hex_count():
		return
	for c: Country in game.countries:
		if c == null or not c.alive:
			continue
		if c.capital != NO_HEX and held(game, c, c.capital):
			continue
		var to := _largest(game, c, true)
		if to == NO_HEX:
			var i := game.map.index_of(c.capital)
			if i >= 0 and _owned_settlement(game, c, i):
				continue  # every settlement is occupied: it stays where it is
			to = _largest(game, c, false)  # its owner changed and none is free: the largest it owns, or none
		if to != c.capital:
			_move(game, c, to)


## Whether every capital is where the rules leave it (a load's check): NO_HEX only for a country that owns no settlement;
## else a settlement the country owns, and one that another country controls only while none of the country's settlements
## is free. A dead country is not asked.
static func load_ok(game: Game) -> bool:
	if game == null or not game.has_countries():
		return true
	for c: Country in game.countries:
		if c == null or not c.alive:
			continue
		if c.capital == NO_HEX:
			if _largest(game, c, false) != NO_HEX:
				return false
			continue
		var i := game.map.index_of(c.capital)
		if i < 0 or not _owned_settlement(game, c, i):
			return false
		if int(game.state.occupier[i]) != 0 and _largest(game, c, true) != NO_HEX:
			return false
	return true


## The settlement of `c` with the most people, among those nobody occupies when `free`; equal: the first in map order.
## NO_HEX with none.
static func _largest(game: Game, c: Country, free: bool) -> Vector2i:
	var best := -1
	var most := -1
	for i: int in Territory.districts(game, c.id):
		if int(game.state.main_use[i]) != ImproveRules.SETTLEMENT:
			continue
		if free and i < game.state.occupier.size() and int(game.state.occupier[i]) != 0:
			continue
		var people := int(game.state.people[i]) if i < game.state.people.size() else 0
		if people > most:
			most = people
			best = i
	return game.map.hex_of(best) if best >= 0 else NO_HEX


static func _owned_settlement(game: Game, c: Country, i: int) -> bool:
	return i >= 0 and i < game.state.owner.size() and int(game.state.owner[i]) == c.id \
			and int(game.state.main_use[i]) == ImproveRules.SETTLEMENT


## The move and its event (4.4 Told): for the owner alone, with who holds the old capital now (`by`: its controller, &"" for
## none) and the old hex (`from`, NO_HEX for a country that had none).
static func _move(game: Game, c: Country, to: Vector2i) -> void:
	var from := c.capital
	var by: StringName = &""
	if from != NO_HEX and game.map.has(from):
		by = Occupation.controller_tag(game, from)
		if by == c.tag:
			by = &""
	c.capital = to
	game.emit({"kind": MOVED, "tag": c.tag, "hex": to, "from": from, "by": by,
		"witnesses": PackedStringArray([String(c.tag)])})
