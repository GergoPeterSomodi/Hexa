@warning_ignore_start("integer_division")
## The working state of one battle while Combat fights it (docs/architecture/m7-build-spec.md 4.6 and 5.3): the fighters, each
## side's lanes (3, 5 or 7, the input's width: battle-board-build-spec.md 1.5), what has held or broken, the day's dawn and
## losses, the orders given and the end. CombatInput builds it, CombatOrders, CombatHit and CombatDay work on it, and Combat
## returns the frames; it is never saved (the record keeps the frames and the orders). Fighters are dictionaries read and
## written with brackets, so a morale is never a dotted field. Pure: no engine calls.
class_name CombatState
extends RefCounted

const EMPTY := -2
const GARRISON := -1
const ATTACKER := 0
const DEFENDER := 1
const NARROW_LANE := 2

var war: WarDef
var rng: Rng
## The two tags, attacker then defender.
var tags: PackedStringArray = PackedStringArray()
var assault := false
var castle_level := 0
## The ground's facts: defence (cover plus relief, permille), rough, narrow, relief, key, elevation.
var ground: Dictionary = {}
var crossing := false
var uphill := false
var river := false
## The stance of each side for the day being fought: "attack", "hold" or "withdraw" (the input's, a withdraw without a
## retreat being a hold, until an order changes it).
var stance: PackedStringArray = PackedStringArray(["attack", "hold"])
var can_retreat: Array = [false, false]
## Per side: whether it has a hex of its own land to fall back to, which an ordered Withdraw needs (CombatOrders.check);
## can_retreat's value where the input names none. It changes no day of the fight.
var own_retreat: Array = [false, false]
## Every fighter, the garrison last; each is a dictionary with key, side, branch, men, full, attack, defence, fire, rank,
## morale, hungry.
var fighters: Array[Dictionary] = []
## fighter key -> its position in fighters.
var index: Dictionary = {}
## The lanes of each side's front (W1): odd, and fixed for the battle. Set by open_front alone.
var width := WarDef.MIN_WIDTH
## The lanes from the centre out (order_of): the order they fill in and a shot looks for its target. Set by open_front.
var lane_order: PackedInt32Array = PackedInt32Array()
## Per side: an Array of `width` keys (EMPTY, GARRISON or a unit id).
var lanes: Array = []
## Per side: an Array of `width` flags, 1 once a company has stood in that lane.
var held: Array = []
## Per side: the open lanes broken at the last dawn.
var broken: Array = []
## Fighters that routed: they stay on the hex, out of the lanes and the reserve.
var routed: Dictionary = {}
## Companies moved up into a lane today (after day 1): their hits are shaken.
var shaken: Dictionary = {}
var dawn: Dictionary = {}
var lost_today: Dictionary = {}
## The days fought, the one being fought included; 0 before the first.
var day := 0
## The orders given that were not the default, in play order, in the record's form: {day, side, orders (normal form)}.
var orders_played: Array[Dictionary] = []
## Battle plans (step 3, CombatPlans), on only when the input says `plans`. The plan each side fights the round with (Hold the
## line until one is chosen), the plan each side has asked for the next round ("" for none), the side whose plan beats the other's
## (-1 for none) and the sides a commander picks for (the input's `commanded`).
var plans_on := false
var plan: PackedStringArray = PackedStringArray([BattlePlanDef.HOLD, BattlePlanDef.HOLD])
var plan_asked: PackedStringArray = PackedStringArray(["", ""])
var plan_winner := -1
var commanded: Array = [false, false]
var rolls: PackedInt32Array = PackedInt32Array([0, 0])
var killed_day: PackedInt32Array = PackedInt32Array([0, 0])
var wounded_day: PackedInt32Array = PackedInt32Array([0, 0])
var killed_total: PackedInt32Array = PackedInt32Array([0, 0])
var wounded_total: PackedInt32Array = PackedInt32Array([0, 0])
var wounded_by_key: Dictionary = {}
var lost_whole: Array = []
var over := false
var how := ""
var cause := ""
## The winning side (0 attacker, 1 defender), -1 when both are wiped out.
var winner := -1
## The side that broke today, -1 for none.
var broke := -1
## 0 for none, else the side that withdrew today plus 1.
var withdrew := 0
## The phase that is striking (CombatHit.PHASE_*).
var phase: StringName = &""
## Set for a traced replay (Combat.replay_traced): the fight then also notes what happened inside it. It changes no number
## and no draw.
var tracing := false
## Traced only: one entry a hit (CombatHit.hit), and one entry a day, the moment after the deploy (CombatDay.dawn_shot).
var hits_traced: Array[Dictionary] = []
var dawns_traced: Array[Dictionary] = []


## The order the lanes of a front fill in from the centre out: the centre, then left and right of it, nearer first.
static func order_of(lanes_wide: int) -> PackedInt32Array:
	var middle := lanes_wide / 2
	var out := PackedInt32Array([middle])
	for step: int in range(1, middle + 1):
		out.append(middle - step)
		out.append(middle + step)
	return out


## Makes both sides' front of `lanes_wide` lanes, empty, with nothing held or broken. Before the first day only.
func open_front(lanes_wide: int) -> void:
	width = lanes_wide
	lane_order = order_of(lanes_wide)
	lanes = [[], []]
	held = [[], []]
	broken = [[], []]
	for side: int in 2:
		for lane: int in lanes_wide:
			(lanes[side] as Array).append(EMPTY)
			(held[side] as Array).append(0)


## The centre lane.
func centre() -> int:
	return width / 2


## The lanes from the centre out.
func order() -> PackedInt32Array:
	return lane_order


## No day is left to fight: the battle has ended, or its last day is fought.
func is_over() -> bool:
	return over or day >= war.battle_days


func fighter(key: int) -> Dictionary:
	return fighters[int(index[key])]


func has_fighter(key: int) -> bool:
	return index.has(key)


## A fighter with men left.
func live(key: int) -> bool:
	return index.has(key) and int(fighter(key)["men"]) > 0


## A field company that has routed (out of the lanes and the reserve, still on the hex).
func is_routed(key: int) -> bool:
	return routed.has(key)


func side_of(key: int) -> int:
	return int(fighter(key)["side"])


func garrison_fights() -> bool:
	return assault and live(GARRISON) and int(fighter(GARRISON)["morale"]) > 0


func rough() -> bool:
	return bool(ground["rough"])


func lane_open(lane: int) -> bool:
	return not (lane == NARROW_LANE and bool(ground["narrow"]))


func in_lanes(side: int, key: int) -> bool:
	return (lanes[side] as Array).has(key)


## The lane a side holds a key in, or -1.
func lane_of(side: int, key: int) -> int:
	return (lanes[side] as Array).find(key)


## A side's live keys: the garrison too (when present), routed companies too unless field_only excludes them.
func live_keys(side: int, field_only: bool = false) -> Array:
	var out: Array = []
	for f: Dictionary in fighters:
		var key: int = int(f["key"])
		if int(f["side"]) != side or int(f["men"]) <= 0:
			continue
		if field_only and key == GARRISON:
			continue
		out.append(key)
	out.sort()
	return out


## The field companies of a side that are alive, not routed and not in a lane: the reserve, lowest key first.
func reserve(side: int) -> Array:
	var out: Array = []
	for key: Variant in live_keys(side, true):
		var k: int = int(key)
		if not is_routed(k) and not in_lanes(side, k):
			out.append(k)
	return out


## Whether a side still has men on the hex: a live field company (routed too) or a live garrison (men left, whatever its morale).
func has_men(side: int) -> bool:
	return not live_keys(side).is_empty()


## The men-weighted morale (permille) of the companies in a side's lanes; -1 when no man stands in a lane.
func front_morale(side: int) -> int:
	var men_total: int = 0
	var weighted: int = 0
	for lane: int in width:
		var key: int = int((lanes[side] as Array)[lane])
		if key == EMPTY or not index.has(key):
			continue
		var men: int = int(fighter(key)["men"])
		men_total += men
		weighted += men * int(fighter(key)["morale"])
	if men_total <= 0:
		return -1
	return weighted / men_total
