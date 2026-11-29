## What the tile window and the Raise companies window show of a settlement's recruitment queue
## (docs/design/recruitment-queue.md section 8, task RQ11): the words a kind's stepper takes (plus and minus), the shared
## refusal said once under the head, the queue's rows in training order, the footer's row for the company in training and the
## toasts of queuing and withdrawing. A queue is its owner's information (section 6): everything here reads the viewer's own
## entries on the viewer's own settlement only, so a foreign or fogged hex gives [] or {}. The rules decide (Recruiting's
## checks); nothing here writes. Pure core/views/ code: no nodes, no engine calls.
class_name QueueView
extends RefCounted

const FULL_WORDS := "Queue full: %d of %d. Withdraw one to change it."
const SIEGE_WORDS := "Under siege: nothing can be queued"
const ENEMY_WORDS := "An enemy army is here: nothing can be queued"
const NONE_QUEUED := "None queued"
const TURN_WORDS := "waiting its turn"


## Whether `viewer` may be shown a queue on `hex` at all: its own settlement (Military.raise_offered).
static func shown(game: Game, viewer: StringName, hex: Vector2i) -> bool:
	return game != null and Military.raise_offered(game, viewer, hex)


## The companies of `kind` that `tag` has queued at `hex`.
static func queued_of(game: Game, tag: StringName, hex: Vector2i, kind: int) -> int:
	if not shown(game, tag, hex):
		return 0
	var n := 0
	for m: Muster in Recruiting.queue_at(game, tag, hex):
		if m.kind == kind:
			n += 1
	return n


## The newest queued company of `kind` (the one the stepper's minus withdraws), or null.
static func newest(game: Game, tag: StringName, hex: Vector2i, kind: int) -> Muster:
	if not shown(game, tag, hex):
		return null
	var out: Muster = null
	for m: Muster in Recruiting.queue_at(game, tag, hex):
		if m.kind == kind:
			out = m
	return out


## The plus of a kind's stepper: {enabled, tooltip}. Ready: "Queue 1 company of pikemen: 25 ducats, 1 iron, 500 men.
## Ready Summer 1481." (the season of its turn in the queue). Refused: `shared` (the words said under the head) when the row
## shares them, else the rule's reason.
static func plus(game: Game, tag: StringName, hex: Vector2i, ud: UnitDef, shared: String = "") -> Dictionary:
	var verdict := Recruiting.raise_check(game, {"hex": hex, "kind": ud.id, "count": 1, "tag": tag})
	if not bool(verdict.get("ok", false)):
		return {"enabled": false, "tooltip": shared if shared != "" else str(verdict.get("reason", ""))}
	var cost := Military.cost_of(game, ud.id, 1)
	var parts := PackedStringArray([Words.ducats(int(cost["ducats"]))])
	var goods: Dictionary = cost["goods"]
	for gid: int in game.defs.goods.size():
		var def := game.defs.good(gid)
		if goods.has(String(def.key)):
			parts.append(Words.loads(int(goods[String(def.key)]), def.name))
	parts.append(Words.men(ud.men))
	return {"enabled": true, "tooltip": "Queue %s: %s. Ready %s." % [Words.units(1, ud), ", ".join(parts),
		_date(game, Recruiting.next_ready_turn(game, tag, hex, ud.id))]}


## The minus of a kind's stepper: {enabled, tooltip, muster}. `muster` is the newest queued company of the kind (-1: none).
## Ready: "Withdraw 1 company of pikemen: +25 ducats, +1 iron, 500 men go home."; none queued: "None queued"; a refund the
## treasury or the stores cannot take: the rule's reason.
static func minus(game: Game, tag: StringName, hex: Vector2i, ud: UnitDef) -> Dictionary:
	var m := newest(game, tag, hex, ud.id)
	if m == null:
		return {"enabled": false, "tooltip": NONE_QUEUED, "muster": -1}
	var verdict := Recruiting.withdraw_check(game, {"muster": m.id, "tag": tag})
	var ok := bool(verdict.get("ok", false))
	return {"enabled": ok, "tooltip": withdraw_words(game, m) if ok else str(verdict.get("reason", "")), "muster": m.id}


## "Withdraw 1 company of pikemen: +25 ducats, +1 iron, 500 men go home." (what the company holds is what comes back).
static func withdraw_words(game: Game, m: Muster) -> String:
	return "Withdraw %s: %s." % [Words.units(1, game.defs.unit_def(m.kind)), _back(game, m)]


## The toast of one company queued: "Queued 1 company of pikemen at Turin (5, 9): −25 ducats, −1 iron. Ready Summer 1481."
static func queued_toast(game: Game, kind: int, hex: Vector2i, ready_turn: int) -> String:
	var cost := Military.cost_of(game, kind, 1)
	var paid := LogLinesQueue.signed_cost(game, {"ducats": int(cost["ducats"]), "goods": cost["goods"]}, -1)
	return "Queued %s at %s: %s. Ready %s." % [Words.units(1, game.defs.unit_def(kind)), Military.hex_text(game, hex),
		paid, _date(game, ready_turn)]


## The toast of one company withdrawn, to be read before the entry is gone: "Withdrawn: 1 company of pikemen at Turin
## (5, 9): +25 ducats, +1 iron, 500 men go home."
static func withdrawn_toast(game: Game, m: Muster) -> String:
	return "Withdrawn: %s at %s: %s." % [Words.units(1, game.defs.unit_def(m.kind)), Military.hex_text(game, m.hex),
		_back(game, m)]


## The refusal every row of the head shares, "" when there is none (section 8: said once under the head): on a settlement
## nobody occupies, no raising place (BarracksView.no_barracks_words), a full queue, a siege, an enemy army; else a refusal
## that every row (two or more, none ready) gives word for word. {words, no_barracks, state}: `state` is true for the first
## kind, where every row that is not locked shares the words.
static func shared_refusal(game: Game, tag: StringName, hex: Vector2i, rows: Array) -> Dictionary:
	if shown(game, tag, hex) and not Occupation.is_occupied(game, hex):
		if not Recruiting.raises_here(game, hex):
			return {"words": BarracksView.no_barracks_words(game, hex), "no_barracks": true, "state": true}
		var size := Recruiting.queue_size(game, tag, hex)
		var queued := Recruiting.queue_at(game, tag, hex).size()
		if queued >= size:
			return {"words": FULL_WORDS % [queued, size], "no_barracks": false, "state": true}
		match Recruiting.halt_of(game, tag, hex):
			Recruiting.WAIT_SIEGE:
				return {"words": SIEGE_WORDS, "no_barracks": false, "state": true}
			Recruiting.WAIT_ENEMY:
				return {"words": ENEMY_WORDS, "no_barracks": false, "state": true}
	return {"words": same_reason(rows), "no_barracks": false, "state": false}


## The refusal that every raise row shares word for word, when there are two rows or more and none is ready; "" when the
## rows differ or one may be queued.
static func same_reason(rows: Array) -> String:
	if rows.size() < 2:
		return ""
	var first := ""
	for raw: Variant in rows:
		var row := raw as Dictionary
		var reason := str(row.get("reason", ""))
		if StringName(str(row.get("state", ""))) == TileArmy.STATE_READY or reason == "":
			return ""
		if first == "":
			first = reason
		elif reason != first:
			return ""
	return first


## The queue's rows in training order (at most the queue's size): {id, no, kind, name, figure, state, bad, enabled, tooltip}.
## `state` is "in training: ready Summer 1481", "queued: ready Autumn 1481", "waiting: under siege", "waiting: an enemy army
## is here", "waiting: no room (8 of 8)" or, behind a company that waits for room, "waiting its turn"; a waiting one is
## `bad`. `enabled` is the withdraw check; `tooltip` says what withdrawing returns, or why it is refused.
static func rows(game: Game, tag: StringName, hex: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not shown(game, tag, hex):
		return out
	var queue := Recruiting.queue_at(game, tag, hex)
	var room_wait := not queue.is_empty() and Recruiting.wait_of(game, queue[0]) == Recruiting.WAIT_ROOM
	for i: int in queue.size():
		var m := queue[i]
		var ud := game.defs.unit_def(m.kind)
		var wait := Recruiting.wait_of(game, m)
		var waits := LogLinesQueue.waiting_words(game, tag, hex, wait)
		var state := ""
		var bad := true
		if waits != "":
			state = "waiting: %s" % waits
		elif i > 0 and room_wait:
			state = TURN_WORDS
		else:
			bad = false
			state = "%s: ready %s" % ["in training" if i == 0 else "queued", _date(game, Recruiting.ready_turn(game, m))]
		var verdict := Recruiting.withdraw_check(game, {"muster": m.id, "tag": tag})
		var ok := bool(verdict.get("ok", false))
		out.append({
			"id": m.id, "no": i + 1, "kind": m.kind, "name": ud.name, "figure": ud.figure, "state": state, "bad": bad,
			"enabled": ok, "tooltip": withdraw_words(game, m) if ok else str(verdict.get("reason", "")),
		})
	return out


## The footer's row, for the company in training only (decision 8): {kind, name, figure, text, bad, tooltip}, `text` being
## "ready Summer 1481" or "waiting: ..."; {} with nothing queued and wherever the viewer is shown no queue.
static func training(game: Game, viewer: StringName, hex: Vector2i) -> Dictionary:
	var queue := rows(game, viewer, hex)
	if queue.is_empty():
		return {}
	var first: Dictionary = queue[0]
	var text := str(first["state"]).trim_prefix("in training: ")
	return {
		"kind": first["kind"], "name": first["name"], "figure": first["figure"], "text": text, "bad": first["bad"],
		"tooltip": "The company in training here: %s, %s.\nClick to open the Army tab." % [
			str(first["name"]).to_lower(), text],
	}


## "+25 ducats, +1 iron, 500 men go home" of a queued company.
static func _back(game: Game, m: Muster) -> String:
	return "%s, %s go home" % [LogLinesQueue.signed_cost(game, {"ducats": m.paid, "goods": m.paid_goods}, 1),
		Words.men(Recruiting.men_of(m))]


static func _date(game: Game, turn: int) -> String:
	return Calendar.date_text(turn, game.start_year)
