## The dashed edge of the reach (ReachEdge): sides only between a reach hex and a hex outside, none inside the area, gone with the reach.
extends GutTest

var _game: Game = null
var _scene: MapScene = null


func before_each() -> void:
	_game = ArmyFixture.game()
	Session.start_game(_game)
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()


func after_each() -> void:
	Session.end_game()


func _edge() -> ReachEdge:
	var node := ReachEdge.new()
	node.setup(_scene.view())
	add_child_autofree(node)
	return node


func test_one_hex_has_six_sides() -> void:
	var node := _edge()
	node.set_areas([Vector2i(10, 10)], [], _game.map)
	assert_eq(node.side_count(), 6)
	assert_eq(node.side_count(true), 0)


func test_two_neighbours_share_a_side_that_is_not_drawn() -> void:
	var node := _edge()
	var a := Vector2i(10, 10)
	node.set_areas([a, _game.map.neighbour(a, 0)], [], _game.map)
	assert_eq(node.side_count(), 10)


func test_two_apart_have_twelve_sides_and_clear_empties() -> void:
	var node := _edge()
	node.set_areas([Vector2i(10, 10), Vector2i(14, 10)], [Vector2i(10, 10)], _game.map)
	assert_eq(node.side_count(), 12)
	assert_eq(node.side_count(true), 0, "the next season's sides on this season's are drawn once")
	node.clear()
	assert_eq(node.side_count(), 0)
	assert_eq(node.side_count(true), 0)


func test_the_selected_armys_reach_gets_an_edge_and_loses_it_with_the_selection() -> void:
	var hex := ArmyFixture.find_town(_game)
	var id := ArmyFixture.army(_game, ArmyFixture.TAG, hex, 0, 2).id
	_game.version += 1
	var armies := _scene.get_node("MapArmies") as MapArmies
	armies.sync()
	var node := armies.get_node("ReachEdge") as ReachEdge
	assert_eq(node.side_count(), 0)
	assert_true(armies.select_army(id))
	assert_gt(node.side_count(), 0, "the reach has an edge")
	armies.clear_army()
	assert_eq(node.side_count(), 0, "gone with the reach")
	assert_lt(node.z_index, HexHighlight.LAYER_Z)
	assert_gt(node.z_index, PathMarks.LAYER_Z)


func test_the_next_season_has_its_own_edge_and_shared_sides_are_drawn_once() -> void:
	var node := _edge()
	var a := Vector2i(10, 10)
	var around: Array = [a]
	for d: int in 6:
		around.append(_game.map.neighbour(a, d))
	node.set_areas([a], around, _game.map)
	assert_eq(node.side_count(), 6)
	assert_eq(node.side_count(true), 18, "the ring of seven hexes has 18 sides, none shared with the single hex")
	node.set_areas([a], [a, _game.map.neighbour(a, 0)], _game.map)
	assert_eq(node.side_count(true), 5, "of the pair's 10 sides, 5 are the single hex's")


func test_an_army_with_next_season_only_reach_has_next_sides() -> void:
	var hex := ArmyFixture.find_town(_game)
	var id := ArmyFixture.army(_game, ArmyFixture.TAG, hex, 0, 2).id
	_game.version += 1
	var armies := _scene.get_node("MapArmies") as MapArmies
	armies.sync()
	assert_true(armies.select_army(id))
	var node := armies.get_node("ReachEdge") as ReachEdge
	assert_gt(armies.reach_count(MapArmies.REACH_NEXT_LAYER), armies.reach_count(MapArmies.REACH_LAYER))
	assert_gt(node.side_count(true), 0, "the next season's edge is built")


func test_the_dashes_run_inside_the_area() -> void:
	var node := _edge()
	var a := Vector2i(10, 10)
	node.set_areas([a], [a, _game.map.neighbour(a, 0)], _game.map)
	var centre := _scene.view().centre_of(a)
	for i: int in node.side_count():
		var side := node.drawn_side(i)
		var corners := BorderLines.hex_corners(a)
		assert_lt(side[0].distance_to(centre), 56.0, "the end is nearer the centre than the corner")
		assert_lt(side[1].distance_to(centre), 56.0)
		assert_lt(side[0].distance_to(side[1]), corners[0].distance_to(corners[1]), "a shorter segment")
