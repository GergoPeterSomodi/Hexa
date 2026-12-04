@warning_ignore_start("integer_division")
## The battle plans as the battle window reads them (docs/design/battle-upgrade-plan.md 3.3, 3.10 and 6; step 4): the four cards
## of a side's round (name, what the plan beats and loses to, whether a side may use it and why not, its state and the maths
## of its tooltip), the plans of a round already fought (plans_of_day) and the reveal sentence ("Stand firm beat Milan's
## Charge"). The numbers are WarDef's, so a card's maths and the fight cannot drift. Pure core/views/ code: it reads a fight's
## state and a record, and changes nothing; no nodes, no engine calls, no luck.
class_name BattlePlans
extends RefCounted

## The card states: normal, chosen (the plan the round is fought with), greyed (a side cannot use it), theirs (the other
## side's plan of a round already fought, shown face up).
const NORMAL := &"normal"
const CHOSEN := &"chosen"
const GREYED := &"greyed"
const THEIRS := &"theirs"
const NEITHER := "Neither plan beat the other."
const BOTH_HELD := "%s and %s both held the line."
const BEAT := "%s beat %s's %s."


## The four cards of `side` in the fight `st` (BattlePlanDef.ALL order: keys 1 to 4), with `pick` the plan the side has
## chosen for the coming round ("" for none: the last plan stands). Reads the state only.
static func cards(war: WarDef, st: CombatState, side: int, pick: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for plan: String in BattlePlanDef.ALL:
		out.append(card(war, st, side, plan, pick))
	return out


## The card of `plan` for `side`: {plan, key (1 to 4), name, beats, loses_to, line (the two lines of the card), usable,
## reason ("" when usable), state (CHOSEN, GREYED or NORMAL), maths (the tooltip), picture (null: the art slot)}.
static func card(war: WarDef, st: CombatState, side: int, plan: String, pick: String) -> Dictionary:
	var why := CombatPlans.usable(st, side, plan)
	var state: StringName = NORMAL
	if why != "":
		state = GREYED
	elif plan == fought_plan(st, side, pick):
		state = CHOSEN
	var beats := BattlePlanDef.beats_of(plan)
	var loses := BattlePlanDef.loses_to(plan)
	return {
		"plan": plan, "key": BattlePlanDef.ALL.find(plan) + 1, "name": BattlePlanDef.name_of(plan),
		"beats": beats, "loses_to": loses, "line": _line(beats, loses), "usable": why == "", "reason": why,
		"state": state, "maths": maths(war, plan), "picture": null,
	}


## The plan the side fights the coming round with, if it chooses `pick` ("" for the last plan): the pick when usable, else the
## last plan when usable, else Hold the line (the rule of CombatPlans.resolve_day).
static func fought_plan(st: CombatState, side: int, pick: String) -> String:
	if pick != "" and CombatPlans.usable(st, side, pick) == "":
		return pick
	var last := str(st.plan[side])
	return last if CombatPlans.usable(st, side, last) == "" else BattlePlanDef.HOLD


## The tooltip of a plan: its help, what it beats and the rule of a beaten plan, in the war's numbers.
static func maths(war: WarDef, plan: String) -> String:
	var text := ""
	match plan:
		BattlePlanDef.STAND:
			text = "Your front loses %d %% fewer men hand to hand (shock and flank), unless its plan is beaten." % _pct_less(war.plan_stand_taken_permille)
		BattlePlanDef.CHARGE:
			text = "Your horse and your flank strikes hit %d %% harder, unless its plan is beaten. Needs a horse company." % _pct_more(war.plan_charge_permille)
		BattlePlanDef.BOMBARD:
			text = "Your companies that shoot hit %d %% harder, unless its plan is beaten. Needs a company that shoots." % _pct_more(war.plan_bombard_permille)
		_:
			text = "No special plan: today's fight, the default."
	var beats := BattlePlanDef.beats_of(plan)
	if beats != "":
		text += " Beats %s: when it wins, the winner's hits count %d %% more this round." % [BattlePlanDef.name_of(beats), _pct_more(war.plan_beats_permille)]
	return text


## The plans of the two sides in round `day` of a record, ["", ""] for a side with no plan in it (a record from before the
## plans, or a day not fought). Reads the record only.
static func plans_of_day(r: BattleRecord, day: int) -> PackedStringArray:
	var out := PackedStringArray(["", ""])
	for entry: Dictionary in r.orders:
		if int(entry["day"]) != day:
			continue
		var parts: Dictionary = entry["orders"]
		if parts.has(BattleRecord.ORDER_PLAN):
			out[int(entry["side"])] = str(parts[BattleRecord.ORDER_PLAN])
	return out


## The reveal of a round fought: {attacker, defender (the two plans), winner (0, 1 or -1 for neither), text} from the two
## sides' plans and their names; {} when a side has no plan in the round. `names` is the viewer's name of each side.
static func reveal(plans: PackedStringArray, names: PackedStringArray) -> Dictionary:
	if plans.size() != 2 or plans[0] == "" or plans[1] == "":
		return {}
	var winner := -1
	if BattlePlanDef.beats(plans[0], plans[1]):
		winner = 0
	elif BattlePlanDef.beats(plans[1], plans[0]):
		winner = 1
	var text := NEITHER
	if winner == 0:
		text = BEAT % [BattlePlanDef.name_of(plans[0]), names[1], BattlePlanDef.name_of(plans[1])]
	elif winner == 1:
		text = BEAT % [BattlePlanDef.name_of(plans[1]), names[0], BattlePlanDef.name_of(plans[0])]
	elif plans[0] == BattlePlanDef.HOLD and plans[1] == BattlePlanDef.HOLD:
		text = BOTH_HELD % [names[0], names[1]]
	return {"attacker": plans[0], "defender": plans[1], "winner": winner, "text": text}


## The four cards of a round already fought, face up (the reveal): the viewer's plan of the round is chosen (lifted), the
## other side's is THEIRS. `side` is the viewer's side (0 attacker, 1 defender), -1 for a viewer who is no side (the attacker's
## plan is chosen). Every card is usable: the round was fought with them.
static func shown(war: WarDef, plans: PackedStringArray, side: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mine := plans[maxi(side, 0)] if plans.size() == 2 else ""
	var theirs := plans[1 - maxi(side, 0)] if plans.size() == 2 else ""
	for plan: String in BattlePlanDef.ALL:
		var state: StringName = NORMAL
		if plan == mine:
			state = CHOSEN
		elif plan == theirs:
			state = THEIRS
		out.append({
			"plan": plan, "key": BattlePlanDef.ALL.find(plan) + 1, "name": BattlePlanDef.name_of(plan),
			"beats": BattlePlanDef.beats_of(plan), "loses_to": BattlePlanDef.loses_to(plan),
			"line": _line(BattlePlanDef.beats_of(plan), BattlePlanDef.loses_to(plan)), "usable": true, "reason": "",
			"state": state, "maths": maths(war, plan), "picture": null,
		})
	return out


static func _line(beats: String, loses: String) -> String:
	var first := "Beats %s." % BattlePlanDef.name_of(beats) if beats != "" else "Beats nothing."
	var second := "Loses to %s." % BattlePlanDef.name_of(loses) if loses != "" else "Loses to nothing."
	return "%s %s" % [first, second]


static func _pct_more(permille: int) -> int:
	return (permille - 1000) / 10


static func _pct_less(permille: int) -> int:
	return (1000 - permille) / 10
