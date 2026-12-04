## The day's modifier signs of the battle window (battle board build plan 0, BB23): one list of named factors, made from the
## factors the fight's own hits carry (CombatHit.factors, noted by Combat.replay_traced), so a sign never says what the fight
## did not do. SIGNS is the one table: its order is the list's order, and a factor of the hit becomes a sign by one entry in
## it. NOT_SIGNS names the factors that are told another way (the die) or not shown yet. A witness reads only the factors of
## hits between two companies of the front lines, and no rank. Pure core/views/ code: no nodes, no engine calls, no luck.
@warning_ignore_start("integer_division")
class_name BattleSigns
extends RefCounted

const PULLING_OUT := &"pulling_out"
const TONE_WARN := &"warn"
## One entry a sign, the first the most worth a look: the kind (CombatHit.factors; pulling_out comes from the day's frame),
## its word (the percent follows it; "" takes the rank's name from WarDef) and why. {name} is the side's country, {where}
## the lanes it applied in, {signed} the percent, {ground} the ground a fit was read on.
const SIGNS: Array[Dictionary] = [
	{"kind": PULLING_OUT, "label": "Pulling out", "why": ""},
	{"kind": &"beats", "label": "Plan won",
		"why": "{name}: its plan beat the other side's, so its hits count {signed} this round."},
	{"kind": &"plan_charge", "label": "Charge",
		"why": "{name} charges ({where}): its horse and flank strikes count {signed} this round."},
	{"kind": &"plan_bombard", "label": "Bombard",
		"why": "{name} fires first ({where}): its shot counts {signed} this round."},
	{"kind": &"plan_stand", "label": "Stand firm",
		"why": "{name} stands firm ({where}): the blows its front takes hand to hand count {signed}."},
	{"kind": &"flank", "label": "Flank",
		"why": "{name}: nobody stood in front ({where}), so the nearest enemy was struck from the side."},
	{"kind": &"moved_up", "label": "Moved up",
		"why": "{name}: fresh from the reserve this round ({where}), so those hits count {signed} once."},
	{"kind": &"river", "label": "River", "why": "{name} attacks across a river: its hits count {signed} this round."},
	{"kind": &"crossing", "label": "Pass", "why": "{name} attacks across a pass: its hits count {signed} this round."},
	{"kind": &"uphill", "label": "Uphill", "why": "{name} attacks uphill: its hits count {signed} all battle."},
	{"kind": &"walls", "label": "Walls", "why": "{name} fights from behind walls: its defence counts {signed}."},
	{"kind": &"pikes", "label": "Pikes",
		"why": "{name}: foot met horse ({where}), and the pikes count {signed} against it."},
	{"kind": &"fit_horse", "label": "Horse", "why": "{name}: horse fights {ground}, so its attack counts {signed}."},
	{"kind": &"elite", "label": "",
		"why": "{name}: its best companies are fighting ({where}); their attack and defence count {signed}."},
	{"kind": &"veteran", "label": "",
		"why": "{name}: seasoned companies are fighting ({where}); their attack and defence count {signed}."},
	{"kind": &"cover", "label": "Cover", "why": "The ground shelters {name}: its defence counts {signed}."},
]
## Factors of a hit that are no sign: the die is shown by the dice, the stance is a side's order (hidden from a witness),
## and the other places in the fight tables (the other arms' attacks, every arm's defence) are not signs yet.
const NOT_SIGNS: Array[StringName] = [&"die", &"stance", &"stance_taken", &"fit_foot", &"fit_shot", &"fit_guns",
		&"guard_foot", &"guard_shot", &"guard_horse", &"guard_guns"]
## Signs that tell a company's rank: a witness does not read them.
const RANK_SIGNS: Array[StringName] = [&"veteran", &"elite"]
## The battle plans' factors (step 4): a witness reads none of them (it reads no plans).
const PLAN_SIGNS: Array[StringName] = [&"beats", &"plan_charge", &"plan_bombard", &"plan_stand"]
## The ground a fit factor was read on, by the fight column (open, rough, walls).
const GROUND_WORDS: Array[String] = ["on open ground", "in rough ground", "against walls"]
const ROLES: Array[StringName] = [&"attacker", &"defender"]


## The signs of one fought day, in SIGNS order (the attacker's before the defender's): [{kind, label, side (&"attacker" or
## &"defender"), side_index, good (it helps that side), tone (&"good", &"bad" or &"warn"), permille (the multiplier; 0 for
## pulling out), lanes (the front lanes it applied in), explanation}].
## `day` is {names: [attacker's, defender's], width, seen, withdrew (the side that left today, -1 none), capped (it left
## because the last round was fought), hits: [{factors, from_front, from_lane, to_front, to_lane}]}.
static func of_day(war: WarDef, day: Dictionary) -> Array[Dictionary]:
	var found: Dictionary = {}
	var seen := bool(day.get("seen", false))
	for hit: Dictionary in day.get("hits", []):
		if seen and not (bool(hit["from_front"]) and bool(hit["to_front"])):
			continue
		for factor: Dictionary in hit["factors"]:
			_gather(found, factor, hit, seen)
	var out: Array[Dictionary] = []
	for entry: Dictionary in SIGNS:
		var kind: StringName = entry["kind"]
		if kind == PULLING_OUT:
			var side := int(day.get("withdrew", -1))
			if side == 0 or side == 1:
				out.append(_pulling_out(war, entry, day, side))
			continue
		var keys: Array = found.keys().filter(func(k: Array) -> bool: return k[0] == kind)
		keys.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2]))
		for key: Array in keys:
			out.append(_sign(war, entry, day, found[key] as Dictionary))
	return out


## "+40 %", "−20 %" for a multiplier in permille.
static func signed_percent(permille: int) -> String:
	var change := permille - 1000
	var size := absi(change)
	var number := str(size / 10) if size % 10 == 0 else "%d.%d" % [size / 10, size % 10]
	return "%s%s %%" % ["+" if change >= 0 else Words.MINUS, number]


## Adds one factor of one hit to the day's signs: one sign a kind, side and multiplier.
static func _gather(found: Dictionary, factor: Dictionary, hit: Dictionary, seen: bool) -> void:
	var kind: StringName = factor["kind"]
	if NOT_SIGNS.has(kind) or (seen and (RANK_SIGNS.has(kind) or PLAN_SIGNS.has(kind))):
		return
	var side := int(factor["side"])
	var permille := int(factor["permille"])
	var on: StringName = factor["on"]
	var key: Array = [kind, side, permille]
	if not found.has(key):
		var helps := permille > 1000
		if on == CombatHit.ON_TAKEN:
			helps = not helps
		found[key] = {"side": side, "permille": permille, "good": helps, "fight": int(factor.get("fight", 0)), "lanes": []}
	# The owner of a defence is the target of the hit, of anything else its striker.
	var mine := "to" if on == CombatHit.ON_DEFENCE or on == CombatHit.ON_TAKEN else "from"
	var lanes: Array = (found[key] as Dictionary)["lanes"]
	if bool(hit[mine + "_front"]) and not lanes.has(int(hit[mine + "_lane"])):
		lanes.append(int(hit[mine + "_lane"]))


static func _sign(war: WarDef, entry: Dictionary, day: Dictionary, found: Dictionary) -> Dictionary:
	var kind: StringName = entry["kind"]
	var side := int(found["side"])
	var permille := int(found["permille"])
	var word := str(entry["label"])
	if word == "":
		var rank := 2 if kind == &"elite" else 1
		word = war.rank_names[rank] if rank < war.rank_names.size() else String(kind).capitalize()
	var lanes: Array = found["lanes"]
	lanes.sort()
	var why := str(entry["why"]).format({
		"name": str((day["names"] as Array)[side]), "where": _where(lanes, int(day["width"])),
		"signed": signed_percent(permille),
		"ground": GROUND_WORDS[clampi(int(found["fight"]), 0, GROUND_WORDS.size() - 1)],
	})
	var good := bool(found["good"])
	return {
		"kind": kind, "label": "%s %s" % [word, signed_percent(permille)], "side": ROLES[side], "side_index": side,
		"good": good, "tone": &"good" if good else &"bad", "permille": permille, "lanes": PackedInt32Array(lanes),
		"explanation": _sentence(why),
	}


static func _pulling_out(war: WarDef, entry: Dictionary, day: Dictionary, side: int) -> Dictionary:
	var name := str((day["names"] as Array)[side])
	var price := war.withdraw_pursuit_attacker_permille if side == 0 else war.withdraw_pursuit_permille
	var first := "%s fights this round while leaving." % name
	var label := str(entry["label"])
	if bool(day.get("capped", false)):
		label = "Leaving the field"  # nobody pulled out: the last round was fought and the weaker front goes
		first = "The last round is fought: %s, with the weaker front, leaves the field." % name
	var why := "%s The price: %d %% of its men, and morale falls to %d %%." % [first, price / 10, war.withdraw_morale / 10]
	return {
		"kind": PULLING_OUT, "label": label, "side": ROLES[side], "side_index": side, "good": false,
		"tone": TONE_WARN, "permille": 0, "lanes": PackedInt32Array(), "explanation": _sentence(why),
	}


## "the centre lane", "lane 7 of 7", "lanes 1 and 3 of 3"; "from the back" when no front company of the side was in it.
static func _where(lanes: Array, width: int) -> String:
	if lanes.is_empty():
		return "from the back"
	if lanes.size() == 1:
		return "the centre lane" if int(lanes[0]) == width / 2 else "lane %d of %d" % [int(lanes[0]) + 1, width]
	var numbers: Array[String] = []
	for lane: Variant in lanes:
		numbers.append(str(int(lane) + 1))
	var head := ", ".join(PackedStringArray(numbers.slice(0, numbers.size() - 1)))
	return "lanes %s and %s of %d" % [head, numbers[numbers.size() - 1], width]


static func _sentence(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)
