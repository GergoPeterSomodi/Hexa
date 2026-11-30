## Battle records for the battle window's tests and pictures (tools/ui/shot_battle_window.gd): fought ones (three lanes,
## replayable, with their signs) and hand-made ones of any width, whose frames follow a simple story (men and
## morale fall, a wing of the attacker runs and its lane is filled, then breaks) and so show no signs. They are written
## straight into the game's records, as the other window rigs do.
@warning_ignore_start("integer_division")
class_name BattleSample
extends RefCounted

const NAME := "Battle of Cerano, 1481"
## A side of eight and of twelve companies (unit keys of data/defs/units).
const EIGHT: Array[String] = ["pikemen", "pikemen", "pikemen", "knights", "knights", "crossbowmen", "crossbowmen",
	"bombards"]
const TWELVE: Array[String] = ["pikemen", "pikemen", "pikemen", "pikemen", "pikemen", "knights", "knights", "knights",
	"crossbowmen", "crossbowmen", "crossbowmen", "bombards"]
const EMPTY := -2
## A fought battle of five rounds with guns on both wings of the story: the attacker, the defender and the luck seed.
const LONG_ATTACKER: Array[String] = ["knights", "pikemen", "pikemen", "pikemen", "pikemen", "crossbowmen", "bombards",
	"bombards"]
const LONG_DEFENDER: Array[String] = ["pikemen", "pikemen", "pikemen", "pikemen", "knights", "crossbowmen",
	"crossbowmen", "bombards"]
const LONG_SEED := 1482


## One company as a fighter of the record's input, of the unit kind `kind`.
static func company(g: Game, kind: String, key: int, side: int) -> Dictionary:
	var out: Dictionary
	match kind:
		"crossbowmen":
			out = CombatFixture.crossbowmen(key, side)
		"knights":
			out = CombatFixture.knights(key, side)
		"bombards":
			out = CombatFixture.bombards(key, side)
		_:
			out = CombatFixture.pikemen(key, side)
	for unit: UnitDef in g.defs.units:
		if String(unit.key) == kind:
			out["kind"] = unit.id
	return out


## Fighters of the given kinds: the attacker's keys from 101, the defender's from 201.
static func fighters(g: Game, attacker: Array, defender: Array) -> Array:
	var out: Array = []
	for i: int in attacker.size():
		out.append(company(g, str(attacker[i]), 101 + i, 0))
	for i: int in defender.size():
		out.append(company(g, str(defender[i]), 201 + i, 1))
	return out


static func input_of(g: Game, attacker: Array, defender: Array) -> Dictionary:
	return CombatFixture.input_of(g.defs.war, fighters(g, attacker, defender))


## The input of the five-round battle.
static func long_input(g: Game) -> Dictionary:
	return input_of(g, LONG_ATTACKER, LONG_DEFENDER)


## Fights `input` with the luck of `luck_seed` and keeps the record in the game: last season's, on `hex`.
static func fought(g: Game, input: Dictionary, hex: Vector2i, attacker: StringName, defender: StringName,
		luck_seed: int = 1480, witnesses: PackedStringArray = PackedStringArray()) -> BattleRecord:
	input["attacker"] = String(attacker)
	input["defender"] = String(defender)
	var record := CombatFixture.record_of(g.defs.war, input, luck_seed)
	return _keep(g, record, hex, attacker, defender, witnesses)


## An input for the fight itself on a wider front, between two lists of unit keys: the width is W2's, with the widest
## front raised to 7 (the game's own war keeps its number).
static func front_input(g: Game, attacker: Array, defender: Array) -> Dictionary:
	var war := EconomyFixture.war_copy(g.defs.war)
	war.width_max = WarDef.MAX_WIDTH
	var input := input_of(g, attacker, defender)
	input["width"] = CombatInput.front_width(war, attacker.size(), defender.size(), input["ground"] as Dictionary, false)
	return input


## A hand-made record of `width` lanes and `days` rounds between two lists of unit keys. The defender wins: the attacker
## pulls out in the last round.
static func wide(g: Game, width: int, attacker_kinds: Array, defender_kinds: Array, days: int, hex: Vector2i,
		attacker: StringName, defender: StringName) -> BattleRecord:
	var input := input_of(g, attacker_kinds, defender_kinds)
	input["width"] = width
	input["attacker"] = String(attacker)
	input["defender"] = String(defender)
	var men := {}
	var morale := {}
	for f: Dictionary in input["fighters"]:
		men[int(f["key"])] = int(f["men"])
		morale[int(f["key"])] = 1000 - (int(f["key"]) % 4) * 90
	var lanes: Array = [_line_up(input["fighters"] as Array, 0, width), _line_up(input["fighters"] as Array, 1, width)]
	var record := BattleRecord.new()
	var routed := PackedInt32Array()
	var dead := [0, 0]
	var wounded := [0, 0]
	var runner: int = (lanes[0] as PackedInt32Array)[0]
	for day: int in range(1, days + 1):
		var lost := [0, 0]
		for f: Dictionary in input["fighters"]:
			var key := int(f["key"])
			var side := int(f["side"])
			if routed.has(key):
				continue
			var in_front := (lanes[side] as PackedInt32Array).has(key)
			var hit := mini(int(men[key]), 4 + (key * 7 + day * 3) % 11) if in_front else 0
			men[key] = int(men[key]) - hit
			morale[key] = maxi(int(morale[key]) - (60 + (key + day) % 5 * 14 if in_front else 5), 40)
			lost[side] += hit
		var shaken := PackedInt32Array()
		var line: PackedInt32Array = (lanes[0] as PackedInt32Array).duplicate()
		if day == 4 and days > 4:
			routed.append(runner)
			line[0] = _spare(input["fighters"] as Array, line, routed)
			shaken.append(line[0])
		if day == 6 and days > 6:
			routed.append(line[width - 1])
			line[width - 1] = EMPTY
		lanes = [line, lanes[1]]
		var killed := PackedInt32Array([lost[0] / 2, lost[1] / 2])
		var hurt := PackedInt32Array([lost[0] - lost[0] / 2, lost[1] - lost[1] / 2])
		for side: int in 2:
			dead[side] += killed[side]
			wounded[side] += hurt[side]
		record.frames.append({"day": day, "rolls": PackedInt32Array([1 + (day * 5) % 6, 1 + (day * 7 + 2) % 6]),
			"lanes": [(lanes[0] as PackedInt32Array).duplicate(), (lanes[1] as PackedInt32Array).duplicate()],
			"men": men.duplicate(), "morale": morale.duplicate(), "routed": routed.duplicate(), "shaken": shaken,
			"killed": killed, "wounded": hurt, "front": _front(lanes, men, morale), "broke": -1, "cause": "",
			"withdrew": 1 if day == days else 0})
	record.input = input
	record.end = {"how": "withdrew", "cause": "", "winner": 1, "loser": String(attacker), "days": days, "men": men,
		"morale": morale, "wounded": {}, "killed": PackedInt32Array(dead), "wounded_total": PackedInt32Array(wounded),
		"lost_whole": PackedInt32Array(), "garrison": {}, "retreat": {1: ImproveRules.neighbour(hex, 0)}, "surrendered": PackedInt32Array(),
		"returned": {}, "stormed": false, "sacked": 0}
	return _keep(g, record, hex, attacker, defender, PackedStringArray())


static func _keep(g: Game, record: BattleRecord, hex: Vector2i, attacker: StringName, defender: StringName,
		witnesses: PackedStringArray) -> BattleRecord:
	record.id = g.next_record_id
	g.next_record_id += 1
	record.turn = g.turn
	record.hex = hex
	record.name = NAME
	record.year = 1481
	record.attacker = attacker
	record.defender = defender
	record.witnesses = witnesses
	g.battle_records.append(record)
	g.version += 1
	return record


## The front of a side: foot from the centre out, horse on the wings; shot and guns wait behind.
static func _line_up(all: Array, side: int, width: int) -> PackedInt32Array:
	var foot: Array[int] = []
	var horse: Array[int] = []
	var rest: Array[int] = []
	for f: Dictionary in all:
		if int(f["side"]) != side:
			continue
		var into: Array[int] = foot if str(f["branch"]) == "infantry" else horse if str(f["branch"]) == "cavalry" else rest
		into.append(int(f["key"]))
	var line := PackedInt32Array()
	line.resize(width)
	line.fill(EMPTY)
	var wings: Array[int] = [0, width - 1]
	for lane: int in wings:
		if not horse.is_empty() and line[lane] == EMPTY:
			line[lane] = horse.pop_front()
	var waiting: Array[int] = foot + horse + rest
	for lane: int in BattleTiles.centre_out(width):
		if line[lane] == EMPTY and not waiting.is_empty():
			line[lane] = waiting.pop_front()
	return line


## A company of the attacker's reserve (the last foot or horse not in the line), EMPTY with none.
static func _spare(all: Array, line: PackedInt32Array, routed: PackedInt32Array) -> int:
	var found := EMPTY
	for f: Dictionary in all:
		var key := int(f["key"])
		if int(f["side"]) == 0 and not line.has(key) and not routed.has(key):
			found = key
	return found


static func _front(lanes: Array, men: Dictionary, morale: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0])
	for side: int in 2:
		var total := 0
		var weighted := 0
		for key: int in lanes[side] as PackedInt32Array:
			if key != EMPTY:
				total += int(men[key])
				weighted += int(men[key]) * int(morale[key])
		out[side] = weighted / total if total > 0 else 0
	return out
