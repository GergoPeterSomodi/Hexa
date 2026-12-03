## Joining several armies and splitting one in half at once (the owner's Merge and Split buttons). The plan and the preview are
## pure and read-only (no luck, no change, no engine calls); merge_all and split_in_half do the work, one existing action at a time.
##
## Doors: a function that changes the game takes `door`, a Callable (action: String, args: Dictionary) -> Dictionary. The
## default is the game's own act, which logs each step so a replay plays it. The shell passes Session.act so that the
## events are sent and the unsaved count grows. Every step is the existing action (merge_armies, split_army) with the
## arguments the Army panel sends today, so the log's words, the save and the move points are as they are.
##
## Joining: all armies must be the country's own, distinct, standing on one hex. The first army given is the main one and
## keeps its order; the others join it in the order given. The move points follow Allowance.after_merge for each step:
## the least of all the armies' points, cut to the full of the slowest company of the joined army.
class_name ArmyRegroup
extends RefCounted

const OWNS: Array[String] = []


## The plan of joining `army_ids` (the first is the main army): {ok, reason, into, armies (the ids that join it, in order),
## companies, left (the move points the joined army keeps), text (a line to show: "12 companies, 3 move points left")}.
static func merge_plan(game: Game, tag: StringName, army_ids: PackedInt32Array) -> Dictionary:
	if game == null or not game.has_countries():
		return _no("no game")
	if army_ids.size() < 2:
		return _no("a join needs two armies")
	var seen := {}
	var found: Array[Army] = []
	for id: int in army_ids:
		var army := Armies.by_id(game, id)
		if army == null:
			return _no("no army %d" % id)
		if army.tag != tag:
			return _no("not your army")
		if seen.has(id):
			return _no("an army cannot join itself")
		seen[id] = true
		found.append(army)
	for army: Army in found:
		if army.hex != found[0].hex:
			return _no("the armies stand on different hexes")
	var joining := PackedInt32Array()
	var companies := 0
	var left := found[0].points
	var slowest := 0
	for army: Army in found:
		if army.id != found[0].id:
			joining.append(army.id)
		companies += army.units.size()
		left = mini(left, army.points)
		for u: Unit in army.units:
			var ud := Military.unit_def(game, u.kind)
			if ud != null and (slowest == 0 or ud.mp < slowest):
				slowest = ud.mp
	left = mini(left, slowest)
	return {"ok": true, "reason": "", "into": found[0].id, "armies": joining, "companies": companies, "left": left,
		"text": "%d companies, %d move point%s left" % [companies, left, "" if left == 1 else "s"]}


## Joins `army_ids` into the first one. The whole plan is checked first, and so is the first step against the game's guards
## (a live battle), so a refusal changes nothing. {ok, reason, army (the joined army's id)}.
## A door that refuses a later step (the Session's season hold would refuse the first too) leaves the steps done so far;
## the verdict then says why and names the army.
static func merge_all(game: Game, tag: StringName, army_ids: PackedInt32Array, door: Callable = Callable()) -> Dictionary:
	var plan := merge_plan(game, tag, army_ids)
	if not bool(plan["ok"]):
		return {"ok": false, "reason": plan["reason"], "army": -1}
	var into := int(plan["into"])
	var first := game.check("merge_armies", {"army": (plan["armies"] as PackedInt32Array)[0], "into": into, "tag": tag})
	if not bool(first["ok"]):
		return {"ok": false, "reason": first["reason"], "army": -1}
	var through: Callable = game.act if door.is_null() else door
	var done := 0
	for id: int in (plan["armies"] as PackedInt32Array):
		var verdict: Dictionary = through.call("merge_armies", {"army": id, "into": into, "tag": tag})
		if not bool(verdict.get("ok", false)):
			# nothing joined: no army to name, so the caller keeps the selection as it was
			return {"ok": false, "reason": str(verdict.get("reason", "")), "army": into if done > 0 else -1}
		done += 1
	return {"ok": true, "reason": "", "army": into}


## Splits `army_id` in half (ArmyHalves.half_of): {ok, reason, army (the new army's id)}; a refusal changes nothing.
static func split_in_half(game: Game, tag: StringName, army_id: int, door: Callable = Callable()) -> Dictionary:
	var why := ArmyHalves.split_reason(game, army_id, tag)
	if why != "":
		return {"ok": false, "reason": why, "army": -1}
	var through: Callable = game.act if door.is_null() else door
	var verdict: Dictionary = through.call("split_army",
		{"army": army_id, "units": ArmyHalves.half_of(game, army_id), "tag": tag})
	if not bool(verdict.get("ok", false)):
		return {"ok": false, "reason": str(verdict.get("reason", "")), "army": -1}
	return {"ok": true, "reason": "", "army": int(verdict.get("army", -1))}


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "into": -1, "armies": PackedInt32Array(), "companies": 0, "left": 0, "text": ""}
