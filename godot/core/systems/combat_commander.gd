@warning_ignore_start("integer_division")
## The commander's pick of a plan for one side (docs/design/battle-upgrade-plan.md 3.3 and 7; step 3, switched off). A commanded
## side with no plan of its own for the round takes the commander's pick (CombatPlans.resolve_day). The weights: every usable plan
## starts at 1,000; Charge and Bombard add commander_taste_permille (the side has the horse or the shooters they need, which is
## what makes them usable); the plan that beats the other side's plan of the last round adds commander_counter_permille. The
## roll (0 to 999, from the world's stream) picks by the weights. With two usable plans no plan is above 58 %, so a mixed army
## is never one plan more than about 60 %. The commander reads the round before the one being fought, never the other side's
## pick of this round, so it cannot peek. Pure.
class_name CombatCommander
extends RefCounted


## The weight of each plan of BattlePlanDef.ALL for `side` (0 for a plan the side cannot use), from the state before the round.
static func weights(st: CombatState, side: int) -> PackedInt32Array:
	var enemy_last: String = str(st.plan[1 - side])
	var out := PackedInt32Array()
	for plan: String in BattlePlanDef.ALL:
		var w: int = 0
		if CombatPlans.usable(st, side, plan) == "":
			w = 1000
			if plan == BattlePlanDef.CHARGE or plan == BattlePlanDef.BOMBARD:
				w += st.war.commander_taste_permille
			if BattlePlanDef.beats(plan, enemy_last):
				w += st.war.commander_counter_permille
		out.append(w)
	return out


## The plan picked for `side` by a roll in 0 to CombatPlans.ROLL - 1: the plan whose share of the weights holds the roll.
static func pick(st: CombatState, side: int, roll: int) -> String:
	var w: PackedInt32Array = weights(st, side)
	var total: int = 0
	for x: int in w:
		total += x
	if total <= 0:
		return BattlePlanDef.HOLD
	var target: int = clampi(roll, 0, CombatPlans.ROLL - 1) * total / CombatPlans.ROLL
	var at: int = 0
	for i: int in w.size():
		at += w[i]
		if target < at:
			return BattlePlanDef.ALL[i]
	return BattlePlanDef.HOLD
