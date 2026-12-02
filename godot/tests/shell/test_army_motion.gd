## The army tokens' motion (display only): the figure on its disc breathes and sways when idle, each army at its own phase from
## its id, and bounces in step with a walker's pose; none under reduce motion or in the far form, none for a token off the
## screen, and every figure returns exactly to rest. The clock is the fixed SimClock, not frames.
extends GutTest

const STEP_S := 0.05

var _game: Game = null
var _scene: MapScene = null
var _hex := Vector2i.ZERO


func before_each() -> void:
	SimClock.step_s = STEP_S
	_game = ArmyFixture.game()
	Session.start_game(_game)
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()
	_hex = ArmyFixture.find_town(_game)
	ArmyFixture.army(_game, ArmyFixture.TAG, _hex, 0, 100)
	_game.version += 1
	_armies().sync()


func after_each() -> void:
	SimClock.step_s = -1.0
	Session.end_game()


func _armies() -> MapArmies:
	return _scene.get_node("MapArmies") as MapArmies


func _tokens() -> ArmyTokens:
	return _armies().tokens()


## The army's token, put in the middle of the screen's area so the off-screen guard lets it move.
func _token() -> ArmyToken:
	var token := _tokens().token_at(_hex, ArmyFixture.TAG)
	token.position = _tokens().motion_area().get_center()
	return token


## Advances the shared clock by `n` fixed frames.
func _frames(n: int) -> void:
	for i: int in n:
		_tokens().advance(SimClock.delta(0.0))


func _moved_somewhere(token: ArmyToken, frames: int) -> bool:
	for i: int in frames:
		_frames(1)
		if token.motion_offset() != Vector2.ZERO:
			return true
	return false


func _dict(id: int, hex: Vector2i = Vector2i(3, 4)) -> Dictionary:
	return {"hex": hex, "tag": &"AAA", "figure": &"fig_infantry", "text": "1", "armies": PackedInt32Array([id])}


func test_an_idle_token_breathes_within_two_pixels_and_sways_a_little() -> void:
	_tokens().set_zoom(1.0)
	var token := _token()
	var lowest := 0.0
	var tilt := 0.0
	for i: int in 200:
		_frames(1)
		lowest = minf(lowest, token.motion_offset().y)
		tilt = maxf(tilt, absf(token.motion_tilt()))
		assert_lte(token.motion_offset().y, 0.02, "the figure only rises from its rest (the sway turns about the feet: a hair)")
	assert_lt(lowest, -0.5, "it does move")
	assert_gte(lowest, -ArmyToken.IDLE_BOB - 0.5, "by 2 px at most (the sway's turn about the feet adds a hair)")
	assert_gt(tilt, 0.0, "it sways")
	assert_lte(tilt, ArmyToken.IDLE_SWAY + 0.0001, "by about a degree")


func test_the_clock_is_one_for_all_and_follows_the_fixed_step() -> void:
	_tokens().set_zoom(1.0)
	var before := _tokens().motion_clock()
	_frames(10)
	assert_almost_eq(_tokens().motion_clock() - before, 10.0 * STEP_S, 0.0001)


func test_no_motion_under_reduce_motion_and_back_when_it_ends() -> void:
	_tokens().set_zoom(1.0)
	var token := _token()
	assert_true(_moved_somewhere(token, 60), "it moves first")
	_tokens().set_reduce_motion(true)
	assert_eq(token.motion_offset(), Vector2.ZERO, "under reduce motion it is at rest at once")
	assert_eq(token.motion_tilt(), 0.0)
	assert_false(_moved_somewhere(token, 60), "and stays so")
	assert_false(_tokens().is_moving())
	_tokens().set_reduce_motion(false)
	assert_true(_moved_somewhere(token, 60), "it moves again when reduce motion goes")


func test_the_setting_reaches_the_tokens() -> void:
	var settings := Settings.new()
	_scene.configure(settings)
	_tokens().set_zoom(1.0)
	var token := _token()
	assert_true(_moved_somewhere(token, 60))
	settings.set_value("accessibility/reduce_motion", true)
	assert_eq(token.motion_offset(), Vector2.ZERO, "the map's setting stops the figures")
	assert_false(_tokens().is_moving())


func test_no_motion_in_the_far_form_and_exact_rest_on_the_way() -> void:
	_tokens().set_zoom(1.0)
	var token := _token()
	assert_true(_moved_somewhere(token, 60))
	_tokens().set_zoom(0.3)
	assert_eq(token.form(), ArmyToken.FORM_FAR)
	assert_eq(token.motion_offset(), Vector2.ZERO, "the far token's figure is at rest")
	assert_false(_tokens().is_moving())
	assert_false(_moved_somewhere(token, 60))
	_tokens().set_zoom(0.5)
	assert_true(_moved_somewhere(token, 60), "the simple form moves")
	_tokens().set_zoom(2.0)
	assert_eq(token.form(), ArmyToken.FORM_FULL)
	assert_true(_moved_somewhere(token, 60), "the full form moves")


func test_a_token_off_the_screen_stays_at_rest() -> void:
	_tokens().set_zoom(1.0)
	var token := _token()
	assert_true(_moved_somewhere(token, 60))
	token.position = _tokens().motion_area().end + Vector2(5000.0, 5000.0)
	_frames(1)
	assert_eq(token.motion_offset(), Vector2.ZERO, "off the screen it is put at rest")
	assert_false(_moved_somewhere(token, 60), "and left alone")


func test_phases_differ_between_armies_and_are_stable() -> void:
	var a := ArmyToken.new()
	var b := ArmyToken.new()
	var c := ArmyToken.new()
	add_child_autofree(a)
	add_child_autofree(b)
	add_child_autofree(c)
	a.show_token(_dict(7), Color.RED)
	b.show_token(_dict(8), Color.RED)
	c.show_token(_dict(7), Color.BLUE)
	assert_ne(a.motion_phase(), b.motion_phase(), "neighbouring ids are out of step")
	assert_eq(a.motion_phase(), c.motion_phase(), "the same id gives the same phase")
	var first := a.motion_phase()
	a.show_token(_dict(7, Vector2i(9, 9)), Color.RED)
	assert_eq(a.motion_phase(), first, "the phase is the id's, not the hex's or the frame's")
	for id: int in range(1, 13):
		var t := ArmyToken.new()
		add_child_autofree(t)
		t.show_token(_dict(id), Color.RED)
		assert_between(t.motion_phase(), 0.0, TAU)
	assert_ne(ArmyToken.idle_pose(1.0, a.motion_phase()), ArmyToken.idle_pose(1.0, b.motion_phase()), "so the poses differ")


func test_a_standing_token_returns_exactly_to_rest() -> void:
	var token := ArmyToken.new()
	add_child_autofree(token)
	token.show_token(_dict(3), Color.RED)
	token.set_zoom(1.0)
	token.set_motion(0.7, true)
	assert_ne(token.motion_offset(), Vector2.ZERO)
	token.set_motion(0.7, false)
	assert_eq(token.motion_offset(), Vector2.ZERO, "offset 0 exactly")
	assert_eq(token.motion_tilt(), 0.0)


func test_the_hit_areas_and_the_drawing_do_not_move() -> void:
	_tokens().set_zoom(1.0)
	var token := _token()
	var rects := token.hit_rects()
	var plate := token.plate_size()
	var points := token.points_state()
	var text := token.badge_text()
	_frames(30)
	assert_ne(token.motion_offset(), Vector2.ZERO, "the figure is off its rest now")
	assert_eq(token.hit_rects(), rects, "the click areas stay where they were")
	assert_eq(token.plate_size(), plate)
	assert_eq(token.points_state(), points)
	assert_eq(token.badge_text(), text)


func test_the_walk_gait_bounces_with_the_pose_and_ends_at_rest() -> void:
	_tokens().set_zoom(1.0)
	var to := _hex + Vector2i(1, 0)
	var area := _tokens().motion_area()
	var poses: Array[Dictionary] = [{"army": 4242, "tag": ArmyFixture.TAG, "from": _hex, "to": to, "t": 0.0, "shown": true}]
	_tokens().show_poses(poses)
	var walker := _tokens().walker(4242)
	assert_not_null(walker)
	var seen: Array[float] = []
	for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		poses[0]["t"] = t
		_tokens().show_poses(poses)
		walker.position = area.get_center()
		_frames(1)
		seen.append(walker.motion_offset().y)
	assert_almost_eq(seen[0], 0.0, 0.0001, "at rest at the start of the hex")
	assert_almost_eq(seen[1], -ArmyToken.GAIT_BOUNCE, 0.35, "the first step's top at a quarter (a hair for the lean)")
	assert_almost_eq(seen[2], 0.0, 0.0001, "down between the steps")
	assert_almost_eq(seen[3], -ArmyToken.GAIT_BOUNCE, 0.35, "the second step")
	assert_almost_eq(seen[4], 0.0, 0.0001, "at rest at the end")
	assert_almost_eq(walker.motion_tilt(), 0.0, 0.0001)
	_tokens().show_poses([])
	assert_eq(_tokens().walker_count(), 0)


func test_the_gait_starts_and_ends_at_rest() -> void:
	assert_almost_eq(ArmyToken.gait_pose(0.0).x, 0.0, 0.00001)
	assert_almost_eq(ArmyToken.gait_pose(1.0).x, 0.0, 0.0001)
	assert_almost_eq(ArmyToken.gait_pose(1.0).y, 0.0, 0.0001)
	assert_ne(ArmyToken.idle_pose(0.0, 1.0), ArmyToken.idle_pose(0.0, 2.0))


func test_no_nodes_or_tweens_leak_over_many_zoom_changes() -> void:
	_token()
	_tokens().set_zoom(1.0)
	_frames(5)
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var tweens := get_tree().get_processed_tweens().size()
	var zooms: Array[float] = [0.3, 0.5, 1.0, 2.0]
	for i: int in 200:
		_tokens().set_zoom(zooms[i % 4])
		_frames(1)
	_tokens().set_zoom(1.0)
	assert_eq(Performance.get_monitor(Performance.OBJECT_NODE_COUNT), nodes, "no node came from the motion")
	assert_eq(get_tree().get_processed_tweens().size(), tweens, "no tween was made")


func test_cost_of_300_tokens_per_frame() -> void:
	var lone := ArmyTokens.new()
	add_child_autofree(lone)
	var dict := _dict(1)
	for i: int in 300:
		var token := ArmyToken.new()
		lone.add_child(token)
		dict["hex"] = Vector2i(i, 0)
		dict["armies"] = PackedInt32Array([i + 1])
		token.show_token(dict, Color.RED)
		token.set_zoom(1.0)
		token.position = lone.motion_area().get_center() + Vector2(float(i % 20) * 10.0, float(i / 20.0) * 10.0)
		lone._tokens["%d,0,AAA" % i] = token
	lone.set_zoom(1.0)
	var start := Time.get_ticks_usec()
	for i: int in 100:
		lone.advance(STEP_S)
	var per_frame_us := float(Time.get_ticks_usec() - start) / 100.0
	lone.set_reduce_motion(true)
	start = Time.get_ticks_usec()
	for i: int in 100:
		lone.advance(STEP_S)
	var off_us := float(Time.get_ticks_usec() - start) / 100.0
	gut.p("300 tokens: motion on %.0f us per frame, off %.0f us per frame" % [per_frame_us, off_us])
	assert_lt(per_frame_us, 2000.0, "well under a frame's budget")
