@warning_ignore_start("integer_division")
## The battle plans inside a round (docs/design/battle-upgrade-plan.md 3.3, 5 and 7; steps 3 and 4, on in the game): what a plan needs,
## the one round's resolution (resolve_day: each side's plan, the commander's draw, the beats pair, the record of both sides'
## plans) and the named multipliers a plan adds to a hit (hit_named) and to the hits a side takes (taken_named). Only a fight
## whose input says `plans` has plans (CombatInput.state); a fight without them is the fight of Hold the line, with no draw and
## no entry. The switch that gives new battles plans is `switched_on` (on in the game since step 4; a test that pins the
## fights of step 3 turns it off). Pure: the one luck draw is made through the state's rng, in one fixed place (resolve_day,
## before the dice).
class_name CombatPlans
extends RefCounted

## The switch (step 3, on from step 4): when true Battles.input_of gives new battles plans.
static var switched_on := true
## The range of the commander's roll (CombatCommander.pick).
const ROLL := 1000
const NO_PLAN := "no such plan"


## Whether new battles are fought with plans (the test-only switch).
static func enabled() -> bool:
	return switched_on


## "" when side may fight with plan now, else the words why not (BattlePlanDef.NO_HORSE, NO_SHOOTER). Hold the line and Stand
## firm need nothing. Reads the state only.
static func usable(st: CombatState, side: int, plan: String) -> String:
	if not BattlePlanDef.is_plan(plan):
		return NO_PLAN
	if plan == BattlePlanDef.CHARGE and not _has_company(st, side, true):
		return BattlePlanDef.NO_HORSE
	if plan == BattlePlanDef.BOMBARD and not _has_company(st, side, false):
		return BattlePlanDef.NO_SHOOTER
	return ""


## One round's plans, after the round's orders are given and before its dice (Combat.play_day, plans on only). Makes two luck
## draws (one a side, attacker first, always both, so a replay that reads the record draws alike), picks each commanded side's
## plan from its draw (CombatCommander.pick, which reads the round before this one only), and takes for each side: the plan it
## asked for this round, else its commander's pick when it is commanded, else the plan of the last round. A plan the side cannot
## use is Hold the line. Then the round's plans are kept in the record for both sides (CombatOrders.note) and the beats pair is set.
static func resolve_day(st: CombatState) -> void:
	var rolls: Array[int] = [st.rng.randi_range(0, ROLL - 1), st.rng.randi_range(0, ROLL - 1)]
	var picks: Array[String] = []
	for side: int in 2:
		picks.append(CombatCommander.pick(st, side, rolls[side]))
	var chosen := PackedStringArray([BattlePlanDef.HOLD, BattlePlanDef.HOLD])
	for side: int in 2:
		var plan: String = str(st.plan_asked[side])
		if plan == "" and bool(st.commanded[side]):
			plan = picks[side]
		if plan == "":
			plan = str(st.plan[side])
		if usable(st, side, plan) != "":
			plan = BattlePlanDef.HOLD
		chosen[side] = plan
	st.plan = chosen
	st.plan_asked = PackedStringArray(["", ""])
	st.plan_winner = _winner(chosen)
	for side: int in 2:
		CombatOrders.note(st.orders_played, {"day": st.day, "side": side, "orders": {CombatOrders.PLAN: chosen[side]}})


## The side whose plan beats the other's (0 attacker, 1 defender), -1 when neither does.
static func _winner(chosen: PackedStringArray) -> int:
	if BattlePlanDef.beats(chosen[0], chosen[1]):
		return 0
	if BattlePlanDef.beats(chosen[1], chosen[0]):
		return 1
	return -1


## The named multipliers a plan adds to a hit that a side strikes with the company `striker` (a fighter, as CombatState holds it):
## the beats bonus to the winner of the pair, and the plan's help unless the side's plan was beaten: Charge for a horse company
## or any flank strike, Bombard for a company that shoots. Each {kind, permille}, only those above 1,000. Draws nothing.
static func hit_named(st: CombatState, side: int, striker: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not st.plans_on:
		return out
	var war := st.war
	if st.plan_winner == side:
		out.append({"kind": &"beats", "permille": war.plan_beats_permille})
	if st.plan_winner != 1 - side:
		var plan: String = str(st.plan[side])
		if plan == BattlePlanDef.CHARGE and (str(striker["branch"]) == "cavalry" or st.phase == CombatHit.PHASE_FLANK):
			out.append({"kind": &"plan_charge", "permille": war.plan_charge_permille})
		elif plan == BattlePlanDef.BOMBARD and int(striker["fire"]) > 0:
			out.append({"kind": &"plan_bombard", "permille": war.plan_bombard_permille})
	return out


## The product of hit_named's permilles (1,000 with plans off, or with none of them): the factor a hit is multiplied by.
static func hit_permille(st: CombatState, side: int, striker: Dictionary) -> int:
	var out: int = 1000
	for entry: Dictionary in hit_named(st, side, striker):
		out = out * int(entry["permille"]) / 1000
	return out


## The named multipliers of the hits a side takes from its front: Stand firm's help (the front loses a share of the men it
## loses hand to hand: the shock and flank phases) unless its plan was beaten. Each {kind, permille}. Draws nothing.
static func taken_named(st: CombatState, side: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not st.plans_on:
		return out
	var hand: bool = st.phase == CombatHit.PHASE_SHOCK or st.phase == CombatHit.PHASE_FLANK
	if hand and str(st.plan[side]) == BattlePlanDef.STAND and st.plan_winner != 1 - side:
		out.append({"kind": &"plan_stand", "permille": st.war.plan_stand_taken_permille})
	return out


## The product of taken_named's permilles (1,000 with plans off): the factor of the hits a side takes.
static func taken_permille(st: CombatState, side: int) -> int:
	var out: int = 1000
	for entry: Dictionary in taken_named(st, side):
		out = out * int(entry["permille"]) / 1000
	return out


## Whether a side has a live company that fights in the field (not routed): a horse company when `horse`, else one that shoots.
static func _has_company(st: CombatState, side: int, horse: bool) -> bool:
	for key: Variant in st.live_keys(side, true):
		var k: int = int(key)
		if st.is_routed(k):
			continue
		var f: Dictionary = st.fighter(k)
		if horse:
			if str(f["branch"]) == "cavalry":
				return true
		elif int(f["fire"]) > 0:
			return true
	return false
