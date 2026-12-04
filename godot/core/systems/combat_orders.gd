## The orders of one side for one day of a battle (docs/architecture/battle-board-build-spec.md R2, R5, R6): {} is the
## default (the stance of the day before, or the input's on day 1), {stance: "withdraw"} the one order of this version.
## check() says in words why an order is refused, normal() gives the form a record keeps, and give() is the one place an
## order changes a fight. A Withdraw once given stands: the side leaves at the end of the first day from withdraw_day that
## it does not break or die on (CombatDay.finish). An ordered Withdraw needs a hex of the side's own land to fall back to
## (the owner, 2026-12-01: CombatState.own_retreat, from the input's `own_retreat`); the computer's pull-out will take the
## same check. Pure: no luck, no engine calls.
class_name CombatOrders
extends RefCounted

const STANCE := BattleRecord.ORDER_STANCE
## The plan part of an order (step 3, CombatPlans): allowed only in a fight with plans (CombatState.plans_on).
const PLAN := BattleRecord.ORDER_PLAN
## The stances a side may be ordered to in this version.
const STANCES: Array[String] = BattleRecord.ORDER_STANCES
const NO_SIDE := "no such side"
const OVER := "the battle is over"
const NOT_YET := "not in this version"
const TOO_EARLY := "you can withdraw from the second round"
const TOO_EARLY_ROUND := "you can withdraw from round %d"
## No hex of the side's own land to fall back to (no hex at all among them). The caller adds the place's name ("from
## Cerano").
const NO_RETREAT := "no hex of your own to fall back to"


## Whether a side (0 attacker, 1 defender) may be given these orders for the next day of the fight: {ok, reason}, the reason
## "" when ok. Reads the state only. The default is allowed while the battle goes on.
static func check(st: CombatState, side: int, orders: Dictionary) -> Dictionary:
	if side != CombatState.ATTACKER and side != CombatState.DEFENDER:
		return _refused(NO_SIDE)
	if st.is_over():
		return _refused(OVER)
	var order := normal(orders)
	if order.is_empty():
		return {"ok": true, "reason": ""}
	for key: String in order:
		var value: Variant = order[key]
		if key == PLAN and st.plans_on and typeof(value) == TYPE_STRING and BattlePlanDef.is_plan(str(value)):
			continue
		if key != STANCE or typeof(value) != TYPE_STRING or not STANCES.has(str(value)):
			return _refused(NOT_YET)
	if order.has(PLAN):
		var why: String = CombatPlans.usable(st, side, str(order[PLAN]))
		if why != "":
			return _refused(why)
	if not order.has(STANCE):
		return {"ok": true, "reason": ""}
	if st.day + 1 < st.war.withdraw_day:
		var from: int = st.war.withdraw_day
		return _refused(TOO_EARLY if from == 2 else TOO_EARLY_ROUND % from)
	if not bool(st.can_retreat[side]) or not bool(st.own_retreat[side]):
		return _refused(NO_RETREAT)
	return {"ok": true, "reason": ""}


## The canonical form of one side's orders: text keys in sorted order, text for a StringName, and no empty part (null, "",
## an empty list or dictionary). Two orders that say the same have the same normal form; the default's is {}.
static func normal(orders: Dictionary) -> Dictionary:
	var parts: Dictionary = {}
	for key: Variant in orders:
		var value: Variant = orders[key]
		if _empty(value):
			continue
		parts[str(key)] = String(value) if value is StringName else value
	var names: Array = parts.keys()
	names.sort()
	var out: Dictionary = {}
	for name: Variant in names:
		out[name] = parts[name]
	return out


## Gives a side its orders for the next day, before the day is fought: an allowed order that is not the default changes the
## side's stance and is noted in st.orders_played. A second order of a side for the same day takes the first one's place,
## and the list stays in the record's order (by day, the attacker before the defender). A refused order changes nothing (a
## caller that must say why asks check).
static func give(st: CombatState, side: int, orders: Dictionary) -> void:
	var order := normal(orders)
	if order.is_empty() or not bool(check(st, side, order)["ok"]):
		return
	if order.has(STANCE):
		st.stance[side] = str(order[STANCE])
	if order.has(PLAN):
		st.plan_asked[side] = str(order[PLAN])
	note(st.orders_played, {"day": st.day + 1, "side": side, "orders": order})


## Puts an order of the next day into the list: merged into the side's entry of that day when it has one (a stance and a plan
## of one day are one entry; a second order of a stance takes the first one's place), else where the record keeps it.
static func note(played: Array[Dictionary], entry: Dictionary) -> void:
	var at := played.size()
	while at > 0 and int(played[at - 1]["day"]) == int(entry["day"]):
		if int(played[at - 1]["side"]) == int(entry["side"]):
			played[at - 1] = _merged(played[at - 1], entry)
			return
		if int(played[at - 1]["side"]) < int(entry["side"]):
			break
		at -= 1
	played.insert(at, entry)


## The entry of a side's day with the orders of `entry` put over its own (the same keys take the new value).
static func _merged(old: Dictionary, entry: Dictionary) -> Dictionary:
	var parts: Dictionary = (old["orders"] as Dictionary).duplicate()
	var new_orders: Dictionary = entry["orders"]
	for key: Variant in new_orders:
		parts[key] = new_orders[key]
	return {"day": int(entry["day"]), "side": int(entry["side"]), "orders": normal(parts)}


static func _empty(value: Variant) -> bool:
	match typeof(value):
		TYPE_NIL:
			return true
		TYPE_STRING, TYPE_STRING_NAME:
			return str(value).is_empty()
		TYPE_DICTIONARY:
			return (value as Dictionary).is_empty()
		TYPE_ARRAY:
			return (value as Array).is_empty()
	return false


static func _refused(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
