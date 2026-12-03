## The replay of a season stopped at a battle (docs/architecture/battle-board-build-spec.md R44, the first REPLAY): ReplayPlan's
## done walks (they keep their place but take no time and have no pose), the closing walk (the waited battle's attacker: laid
## after everything else, timed whatever the focus says, a hold after it), presented() (what a running plan uses up), one pose
## an army, and ReplayStop (who closes, who is held back). Pure: records and a fake clock; the core's own games for the view.
## Every case names its planted fault (P).
extends GutTest

const A := Vector2i(1, 1)
const B := Vector2i(2, 1)
const C := Vector2i(3, 1)
const D := Vector2i(4, 1)
const E := Vector2i(5, 1)
const F := Vector2i(6, 1)
const G := Vector2i(7, 1)
const SAV := SeasonWaitFixture.SAV
const MLO := SeasonWaitFixture.MLO


func _p(hexes: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(hexes)
	return out


func _rec(army: int, path: Array[Vector2i], ticks: Array, extra: Dictionary = {}) -> Dictionary:
	var seen := PackedByteArray()
	seen.resize(path.size())
	seen.fill(1)
	var out := {"tag": &"SAV", "army": army, "path": path, "seen": seen, "ticks": PackedInt32Array(ticks), "key": army}
	out.merge(extra, true)
	return out


func _pose_of(poses: Array[Dictionary], army: int) -> Dictionary:
	for pose: Dictionary in poses:
		if int(pose["army"]) == army:
			return pose
	return {}


func _plan(records: Array[Dictionary], focus: Rect2i = Rect2i(), battles: Array = []) -> ReplayPlan:
	var plan := ReplayPlan.new()
	plan.set_focus(focus)
	for b: Array in battles:
		plan.record_battle(b[0] as Vector2i, int(b[1]))
	plan.setup(ReplayPlan.chain(records), &"normal")
	return plan


# --- done walks ---------------------------------------------------------------------------------------------------------


## P: a walk shown at the first stop that plays again; a duration that still counts its steps.
func test_a_done_walk_takes_no_time_and_has_no_pose() -> void:
	var records: Array[Dictionary] = [_rec(1, _p([A, B, C]), [1, 2], {"done": true}), _rec(2, _p([D, E]), [1])]
	var plan := _plan(records)
	assert_almost_eq(plan.duration(), 0.32, 0.0001, "P: the done walk's two steps count")
	assert_eq(plan.poses().size(), 1, "only the other walk")
	assert_true(_pose_of(plan.poses(), 1).is_empty(), "P: a done walker drawn")
	assert_eq(plan.presented(), PackedInt32Array([2]), "a done walk is used up already, not again")


## P: a retreat that comes beside the marches because its battle's walk was dropped from the plan.
func test_a_retreat_after_a_done_battle_walk_is_still_laid_after_the_movement() -> void:
	# Army 1 attacked at once (shown at the first stop) and lost: it retreats B, C after the battle. Army 2 marches on.
	var records: Array[Dictionary] = [
		_rec(1, _p([A, B]), [1], {"now": true, "done": true}),
		_rec(2, _p([D, E, F]), [1, 2]),
		_rec(1, _p([B, C]), [2], {"key": 9})]
	var plan := _plan(records, Rect2i(), [[B, 1]])
	plan.advance(0.16)
	assert_eq(_pose_of(plan.poses(), 1)["from"], B, "the loser waits on the battle hex while the movement goes on")
	assert_eq(_pose_of(plan.poses(), 1)["to"], B)
	plan.advance(0.64)  # 0.8: the retreat's step
	assert_eq([_pose_of(plan.poses(), 1)["from"], _pose_of(plan.poses(), 1)["to"]], [B, C], "P: a retreat before the movement")
	assert_almost_eq(plan.duration(), 0.96, 0.0001, "the movement's two steps, then the retreat")


# --- the closing walk ---------------------------------------------------------------------------------------------------


## P: the attacker's walk that plays with the others, or before them: the window would open before it arrives.
func test_the_closing_walk_is_laid_after_every_other() -> void:
	var records: Array[Dictionary] = [
		_rec(1, _p([A, B]), [1], {"now": true, "closing": true}),
		_rec(2, _p([D, E, F]), [1, 2]),
		_rec(3, _p([G, F]), [1], {"now": true})]
	var plan := _plan(records, Rect2i(), [[B, 1]])
	plan.advance(0.16)
	var attack := _pose_of(plan.poses(), 1)
	assert_eq([attack["from"], attack["to"]], [A, A], "the attacker waits at its first hex")
	assert_true(attack.has("last"), "and says it has not begun")
	plan.advance(0.8)  # 0.6: past the at-once walk (0.2) and the march (0.4); the closing walk begins at 0.6
	plan.advance(0.16)
	attack = _pose_of(plan.poses(), 1)
	assert_eq([attack["from"], attack["to"]], [A, B], "then it walks onto the battle hex")
	assert_true(attack.has("lead") and not attack.has("last"), "and is the walker the camera follows")
	assert_almost_eq(plan.duration(), 0.32 + 0.64 + 0.32 + ReplayPlan.ARRIVE_HOLD, 0.0001, "the arrival is held for a moment")
	var marks := plan.marks()
	assert_eq(marks.size(), 1, "the battle's mark comes with the arrival")
	plan.advance(0.0)
	assert_eq(plan.marks()[0]["hex"], B)


## P: a mark of the battle that shows before its attacker has arrived.
func test_the_battle_mark_moves_with_the_closing_walk() -> void:
	var records: Array[Dictionary] = [_rec(1, _p([A, B]), [1], {"closing": true}), _rec(2, _p([D, E]), [1])]
	var plan := _plan(records, Rect2i(), [[B, 1]])
	plan.advance(0.16)
	assert_eq(plan.marks().size(), 0, "P: a mark while the other walk plays")
	plan.advance(0.32)
	assert_eq(plan.marks().size(), 1)


## P: an attacker coming from beyond the view whose step is instant: nobody sees it arrive.
func test_the_closing_walk_is_timed_out_of_the_focus_and_the_others_are_not() -> void:
	var records: Array[Dictionary] = [_rec(1, _p([A, B]), [1], {"closing": true}), _rec(2, _p([F, G]), [1]),
		_rec(3, _p([C, D]), [1])]
	var plan := _plan(records, Rect2i(Vector2i(6, 1), Vector2i(2, 1)))
	assert_almost_eq(plan.duration(), 0.32 + 0.32 + ReplayPlan.ARRIVE_HOLD, 0.0001, "the walk in view, then the closing walk")
	var used := plan.presented()
	assert_true(used.has(1) and used.has(2), "the closing walk and the walk in view are used up")
	assert_false(used.has(3), "P: a walk nobody saw move counts as shown")


## P: a hold after a walk nobody saw, or none after the one that was.
func test_no_hold_without_a_timed_closing_walk() -> void:
	var records: Array[Dictionary] = [_rec(1, _p([A, B]), [1])]
	assert_almost_eq(_plan(records).duration(), 0.32, 0.0001)
	var unseen := _rec(1, _p([A, B]), [1], {"closing": true})
	unseen["seen"] = PackedByteArray([1, 0])
	assert_almost_eq(_plan([unseen] as Array[Dictionary]).duration(), 0.0, 0.0001, "nothing to see, nothing to hold")


## P: a closing walk that is only an earlier step of an army with two walks: the earlier one is walked first.
func test_one_pose_an_army_the_first_unfinished_walk() -> void:
	var records: Array[Dictionary] = [
		_rec(1, _p([A, B]), [1], {"now": true, "key": 10}),
		_rec(1, _p([B, C]), [1], {"closing": true, "key": 11})]
	var plan := _plan(records)
	plan.advance(0.16)
	var poses := plan.poses()
	assert_eq(poses.size(), 1, "P: two poses for one army")
	assert_eq([poses[0]["from"], poses[0]["to"]], [A, B], "the first walk plays first")
	plan.advance(0.24)
	poses = plan.poses()
	assert_eq([poses[0]["from"], poses[0]["to"]], [B, C], "then the second")


## The stop of the End-turn leg (march_on): the attacker's walk has the leg's late ticks and still comes last, with its mark.
## P: a late closing walk that plays with, or before, the phase's walks.
func test_a_closing_walk_of_the_end_turn_leg_is_laid_last() -> void:
	var late := MovementPhase.NEXT_LEG_TICK
	var records: Array[Dictionary] = [
		_rec(2, _p([D, E, F]), [1, 2]),
		_rec(3, _p([G, F]), [late + 1], {}),
		_rec(1, _p([A, B, C]), [late + 1, late + 2], {"closing": true})]
	var plan := _plan(records, Rect2i(), [[C, late + 2]])
	assert_almost_eq(plan.duration(), 0.64 + 0.32 + 0.64 + ReplayPlan.ARRIVE_HOLD, 0.0001, "two steps, one, then the closing walk's two")
	plan.advance(0.8)
	assert_eq(_pose_of(plan.poses(), 1)["from"], A, "the closing walk waits")
	assert_eq(_pose_of(plan.poses(), 1)["to"], A)
	plan.advance(0.32)  # 0.7: its first step
	assert_eq([_pose_of(plan.poses(), 1)["from"], _pose_of(plan.poses(), 1)["to"]], [A, B])
	assert_eq(plan.marks().size(), 0, "the mark waits for the arrival")
	plan.advance(0.48)  # 1.0: its second step
	assert_eq(plan.marks().size(), 1)


# --- presented ----------------------------------------------------------------------------------------------------------


## P: a walk used up that nobody saw move (it would never be shown); a walk that was shown and is used up again.
func test_presented_names_the_walks_animated_and_those_with_nothing_to_see() -> void:
	var out_of_view := _rec(3, _p([F, G]), [1])
	var leaves := _rec(4, _p([A, B]), [1])
	leaves["seen"] = PackedByteArray([1, 0])
	var records: Array[Dictionary] = [_rec(1, _p([A, B]), [1]), _rec(2, _p([C, D]), [1]), out_of_view, leaves]
	var plan := _plan(records, Rect2i(Vector2i(1, 1), Vector2i(4, 1)))
	var used := plan.presented()
	assert_true(used.has(1) and used.has(2), "the walks in view")
	assert_false(used.has(3), "P: a walk out of view, which was instant, is used up: it would never be shown")
	assert_true(used.has(4), "a walk with no step the viewer sees has nothing left to show")


## P: an army whose first walk was instant (out of view) and whose second was animated: the first would play after the second.
func test_an_earlier_walk_of_an_animated_army_is_used_up_with_it() -> void:
	var records: Array[Dictionary] = [_rec(1, _p([F, G]), [1], {"now": true, "key": 20}), _rec(1, _p([A, B]), [1], {"key": 21})]
	var plan := _plan(records, Rect2i(Vector2i(1, 1), Vector2i(2, 1)))
	var used := plan.presented()
	assert_true(used.has(21) and used.has(20), "P: the earlier walk stays for a later replay, after the army's later one")


# --- ReplayStop ---------------------------------------------------------------------------------------------------------


func _stopped(attackers: Array[StringName]) -> Game:
	var g := SeasonWaitFixture.field(attackers)["game"] as Game
	g.battle_hook = BattleHook.new()
	assert_true(bool(Season.run(g).get("waiting", false)), "the season stops at the first battle")
	return g


## P: no battle waited for that still names a stop; the waited battle's attacker not the closing one.
func test_the_stop_names_the_waited_battle_its_attackers_and_the_armies_held_back() -> void:
	assert_eq(ReplayStop.of(null), {})
	var g := _stopped([SAV, SAV, SAV])
	var waited := SeasonBattles.waiting(g)
	var stop := ReplayStop.of(g)
	assert_eq(stop["hex"], waited.hex)
	var mine: Array[Army] = []
	for a: Army in Battles.armies_of(g, waited):
		if a.tag == waited.attacker:
			mine.append(a)
	assert_eq(Array(stop["attackers"] as PackedInt32Array), [mine[0].id])
	var held := stop["held"] as Dictionary
	assert_eq(held.size(), 4, "both armies of each of the two later battles")
	for b: Battle in g.battles:
		if b != waited:
			for a: Army in Battles.armies_of(g, b):
				assert_eq(held[a.id], b.hex, "P: an army held with another hex than its battle's")
	for a: Army in Battles.armies_of(g, waited):
		assert_false(held.has(a.id), "P: the waited battle's own army held back")


## P: a stop left over after the battle was fought.
func test_no_stop_once_the_battle_is_fought() -> void:
	var g := _stopped([SAV])
	assert_true(bool(g.act("battle_auto", {"hex": SeasonBattles.waiting(g).hex, "tag": SAV})["ok"]))
	assert_eq(ReplayStop.of(g), {})
	var twin := SeasonWaitFixture.field([SAV])["game"] as Game
	assert_eq(ReplayStop.of(twin), {}, "no season, no stop")


## The view reads and writes nothing.
func test_the_stop_changes_nothing() -> void:
	var g := _stopped([SAV, SAV])
	var before := g.digest()
	var version := g.version
	ReplayStop.of(g)
	assert_eq([g.digest(), g.version], [before, version])


# ----- the tokens of walking foreign armies ---------------------------------------------------------------------------------


## P: a foreign army that walks left standing as a token on its hex (the enemy already there before it arrives); a token
## that loses its standing armies' men; an army out of sight or the viewer's own listed.
func test_a_foreign_token_is_drawn_without_the_armies_that_walk() -> void:
	var made := SeasonWaitFixture.attacked(2)
	var site := made["site"] as Dictionary
	var g := made["game"] as Game
	var stand: Vector2i = site["stand"]
	var mlo := Armies.at(g, stand)[0]
	var sav := Armies.at(g, site["hex"])[0]
	assert_true(ArmyView.visible(g, SAV, mlo), "precondition: the enemy army is in sight")
	var key := "%d,%d,%s" % [stand.x, stand.y, String(MLO)]
	assert_eq(ArmyView.foreign_walking(g, SAV, {}), {}, "none walks")
	var found := ArmyView.foreign_walking(g, SAV, {mlo.id: true, sav.id: true})
	assert_eq(found.keys(), [key], "P: the viewer's own army is listed as a foreign one")
	assert_eq(Array((found[key] as Dictionary)["walking"] as PackedInt32Array), [mlo.id])
	assert_eq((found[key] as Dictionary)["rest"], {}, "all of them walk: nothing stays")
	# A second army of Milan on the hex stays.
	var stays := ArmyFixture.army(g, MLO, stand, 0, 1)
	g.version += 1
	found = ArmyView.foreign_walking(g, SAV, {mlo.id: true})
	var rest := (found[key] as Dictionary)["rest"] as Dictionary
	assert_eq(int(rest["men"]), stays.men(), "P: the token keeps the walking army's men")
	assert_false((rest["armies"] as PackedInt32Array).has(mlo.id) or (rest["armies"] as PackedInt32Array).has(stays.id),
		"a foreign token carries no army ids")
	assert_eq(ArmyView.foreign_walking(g, SAV, {mlo.id: true, stays.id: true})[key]["rest"], {})
	assert_eq(ArmyView.foreign_walking(g, &"", {mlo.id: true}), {}, "the viewer of everything has ids in its tokens")
	assert_eq(ArmyView.foreign_walking(null, SAV, {mlo.id: true}), {})


## P: a table made again every frame of a replay; a cache that outlives a change of the walkers or of the game.
func test_the_foreign_walking_table_is_cached_and_follows_its_key() -> void:
	var made := SeasonWaitFixture.attacked(2)
	var g := made["game"] as Game
	var mlo := Armies.at(g, (made["site"] as Dictionary)["stand"])[0]
	var one := ArmyView.foreign_walking(g, SAV, {mlo.id: true})
	assert_true(ArmyView.foreign_walking(g, SAV, {mlo.id: true}) == one, "the same table")
	assert_true(is_same(ArmyView.foreign_walking(g, SAV, {mlo.id: true}), one), "P: made again for the same walkers")
	assert_false(is_same(ArmyView.foreign_walking(g, SAV, {mlo.id: true, 99: true}), one), "other walkers, another table")
	g.version += 1
	assert_false(is_same(ArmyView.foreign_walking(g, SAV, {mlo.id: true}), one), "P: a table kept past a new version")


## A walker of a seen foreign army has its figure and men; one out of sight, or gone, has none.
func test_a_foreign_walker_is_its_own_token_when_seen() -> void:
	var made := SeasonWaitFixture.attacked(2)
	var g := made["game"] as Game
	var site := made["site"] as Dictionary
	var mlo := Armies.at(g, site["stand"])[0]
	var token := ArmyView.walker(g, SAV, mlo.id)
	assert_eq([token["tag"], token["men"], (token["armies"] as PackedInt32Array).size()], [MLO, mlo.men(), 0],
		"the army's men, and no ids of a foreign army")
	assert_eq(ArmyView.walker(g, SAV, 99999), {}, "an army that is gone")
	var far := ArmyFixture.army(g, MLO, g.map.hex_of(g.map.hex_count() - 1), 0, 1)
	if not ArmyView.visible(g, SAV, far):
		assert_eq(ArmyView.walker(g, SAV, far.id), {}, "P: an army out of sight given a token")
