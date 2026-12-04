## Issue 520: the route line stays while an army walks and shrinks behind it (live walk of an order), and issue 521's setting.
extends GutTest

var _game: Game = null
var _scene: MapScene = null
var _replay: MoveReplay = null
var _army: Army = null
var _hex := Vector2i.ZERO
var _goal := Vector2i.ZERO


func before_each() -> void:
	Session.start_game(ArmyFixture.game())
	_game = Session.game
	_hex = ArmyFixture.find_town(_game)
	_army = ArmyFixture.army(_game, ArmyFixture.TAG, _hex, 0, 2, _game.turn - 1)
	_game.version += 1
	_goal = _two_steps_away()
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()
	_replay = MoveReplay.new()
	add_child_autofree(_replay)
	_replay.bind(_armies().tokens(), func(_h: Vector2i) -> void: pass)


func after_each() -> void:
	Session.end_game()


## A goal two hexes from the army's town that it may march to (not land of a country at peace).
func _two_steps_away() -> Vector2i:
	for d1: int in 6:
		for d2: int in 6:
			var hex := _game.map.neighbour(_game.map.neighbour(_hex, d1), d2)
			if hex != _hex and ImproveRules.hex_distance(_hex, hex) == 2 and _game.map.is_land(hex) 					and bool(Movement.march_check(_game, {"army": _army.id, "goal": hex, "tag": ArmyFixture.TAG}).ok):
				return hex
	return _hex


func _armies() -> MapArmies:
	return _scene.get_node("MapArmies") as MapArmies


func test_the_line_stays_during_a_live_walk_and_shrinks_with_the_token() -> void:
	var verdict := Session.act("march", {"army": _army.id, "goal": _goal})
	assert_true(bool(verdict.get("ok", false)), str(verdict.get("reason", "")))
	_armies().sync()
	var lines := _armies().walk_lines()
	assert_eq(lines.line_count(), 0, "nothing before the walk's first frame")
	_replay._process(0.0)
	assert_eq(lines.line_count(), 1, "the walk's line shows at once, it does not vanish")
	var first := lines.points_of(_army.id)
	assert_eq(first.size(), 3, "the army's place, then the two hexes of the route")
	_replay._process(0.32 + 0.16)
	var later := lines.points_of(_army.id)
	assert_eq(later.size(), 2, "the walked step is gone behind the token")
	assert_true(later[1].is_equal_approx(first[2]), "the line still ends at the goal")
	_replay._process(5.0)
	assert_eq(lines.line_count(), 0, "arrived: the line is gone")


func test_the_walk_pace_setting_is_a_player_setting_with_an_unchanged_default() -> void:
	var entry := Settings.SCHEMA["game/walk_pace"] as Dictionary
	assert_eq(int(entry["default"]), 100, "the default is today's pace")
	assert_eq(str(entry["page"]), "game", "it shows on the options screen")
	var s := Settings.new()
	assert_eq(int(s.get_value("game/walk_pace")), 100)
	s.set_value("game/walk_pace", 20)
	assert_eq(int(s.get_value("game/walk_pace")), 20)
	s.set_value("game/walk_pace", 5)
	assert_eq(int(s.get_value("game/walk_pace")), 20, "below the slowest end it is held at the end")
	assert_between(ReplayPlan.step_seconds(&"normal", 20), 1.4, 1.7)
