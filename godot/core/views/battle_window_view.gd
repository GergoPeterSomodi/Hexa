## What the battle window reads (docs/architecture/battle-board-build-plan.md 0, BB23): one kept battle, round by round,
## with both sides' header numbers, every company's tile (BattleTiles), the day's modifier signs (BattleSigns), who
## struck whom and the result card. The access, the names, the ground, the log and the result's sentence are
## BattleView.of's, so the fog is the same: a side and the viewer "" read all, a witness reads men and morale and the
## front lines but no company ids, ranks, stances or make-up of the reserve, any other viewer reads nothing.
## What a record's frames do not hold (the lanes, the routed and the morale at dawn, who hit whom and with what factors)
## comes from fighting it again from its input and luck state (Combat.replay_traced), and is used only when that gives the
## record's own frames; a record that no longer replays (the war's numbers changed since) says `replayed` false and has no
## signs, strikes or line-up. A witness reads only blows between the front lines.
## A side's `companies` and its families' `companies` are those still holding men, the garrison included. On the last
## round of a surrender the header (men, companies, families, losses) counts the captured as gone, as the card does:
## they are in `lost` and in `captured`, not in `killed`; the tiles show the round as it was fought.
## Pure core/views/ code: a function of the game and the viewer; no nodes, no engine calls; the game is not changed.
@warning_ignore_start("integer_division")
class_name BattleWindowView
extends RefCounted

const ROLES: Array[StringName] = [&"attacker", &"defender"]
## The card's line for a battle that ended because it had no round left: how many it ran, and who left.
## The rounds the battle window's log shows at once (the newest first).
const SHORT_LOG_ROUNDS := 5
const CAPPED_WORDS := "The battle ran %s; %s left the field"


## The window's model of a kept battle at a round: `day` 1 to the battle's rounds, 0 the line-up before round 1 (round 1
## when the record does not replay), -1 or a round it does not have the last one. {} when BattleView.of gives nothing; a
## battle no longer kept gives BattleView.of's own totals (`kept` false). Cached in the view cache.
## {kept, access, id, name, year, hex, place, ground, viewer_side, note, result, log,
##  day, days, line_up, has_line_up, replayed, detail, width, centre, flee_morale,
##  sides: {attacker: side, defender: side}, signs, strikes, dawn, card}
## `stance` and `stance_text` are empty for a witness, and for the viewer's enemy before the first round is fought.
## A side: {side, role, ref, name, tag, arms, role_text, is_viewer, general, stance, stance_text, pulled_out, left_at_cap, men, start,
##  companies, ran_count (the routed among them, the garrison not counted), families, front, front_before, round, total,
##  die, front_row, back_row, reserve, ran, gone}; `round` and `total` are {killed, wounded, captured, lost (all
## three)}.
static func of(game: Game, viewer: StringName, record_id: int, day: int = -1) -> Dictionary:
	if game == null or game.map == null or record_id < 0:
		return {}
	var key: Array = [&"battle_window", game.version, viewer, record_id, day]
	return game.view_cache.get_or_make(key, func() -> Dictionary: return _make(game, viewer, record_id, day)) as Dictionary


## The live battle in the same model, from the rounds fought so far (BB6; spec R28): `day` 0 the line-up, -1 the last
## round fought (the line-up before round 1). {} with no live battle, or for a viewer who is not one of its sides or "".
## `kept` true, id -1, `days` the rounds fought, no `card`; and two keys more: `days_max` (the most rounds the battle may
## last) and `prices` (the war's numbers of a withdrawal and a flight, spec R29). Reads only: the trace fights no round that
## has not been fought (Combat.trace_days). Cached in the view cache.
static func of_live(game: Game, viewer: StringName, day: int = -1) -> Dictionary:
	var battle := BattleLive.live(game) if game != null and game.map != null else null
	var r := BattleView.live_record(game, viewer, battle.hex) if battle != null else null
	if r == null:
		return {}
	var key: Array = [&"battle_window_live", game.version, r.frames.size(), viewer, day]
	return game.view_cache.get_or_make(key, func() -> Dictionary: return _make_live(game, viewer, r, day)) as Dictionary


static func _make_live(game: Game, viewer: StringName, r: BattleRecord, day: int) -> Dictionary:
	var war := game.defs.war
	var base := BattleView.of_live(game, viewer, r.hex, day if day > 0 else -1)
	var trace := _checked(r, Combat.trace_days(war, r, r.frames.size()))
	var out := _compose(game, viewer, base, r, trace, day)
	out["days_max"] = war.battle_days
	out["prices"] = {"withdraw_day": war.withdraw_day, "withdraw": war.withdraw_pursuit_permille,
		"withdraw_attacker": war.withdraw_pursuit_attacker_permille, "withdraw_morale": war.withdraw_morale,
		"flee_morale": war.flee_morale, "flee": war.flee_pursuit_permille, "flee_left": war.flee_morale_left}
	return out


## The traced replay of a record, {} when its input is no valid input or the fight no longer gives the record's frames.
static func trace_of(game: Game, r: BattleRecord) -> Dictionary:
	var key: Array = [&"battle_trace", game.version, r.id]
	return game.view_cache.get_or_make(key, func() -> Dictionary: return _make_trace(game.defs.war, r)) as Dictionary


static func _make_trace(war: WarDef, r: BattleRecord) -> Dictionary:
	if not CombatInput.validate(war, r.input).is_empty():
		return {}
	return _checked(r, Combat.replay_traced(war, r))


## `out` (a traced fight) when it gives the record's own frames, else {}.
static func _checked(r: BattleRecord, out: Dictionary) -> Dictionary:
	var frames: Array = out["frames"]
	if frames.size() != r.frames.size():
		return {}
	for i: int in frames.size():
		var again: Dictionary = frames[i]
		for field: String in BattleRecord.FRAME_KEYS:
			if r.frames[i][field] != again[field]:
				return {}
	return out


static func _make(game: Game, viewer: StringName, record_id: int, day: int) -> Dictionary:
	var base := BattleView.of(game, viewer, record_id, day if day > 0 else -1)
	if base.is_empty() or not bool(base["kept"]):
		return base
	var r := Battles.record(game, record_id)
	var trace := trace_of(game, r)
	if day == 0 and trace.is_empty():
		# No line-up to show: round 1, with the log up to it.
		base = BattleView.of(game, viewer, record_id, BattleView.int_of(r.frames[0]["day"]))
	return _compose(game, viewer, base, r, trace, day)


## The model of a record from BattleView's `base` and its checked trace ({} when it does not replay). A record with no
## frame (a live battle before round 1) shows its line-up.
static func _compose(game: Game, viewer: StringName, base: Dictionary, r: BattleRecord, trace: Dictionary,
		day: int) -> Dictionary:
	var war := game.defs.war
	var replayed := not trace.is_empty()
	var line_up := r.frames.is_empty() or (day == 0 and replayed)
	var idx := 0 if day == 0 or r.frames.is_empty() else BattleView.index_of_day(r, day)
	var seen: bool = base["access"] == &"seen"
	var width := BattleView.width_of(r)
	var known := BattleTiles.companies(game, r)
	var dawns: Array = trace.get("dawns", [])
	var start := _start_shot(known, dawns[0]["lanes"] if replayed else [PackedInt32Array(), PackedInt32Array()])
	var now: Dictionary = start if line_up else r.frames[idx]
	var before: Dictionary = start if idx == 0 else r.frames[idx - 1]
	var held: Array = []
	if not line_up:
		for j: int in idx:
			held.append(r.frames[j]["lanes"])
		held.append_array(_dawn_lanes(dawns, idx + 1))
	var ctx := {"game": game, "r": r, "base": base, "war": war, "known": known, "width": width, "seen": seen,
		"idx": idx, "line_up": line_up, "now": now, "before": before,
		"replayed": replayed}
	var dawn_shot: Dictionary = {}
	if replayed and not line_up:
		var woke: Dictionary = dawns[idx]
		dawn_shot = {"men": before["men"], "morale": woke["morale"], "lanes": woke["lanes"], "routed": woke["routed"],
			"shaken": now["shaken"]}
	var blows := _blows(ctx, trace, dawn_shot)
	var sides := {}
	var dawn := {}
	for side: int in 2:
		var view := _tile_view(ctx, side, held, blows)
		var entry := _side(ctx, side)
		entry.merge(BattleTiles.rows(view, side, now, now if line_up else before))
		mark_exposed(entry)
		sides[ROLES[side]] = entry
		if not dawn_shot.is_empty():
			var earlier: Array = []
			for j: int in idx:
				earlier.append(r.frames[j]["lanes"])
			earlier.append_array(_dawn_lanes(dawns, idx))
			view["held"] = earlier
			var rows := BattleTiles.rows(view, side, dawn_shot, dawn_shot)
			rows.erase("gone")
			mark_exposed(rows)
			dawn[ROLES[side]] = rows
	return {
		"kept": true, "access": base["access"], "id": base["id"], "name": base["name"], "year": base["year"],
		"hex": base["hex"], "place": base["place"], "ground": base["ground"], "viewer_side": base["viewer_side"],
		"note": base["note"], "result": base["result"], "log": [] if line_up else base["log"],
		"short_log": [] if line_up else _short_log(ctx, r, idx),
		"day": 0 if line_up else BattleView.int_of(now["day"]), "days": base["days"], "line_up": line_up,
		"has_line_up": replayed, "replayed": replayed, "detail": not seen, "width": width, "centre": width / 2,
		"flee_morale": war.flee_morale, "sides": sides, "signs": _signs(ctx, blows), "strikes": blows["strikes"],
		"dawn": dawn,
		"plans": {} if line_up else _reveal(ctx, r, now),
		"card": _card(ctx, viewer) if not line_up and idx == r.frames.size() - 1 and not r.end.is_empty() else {},
	}


## The last rounds fought up to round `idx`, the newest first, {day, lines: [{text, tone}]}: a line of the round's losses
## and at most two of what broke or withdrew (BattleLook.LOG_LINES a round). Names are the viewer's (`_name`), so the fog is
## the window's own.
static func _short_log(ctx: Dictionary, r: BattleRecord, idx: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var viewer: StringName = (ctx["base"] as Dictionary)["viewer_side"]
	for j: int in range(idx, maxi(idx - SHORT_LOG_ROUNDS, -1), -1):
		var frame: Dictionary = r.frames[j]
		var killed: PackedInt32Array = frame["killed"]
		var wounded: PackedInt32Array = frame["wounded"]
		var day := BattleView.int_of(frame["day"])
		var text := "Round %d: %s lost %s; %s lost %s." % [day, _name(ctx, 0),
			Words.men(killed[0] + wounded[0]), _name(ctx, 1), Words.men(killed[1] + wounded[1])]
		var lines: Array[Dictionary] = [{"text": text, "tone": BattleView.TONE_PLAIN}]
		var plan_words := _reveal(ctx, r, frame)
		if not plan_words.is_empty():
			lines.insert(0, {"text": str(plan_words["text"]), "tone": BattleView.TONE_PLAIN})
		var broke := BattleView.int_of(frame["broke"])
		if broke == 0 or broke == 1:
			var cause := str(frame["cause"])
			var said := "%s broke (%s)." % [BattleView.sentence(_name(ctx, broke)), cause] if cause != "" 				else "%s broke." % BattleView.sentence(_name(ctx, broke))
			lines.append({"text": said, "tone": _side_tone(viewer, broke)})
		var withdrew := BattleView.int_of(frame["withdrew"]) - 1
		if withdrew == 0 or withdrew == 1:
			lines.append({"text": "%s withdrew." % BattleView.sentence(_name(ctx, withdrew)),
				"tone": _side_tone(viewer, withdrew)})
		out.append({"day": day, "lines": lines})
	return out


## The plans of the round of `frame` (BattlePlans.reveal): {} for a witness (it reads no plans), for a round with none in the
## record (a record from before the plans), and before round 1. Names are the viewer's (`_name`).
static func _reveal(ctx: Dictionary, r: BattleRecord, frame: Dictionary) -> Dictionary:
	if bool(ctx["seen"]):
		return {}
	var names := PackedStringArray([_name(ctx, 0), _name(ctx, 1)])
	return BattlePlans.reveal(BattlePlans.plans_of_day(r, BattleView.int_of(frame["day"])), names)


## Bad for the viewer's side, good for its enemy, plain for a viewer who is no side.
static func _side_tone(viewer: StringName, side: int) -> StringName:
	if viewer == &"":
		return BattleView.TONE_PLAIN
	return BattleView.TONE_BAD if ROLES[side] == viewer else BattleView.TONE_GOOD


## The moment before round 1: every company as the battle began, in the lanes of the first dawn.
static func _start_shot(known: Dictionary, lanes: Array) -> Dictionary:
	var men := {}
	var morale := {}
	for key: int in known:
		men[key] = (known[key] as Dictionary)["men"]
		morale[key] = (known[key] as Dictionary)["morale"]
	return {"men": men, "morale": morale, "lanes": lanes, "routed": PackedInt32Array(), "shaken": PackedInt32Array()}


## The lanes pairs of the first `count` traced dawns.
static func _dawn_lanes(dawns: Array, count: int) -> Array:
	return dawns.slice(0, count).map(func(d: Dictionary) -> Array: return d["lanes"])


static func _name(ctx: Dictionary, side: int) -> String:
	return str(_base_side(ctx, side)["name"])


static func _base_side(ctx: Dictionary, side: int) -> Dictionary:
	var base: Dictionary = ctx["base"]
	var ref: String = (base["sides"] as Dictionary)[String(ROLES[side])][0]
	return (base["side"] as Dictionary)[ref]


static func _tile_view(ctx: Dictionary, side: int, held: Array, blows: Dictionary) -> Dictionary:
	var r: BattleRecord = ctx["r"]
	return {"war": ctx["war"], "known": ctx["known"], "width": ctx["width"], "seen": ctx["seen"],
		"narrow": BattleView.flag_of(BattleView.ground_of(r).get("narrow", false)), "name": _name(ctx, side), "held": held,
		"struck": blows["struck"]}


## The back companies are exposed (the window's red tag) while the side's centre lane in front is empty: the rule's back line
## (combat_hit.backline) hits the reserve of a side whose centre is empty. `rows` is a side's rows, edited in place.
static func mark_exposed(rows: Dictionary) -> void:
	var front: Array = rows.get("front_row", [])
	var back: Array = rows.get("back_row", [])
	if front.is_empty() or back.is_empty():
		return
	var centre := int(front.size() / 2.0)
	if (front[centre] as Dictionary).get("state") == BattleTiles.COMPANY:
		return
	for lane: int in back.size():
		var behind := back[lane] as Dictionary
		if behind.get("state") == BattleTiles.COMPANY:
			behind["exposed"] = true


# --- the day's hits --------------------------------------------------------------------------------------------------


## The day's blows from the traced hits, as the viewer may read them: {strikes: [{phase, from: place, to: place}],
## struck (a key set), signs (the hits in BattleSigns' form)}. A place is {side (role), row, lane (-1 in the reserve
## strip), kind, family, name, key (never for a witness)}, where the company stood at dawn. A witness reads only blows
## between two front lines.
static func _blows(ctx: Dictionary, trace: Dictionary, dawn_shot: Dictionary) -> Dictionary:
	var out := {"strikes": [], "struck": {}, "signs": []}
	if dawn_shot.is_empty():
		return out
	var known: Dictionary = ctx["known"]
	var seen: bool = ctx["seen"]
	var stood: Dictionary = {}
	for side: int in 2:
		var at := BattleTiles.places(known, dawn_shot, side, int(ctx["width"]))
		for row: StringName in [BattleTiles.FRONT, BattleTiles.BACK]:
			var line: PackedInt32Array = at[String(row)]
			for lane: int in line.size():
				if line[lane] != BattleView.EMPTY:
					stood[line[lane]] = [row, lane]
		for key: int in at["reserve"] as Array[int]:
			stood[key] = [BattleTiles.RESERVE, -1]
	var today := BattleView.int_of((ctx["now"] as Dictionary)["day"])
	for hit: Dictionary in trace["hits"]:
		if int(hit["day"]) != today:
			continue
		var striker := int(hit["striker"])
		var target := int(hit["target"])
		if not stood.has(striker) or not stood.has(target):
			continue
		var from := _place(ctx, striker, stood[striker] as Array)
		var to := _place(ctx, target, stood[target] as Array)
		var from_front: bool = from["row"] == BattleTiles.FRONT
		var to_front: bool = to["row"] == BattleTiles.FRONT
		(out["signs"] as Array).append({"factors": hit["factors"], "from_front": from_front, "to_front": to_front,
			"from_lane": from["lane"], "to_lane": to["lane"]})
		if seen and not (from_front and to_front):
			continue
		(out["strikes"] as Array).append({"phase": hit["phase"], "from": from, "to": to})
		(out["struck"] as Dictionary)[striker] = true
	return out


static func _place(ctx: Dictionary, key: int, at: Array) -> Dictionary:
	var info: Dictionary = (ctx["known"] as Dictionary)[key]
	var out := {"side": ROLES[int(info["side"])], "row": at[0], "lane": at[1], "kind": info["kind"],
		"family": info["family"], "name": info["name"]}
	if not bool(ctx["seen"]):
		out["key"] = key
	return out


## Whether the battle ended because the last round was fought (the cap or the timer), not because a side pulled out.
static func _ran_out_of_rounds(r: BattleRecord) -> bool:
	var cause := str(r.end.get("cause", ""))
	return cause == "cap" or cause == "timer"


static func _signs(ctx: Dictionary, blows: Dictionary) -> Array[Dictionary]:
	var empty: Array[Dictionary] = []
	# Without a replay even the pulling out is left out: its price would be today's war numbers.
	if bool(ctx["line_up"]) or not bool(ctx["replayed"]):
		return empty
	var r: BattleRecord = ctx["r"]
	var withdrew := BattleView.int_of((ctx["now"] as Dictionary)["withdrew"]) - 1
	return BattleSigns.of_day(ctx["war"] as WarDef, {
		"names": [_name(ctx, 0), _name(ctx, 1)], "width": ctx["width"], "seen": ctx["seen"], "withdrew": withdrew,
		"capped": _ran_out_of_rounds(r), "hits": blows["signs"],
	})


# --- the sides -------------------------------------------------------------------------------------------------------


static func _side(ctx: Dictionary, side: int) -> Dictionary:
	var r: BattleRecord = ctx["r"]
	var base: Dictionary = ctx["base"]
	var shown := _base_side(ctx, side)
	var now: Dictionary = ctx["now"]
	var seen: bool = ctx["seen"]
	var line_up: bool = ctx["line_up"]
	var idx: int = ctx["idx"]
	var known: Dictionary = ctx["known"]
	var keys := BattleTiles.side_keys(known, side)
	var last := not line_up and idx == r.frames.size() - 1
	# The round shown: 0 at the line-up, before any order.
	var day := 0 if line_up else BattleView.int_of(now["day"])
	# The moment the header counts: after the last round, without those who surrendered.
	var held := _without_taken(r, now) if last else now
	var routed: PackedInt32Array = held["routed"]
	var men := 0
	var standing := 0
	var ran := 0
	for key: int in keys:
		var n := BattleTiles.value_of(held, "men", key)
		men += n
		if n > 0:
			standing += 1
			if key != BattleView.GARRISON and routed.has(key):
				ran += 1
	var front := _front(ctx, side, now, line_up)
	var front_before := front
	if not line_up:
		if idx > 0:
			front_before = _front(ctx, side, ctx["before"] as Dictionary, false)
		elif bool(ctx["replayed"]):
			front_before = _front(ctx, side, ctx["before"] as Dictionary, true)
	var round_lost := {"killed": 0, "wounded": 0, "captured": 0, "lost": 0}
	var total_lost := round_lost.duplicate()
	if not line_up:
		round_lost = _losses(r, side, idx, idx)
		total_lost = _losses(r, side, 0, idx)
	if last:
		# The surrender takes its men after the last frame (the record books them as killed; here they are captured).
		var captured := _captured(ctx)[side]
		for losses: Dictionary in [round_lost, total_lost]:
			losses["captured"] = captured
			losses["lost"] = int(losses["lost"]) + captured
	# The enemy's standing order is not told before the first round is fought.
	var untold: bool = seen or (r.frames.is_empty() and base["viewer_side"] != &"" and base["viewer_side"] != ROLES[side])
	return {
		"side": side, "role": ROLES[side], "ref": (base["sides"] as Dictionary)[String(ROLES[side])][0],
		"name": shown["name"], "tag": shown["tag"], "arms": shown["arms"], "role_text": shown["role_text"],
		"is_viewer": base["viewer_side"] == ROLES[side],
		# The place for the side's general: none exists yet.
		"general": {},
		"stance": &"" if untold else _stance(r, side, day),
		"stance_text": "" if untold else BattleView.stance_text(r, side, day),
		"pulled_out": not line_up and BattleView.int_of(now["withdrew"]) == side + 1,
		# The side that left only because the last round was fought: its words differ from a pull-out by order.
		"left_at_cap": not line_up and BattleView.int_of(now["withdrew"]) == side + 1 and _ran_out_of_rounds(r),
		"men": men, "start": shown["start"], "companies": -1 if seen else standing, "ran_count": -1 if seen else ran,
		"families": [] if seen else _families(known, keys, held),
		"front": front, "front_before": front_before, "round": round_lost, "total": total_lost,
		"die": _die(ctx, side),
	}


## The front morale of a moment: a frame's own, or for the line-up (no frame) the men-weighted morale of the lanes.
static func _front(ctx: Dictionary, side: int, shot: Dictionary, from_lanes: bool) -> int:
	if not from_lanes:
		return maxi((shot["front"] as PackedInt32Array)[side], 0)
	var men := 0
	var weighted := 0
	for key: int in (shot["lanes"] as Array)[side] as PackedInt32Array:
		if (ctx["known"] as Dictionary).has(key):
			var n := BattleTiles.value_of(shot, "men", key)
			men += n
			weighted += n * BattleTiles.value_of(shot, "morale", key)
	return weighted / men if men > 0 else 0


## The men a side lost in the frames from `first` to `last`: {killed, wounded, captured (none: a frame takes no one),
## lost (all of them)}.
static func _losses(r: BattleRecord, side: int, first: int, last: int) -> Dictionary:
	var killed := 0
	var wounded := 0
	for j: int in range(first, last + 1):
		killed += (r.frames[j]["killed"] as PackedInt32Array)[side]
		wounded += (r.frames[j]["wounded"] as PackedInt32Array)[side]
	return {"killed": killed, "wounded": wounded, "captured": 0, "lost": killed + wounded}


## The stance a side's hits of a round were fought with: its latest order up to the round, else the input's, a withdraw
## with no hex to fall back to being a hold.
static func _stance(r: BattleRecord, side: int, day: int) -> StringName:
	var ordered := BattleView.ordered_stance(r, side, day)
	if not ordered.is_empty():
		return StringName(ordered)
	var key := "att" if side == BattleView.SIDE_ATTACKER else "def"
	var stances: Variant = r.input.get("stance", {})
	var retreats: Variant = r.input.get("can_retreat", {})
	var word := str((stances as Dictionary).get(key, "hold")) if stances is Dictionary else "hold"
	var can := retreats is Dictionary and BattleView.flag_of((retreats as Dictionary).get(key, false))
	return &"hold" if word == "withdraw" and not can else StringName(word)


## A side's men by arm, every family in BattleTiles.FAMILIES order: {family, name, men, companies (with men left), kinds:
## [{kind, name, men, companies}], strong, strong_words, weak, weak_words}.
static func _families(known: Dictionary, keys: Array[int], shot: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for family: Dictionary in BattleTiles.FAMILIES:
		var men := 0
		var count := 0
		var kinds: Array[Dictionary] = []
		for key: int in keys:
			var info: Dictionary = known[key]
			if info["family"] != family["family"]:
				continue
			var n := BattleTiles.value_of(shot, "men", key)
			var at := -1
			for i: int in kinds.size():
				if kinds[i]["kind"] == info["kind"]:
					at = i
			if at < 0:
				at = kinds.size()
				kinds.append({"kind": info["kind"], "name": info["name"], "men": 0, "companies": 0})
			kinds[at]["men"] = int(kinds[at]["men"]) + n
			men += n
			if n > 0:
				kinds[at]["companies"] = int(kinds[at]["companies"]) + 1
				count += 1
		var entry := family.duplicate(true)
		entry.erase("branch")
		entry.merge({"men": men, "companies": count, "kinds": kinds})
		out.append(entry)
	return out


## The side's die of the round: {roll (0 at the line-up), permille, text ("×1.1"), tone}.
static func _die(ctx: Dictionary, side: int) -> Dictionary:
	if bool(ctx["line_up"]):
		return {"roll": 0, "permille": 1000, "text": "", "tone": BattleView.TONE_PLAIN}
	var roll := ((ctx["now"] as Dictionary)["rolls"] as PackedInt32Array)[side]
	var mult := BattleView.mult_of(ctx["game"] as Game, roll)
	return {"roll": roll, "permille": mult, "text": "×%.1f" % (mult / 1000.0), "tone": BattleView.mult_tone(mult)}


# --- the result card -------------------------------------------------------------------------------------------------


## The card of the last round: {title, outcome (&"victory", &"defeat", &"draw" or &"watched"), tone, winner (a role, &"" for
## none), round, how, lost: [attacker, defender] (killed, wounded and captured), left (men on the field at the end), returned
## (wounded back with their companies; [-1, -1] for a witness, who does not read them), captured, retreat_hex (Army.NO_HEX
## for none), where}.
static func _card(ctx: Dictionary, viewer: StringName) -> Dictionary:
	var game: Game = ctx["game"]
	var r: BattleRecord = ctx["r"]
	var base: Dictionary = ctx["base"]
	var winner := BattleView.int_of(r.end.get("winner", -1))
	if winner != 0 and winner != 1:
		winner = -1
	var viewer_side: StringName = base["viewer_side"]
	var at := _card_place(game, r, viewer)
	var outcome := &"draw"
	var title := "Draw %s" % at
	if winner >= 0 and viewer_side == &"":
		outcome = &"watched"
		title = "%s wins %s" % [BattleView.sentence(_name(ctx, winner)), at]
	elif winner >= 0:
		outcome = &"victory" if viewer_side == ROLES[winner] else &"defeat"
		title = "%s %s" % [String(outcome).capitalize(), at]
	var rounds := BattleView.int_of(r.end.get("days", 0))
	var how := "Neither army holds the field"
	var loser := ""
	var ran_out := false
	if winner >= 0:
		loser = BattleView.sentence(_name(ctx, 1 - winner))
		var cause := str(r.end.get("cause", ""))
		match str(r.end.get("how", "")):
			"withdrew", "withdraw":
				# At the last round the weaker front leaves by the rules, not by anyone's order.
				ran_out = cause == "cap" or cause == "timer"
				how = "%s pulled out" % loser
			"broke":
				how = "%s fled" % loser if cause == "morale" else "%s's line broke" % loser
			"surrendered":
				how = "%s surrendered" % loser
			"destroyed", "wiped":
				how = "%s was destroyed" % loser
			_:
				how = "%s left the field" % loser
	var men := _per_side(ctx, r.frames[r.frames.size() - 1]["men"] as Dictionary, PackedInt32Array())
	var captured := _captured(ctx)
	var spots: Dictionary = r.end["retreat"]
	var armies_gone: Array = spots.keys()
	armies_gone.sort()
	var retreat := Army.NO_HEX
	if not armies_gone.is_empty() and typeof(spots[armies_gone[0]]) == TYPE_VECTOR2I:
		retreat = spots[armies_gone[0]]
	var where := ""
	if loser != "" and not _taken_keys(r).is_empty():
		where = "%s had no hex to fall back to." % loser
	elif loser != "" and retreat != Army.NO_HEX:
		where = "%s falls back to %s." % [loser, Words.place_known(game, viewer, retreat)]
	var killed: PackedInt32Array = r.end["killed"]
	var wounded: PackedInt32Array = r.end["wounded_total"]
	return {
		"title": title, "outcome": outcome, "tone": BattleView.tone_for(viewer_side, winner),
		"winner": ROLES[winner] if winner >= 0 else &"", "round": rounds,
		"how": CAPPED_WORDS % [Words.plural(rounds, "round", "rounds"), _name(ctx, 1 - winner)] if ran_out \
			else "%s · round %d" % [how, rounds],
		"lost": PackedInt32Array([killed[0] + wounded[0], killed[1] + wounded[1]]),
		"left": PackedInt32Array([men[0] - captured[0], men[1] - captured[1]]),
		"returned": PackedInt32Array([-1, -1]) if bool(ctx["seen"]) else r.returned_by_side(),
		"captured": captured, "retreat_hex": retreat, "where": where,
	}


## A battle's name without its year ("Battle of Cerano, 1480" reads "Battle of Cerano"): the window's title.
static func short_name(full: String) -> String:
	var cut := full.rfind(", ")
	return full.substr(0, cut) if cut > 0 and full.substr(cut + 2).is_valid_int() else full


## "at Cerano", "at (3, 8)": the place the record's name gives (Battles.name_for), so the card names what the window's
## title names; the hex's place for a name of another shape.
static func _card_place(game: Game, r: BattleRecord, viewer: StringName) -> String:
	var short := short_name(r.name)
	for head: String in ["Battle of ", "Battle at "]:
		var at := short.find(head)
		if at >= 0 and short.length() > at + head.length():
			return "at %s" % short.substr(at + head.length())
	return Words.heading_place(game, r.hex, viewer)


## The companies that gave up after the last round's blows (end.surrendered).
static func _taken_keys(r: BattleRecord) -> PackedInt32Array:
	var taken: Variant = r.end.get("surrendered", PackedInt32Array())
	return taken if taken is PackedInt32Array else PackedInt32Array()


## The men of each side taken at a surrender, as the last frame left them.
static func _captured(ctx: Dictionary) -> PackedInt32Array:
	var r: BattleRecord = ctx["r"]
	var taken := _taken_keys(r)
	if taken.is_empty():
		return PackedInt32Array([0, 0])
	return _per_side(ctx, r.frames[r.frames.size() - 1]["men"] as Dictionary, taken)


## A copy of a moment in which the companies taken at a surrender hold no men.
static func _without_taken(r: BattleRecord, shot: Dictionary) -> Dictionary:
	var men: Dictionary = (shot["men"] as Dictionary).duplicate()
	for key: int in _taken_keys(r):
		men[key] = 0
	var out := shot.duplicate()
	out["men"] = men
	return out


## The men of each side in a map of men by key, of the keys in `only` (all of them when it is empty).
static func _per_side(ctx: Dictionary, men: Dictionary, only: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0])
	var known: Dictionary = ctx["known"]
	for key: int in known:
		if only.is_empty() or only.has(key):
			out[int((known[key] as Dictionary)["side"])] += BattleView.int_of(men.get(key, 0))
	return out
