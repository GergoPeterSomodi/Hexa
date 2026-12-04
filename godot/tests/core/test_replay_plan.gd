## The movement replay's timeline (docs/architecture/m6-build-spec.md 6.4, 5.6; task L15): the walks laid on one clock. Pure
## records and a fake clock; no game, no engine. Ticks are played together, an unseen step takes no time, a shown step
## takes the speed's seconds, the whole replay stays within MAX_SECONDS and a step never below MIN_STEP. P: a malformed
## record is left out, a skip lands on the end.
extends GutTest

const A := Vector2i(1, 1)
const B := Vector2i(2, 1)
const C := Vector2i(3, 1)
const D := Vector2i(4, 1)


func _p(hexes: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(hexes)
	return out


func _rec(army: int, path: Array[Vector2i], seen: Array, ticks: Array) -> Dictionary:
	return {"tag": &"SAV", "army": army, "path": path, "seen": PackedByteArray(seen), "ticks": PackedInt32Array(ticks)}


func _plan(records: Array[Dictionary], speed: StringName = &"normal") -> ReplayPlan:
	var plan := ReplayPlan.new()
	plan.setup(records, speed)
	return plan


func _walk_abc() -> Array[Dictionary]:
	var path: Array[Vector2i] = [A, B, C]
	var out: Array[Dictionary] = [_rec(1, path, [1, 1, 1], [1, 2])]
	return out


func test_nothing_to_show_is_finished_at_once() -> void:
	var plan := _plan([])
	assert_eq(plan.duration(), 0.0)
	assert_true(plan.finished())
	assert_eq(plan.poses().size(), 0)


func test_a_walk_steps_hex_by_hex_on_the_clock() -> void:
	var plan := _plan(_walk_abc())
	assert_almost_eq(plan.duration(), 0.64, 0.0001, "two shown ticks at 0.32 s")
	var at_start := plan.poses()[0]
	assert_eq(at_start["from"], A)
	assert_eq(at_start["to"], B)
	assert_almost_eq(float(at_start["t"]), 0.0, 0.0001)
	plan.advance(0.16)
	assert_almost_eq(float(plan.poses()[0]["t"]), 0.5, 0.0001, "halfway through the first step")
	plan.advance(0.16)
	var second := plan.poses()[0]
	assert_eq(second["from"], B, "the second step starts where the first ends")
	assert_eq(second["to"], C)
	assert_almost_eq(float(second["t"]), 0.0, 0.0001)
	plan.advance(0.48)
	assert_true(plan.finished())
	assert_eq(plan.poses().size(), 0, "a finished walk leaves the poses: the core's hex stands")


func test_ticks_are_played_together_for_two_walks() -> void:
	var first: Array[Dictionary] = [_rec(1, _p([A, B]), [1, 1], [1])]
	var second: Array[Dictionary] = [_rec(2, _p([C, D]), [1, 1], [1])]
	var records: Array[Dictionary] = []
	records.append_array(first)
	records.append_array(second)
	var plan := _plan(records)
	assert_almost_eq(plan.duration(), 0.32, 0.0001, "one tick, not two")
	var poses := plan.poses()
	assert_eq(poses.size(), 2)
	plan.advance(0.16)
	poses = plan.poses()
	assert_almost_eq(float(poses[0]["t"]), 0.5, 0.0001)
	assert_almost_eq(float(poses[1]["t"]), 0.5, 0.0001, "the other walk is at the same fraction")


func test_an_unseen_step_takes_no_time_and_is_not_shown() -> void:
	var path: Array[Vector2i] = [A, B, C]
	var records: Array[Dictionary] = [_rec(1, path, [0, 0, 1], [1, 2])]
	var plan := _plan(records)
	assert_almost_eq(plan.duration(), 0.32, 0.0001, "only the second step (seen at C) takes time")
	var first := plan.poses()[0]
	assert_eq(first["from"], B, "the unseen first step is instant: the walker is already past B")
	assert_true(bool(first["shown"]))
	var hidden: Array[Dictionary] = [_rec(2, _p([A, B]), [0, 0], [1])]
	assert_eq(_plan(hidden).duration(), 0.0, "a walk the viewer did not see is nothing to show")


func test_a_step_is_shown_only_when_its_end_hex_is_seen() -> void:
	var path: Array[Vector2i] = [A, B]
	var records: Array[Dictionary] = [_rec(1, path, [0, 1], [1])]
	var plan := _plan(records)
	assert_true(bool(plan.poses()[0]["shown"]), "B is seen: the step is shown")
	var unseen_end: Array[Dictionary] = [_rec(2, _p([C, D]), [1, 0], [1])]
	assert_eq(_plan(unseen_end).duration(), 0.0, "P: an unseen end hex: the step is not shown, nothing to replay")


func test_strict_fog_never_shows_a_pose_on_an_unseen_hex() -> void:
	# A walks A -> B -> C; the viewer sees A and C but not B. The step into B is instant and hidden; the step to C is
	# hidden too (C is seen, so it is shown: the pose stands on C only).
	var path: Array[Vector2i] = [A, B, C]
	var records: Array[Dictionary] = [_rec(1, path, [1, 0, 1], [1, 2])]
	var plan := _plan(records)
	for step: int in range(0, 41):
		plan.advance(0.01)
		for pose: Dictionary in plan.poses():
			if bool(pose["shown"]):
				assert_ne(pose["to"], B, "P: a shown pose never stands on the unseen hex B (t %.2f)" % plan.time())
	assert_true(plan.finished())


func test_speed_sets_the_step_length() -> void:
	var slow := _plan(_walk_abc(), &"slow")
	assert_almost_eq(slow.duration(), 1.6, 0.0001, "slow: 0.8 s a step")
	var unknown := _plan(_walk_abc(), &"fast")
	assert_almost_eq(unknown.duration(), 0.64, 0.0001, "an unknown speed takes normal")


func test_the_whole_replay_is_capped_at_six_seconds() -> void:
	var path: Array[Vector2i] = [A, B]
	var records: Array[Dictionary] = []
	for t: int in range(1, 41):
		records.append(_rec(t, path, [1, 1], [t]))
	var plan := _plan(records)
	assert_almost_eq(plan.duration(), 9.6, 0.0001, "40 shown ticks share 9.6 seconds (0.24 s each)")


func test_a_step_is_never_shorter_than_min_step() -> void:
	var path: Array[Vector2i] = [A, B]
	var records: Array[Dictionary] = []
	for t: int in range(1, 201):
		records.append(_rec(t, path, [1, 1], [t]))
	var plan := _plan(records)
	assert_almost_eq(plan.duration(), 12.8, 0.0001, "200 ticks at MIN_STEP 0.064 win over the 9.6-second cap")


func test_skip_lands_on_the_end() -> void:
	var plan := _plan(_walk_abc())
	plan.skip()
	assert_true(plan.finished())
	assert_eq(plan.poses().size(), 0)


func test_a_malformed_record_is_left_out() -> void:
	var short_seen: Array[Dictionary] = [_rec(1, _p([A, B]), [1], [1])]
	var missing_tick: Array[Dictionary] = [_rec(2, _p([A, B]), [1, 1], [])]
	var one_hex: Array[Dictionary] = [_rec(3, _p([A]), [1], [])]
	var records: Array[Dictionary] = []
	records.append_array(short_seen)
	records.append_array(missing_tick)
	records.append_array(one_hex)
	assert_eq(_plan(records).duration(), 0.0, "P: none of the three is shown")
	assert_eq(_plan(records).poses().size(), 0)


func test_the_clock_never_runs_past_the_end() -> void:
	var plan := _plan(_walk_abc())
	plan.advance(100.0)
	assert_almost_eq(plan.time(), plan.duration(), 0.0001)
	assert_true(plan.finished())


## D37: a seen step with neither hex in the focus is instant; one with a hex in it is timed; the default focus times all.
func test_a_seen_step_outside_the_focus_is_instant() -> void:
	var plan := ReplayPlan.new()
	plan.set_focus(Rect2i(A, Vector2i(2, 1)))  # x 1 and 2: A and B are in view, C and D are not
	var path: Array[Vector2i] = [A, B, C, D]
	plan.setup([_rec(1, path, [1, 1, 1, 1], [1, 2, 3])], &"normal")
	assert_almost_eq(plan.duration(), 0.64, 0.0001, "the A-B and B-C steps are timed; C-D is instant")
	plan.advance(0.32)
	var pose := plan.poses()[0]
	assert_eq(pose["from"], B, "the second timed step starts on B")
	assert_eq(pose["to"], C)
	plan.advance(0.32)
	assert_true(plan.finished(), "the instant step leaves nothing to wait for")
	assert_eq(plan.poses().size(), 0)


func test_a_walk_wholly_outside_the_focus_takes_no_time() -> void:
	var plan := ReplayPlan.new()
	plan.set_focus(Rect2i(Vector2i(50, 50), Vector2i(2, 2)))
	plan.setup(_walk_abc(), &"normal")
	assert_eq(plan.duration(), 0.0, "P: no step is in view, so nothing is timed")
	assert_eq(plan.poses().size(), 0)


func test_an_unseen_step_in_the_focus_stays_instant_and_unshown() -> void:
	var plan := ReplayPlan.new()
	plan.set_focus(Rect2i(0, 0, 10, 10))
	var path: Array[Vector2i] = [A, B, C]
	plan.setup([_rec(1, path, [1, 0, 1], [1, 2])], &"normal")
	assert_almost_eq(plan.duration(), 0.32, 0.0001, "only the B-C step is seen at its end, so only it is timed")
	var first := plan.poses()
	assert_eq(first.size(), 1, "one walker, on B: the unseen A-B step took no time")
	assert_eq(first[0]["from"], B, "the walk never animates the unseen A-B step")
	assert_eq(first[0]["to"], C)
	assert_true(bool(first[0]["shown"]), "B-C ends on a seen hex, so it is shown")


func test_an_empty_focus_times_every_seen_step() -> void:
	var plan := ReplayPlan.new()
	plan.set_focus(Rect2i())
	plan.setup(_walk_abc(), &"normal")
	assert_almost_eq(plan.duration(), 0.64, 0.0001, "no focus is the M6 rule: two shown ticks")


## R50: the chained cases. The old cases above have no `now` and no `fixed`: they are unchanged.
func test_a_fixed_walk_keeps_its_ticks_even_when_it_starts_on_a_battle_hex() -> void:
	var plan := ReplayPlan.new()
	plan.record_battle(B, 1)
	var path: Array[Vector2i] = [B, C]
	var fixed := _rec(1, path, [1, 1], [3])
	fixed["fixed"] = true
	var first := _rec(2, _p([A, B]), [1, 1], [1])
	plan.setup([first, fixed], &"normal")
	plan.advance(0.48)
	var pose := _plan_pose(plan, 1)
	assert_eq(pose["to"], C, "the chained walk is on its own step (ticks 3 starts at 0.32 s; tick 2 has no walk)")
	assert_gt(float(pose["t"]), 0.0)


func test_the_cap_holds_for_a_chained_season() -> void:
	var records: Array[Dictionary] = []
	for i: int in 60:
		var r := _rec(i, _p([A, B]), [1, 1], [1])
		r["now"] = true
		records.append(r)
	var plan := ReplayPlan.new()
	plan.setup(ReplayPlan.chain(records), &"normal")
	assert_lte(plan.duration(), ReplayPlan.MAX_SECONDS + 0.001, "sixty one-step walks in a row stay within the cap")
	assert_gt(plan.duration(), 0.0)


func _plan_pose(plan: ReplayPlan, army: int) -> Dictionary:
	for pose: Dictionary in plan.poses():
		if int(pose["army"]) == army:
			return pose
	return {}


# --- issue 521: the walking pace --------------------------------------------------------------------------------------

func test_pace_100_is_todays_speed_and_the_slow_end_is_about_one_and_a_half_seconds() -> void:
	assert_almost_eq(ReplayPlan.step_seconds(&"normal"), 0.32, 0.0001, "the default is unchanged")
	assert_almost_eq(ReplayPlan.step_seconds(&"slow"), 0.8, 0.0001, "slow is unchanged at pace 100")
	assert_almost_eq(ReplayPlan.step_seconds(&"normal", 40), 0.8, 0.0001, "pace 40 is the old slow")
	assert_between(ReplayPlan.step_seconds(&"normal", ReplayPlan.PACE_MIN), 1.4, 1.7, "the slowest end is about 1.5 s a step")
	assert_almost_eq(ReplayPlan.step_seconds(&"normal", 1), ReplayPlan.step_seconds(&"normal", ReplayPlan.PACE_MIN), 0.0001, "clamped")


func test_a_slow_pace_lengthens_the_replay_and_the_cap_grows_with_it() -> void:
	var plan := ReplayPlan.new()
	plan.pace = ReplayPlan.PACE_MIN
	plan.setup(_walk_abc(), &"normal")
	assert_almost_eq(plan.duration(), 3.2, 0.0001, "two steps at 1.6 s")
	var long_path: Array[Vector2i] = []
	for x: int in 41:
		long_path.append(Vector2i(x, 1))
	var ticks: Array[int] = []
	for t: int in 40:
		ticks.append(t + 1)
	var seen: Array[int] = []
	for i: int in 41:
		seen.append(1)
	var slow := ReplayPlan.new()
	slow.pace = ReplayPlan.PACE_MIN
	slow.setup([_rec(1, long_path, seen, ticks)], &"normal")
	assert_almost_eq(slow.duration(), 48.0, 0.001, "forty steps: the 9.6 s cap grows fivefold at pace 20, a step is 1.2 s")
	var normal := _plan([_rec(1, long_path, seen, ticks)])
	assert_almost_eq(normal.duration(), 9.6, 0.001, "at the default the cap is as before")


# --- issue 520: the route ahead of a walker ----------------------------------------------------------------------------

func test_a_pose_carries_the_hexes_still_ahead_and_they_shrink_step_by_step() -> void:
	var path: Array[Vector2i] = [A, B, C, D]
	var plan := _plan([_rec(1, path, [1, 1, 1, 1], [1, 2, 3])])
	assert_eq(plan.poses()[0]["ahead"], [C, D] as Array[Vector2i], "at the start: the hexes after the step's end are ahead")
	plan.advance(0.16)
	var mid := plan.poses()[0]
	assert_eq([mid["from"], mid["to"]], [A, B])
	assert_eq(mid["ahead"], [C, D] as Array[Vector2i], "half way through step one: the hexes after its end")
	plan.advance(0.32)
	assert_eq(plan.poses()[0]["ahead"], [D] as Array[Vector2i], "in step two")
	plan.advance(0.5)
	assert_eq(plan.poses().size(), 0, "arrived: no pose, no line")
