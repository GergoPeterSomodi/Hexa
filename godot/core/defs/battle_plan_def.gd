## The battle plans (docs/design/battle-upgrade-plan.md, sections 3.3 and 8, step 3): the four plan names, the one "beats" cycle
## (Stand firm beats Charge, Charge beats Bombard, Bombard beats Stand firm; Hold the line beats and loses to nobody) and the
## words of a plan a side cannot use. The numbers (the help of each plan, the beats bonus, the commander's weights) are
## WarDef's, so every number of the war is in war.tres. Pure constants and text: no state, no engine calls.
class_name BattlePlanDef
extends RefCounted

const HOLD := "hold"
const STAND := "stand"
const CHARGE := "charge"
const BOMBARD := "bombard"
## Every plan, in the order the commander's weights and the record's text use.
const ALL: Array[String] = [HOLD, STAND, CHARGE, BOMBARD]
## The plan each plan beats (the key beats the value). Hold the line is in no pair.
const BEATS: Dictionary = {STAND: CHARGE, CHARGE: BOMBARD, BOMBARD: STAND}
## What a side cannot use a plan for, in words (CombatPlans.usable gives one of these).
const NO_HORSE := "No horse in the line"
const NO_SHOOTER := "No company that shoots"
## The plans' names as the window and the log say them (step 4).
const NAMES: Dictionary = {HOLD: "Hold the line", STAND: "Stand firm", CHARGE: "Charge", BOMBARD: "Bombard"}


## Whether text names a plan of this version.
static func is_plan(text: String) -> bool:
	return ALL.has(text)


## The name of a plan as the window says it ("Stand firm"); the text itself for a name that is no plan.
static func name_of(plan: String) -> String:
	return str(NAMES.get(plan, plan))


## The plan that `plan` beats, "" for none (Hold the line beats nobody).
static func beats_of(plan: String) -> String:
	return str(BEATS.get(plan, ""))


## The plan that beats `plan`, "" for none (Hold the line loses to nobody).
static func loses_to(plan: String) -> String:
	for key: Variant in BEATS:
		if str(BEATS[key]) == plan:
			return str(key)
	return ""


## Whether plan a beats plan b (both plans of ALL; false for Hold the line on either side).
static func beats(a: String, b: String) -> bool:
	return BEATS.has(a) and str(BEATS[a]) == b
