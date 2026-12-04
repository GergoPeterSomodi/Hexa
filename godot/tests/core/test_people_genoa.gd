## Genoa's first year with people growing (docs/architecture/m5-build-spec.md 4.11 (a)): seed 1480, Normal taxes, calm weather,
## no works. Four seasons to the person and the ducat: the people at the start and end of each season and what grew, the towns'
## people and food need, fed, taxes on people and goods, port dues, upkeep, walls, net and treasury (1,002 at the year's end).
extends GutTest

const GENOA := Vector2i(8, 13)
const SAVONA := Vector2i(6, 13)


func _people_of(g: Game, id: int) -> int:
	var total := 0
	for i: int in g.map.hex_count():
		if g.map.land[i] == 1 and int(g.state.owner[i]) == id:
			total += g.state.people[i]
	return total


func _towns_of(g: Game, id: int) -> int:
	var total := 0
	for i: int in g.map.hex_count():
		if g.map.land[i] == 1 and int(g.state.owner[i]) == id and g.state.main_use[i] == Economy.SETTLEMENTS:
			total += g.state.people[i]
	return total


func test_genoas_first_year_with_people_growing() -> void:
	var g := PeopleFixture.genoa()
	var c := Countries.by_tag(g, &"GEN")
	assert_eq(c.treasury, 610)
	assert_eq(_people_of(g, c.id), 82700, "the start people")
	# per season: people at the start, at the end, towns at the start, need, [people, goods, dues, upkeep, walls], net, treasury.
	var years: Array = [
		[82700, 83186, 40000, 4, [65, 5, 30, -8, -4], 88, 698],
		[83186, 83676, 40400, 5, [66, 5, 33, -8, -4], 92, 790],
		[83676, 84171, 40804, 5, [66, 48, 30, -8, -4], 132, 922],
		[84171, 84578, 41212, 5, [66, 5, 21, -8, -4], 80, 1002],
	]
	for n: int in 4:
		var row: Array = years[n]
		var label := "season %d" % (n + 1)
		var before := c.treasury
		assert_eq(_people_of(g, c.id), row[0], "people at the start, " + label)
		assert_eq(_towns_of(g, c.id), row[2], "towns at the start, " + label)
		assert_true(bool(Season.run(g)["ok"]))
		assert_eq(_people_of(g, c.id), row[1], "people at the end, " + label)
		assert_eq(c.food_need, row[3], "food need, " + label)
		assert_eq(c.food_fed, 1000, "fed, " + label)
		var grew := int((c.people_closed["flows"] as PackedInt32Array)[People.GREW])
		assert_eq(grew, int(row[1]) - int(row[0]), "the season's growth is the flow, " + label)
		var totals := EconomyFixture.totals(c.ledger_closed["lines"] as Array)
		var lines: Array = row[4]
		assert_eq(int(totals["tax_people"]), lines[0], "taxes on people, " + label)
		assert_eq(int(totals["tax_goods"]), lines[1], "taxes on goods, " + label)
		assert_eq(int(totals["port_dues"]), lines[2], "port dues, " + label)
		assert_eq(int(totals["upkeep_districts"]), lines[3], "district upkeep, " + label)
		assert_eq(int(totals["upkeep_walls"]), lines[4], "walls, " + label)
		assert_eq(c.treasury - before, row[5], "net, " + label)
		assert_eq(c.treasury, row[6], "treasury, " + label)
	assert_eq(c.treasury, 1002, "the year's treasury (2026-12-04 re-pin: roads no longer count; was 1,067)")


func test_springs_growth_is_genoa_savona_and_three_countryside_hexes() -> void:
	var g := PeopleFixture.genoa()
	var before := g.state.people.duplicate()
	Season.run(g)
	assert_eq(g.state.people[g.map.index_of(GENOA)] - before[g.map.index_of(GENOA)], 300, "Genoa 30,000 x 1 %")
	assert_eq(g.state.people[g.map.index_of(SAVONA)] - before[g.map.index_of(SAVONA)], 100, "Savona 10,000 x 1 %")
	var c := Countries.by_tag(g, &"GEN")
	var grew := 0
	var risen: Array[int] = []
	for i: int in g.map.hex_count():
		if g.map.land[i] == 1 and int(g.state.owner[i]) == c.id and g.state.people[i] != before[i]:
			grew += 1
			risen.append(g.state.people[i] - before[i])
	risen.sort()
	# 2026-12-04 re-pin: the olives and the timber camp are no longer districts, so four hexes grow.
	assert_eq(risen, [6, 80, 100, 300], "two countryside hexes, Savona and Genoa grow")
	assert_eq(grew, 4)
