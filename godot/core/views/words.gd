## Shared word helpers for the read models: numbers, plurals, places, lists, countries, seasons
## (docs/architecture/m3-build-spec.md 5.6). Pure core/views/ code: no nodes, no engine calls, no luck.
class_name Words
extends RefCounted

const MINUS := "−"
## A named place counts as "near" within this many hexes.
const NEAR := 2


## "1,240"; a negative number takes the true minus sign: "−1,240".
static func number(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	var count := 0
	for i: int in range(digits.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = digits[i] + out
		count += 1
	return (MINUS + out) if n < 0 else out


## "+86", "−6", "0".
static func signed(n: int) -> String:
	if n > 0:
		return "+" + number(n)
	return number(n)


## "40 ducats", "1 ducat".
static func ducats(n: int) -> String:
	return "%s %s" % [number(n), "ducat" if absi(n) == 1 else "ducats"]


## "12 wine", "1 salt": a count and the good's name (in lower case).
static func loads(n: int, name: String) -> String:
	return "%s %s" % [number(n), name.to_lower()]


## "+48 ducats", "−40 ducats", "0 ducats".
static func signed_ducats(n: int) -> String:
	return "%s %s" % [signed(n), "ducat" if absi(n) == 1 else "ducats"]


## "Low", "Normal", "High" for tax level 0, 1, 2 ("" for any other).
static func tax_name(level: int) -> String:
	return ["Low", "Normal", "High"][level] if level >= 0 and level <= 2 else ""


## "1 work", "2 works": the count and the matching word.
static func plural(n: int, one: String, many: String) -> String:
	return "%s %s" % [number(n), one if n == 1 else many]


## "1 season", "4 seasons".
static func seasons(n: int) -> String:
	return plural(n, "season", "seasons")


## "Countries are moving 3 / 12": the busy pill's line while the countries' orders are made. `done` seats have finished, so the
## one thinking now is number done + 1, never past `total` (and "3 / 12" never reads "13 / 12").
static func orders_progress(done: int, total: int) -> String:
	return "Countries are moving %d / %d" % [mini(done + 1, total), total]


## "Savona (6, 13)" for the hex of a named place; "near Savona (7, 12)" for a hex within 2 hexes of one (the nearest,
## ties by place order); "(7, 12)" otherwise. A `viewer` reads no name of a hex or a place it has not discovered.
static func place(game: Game, hex: Vector2i, viewer: StringName = &"") -> String:
	var coords := "(%d, %d)" % [hex.x, hex.y]
	var found := _pick(game, hex, viewer)
	if found.is_empty():
		return coords
	return "%s %s" % [found[0], coords] if int(found[1]) == 0 else "near %s %s" % [found[0], coords]


## "at Susa (4, 9)" on a named hex, "to (3, 8) near Hospice Mont Cenis" beside one (the coordinates first), "at (3, 8)"
## with none; `word` is "at", "to" or another preposition.
static func at(game: Game, hex: Vector2i, word: String = "at", viewer: StringName = &"") -> String:
	var coords := "(%d, %d)" % [hex.x, hex.y]
	var found := _pick(game, hex, viewer)
	if found.is_empty():
		return "%s %s" % [word, coords]
	if int(found[1]) == 0:
		return "%s %s %s" % [word, found[0], coords]
	return "%s %s near %s" % [word, coords, found[0]]


## `at` as `viewer` may be told it (a line about another country, or about land that changed hands, #504): `at` read for
## that viewer, so no name of a hex or a place it has not discovered. The viewer "" reads all.
static func at_known(game: Game, viewer: StringName, hex: Vector2i, word: String = "at") -> String:
	return at(game, hex, word, viewer)


## `place` as `viewer` may be told it, as at_known.
static func place_known(game: Game, viewer: StringName, hex: Vector2i) -> String:
	return place(game, hex, viewer)


## "at Cerano", "near Cerano" or "at (7, 12)": a hex by name alone, for a heading, read for `viewer` as `place`.
static func heading_place(game: Game, hex: Vector2i, viewer: StringName = &"") -> String:
	var found := _pick(game, hex, viewer)
	if found.is_empty():
		return "at (%d, %d)" % [hex.x, hex.y]
	return "%s %s" % ["at" if int(found[1]) == 0 else "near", found[0]]


## "1,000 men".
static func men(n: int) -> String:
	return "%s men" % number(n)


## "2 companies of pikemen", "1 company of pikemen": the count and the kind's one or many name.
static func units(n: int, def: UnitDef) -> String:
	if def == null:
		return plural(n, "company", "companies")
	return "%s %s" % [number(n), def.one if n == 1 else def.many]


## "A Milanese army" (the country's adjective); "The army of XYZ" for a tag with no adjective; "An army" for no tag.
static func army_of(game: Game, tag: StringName) -> String:
	return _of_country(game, tag, "army")


## "A Milanese company" (the country's adjective); "The company of XYZ" for a tag with no adjective; "A company" for no tag.
static func company_of(game: Game, tag: StringName) -> String:
	return _of_country(game, tag, "company")


## The country's adjective, one noun: "A Genoese army", "An Austrian company", "The army of ZZZ", "An army".
static func _of_country(game: Game, tag: StringName, noun: String) -> String:
	if tag == &"":
		return "%s %s" % [_article(noun), noun]
	var def := Countries.def_of(game, tag) if game != null else null
	var adjective := def.adjective if def != null else ""
	if adjective.is_empty():
		return "The %s of %s" % [noun, String(tag)]
	return "%s %s %s" % [_article(adjective), adjective, noun]


## "A" or "An" before `word`.
static func _article(word: String) -> String:
	return "An" if "AEIOUaeiou".contains(word.left(1)) else "A"


## The nearest named place within NEAR hexes of `hex` as [name, distance, its hex] (distance 0 on the hex itself), [] when none.
## The nearest wins; ties go to the place order (the first of two on one hex). For a `viewer`: nothing for a hex it has not
## discovered, and no place on such a hex.
static func _pick(game: Game, hex: Vector2i, viewer: StringName = &"") -> Array:
	if game == null or game.map == null or (viewer != &"" and not Knowledge.discovered(game, viewer, hex)):
		return []
	var names := _place_names(game)
	var seen: Dictionary = {hex: true}
	var ring: Array[Vector2i] = [hex]
	for distance: int in NEAR + 1:
		var best_name := ""
		var best_order := 1 << 30
		var best_hex := hex
		for at: Vector2i in ring:
			var held: Variant = names.get(at)
			if held != null and int((held as Array)[1]) < best_order and (viewer == &"" or Knowledge.discovered(game, viewer, at)):
				best_order = int((held as Array)[1])
				best_name = str((held as Array)[0])
				best_hex = at
		if best_name != "":
			return [best_name, distance, best_hex]
		var next: Array[Vector2i] = []
		for at: Vector2i in ring:
			for d: int in 6:
				var beside := ImproveRules.neighbour(at, d)
				if not seen.has(beside):
					seen[beside] = true
					next.append(beside)
		ring = next
	return []


## hex -> [name, place order] for the named places of the map (the first of two on one hex), made once for a game and
## kept in its view cache: the scan of every place per call was the cost of a works line.
static func _place_names(game: Game) -> Dictionary:
	var scenario_id := game.scenario.id if game.scenario != null else ""
	var key: Array = [game.map.id, game.map.places.size(), scenario_id]
	return game.view_cache.pinned(&"place_names", key, func() -> Dictionary:
		var out: Dictionary = {}
		for order: int in game.map.places.size():
			var entry: Dictionary = game.map.places[order]
			var place_name := Improve.entry_name(game, entry)
			var at: Variant = entry.get("hex", null)
			if place_name != "" and typeof(at) == TYPE_VECTOR2I and not out.has(at):
				out[at] = [place_name, order]
		return out) as Dictionary


## "Savona (6, 13)" for a named settlement; "the village near Turin (6, 11)" for an unnamed one: its level word
## (FamilyIds.LEVEL_WORDS) and then `place` (read for `viewer`). A level with no word gives the place alone.
static func settlement(game: Game, hex: Vector2i, level: int, viewer: StringName = &"") -> String:
	var at := place(game, hex, viewer)
	if not (at.begins_with("near ") or at.begins_with("(")):
		return at
	var words: Array = FamilyIds.LEVEL_WORDS["settlements"]
	if level < 1 or level >= words.size():
		return at
	return "the %s %s" % [str(words[level]), at]


## "1 person", "30,300 people".
static func people(n: int) -> String:
	return plural(n, "person", "people") if n == 1 else "%s people" % number(n)


## "a, b and 2 more": the first `shown` items, then how many are left. Up to `shown` items are all named.
## `separator` joins the named items before the last one ("; " when the items hold commas themselves).
static func list(items: Array[String], shown: int = 2, separator: String = ", ") -> String:
	var keep := maxi(shown, 1)
	if items.size() <= keep:
		if items.size() <= 1:
			return items[0] if items.size() == 1 else ""
		return "%s and %s" % [separator.join(PackedStringArray(items.slice(0, items.size() - 1))), items[items.size() - 1]]
	return "%s and %d more" % [separator.join(PackedStringArray(items.slice(0, keep))), items.size() - keep]


## The one singular noun of each family, for a sentence about the piece itself ("clearing the pasture"). The level
## families (settlements, castles, harbour) have level words as well (HexCard.LEVEL_WORDS).
const PIECE_NOUNS := {
	"settlements": "settlement", "castles": "castle", "wheat": "wheat field", "hemp": "hemp field",
	"silk": "mulberry grove", "dyes": "dye field", "vineyard": "vineyard", "olives": "olive grove",
	"grazing": "pasture", "timber": "woodland", "mines": "mine", "quarry": "quarry", "salt": "salt pans",
	"harbour": "harbour",
}
## Nouns that take no article ("salt pans" is plural).
const NO_ARTICLE: Array[String] = ["salt pans"]


## The singular noun of a family name ("olives" -> "olive grove"); the name itself when unknown.
static func piece_noun(family_name: String) -> String:
	return str(PIECE_NOUNS.get(family_name, family_name))


## "a vineyard", "an olive grove", "salt pans".
static func with_article(noun: String) -> String:
	if noun == "" or NO_ARTICLE.has(noun):
		return noun
	return ("an " if "aeiou".contains(noun.left(1)) else "a ") + noun


## "the Republic of Genoa"; "" for no tag. Falls back to the short name, then the tag.
static func country_the(game: Game, tag: StringName) -> String:
	if tag == &"":
		return ""
	var def := Countries.def_of(game, tag)
	var label := String(tag)
	if def != null:
		if not def.long_name.is_empty():
			label = def.long_name
		elif not def.name.is_empty():
			label = def.name
	return "the " + label
