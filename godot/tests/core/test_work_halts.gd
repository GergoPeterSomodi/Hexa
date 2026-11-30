## Each halt of a work is said with its real reason (#496): a work on occupied or besieged land is "halted by war", never
## "stopped for the winter", on the hex card, in the tile window's view, in the season report and in the winter reminder;
## a snow winter keeps its own words. The window's job line is pinned in tests/shell/test_tile_window_foldin.gd.
extends GutTest

const GEN := &"GEN"
## Genoa's snow woodland and its frost-land vineyard (the economy fixture).
const WOODS := Vector2i(9, 11)
const SAVONA := Vector2i(7, 12)
const WINTER := 4
const AUTUMN := 3

var _g: Game
var _enemy: StringName


func before_each() -> void:
	_g = EconomyFixture.game(GEN, true)
	_enemy = WarFixture.neighbour_of(_g, GEN)
	assert_true(bool(_g.act("build", {"hex": SAVONA, "family": ImproveRules.VINEYARD, "tag": GEN})["ok"]))
	assert_true(bool(_g.act("build", {"hex": WOODS, "family": ImproveRules.TIMBER, "tag": GEN})["ok"]))


func _occupy(hex: Vector2i) -> void:
	WarFixture.at_war(_g, _enemy, GEN)
	Occupation.capture(_g, hex, _enemy, &"walk", {})
	_g.version += 1


func _besiege(hex: Vector2i) -> void:
	WarFixture.at_war(_g, _enemy, GEN)
	var s := Siege.new()
	s.hex = hex
	s.besieger = _enemy
	_g.sieges.append(s)
	_g.version += 1


func _card_line(hex: Vector2i) -> String:
	return HexCard.work_text(_g, hex)


func test_the_reasons_and_their_words() -> void:
	var work := _g.state.work_at(WOODS)
	assert_eq(Works.halt_reason(_g, work, AUTUMN), &"")
	assert_eq(Works.halt_reason(_g, work, WINTER), Works.HALT_WINTER)
	_occupy(WOODS)
	assert_eq(Works.halt_reason(_g, work, AUTUMN), Works.HALT_WAR)
	assert_eq(Works.halt_reason(_g, work, WINTER), Works.HALT_WAR, "war before the winter: it has no date")
	assert_eq([Works.halt_words(Works.HALT_WAR), Works.halt_words(Works.HALT_WINTER), Works.halt_words(&"")],
		["halted by war", "stopped for the winter", ""])


func test_the_hex_card_says_war_on_occupied_land() -> void:
	_occupy(SAVONA)
	assert_eq(_card_line(SAVONA), "vineyard, first stage: halted by war")


func test_the_hex_card_says_war_under_siege_in_a_snow_winter_too() -> void:
	_g.turn = WINTER
	assert_string_contains(_card_line(WOODS), ": stopped for the winter, ready ")
	_besiege(WOODS)
	assert_eq(_card_line(WOODS), "timber, first stage: halted by war")


func test_the_season_report_says_war() -> void:
	assert_true(bool(Season.run(_g)["ok"]))
	_occupy(SAVONA)
	assert_true(bool(Season.run(_g)["ok"]))
	var found: Array[Array] = []
	for section: Dictionary in SeasonSummary.of(_g, GEN, _g.turn - 1)["sections"]:
		for line: Dictionary in section["lines"]:
			if str(line["text"]).begins_with("Under way") and line.get("hex", Vector2i.ZERO) == SAVONA:
				found.append([line["text"], line["tone"]])
	assert_eq(found, [["Under way: %s: halted by war." % WorksView.line(_g, _g.state.work_at(SAVONA)), "warn"]]
		as Array[Array])


func test_winter_comes_leaves_out_a_work_war_halts() -> void:
	_g.turn = AUTUMN
	assert_string_contains(str(Reminders.winter_halt(_g, GEN)["text"]), "1 work in the snow")
	_occupy(SAVONA)
	var line := Reminders.winter_halt(_g, GEN)
	assert_eq(line["text"], "Winter comes: 1 work in the snow stops until spring: %s." % WorksView.line(_g,
		_g.state.work_at(WOODS)), "the occupied vineyard on frost land is not the winter's")
	_besiege(WOODS)
	assert_eq(Reminders.winter_halt(_g, GEN), {}, "nor is a work in the snow that war halts")


## The log's "Begun" line of a work whose land is occupied now has no date to give.
func test_the_begun_line_says_war() -> void:
	_occupy(SAVONA)
	var found := ""
	for entry: Dictionary in _g.chronicle.entries:
		if str(entry.get("kind", "")) == "work_started" and entry.get("hex", Vector2i.ZERO) == SAVONA:
			found = str(LogLines.line_of(_g, entry, GEN).get("text", ""))
	var head := "Begun: vineyard, first stage, %s." % Words.place(_g, SAVONA)
	assert_string_starts_with(found, head + " Halted by war. (")
	assert_false(found.contains("Ready"), found)


func test_the_districts_row_says_war() -> void:
	var g := InsightsFixture.genoa_1483()
	var town := Vector2i(8, 13)
	var enemy := WarFixture.neighbour_of(g, GEN)
	WarFixture.at_war(g, enemy, GEN)
	Occupation.capture(g, town, enemy, &"walk", {})
	g.version += 1
	var what: Array[String] = []
	for row: Dictionary in StudyEconomy.districts(g, GEN)["rows"]:
		if row["hex"] == town:
			what.append(str(row["what"]))
	assert_eq(what, ["walled town, port · under way: to city, halted by war"] as Array[String])
