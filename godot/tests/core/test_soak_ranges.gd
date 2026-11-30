## The soak's expected ranges (tools/soak_ranges.gd, m8-build-spec.md 4.17): a row known over (an open issue) is printed with
## its note and does not fail the run; every other range still fails.
extends GutTest

const AI_WORST := "the AI season, worst ms"
const EUROPE_MEAN := "the AI season, mean ms"


func test_the_ai_season_worst_over_its_range_passes_with_its_note() -> void:
	var games := _games(100, {})
	assert_false(SoakRanges.failed(SoakRanges.rows("ai", games)), "the made-up games are inside every range")
	games = _games(100, {"ai_ms_worst": 520.0})
	var table := SoakRanges.rows("ai", games)
	var row := _find(table, AI_WORST)
	assert_true(bool(row["judged"]))
	assert_false(bool(row["ok"]), "still measured against its range")
	assert_eq(row["value"], "520")
	assert_false(SoakRanges.failed(table))
	assert_string_contains(SoakRanges.markdown("ai", games, table),
		"| %s | 520 | <= 400 | KNOWN OVER (issue #510) |" % AI_WORST)


func test_the_europe_mean_over_its_range_passes_with_its_note() -> void:
	var games := _games(4, {"ai_ms_mean": 20000.0})
	var table := SoakRanges.rows("europe", games)
	assert_false(bool(_find(table, EUROPE_MEAN)["ok"]))
	assert_false(SoakRanges.failed(table))
	assert_string_contains(SoakRanges.markdown("europe", games, table),
		"| %s | 20000 | <= 3000 | KNOWN OVER (issue #440) |" % EUROPE_MEAN)


func test_a_normal_broken_range_still_fails_beside_a_known_over_row() -> void:
	var games := _games(100, {"ai_ms_worst": 520.0, "stats_ms_worst": 90.0})
	var table := SoakRanges.rows("ai", games)
	assert_true(SoakRanges.failed(table))
	assert_string_contains(SoakRanges.markdown("ai", games, table), "| the stats phase, worst ms | 90.0 | <= 60 | OUT OF RANGE |")
	assert_true(SoakRanges.failed(SoakRanges.rows("passive", _games(20, {"passive_declared": false}))))


func test_only_the_two_ai_season_rows_are_known_over() -> void:
	var listed: Array[String] = []
	for suite: String in SoakRanges.FULL:
		for r: Dictionary in SoakRanges.rows(suite, _games(int(SoakRanges.FULL[suite]), {})):
			if int(r["known_over"]) != 0:
				listed.append(str(r["measure"]))
	assert_eq(listed, [AI_WORST, EUROPE_MEAN] as Array[String])


## `count` game records inside every range of every suite, with `change` over them.
func _games(count: int, change: Dictionary) -> Array:
	var record := {"seed": 1, "played": 80, "failure": [], "wars": 4, "ended": 4, "ended_by_peace": 3, "battles": 6,
		"share_max": 200, "negative": 0, "countries": 13, "treasury_max": 1000, "people_permille": 1100, "men_permille": 20,
		"works_per_country_year": 1.0, "refused_per_seat": 0.5, "orders_per_army": 0.1, "ai_ms_worst": 300.0,
		"ai_ms_mean": 100.0, "stats_ms_worst": 10.0, "save_bytes": 100000, "chronicle_seasons": 40, "passive_declared": true,
		"passive_lost": true}
	record.merge(change, true)
	var games: Array = []
	for _n: int in count:
		games.append(record.duplicate())
	return games


func _find(table: Array[Dictionary], measure: String) -> Dictionary:
	for r: Dictionary in table:
		if r["measure"] == measure:
			return r
	fail_test("no row '%s'" % measure)
	return {}
