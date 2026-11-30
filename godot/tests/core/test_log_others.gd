## LogLines' rules for what others did (docs/architecture/m8-build-spec.md 4.14, D39): the viewer's lines first, at most
## OTHERS_PER_SEASON of others' with one muted "more" line, and another's raise notifies only at war with the viewer or within
## NOTIFY_RANGE of the viewer's land. Split from test_log_lines.gd to keep both under the size limit.
extends GutTest

const MAP_PATH := "res://data/maps/north_italy.tres"
const DEFS_PATH := "res://data/defs/game_defs.tres"
const SAVONA := Vector2i(7, 12)
const GENOA := Vector2i(8, 13)

var _g: Game


func before_each() -> void:
	var defs := load(DEFS_PATH) as GameDefs
	_g = Game.new_scenario(load(MAP_PATH) as MapData, defs, defs.scenarios[defs.scenarios.size() - 1], 1480)
	assert_true(bool(_g.act("choose_country", {"tag": &"GEN"})["ok"]))


func _work(action: StringName, family: int, level_to: int, hex: Vector2i, seasons: int, tag: StringName = &"GEN") -> Work:
	var w := Work.new()
	w.id = 1
	w.tag = tag
	w.hex = hex
	w.action = action
	w.family = family
	w.level_to = level_to
	w.started_turn = _g.turn
	w.seasons = seasons
	w.seasons_left = seasons
	return w


func _emit(kind: String, w: Work, extra: Dictionary = {}) -> Dictionary:
	var event := {"kind": kind, "tag": w.tag, "hex": w.hex, "work": w.to_dict()}
	event.merge(extra)
	_g.emit(event)
	return _g.chronicle.entries[_g.chronicle.entries.size() - 1]


func _known() -> StringName:
	return Knowledge.known(_g, &"GEN")[0]


# ----- M8 (m8-build-spec.md 4.14, D39): what others did in the log ---------------------------------------------------

## A raise of `tag` at `hex` in this season, from the real producer's event shape (Military.raise_check's army_raised).
func _raise(tag: StringName, hex: Vector2i) -> Dictionary:
	_g.emit({"kind": "army_raised", "tag": tag, "hex": hex, "army": 1, "units": [], "kind_id": 0, "count": 2,
		"men": 1000, "ducats": 0, "goods": {}, "name": "Army", "witnesses": ["GEN", String(tag)]})
	return _g.chronicle.entries[_g.chronicle.entries.size() - 1]


## The first land hex at least NOTIFY_RANGE + 1 from every district of Genoa (or (-1, -1)).
func _far_from_genoa() -> Vector2i:
	var mine := Territory.districts(_g, Countries.by_tag(_g, &"GEN").id)
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if not _g.map.is_land(hex):
			continue
		var near := false
		for d: int in mine:
			if ImproveRules.hex_distance(hex, _g.map.hex_of(d)) <= LogLines.NOTIFY_RANGE:
				near = true
				break
		if not near:
			return hex
	return Vector2i(-1, -1)


func test_others_are_capped_a_season_and_the_rest_counted() -> void:
	var known := _known()
	var own := _emit("work_started", _work(Works.BUILD, ImproveRules.VINEYARD, 1, SAVONA, 4))  # the viewer's, first in time
	var others := LogLines.OTHERS_PER_SEASON + 6
	for k: int in others:
		_emit("work_finished", _work(Works.BUILD, ImproveRules.VINEYARD, 1, Vector2i(k % 20, 3 + k % 9), 4, known),
			{"witnesses": ["GEN", String(known)]})
	assert_false(LogLines.line_of(_g, own, &"GEN").is_empty(), "the viewer's own line exists")
	var seasons := LogLines.entries(_g, &"GEN", &"all")
	assert_eq(seasons.size(), 1, "one season")
	var lines: Array = seasons[0]["lines"]
	# The choice of Genoa is the viewer's line of the same season too (the game emits it).
	assert_eq(lines.size(), _mine_count(lines) + LogLines.OTHERS_PER_SEASON + 1, "the viewer's lines, 24 of others, the more line")
	assert_eq(_mine_count(lines), 2, "the choice and the viewer's own work")
	assert_true(bool(lines[0]["mine"]), "the viewer's lines come first, though the others are newer")
	assert_eq(_others_count(lines), LogLines.OTHERS_PER_SEASON, "24 of others")
	var more: Dictionary = lines[lines.size() - 1]
	assert_eq(str(more["text"]), "and 6 more about other countries", "the count of the others the cap leaves out")
	assert_eq(more["hex"], WorksView.NO_HEX, "the more line has no link")
	assert_eq(more["tone"], "muted", "the more line is muted")


func test_exactly_the_cap_of_others_has_no_more_line() -> void:
	var known := _known()
	for k: int in LogLines.OTHERS_PER_SEASON:
		_emit("work_finished", _work(Works.BUILD, ImproveRules.VINEYARD, 1, Vector2i(k % 20, 3 + k % 9), 4, known),
			{"witnesses": ["GEN", String(known)]})
	var lines: Array = LogLines.entries(_g, &"GEN", &"all")[0]["lines"]
	assert_eq(_others_count(lines), LogLines.OTHERS_PER_SEASON, "24 others")
	for line: Dictionary in lines:
		assert_ne(str(line["text"]).begins_with("and "), true, "P: no more line at the cap")


func _mine_count(lines: Array) -> int:
	var n := 0
	for line: Dictionary in lines:
		if bool(line["mine"]):
			n += 1
	return n


func _others_count(lines: Array) -> int:
	var n := 0
	for line: Dictionary in lines:
		if not bool(line["mine"]) and str(line["text"]) != "" and not str(line["text"]).begins_with("and "):
			n += 1
	return n


func test_a_raise_near_the_viewer_notifies_and_a_far_one_at_peace_does_not() -> void:
	var near_hex := _g.map.hex_of(Territory.districts(_g, Countries.by_tag(_g, &"GEN").id)[0])
	var other := _known()
	assert_true(bool(LogLines.line_of(_g, _raise(other, near_hex), &"GEN")["notify"]), "a raise within the range notifies")
	var far := _far_from_genoa()
	assert_ne(far, Vector2i(-1, -1), "a land hex far from Genoa")
	assert_false(Wars.at_war(_g, other, &"GEN"), "the other is at peace with Genoa")
	assert_false(bool(LogLines.line_of(_g, _raise(other, far), &"GEN")["notify"]), "P: a far raise at peace does not notify")


func test_a_far_raise_by_a_country_at_war_notifies() -> void:
	var far := _far_from_genoa()
	var enemy := _known()
	WarFixture.at_war(_g, enemy, &"GEN")
	assert_true(bool(LogLines.line_of(_g, _raise(enemy, far), &"GEN")["notify"]), "a country at war with the viewer notifies from anywhere")



## A capture between two others (owners_changed, a land event: fog build R10, R29, R30) is told to Genoa by the hexes Genoa has
## discovered, and names only those: a hex it has not discovered is never named (a planted fault would name both).
func test_a_capture_between_others_names_only_the_hexes_the_viewer_discovered() -> void:
	FogFixture.thin(_g, &"GEN", 0)  # Genoa keeps its land sight: Savona is its, the far hex is not discovered
	var far := _far_from_genoa()
	assert_ne(far, Vector2i(-1, -1), "a land hex far from Genoa")
	assert_true(Knowledge.discovered(_g, &"GEN", SAVONA), "precondition: Genoa discovered Savona")
	assert_false(Knowledge.discovered(_g, &"GEN", far), "precondition: Genoa has not discovered the far hex")
	_g.emit({"kind": "owners_changed", "tag": &"SAV", "others": [&"MLO"], "hexes": [SAVONA, far]})
	var entry := _g.chronicle.entries[_g.chronicle.entries.size() - 1]
	var line := LogLines.line_of(_g, entry, &"GEN")
	assert_false(line.is_empty(), "Genoa is told of a capture on a hex it discovered")
	assert_true(str(line["text"]).contains(Words.place(_g, SAVONA)), str(line["text"]))
	assert_false(str(line["text"]).contains(Words.place(_g, far)), "P: an undiscovered hex is not named: %s" % str(line["text"]))
	assert_false(LogLines.filters_of(_g, entry, &"GEN").is_empty(), "the filters agree with the line")
	# Planted fault: a capture on the far hex alone reaches no line of Genoa's, though Genoa knows the actor's neighbours.
	_g.emit({"kind": "owners_changed", "tag": &"SAV", "others": [&"MLO"], "hexes": [far]})
	var alone := _g.chronicle.entries[_g.chronicle.entries.size() - 1]
	assert_true(LogLines.line_of(_g, alone, &"GEN").is_empty(), "P: no discovered hex, no line")
	assert_true(LogLines.filters_of(_g, alone, &"GEN").is_empty(), "and no filter")


# ----- #504: another country's work names its place only as far as the viewer knows it ---------------------------------


## The line of another's finished vineyard on `hex`, told to Genoa by its knowing the actor (an entry with no land flag and
## no witness list, as an old save holds), so Genoa may read it of a hex it has not discovered.
func _others_work_text(who: StringName, hex: Vector2i) -> String:
	var w := _work(Works.BUILD, ImproveRules.VINEYARD, 1, hex, 4, who)
	var entry := {"kind": "work_finished", "tag": String(who), "hex": hex, "work": w.to_dict(), "turn": _g.turn}
	return str(LogLines.line_of(_g, entry, &"GEN").get("text", ""))


func test_others_work_on_a_named_town_names_it() -> void:
	var other := _known()
	var who := LogLines.short_name(_g, other)
	var genoa := Vector2i(8, 13)
	assert_eq(_others_work_text(other, genoa), "%s finished a vineyard at Genoa (8, 13)." % who)
	assert_eq(_others_work_text(other, SAVONA), "%s finished a vineyard at (7, 12) near Savona." % who)


## No new fact (#504): on an undiscovered hex (its own town unknown, or a known town near it) only the coordinates; beside
## a town the viewer has not discovered, never that town's name (a discovered town may stand for it).
func test_others_work_tells_no_name_the_viewer_has_not_discovered() -> void:
	FogFixture.thin(_g, &"GEN", 0)
	var other := _known()
	var who := LogLines.short_name(_g, other)
	var unseen_town := Vector2i(-1, -1)
	var beside := Vector2i(-1, -1)  # a discovered hex whose nearest named place is undiscovered
	var hidden := ""  # that place's name
	for place: Dictionary in _g.map.places:
		var at: Vector2i = place.get("hex", Vector2i(-1, -1))
		if Improve.entry_name(_g, place) == "" or Knowledge.discovered(_g, &"GEN", at):
			continue
		if unseen_town.x < 0:
			unseen_town = at
		for d: int in 6:
			var n := ImproveRules.neighbour(at, d)
			if beside.x < 0 and _g.map.is_land(n) and Knowledge.discovered(_g, &"GEN", n) \
					and Words.at(_g, n).ends_with(" near " + Improve.entry_name(_g, place)):
				beside = n
				hidden = Improve.entry_name(_g, place)
	var unseen_beside := Vector2i(-1, -1)  # an undiscovered hex whose nearest named place is discovered
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if unseen_beside.x >= 0 or not _g.map.is_land(hex) or Knowledge.discovered(_g, &"GEN", hex):
			continue
		for place: Dictionary in _g.map.places:
			var name := Improve.entry_name(_g, place)
			if name != "" and Knowledge.discovered(_g, &"GEN", place.get("hex", Vector2i(-1, -1)) as Vector2i) 					and Words.at(_g, hex).ends_with(" near " + name):
				unseen_beside = hex
	assert_ne(unseen_beside, Vector2i(-1, -1), "an undiscovered hex near a town Genoa knows")
	assert_ne(unseen_town, Vector2i(-1, -1), "a named town Genoa has not discovered")
	assert_ne(beside, Vector2i(-1, -1), "a discovered hex beside such a town")
	assert_eq(_others_work_text(other, unseen_town), "%s finished a vineyard at (%d, %d)." % [who, unseen_town.x,
		unseen_town.y])
	var told := _others_work_text(other, beside)
	assert_string_contains(told, "(%d, %d)" % [beside.x, beside.y])
	assert_false(told.contains(hidden), "the undiscovered town %s is named: %s" % [hidden, told])
	assert_eq(_others_work_text(other, unseen_beside), "%s finished a vineyard at (%d, %d)." % [who, unseen_beside.x,
		unseen_beside.y])


## An undiscovered named town with a discovered land hex beside it whose line would say "near" it, under thin fog:
## [that hex, the town's name].
func _beside_an_unseen_town() -> Array:
	FogFixture.thin(_g, &"GEN", 0)
	for place: Dictionary in _g.map.places:
		var at: Vector2i = place.get("hex", Vector2i(-1, -1))
		var name := Improve.entry_name(_g, place)
		if name == "" or Knowledge.discovered(_g, &"GEN", at):
			continue
		for d: int in 6:
			var n := ImproveRules.neighbour(at, d)
			if _g.map.is_land(n) and Knowledge.discovered(_g, &"GEN", n) and Words.at(_g, n).ends_with(" near " + name):
				return [n, name]
	return [Vector2i(-1, -1), ""]


## The text Genoa reads of a hand-made entry of `kind` on `hex` (as the chronicle stores it).
func _read(kind: String, who: StringName, hex: Vector2i, extra: Dictionary = {}) -> String:
	var entry := {"kind": kind, "tag": String(who), "hex": hex, "turn": _g.turn, "witnesses": ["GEN", String(who)]}
	entry.merge(extra, true)
	return str(LogLines.line_of(_g, entry, &"GEN").get("text", ""))


func test_foreign_army_lines_name_no_undiscovered_town() -> void:
	var found := _beside_an_unseen_town()
	var hex: Vector2i = found[0]
	assert_ne(hex, Vector2i(-1, -1))
	var other := _known()
	var coords := "at (%d, %d)" % [hex.x, hex.y]
	var texts: Array[String] = [
		_read("army_raised", other, hex, {"count": 1, "men": 500}),
		_read("army_disbanded", other, hex, {"men": 500}),
		_read("army_starved", other, hex, {"why": "out_of_supply", "lost": 10}),
		_read("unit_lost", other, hex, {"why": "starved"}),
	]
	var told := 0
	for text: String in texts:
		told += 1 if text.contains(coords) and not text.contains(str(found[1])) else 0
	assert_eq(told, 4, str(texts))


func test_land_war_and_capital_lines_name_no_undiscovered_town() -> void:
	var found := _beside_an_unseen_town()
	var hex: Vector2i = found[0]
	var other := _known()
	var coords := "(%d, %d)" % [hex.x, hex.y]
	var land := {"land": true}
	var texts: Array[String] = [
		_read("owners_changed", other, hex, {"hexes": [hex], "others": [], "land": true}),
		_read("owners_changed", &"GEN", hex, {"hexes": [hex, GENOA], "others": [String(other)], "barracks": [hex],
			"land": true}),
		_read("district_captured", other, hex, land.merged({"by": "walk", "others": []})),
		_read("district_captured", &"GEN", hex, land.merged({"by": "walk", "others": [String(other)]})),
		_read("capital_moved", &"GEN", hex, {"from": hex, "by": ""}),
	]
	var told := 0
	for text: String in texts:
		told += 1 if text.contains(coords) and not text.contains(str(found[1])) else 0
	assert_eq(told, texts.size(), str(texts))


## The season report's "What befell" raise and the foreign army in sight tell no such name either.
func test_the_report_names_no_undiscovered_town_for_others() -> void:
	var found := _beside_an_unseen_town()
	var hex: Vector2i = found[0]
	var other := _known()
	_g.emit({"kind": "army_raised", "tag": other, "hex": hex, "army": 1, "units": [], "kind_id": 0, "count": 1,
		"men": 500, "ducats": 0, "goods": {}, "name": "Army", "witnesses": ["GEN", String(other)]})
	ArmyFixture.army(_g, other, hex, 0, 1)
	var turn := _g.turn
	assert_true(bool(Season.run(_g)["ok"]))
	var lines := SummaryDoings.of(_g, &"GEN", turn)
	lines.append_array(SummaryArmies.of(_g, &"GEN", turn)["sight"] as Array[Dictionary])
	var told: Array[String] = []
	for line: Dictionary in lines:
		var text := str(line["text"])
		if text.contains("at (%d, %d)" % [hex.x, hex.y]) and not text.contains(str(found[1])):
			told.append(text)
	assert_eq(told.size(), 2, str(lines.map(func(l: Dictionary) -> String: return l["text"])))
