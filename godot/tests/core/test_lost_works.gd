## A work whose country no longer holds the hex (#506): until the works phase drops it as lost, no screen lists it
## (Works.lost), the loser's or the new owner's, and the new owner's checks refuse without naming it.
extends GutTest

const GEN := &"GEN"
const MLO := &"MLO"
const VINEYARD := Vector2i(7, 12)
const WOODS := Vector2i(9, 11)
const TOWN := Vector2i(6, 13)
const AUTUMN := 3
const WINE := 3

var _g: Game


func before_each() -> void:
	var defs := EconomyFixture.defs()
	defs.start_treasury_base = 1000000
	defs.reserve_seasons = 10000
	_g = Game.new_scenario(EconomyFixture.map(), defs, defs.scenarios[defs.scenarios.size() - 1], 1480)
	assert_true(bool(_g.act("choose_country", {"tag": GEN})["ok"]))
	_g.improvement.clear(VINEYARD)
	_g.districts.clear()
	_g.version += 1
	for good: int in _g.defs.goods.size():
		_g.dev_goods(GEN, good, 1000)


func _begin(action: String, hex: Vector2i, family: int = 0) -> void:
	var args := {"hex": hex, "tag": GEN}
	if family > 0:
		args["family"] = family
	var verdict := _g.act(action, args)
	assert_true(bool(verdict["ok"]), "%s at %s: %s" % [action, hex, verdict["reason"]])


## A work of `tag` on the player's town put straight into the state (the pair rules refuse an upgrade there as an order).
## For MLO it is a lost work on land the player has taken: the Study, the outlook and the cards show the player's land only.
func _put(tag: StringName, action: StringName, level_to: int = 0) -> void:
	var w := Work.new()
	w.id = _g.state.next_work_id
	_g.state.next_work_id += 1
	w.tag = tag
	w.hex = TOWN
	w.action = action
	w.family = ImproveRules.SETTLEMENT
	w.level_to = level_to
	w.started_turn = _g.turn
	w.seasons = 8
	w.seasons_left = 8
	_g.state.works.append(w)
	_g.version += 1


func _cede(hex: Vector2i) -> void:
	assert_eq(_g.dev_transfer([hex] as Array[Vector2i], Countries.by_tag(_g, MLO).id), 1, "the hex is ceded")
	assert_not_null(_g.state.work_at(hex), "the work waits for the works phase")


func _row_of(rows: Array, hex: Vector2i) -> Dictionary:
	for row: Dictionary in rows:
		if row["hex"] == hex:
			return row
	return {}


func _second_snow_hex() -> Vector2i:
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if hex != WOODS and int(_g.map.climate[i]) == 0 and Territory.owner_tag(_g, hex) == GEN \
				and bool(_g.check("build", {"hex": hex, "family": ImproveRules.TIMBER, "tag": GEN})["ok"]):
			return hex
	return WorksView.NO_HEX


func test_the_winter_reminder_leaves_a_lost_work_out() -> void:
	var other := _second_snow_hex()
	_begin("build", WOODS, ImproveRules.TIMBER)
	_begin("build", other, ImproveRules.TIMBER)
	_g.turn = AUTUMN
	_cede(WOODS)
	var line := Reminders.winter_halt(_g, GEN)
	assert_eq(line.get("text", ""), "Winter comes: 1 work in the snow stops until spring: timber, first stage, %s." % Words.place(_g, other))
	assert_eq(line.get("hex"), other)
	_cede(other)
	assert_eq(Reminders.winter_halt(_g, GEN), {})
	assert_eq(Reminders.winter_halt(_g, MLO), {}, "the new owner did not order it")


func test_a_goods_reminder_does_not_point_at_a_lost_work() -> void:
	_begin("build", VINEYARD, ImproveRules.VINEYARD)
	var view := StateView.of(_g.state)
	for i: int in Territory.districts(_g, Countries.by_tag(_g, GEN).id):
		var hex := _g.map.hex_of(i)
		if hex != VINEYARD and int(Economy.district_base(_g, view, hex)["good"]) == WINE:
			_g.improvement.clear(hex)
	_g.districts.clear()
	_g.version += 1
	var goods: Array[int] = [WINE]
	assert_eq(Reminders._maker(_g, Countries.by_tag(_g, GEN), goods, _g.turn + 8), VINEYARD, "the work will make it")
	_cede(VINEYARD)
	assert_eq(Reminders._maker(_g, Countries.by_tag(_g, GEN), goods, _g.turn + 8), WorksView.NO_HEX)


func test_the_works_lists_and_the_hex_card_leave_it_out() -> void:
	_put(GEN, Works.UPGRADE, 4)
	assert_ne(HexCard.work_text(_g, TOWN), "")
	assert_eq(WorksView.of_country(_g, GEN).size(), 1)
	_cede(TOWN)
	assert_eq(HexCard.work_text(_g, TOWN), "")
	assert_eq(WorksView.at(_g, TOWN, GEN), {})
	assert_eq(WorksView.of_country(_g, GEN).size(), 0)
	assert_eq((TileView.of(_g, GEN, TOWN)["job"] as Dictionary), {}, "no job on what is now foreign land")


func test_the_season_report_has_no_under_way_line_for_it() -> void:
	_put(GEN, Works.UPGRADE, 4)
	assert_true(bool(Season.run(_g)["ok"]))
	_begin("build", VINEYARD, ImproveRules.VINEYARD)  # an order of the season: the report is not a quiet one
	assert_true(bool(Season.run(_g)["ok"]))
	var before := str(SeasonSummary.of(_g, GEN, _g.turn - 1))
	assert_string_contains(before, "Under way: ")
	assert_string_contains(before, "2 under way")
	_cede(TOWN)
	var after := str(SeasonSummary.of(_g, GEN, _g.turn - 1))
	assert_false(after.contains("Under way: "), "no line")
	assert_string_contains(after, "1 under way")


func test_the_study_rows_do_not_name_it() -> void:
	_put(MLO, Works.UPGRADE, 4)
	var district := _row_of(StudyEconomy.districts(_g, GEN)["rows"] as Array, TOWN)
	assert_false(district.is_empty(), "the town is a row of its owner")
	assert_eq(district.get("work"), {})
	assert_false(str(district.get("what")).contains("under way"), str(district.get("what")))
	var town := _row_of(StudyPeople.of(_g, GEN, 12)["rows"] as Array, TOWN)
	assert_false(town.is_empty())
	assert_false(str(town.get("what")).contains("under way"), str(town.get("what")))


func test_the_town_outlook_and_the_full_town_reminder_ignore_it() -> void:
	_put(MLO, Works.UPGRADE, 4)
	var outlook := str(PeopleView.outlook(_g, TOWN).get("text", ""))
	assert_string_contains(outlook, "walls would give room")
	assert_true(_g.dev_people(TOWN, 20000))
	_g.version += 1
	assert_string_contains(str(Reminders.town_full(_g, GEN).get("text", "")), "is full at 20,000 people")


func test_a_village_outlook_is_not_stayed_by_it() -> void:
	_put(MLO, Works.UPGRADE, 4)
	_g.state.level[_g.map.index_of(TOWN)] = 2
	_g.districts.clear()
	_g.version += 1
	var outlook := str(PeopleView.outlook(_g, TOWN).get("text", ""))
	assert_ne(outlook, "")
	assert_false(outlook.contains("work is under way"), outlook)


func test_the_tile_window_of_the_new_owner_leaves_it_out() -> void:
	_put(MLO, Works.UPGRADE, 4)
	var view := TileView.of(_g, GEN, TOWN)
	assert_true(bool((view["job"] as Dictionary).get("idle", false)), "no work under way")
	var rows: Array = []
	for group: Dictionary in TileBuildings.of(_g, GEN, TOWN)["groups"]:
		rows.append_array(group["rows"] as Array)
	assert_eq(rows.filter(func(r: Dictionary) -> bool: return r["id"] == "work").size(), 0, "no work row")
	var refused := rows.filter(func(r: Dictionary) -> bool: return str(r["reason"]).to_lower().contains(Works.LOST_WORDS))
	assert_gt(refused.size(), 0, "the offers stand, refused with the lost words")
	assert_false(str(rows).contains("under way"), "no row names the lost work")


func test_a_lost_barracks_is_not_being_built() -> void:
	_put(MLO, Works.BARRACKS)
	assert_true(BarracksView.offered(_g, TOWN))
	var card := BuildingCard.of(_g, GEN, TOWN, BarracksView.option())
	var verdict := str((card.get("verdict", {}) as Dictionary).get("text", ""))
	assert_string_contains(verdict.to_lower(), Works.LOST_WORDS)


func test_the_new_owner_is_refused_without_naming_it_until_the_season_ends() -> void:
	_put(MLO, Works.UPGRADE, 4)
	var args := {"hex": TOWN, "tag": GEN}
	assert_eq(_g.check("upgrade", args), {"ok": false, "reason": Works.LOST_WORDS})
	assert_true(bool(Season.run(_g)["ok"]))
	assert_null(_g.state.work_at(TOWN), "the works phase dropped it")
	assert_ne(str(_g.check("upgrade", args)["reason"]), Works.LOST_WORDS)
