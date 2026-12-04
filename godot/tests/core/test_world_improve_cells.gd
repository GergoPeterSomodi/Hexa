## The cell rules of the improvement step (core/systems/improve_rules.gd): each family on its ground, and the stage-3
## reach: a mine or quarry needs no town at stage 3 (removed 2026-12-04); the other goods still need one.
extends GutTest


func test_the_cell_rules_put_each_family_on_its_ground() -> void:
	var plain := {"cover": WorldCover.FARMLAND, "height_m": 90.0, "climate": "frost", "place_distance": 2,
		"town_distance": 2, "river": false, "coast": false}
	assert_true(ImproveRules.cell_allowed(ImproveRules.WHEAT, 3, plain), "wheat on the plain near a town")
	assert_false(ImproveRules.cell_allowed(ImproveRules.HEMP, 1, plain), "hemp needs a river edge")
	var wet := plain.duplicate()
	wet["river"] = true
	assert_true(ImproveRules.cell_allowed(ImproveRules.HEMP, 1, wet), "hemp at a river")
	assert_false(ImproveRules.cell_allowed(ImproveRules.TIMBER, 1, plain), "timber only in woods")
	assert_false(ImproveRules.cell_allowed(ImproveRules.OLIVES, 1, plain), "olives only in the mild winter")
	assert_false(ImproveRules.cell_allowed(ImproveRules.MINES, 1, plain), "mines on rock or high ground")
	assert_false(ImproveRules.cell_allowed(ImproveRules.SALT, 1, plain), "salt only on the coast")
	assert_false(ImproveRules.cell_allowed(ImproveRules.HARBOUR, 1, plain), "a fishing harbour only on the coast")
	assert_false(ImproveRules.cell_allowed(ImproveRules.DYES, 1, plain), "dye works stand beside a town")
	assert_true(ImproveRules.cell_allowed(ImproveRules.SILK, 1, plain), "silk within two hexes of a town")
	var far := plain.duplicate()
	far["town_distance"] = 5
	far["place_distance"] = 5
	assert_true(ImproveRules.cell_allowed(ImproveRules.WHEAT, 1, far), "level 1 anywhere on its ground")
	assert_false(ImproveRules.cell_allowed(ImproveRules.WHEAT, 2, far), "level 2 needs a place within two hexes")
	assert_false(ImproveRules.cell_allowed(ImproveRules.WHEAT, 3, far), "level 3 needs a town")
	assert_false(ImproveRules.cell_allowed(ImproveRules.SILK, 1, far), "no silk far from a town")
	var coast_hill := {"cover": WorldCover.GRASSLAND, "height_m": 300.0, "climate": "mild", "place_distance": 1,
		"town_distance": 1, "river": false, "coast": true, "port_near": false}
	assert_true(ImproveRules.cell_allowed(ImproveRules.OLIVES, 2, coast_hill), "olives on a warm coast hill")
	assert_true(ImproveRules.cell_allowed(ImproveRules.VINEYARD, 2, coast_hill), "vines on a hill")
	assert_true(ImproveRules.cell_allowed(ImproveRules.HARBOUR, 1, coast_hill), "a fishing harbour on the coast")
	coast_hill["port_near"] = true
	assert_false(ImproveRules.cell_allowed(ImproveRules.HARBOUR, 1, coast_hill), "no fishing harbour beside a port")
	var rock := {"cover": WorldCover.ROCK, "height_m": 1500.0, "climate": "snow", "place_distance": 2, "town_distance": 2, "river": false, "coast": false}
	assert_true(ImproveRules.cell_allowed(ImproveRules.MINES, 2, rock), "a mine on rock")
	assert_true(ImproveRules.cell_allowed(ImproveRules.MINES, 3, rock), "a mine at stage 3 near a town and a place")
	# Removed 2026-12-04: a mine or quarry at stage 3 needs a place within two hexes, not a town.
	var lone_rock := rock.merged({"town_distance": 3}, true)
	assert_true(ImproveRules.cell_allowed(ImproveRules.MINES, 3, lone_rock), "a mine at stage 3 needs no town")
	assert_true(ImproveRules.cell_allowed(ImproveRules.QUARRY, 3, lone_rock), "a quarry at stage 3 needs no town")
	# The map generator keeps the old rule: the same hex is refused there, so the 1480 start is unchanged.
	assert_false(ImproveRules.cell_allowed(ImproveRules.MINES, 3, lone_rock, true), "the generator still needs a town")
	assert_false(ImproveRules.cell_allowed(ImproveRules.QUARRY, 3, lone_rock, true), "the generator still needs a town (quarry)")
	var no_place := rock.merged({"town_distance": 3, "place_distance": 3}, true)
	assert_false(ImproveRules.cell_allowed(ImproveRules.MINES, 3, no_place), "a mine at stage 3 still needs a place within two hexes")
	assert_false(ImproveRules.cell_allowed(ImproveRules.QUARRY, 3, no_place), "a quarry at stage 3 still needs a place within two hexes")
	var far_town := plain.merged({"town_distance": 3}, true)
	assert_false(ImproveRules.cell_allowed(ImproveRules.WHEAT, 3, far_town), "the other stage-3 goods still need a town within two hexes")
	assert_false(ImproveRules.cell_allowed(ImproveRules.VINEYARD, 1, rock), "no vines on rock")
	for f: int in range(1, ImproveRules.FAMILIES):
		var snow := {"cover": WorldCover.SNOW, "height_m": 2000.0, "climate": "snow", "place_distance": 1,
			"town_distance": 1, "river": true, "coast": true}
		assert_false(ImproveRules.cell_allowed(f, 1, snow), "%s never on snow and ice" % ImproveRules.NAMES[f])
