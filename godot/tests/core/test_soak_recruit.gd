## The soak's raising measures (docs/design/recruitment-queue.md section 9; task RQ12): the barracks counts as a work begun,
## a season's start counts the countries with nowhere to raise and the queued companies that wait, the season's events count
## ready companies, lost queues, capital moves and districts taken, and the report reads the records back from JSON.
@warning_ignore_start("integer_division")
extends GutTest

const MAN := &"MAN"
const SAV := &"SAV"
const MANTUA_ENEMY := &"VEN"


func test_the_barracks_counts_as_a_work_begun() -> void:
	var judge := SoakGame.Judge.new()
	judge.on_act(SAV, "build_barracks", {"tag": SAV}, {"ok": true}, {"ok": true})
	assert_eq(int(judge.works.get("SAV", 0)), 1, "a barracks is a work")


func test_a_siege_on_the_only_raising_place_counts_the_season_and_the_waiting_company() -> void:
	var g := AiFixture.watch()
	var capital := Countries.by_tag(g, MAN).capital
	var queued := g.act("raise", {"hex": capital, "kind": 0, "count": 1, "tag": MAN})
	assert_true(bool(queued["ok"]), str(queued.get("reason", "")))
	var count := SoakRecruit.start(g)
	SoakRecruit.look(g, count, 0)
	assert_eq(int(count["MAN"]["no_raise"]), 0, "its capital is free")
	assert_eq(int(count["MAN"]["waited"]), 1, "a queued company stands at the season's start")
	WarFixture.at_war(g, MANTUA_ENEMY, MAN)
	var siege := Siege.new()
	siege.hex = capital
	siege.besieger = MANTUA_ENEMY
	g.sieges.append(siege)
	g.version += 1
	SoakRecruit.look(g, count, 1)
	SoakRecruit.look(g, count, 2)
	assert_eq(int(count["MAN"]["no_raise"]), 2, "besieged: nowhere to raise")
	assert_eq(int(count["MAN"]["no_raise_longest"]), 2)
	assert_eq(int(count["SAV"]["no_raise"]), 0, "another country is not touched")
	g.sieges.clear()
	g.version += 1
	SoakRecruit.look(g, count, 3)
	siege.hex = capital
	g.sieges.append(siege)
	g.version += 1
	SoakRecruit.look(g, count, 4)
	assert_eq(int(count["MAN"]["no_raise"]), 3, "counted again")
	assert_eq(int(count["MAN"]["no_raise_longest"]), 2, "the longest run, not the sum")


func test_the_war_goal_is_met_once_the_men_reach_it() -> void:
	var g := AiFixture.watch()
	var count := SoakRecruit.start(g)
	var goal := SoakRecruit.war_goal(g, SAV)
	assert_gte(goal, g.defs.ai.min_army_men)
	assert_lt(Armies.men_of_country(g, SAV), goal, "Savoy starts under it")
	SoakRecruit.look(g, count, 0)
	assert_eq(int(count["SAV"]["goal_season"]), SoakRecruit.NEVER)
	var capital := Countries.by_tag(g, SAV).capital
	var army := Armies.create(g, SAV, capital, "Test")
	Armies.add_units(g, army, 0, 1 + goal / g.defs.unit_def(0).men, g.turn, capital)
	SoakRecruit.look(g, count, 7)
	SoakRecruit.look(g, count, 9)
	assert_eq(int(count["SAV"]["goal_season"]), 7, "the first season it was met")


func test_the_events_count_and_the_report_reads_them_back_from_json() -> void:
	var g := AiFixture.watch()
	var count := SoakRecruit.start(g)
	SoakRecruit.tally([
		{"kind": "army_raised", "tag": MAN, "count": 1},
		{"kind": "muster_lost", "tag": MAN, "count": 3, "ducats": 75},
		{"kind": "capital_moved", "tag": MAN},
		{"kind": "district_captured", "tag": SAV, "owner": "MLO"},
		{"kind": "district_captured", "tag": SAV, "owner": "SAV"},
	], count)
	assert_eq(int(count["MAN"]["raised"]), 1)
	assert_eq(int(count["MAN"]["queues_lost"]), 1)
	assert_eq(int(count["MAN"]["companies_lost"]), 3)
	assert_eq(int(count["MAN"]["ducats_lost"]), 75)
	assert_eq(int(count["MAN"]["capital_moves"]), 1)
	assert_eq(int(count["SAV"]["captures"]), 1, "a retake of its own land is not counted")
	var records := {"MAN": {"men": 10, "land": 3}, "SAV": {"men": 40, "land": 9}}
	SoakRecruit.finish(g, count, 4, records)
	assert_eq(int(records["MAN"]["companies_lost"]), 3)
	assert_false((records["MAN"] as Dictionary).has("no_raise_run"), "the running count is not part of the record")
	var games: Array = JSON.parse_string(JSON.stringify([{"played": 4, "wars": 1, "rows": records}]))
	var rows := SoakRecruit.rows(games)
	var values := {}
	for r: Dictionary in rows:
		values[r["measure"]] = r["value"]
	assert_eq(values.get("capital moves a game (mean)"), "1.00")
	assert_eq(values.get("districts taken a war"), "1.00")
	assert_eq(values.get("queues lost a game (mean), with their companies"), "1.00 (3.00)")
	assert_string_contains(SoakRecruit.markdown(games), "| MAN | 0.0 | 0 | 1.0 |")
	assert_eq(SoakRecruit.rows([{"played": 4, "rows": {"MAN": {"men": 1}}}]).size(), 0, "a record without the measures gives none")
