## The owner loses a war (docs/architecture/m8-build-spec.md 9, done-when 5 and 6, the duel): Milan's AI alone against a passive Genoa
## (the player's stand-in, every other country standing still; Genoa's own army taken off, as the spec's duel has it) declares on
## Genoa, takes at least one Genoese district and makes a take peace that moves at least one, within 40 seasons. The seasons the
## build gives are pinned: a changed pin means the AI's war changed on purpose (read the table, then move the pin).
extends GutTest

const M := AiFixture.MILAN
const GEN := AiFixture.GENOA
## The war's start_turn, the first season after which Milan holds a Genoese district, the peace's turn and the districts it moved.
## RQ6 (the recruitment queue) moved two: the companies Milan raises at war in turns 8 and 9 now stand after the End-turn leg
## (the muster step), one leg later than an instant raise did, so the first district falls in turn 12, not 11; Milan has the
## same companies through turn 9 (5 by turn 3, 12 by turn 9; from turn 11 some seasons differ by one), and by the peace of
## turn 19 it holds 4 Genoese districts instead of 1, of which the take peace moves 3.
## RQ8 (the barracks requirement) moved the last: Milan queues one company a season at each of its barracks alone (one at the
## start, two by turn 4, three at war), so it has 3 companies by turn 3 where it had 5, and 10 by turn 9 where it had 12.
## The declaration, the first district and the peace keep their seasons, but at turn 18 it holds 1 Genoese district where it
## held 4, and the take peace moves that 1.
const DECLARED := 7
## 2026-12-04 re-pin: the same district (6, 14) is taken one season later, armies no longer move faster on roads.
const FIRST_TAKEN := 13
const PEACE_TURN := 19
const MOVED := 1


func _duel() -> Game:
	var g := AiFixture.duel()
	for a: Army in Armies.of_country(g, GEN):
		Armies.remove(g, a)
	return g


## The other neighbours' companies back at full strength, each season: they are there so that Milan's ratio over them
## stays low and Genoa is its target (spec 4.16 (b)), and standing unfed they waste away. Without this Austria's is half
## gone by turn 7, and Milan declares on Genoa only if its one roll of turn 3 (150 in 1,000) comes up.
func _keep_neighbours(g: Game) -> void:
	for a: Army in g.armies:
		if a.tag != M:
			for u: Unit in a.units:
				u.men = g.defs.unit_def(u.kind).men


## Milan's controlled districts that Genoa owns.
func _held(g: Game) -> int:
	var total := 0
	for i: int in AiKnow.land_of(g, GEN):
		if AiKnow.controller_of(g, g.map.hex_of(i)) == M:
			total += 1
	return total


func _war(g: Game) -> War:
	for w: War in g.wars:
		if (w.a == M and w.b == GEN) or (w.b == M and w.a == GEN):
			return w
	return null


func test_milan_declares_takes_land_and_makes_a_take_peace_within_forty_seasons() -> void:
	var g := _duel()
	var judge := AiJudge.new(g, false)
	judge.attach(g.orders as AiTurn)
	var start := AiKnow.land_of(g, GEN).size()
	var first_taken := 0
	for n: int in 40:
		_keep_neighbours(g)
		Season.run(g)
		if first_taken == 0 and _held(g) > 0:
			first_taken = g.turn - 1
	var war := _war(g)
	assert_not_null(war, "Milan declared on Genoa")
	assert_eq(judge.problems, [] as Array[String])
	assert_eq(war.start_turn, DECLARED, "the declaration")
	assert_gt(first_taken, 0, "a Genoese district was taken")
	assert_eq(first_taken, FIRST_TAKEN, "the first district taken")
	assert_false(war.live(), "the war ended")
	assert_eq(war.terms, &"take", "a take peace")
	assert_eq(war.end_turn, PEACE_TURN, "the peace")
	assert_eq(start - AiKnow.land_of(g, GEN).size(), MOVED, "districts the peace moved")
	var kept := 0
	for i: int in AiKnow.land_of(g, M):
		if AiKnow.owner_of(g, g.map.hex_of(i)) == M:
			kept += 1
	assert_gt(kept, 0)


func test_the_duel_is_the_same_twice() -> void:
	var a := _duel()
	var b := _duel()
	for n: int in 16:
		Season.run(a)
		Season.run(b)
	assert_eq(b.digest(), a.digest())
