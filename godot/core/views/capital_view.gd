## A country's capital as a viewer may know it, and the name of the town it is in (docs/design/recruitment-queue.md 4.4,
## task RQ8b). The fog: a country knows its own capital; of another country it knows the current capital only on land it has
## discovered (where the pennant and the labels show it). Where it has not discovered the current capital, it still takes the
## scenario's capital for it while it has not discovered that one either (what it has seen tells it no more); with the
## scenario's capital discovered and empty of the pennant, it knows none. So two games that differ only in where a capital
## moved on land the viewer has not discovered read the same. The viewer &"" (no player, the watched game) knows every one.
## Pure core/views/ code: reads the countries, the scenario and the viewer's discovery; writes nothing.
class_name CapitalView
extends RefCounted

const NO_HEX := Country.NO_HEX


## The capital of `tag` as `viewer` knows it (see the class comment), NO_HEX when it knows none or the country has none.
static func known(game: Game, viewer: StringName, tag: StringName) -> Vector2i:
	var c := Countries.by_tag(game, tag) if game != null else null
	if c == null:
		return NO_HEX
	if viewer == &"" or viewer == tag:
		return c.capital
	if c.capital != NO_HEX and Knowledge.discovered(game, viewer, c.capital):
		return c.capital
	var start := start_of(game, tag)
	if start != NO_HEX and not Knowledge.discovered(game, viewer, start):
		return start
	return NO_HEX


## The scenario's capital of `tag` (the one written in the scenario, on the map), NO_HEX for an outside power or none.
static func start_of(game: Game, tag: StringName) -> Vector2i:
	if game == null or game.scenario == null:
		return NO_HEX
	var i := game.scenario.countries.find(tag)
	if i < 0 or i >= game.scenario.capitals.size():
		return NO_HEX
	return game.scenario.capitals[i]


## The name of the town on `hex`: its place's name in this game (Improve.place_name); for a hex with no place name that
## is a country's capital in the scenario, the capital's name there (CountryDef.capital_name); else Words.place ("near
## Turin (5, 10)" or "(19, 0)"), or "" when `coords` is false (a map label shows no coordinates); "" off the map.
static func town_name(game: Game, hex: Vector2i, coords: bool = true) -> String:
	if game == null or game.map == null or hex == NO_HEX or not game.map.has(hex):
		return ""
	var name := Improve.place_name(game, hex)
	if name != "" or game.scenario == null:
		return name
	for i: int in mini(game.scenario.countries.size(), game.scenario.capitals.size()):
		if game.scenario.capitals[i] == hex:
			var cdef := Countries.def_of(game, game.scenario.countries[i])
			if cdef != null and cdef.capital_name != "":
				return cdef.capital_name
	return Words.place(game, hex) if coords else ""


## The name of the capital of `tag` as `viewer` knows it: the town it is in now (town_name), "" when unknown or none.
static func name_of(game: Game, viewer: StringName, tag: StringName) -> String:
	return town_name(game, known(game, viewer, tag))


## The capital term of the war score between `viewer` and `enemy` in words (Wars.holds_capital, 4.4, decision 31): "you hold
## a town that was their capital (+3)", "they hold a town that was your capital (-3)", both joined by "; ", or "". Both sides
## know it: the holder took the town, the other lost it.
static func score_note(game: Game, viewer: StringName, enemy: StringName) -> String:
	var points := game.defs.war.capital_score if game != null and game.defs != null and game.defs.war != null else 0
	var parts := PackedStringArray()
	if Wars.holds_capital(game, viewer, enemy):
		parts.append("you hold a town that was their capital (%s)" % Words.signed(points))
	if Wars.holds_capital(game, enemy, viewer):
		parts.append("they hold a town that was your capital (%s)" % Words.signed(-points))
	return "; ".join(parts)


## Whether `viewer` knows `hex` as the current capital of its owner: the owner's capital as the viewer knows it is this hex
## and it is the owner's current capital (a stale belief on land the viewer has not discovered is never shown as a tag).
static func shows_seat(game: Game, viewer: StringName, hex: Vector2i) -> bool:
	var tag := Capitals.seat_at(game, hex)
	return tag != &"" and known(game, viewer, tag) == hex
