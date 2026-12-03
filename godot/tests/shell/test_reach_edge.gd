## The dotted edge of the reach (ReachEdge): sides only between a reach hex and a hex outside, none inside the area, gone with the reach.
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
	assert_eq(node.side_count(true), 6)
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
