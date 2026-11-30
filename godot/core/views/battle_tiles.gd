## The company tiles of the battle window (battle board build plan 0, BB23): where each company of a side stands at one moment
## of a kept battle (front lane, back row, reserve, ran, gone), its numbers and its hover lines, for a front of any width.
## The back row is a display, not a rule (build spec 1.5, W6): the first `width` companies of the reserve, guns and shot
## first, placed from the centre out. A side or the viewer "" reads every company. A witness reads the front lines (no ids,
## no rank, no attack or defence) and the rest of a side as one tile for the reserve and one for those who ran.
## A moment ("shot") is {men: {key: n}, morale: {key: n}, lanes: [attacker's, defender's], routed, shaken}; a key is a unit
## id, or BattleView.GARRISON. Pure core/views/ code: no nodes, no engine calls, no luck.
@warning_ignore_start("integer_division")
class_name BattleTiles
extends RefCounted

const COMPANY := &"company"
const EMPTY_LANE := &"empty"
const BROKEN_LANE := &"broken"
const CLOSED_LANE := &"closed"
const FRONT := &"front"
const BACK := &"back"
const RESERVE := &"reserve"
const RAN := &"ran"
const GONE := &"gone"
## The arm families, in the order the header shows them: a unit kind belongs to a family by its branch, so a new kind needs
## no entry here. `strong` and `weak` are the families it does well and badly against, with the words for both.
const FAMILIES: Array[Dictionary] = [
	{"family": &"foot", "branch": "infantry", "name": "Foot", "strong": [&"horse"], "strong_words": "horse",
		"weak": [&"shot", &"guns"], "weak_words": "shot and guns from the back"},
	{"family": &"shot", "branch": "missile", "name": "Shot", "strong": [&"foot"], "strong_words": "pikemen",
		"weak": [&"horse"], "weak_words": "horse"},
	{"family": &"horse", "branch": "cavalry", "name": "Horse", "strong": [&"shot", &"guns"],
		"strong_words": "shot and guns", "weak": [&"foot"], "weak_words": "pikemen"},
	{"family": &"guns", "branch": "artillery", "name": "Guns", "strong": [&"foot"], "strong_words": "pikemen",
		"weak": [&"horse"], "weak_words": "horse"},
]
## The families that stand first in the back row, in this order; every other comes after them.
const BACK_FIRST: Array[StringName] = [&"guns", &"shot"]
const GARRISON_NAME := "The garrison"


## The entry of FAMILIES for a branch (foot for a branch no family names).
static func family_of(branch: String) -> Dictionary:
	for f: Dictionary in FAMILIES:
		if str(f["branch"]) == branch:
			return f
	return FAMILIES[0]


## What the record knows of every company, by key: {key, side, kind (UnitDef id, -1 for the garrison), name, family, figure,
## full, men, morale (both as the battle began), attack, defence, rank, hungry}.
static func companies(game: Game, r: BattleRecord) -> Dictionary:
	var out: Dictionary = {}
	for f: Dictionary in BattleView.fighters_of(r):
		var key := BattleView.int_of(f.get("key", -9))
		var side := BattleView.int_of(f.get("side", -1))
		if key < 0 or (side != 0 and side != 1):
			continue
		var def := BattleView.unit_of(game, r, key)
		var branch := String(def.branch) if def != null else str(f.get("branch", ""))
		out[key] = _info(key, side, def, branch, f)
	var g := BattleView.garrison_input(r)
	if not g.is_empty():
		var war := game.defs.war
		var level := BattleView.int_of(g.get("level", 0))
		var info := _info(BattleView.GARRISON, BattleView.SIDE_DEFENDER, null, "infantry", g)
		info["name"] = GARRISON_NAME
		info["attack"] = war.garrison_attack
		info["defence"] = war.garrison_defence + war.garrison_defence_per_level * level
		info["morale"] = BattleView.int_of(g.get("morale", 1000))
		out[BattleView.GARRISON] = info
	return out


static func _info(key: int, side: int, def: UnitDef, branch: String, f: Dictionary) -> Dictionary:
	var family := family_of(branch)
	return {
		"key": key, "side": side, "kind": def.id if def != null else -1,
		"name": def.name if def != null else str(family["name"]), "family": family["family"],
		"figure": def.figure if def != null else &"", "full": BattleView.int_of(f.get("full", 0)),
		"men": BattleView.int_of(f.get("men", 0)), "morale": BattleView.int_of(f.get("morale", 0)),
		"attack": BattleView.int_of(f.get("attack", 0)), "defence": BattleView.int_of(f.get("defence", 0)),
		"rank": clampi(BattleView.int_of(f.get("rank", 0)), 0, WarDef.RANK_COUNT - 1),
		"hungry": BattleView.flag_of(f.get("hungry", false)),
	}


## The keys of one side, lowest first (the garrison, -1, before the units).
static func side_keys(known: Dictionary, side: int) -> Array[int]:
	var out: Array[int] = []
	for key: int in known:
		if int((known[key] as Dictionary)["side"]) == side:
			out.append(key)
	out.sort()
	return out


## A company's men or morale at a moment.
static func value_of(shot: Dictionary, field: String, key: int) -> int:
	return BattleView.int_of((shot[field] as Dictionary).get(key, 0))


## The order the lanes fill in from the centre out: the centre, then left and right of it, nearer first.
static func centre_out(width: int) -> PackedInt32Array:
	var centre := width / 2
	var out := PackedInt32Array([centre])
	for step: int in range(1, centre + 1):
		out.append(centre - step)
		out.append(centre + step)
	return out


## Where a side's companies stand at a moment: {front: a key or BattleView.EMPTY a lane, back: the same, reserve: keys,
## ran: keys (the routed, and a garrison that no longer holds)}. A company with no man left stands nowhere.
static func places(known: Dictionary, shot: Dictionary, side: int, width: int) -> Dictionary:
	var lines: Array = shot["lanes"]
	var line: PackedInt32Array = lines[side]
	var front := PackedInt32Array()
	var back := PackedInt32Array()
	for lane: int in width:
		var key := line[lane] if lane < line.size() else BattleView.EMPTY
		var mine := known.has(key) and int((known[key] as Dictionary)["side"]) == side
		front.append(key if mine else BattleView.EMPTY)
		back.append(BattleView.EMPTY)
	var routed: PackedInt32Array = shot["routed"]
	var waiting: Array[int] = []
	var ran: Array[int] = []
	for key: int in side_keys(known, side):
		if front.has(key) or value_of(shot, "men", key) <= 0:
			continue
		if key == BattleView.GARRISON or routed.has(key):
			ran.append(key)
		else:
			waiting.append(key)
	waiting.sort_custom(func(a: int, b: int) -> bool:
		var ra := _back_rank(known[a] as Dictionary)
		var rb := _back_rank(known[b] as Dictionary)
		return ra < rb or (ra == rb and a < b))
	var order := centre_out(width)
	var reserve: Array[int] = []
	for i: int in waiting.size():
		if i < width:
			back[order[i]] = waiting[i]
		else:
			reserve.append(waiting[i])
	return {"front": front, "back": back, "reserve": reserve, "ran": ran}


static func _back_rank(info: Dictionary) -> int:
	var at := BACK_FIRST.find(info["family"])
	return at if at >= 0 else BACK_FIRST.size()


## The tiles of one side at a moment: {front_row (one a lane), back_row (one a lane; none for a witness), reserve, ran,
## gone (those who lost their last man since `before`; none for a witness)}.
## `view` is {war, known, width, narrow, seen, name (the side's country), held (earlier lanes pairs, for broken lanes),
## struck and fired (key sets of today)}. `before` is the moment the losses are counted from (the same shot for none).
static func rows(view: Dictionary, side: int, shot: Dictionary, before: Dictionary) -> Dictionary:
	var known: Dictionary = view["known"]
	var width := int(view["width"])
	var seen := bool(view["seen"])
	var at := places(known, shot, side, width)
	var front: PackedInt32Array = at["front"]
	var back: PackedInt32Array = at["back"]
	var strip: Array[int] = at["reserve"]
	var ran: Array[int] = at["ran"]
	var waiting := not strip.is_empty() or back.count(BattleView.EMPTY) < back.size()
	var out := {"front_row": [], "back_row": [], "reserve": [], "ran": [], "gone": []}
	for lane: int in width:
		if front[lane] != BattleView.EMPTY:
			(out["front_row"] as Array).append(_tile(view, front[lane], FRONT, lane, shot, before))
		else:
			(out["front_row"] as Array).append(_slot(view, side, lane, _lane_state(view, side, lane, waiting)))
	if seen:
		var hidden: Array[int] = []
		for lane: int in centre_out(width):
			if back[lane] != BattleView.EMPTY:
				hidden.append(back[lane])
		hidden.append_array(strip)
		if not hidden.is_empty():
			(out["reserve"] as Array).append(_group(view, hidden, RESERVE, shot, before))
		if not ran.is_empty():
			(out["ran"] as Array).append(_group(view, ran, RAN, shot, before))
		return out
	for lane: int in width:
		if back[lane] != BattleView.EMPTY:
			(out["back_row"] as Array).append(_tile(view, back[lane], BACK, lane, shot, before))
		else:
			(out["back_row"] as Array).append(_slot(view, side, lane, EMPTY_LANE, BACK))
	for key: int in strip:
		(out["reserve"] as Array).append(_tile(view, key, RESERVE, -1, shot, before))
	for key: int in ran:
		(out["ran"] as Array).append(_tile(view, key, RAN, -1, shot, before))
	for key: int in side_keys(known, side):
		if value_of(shot, "men", key) <= 0 and value_of(before, "men", key) > 0:
			(out["gone"] as Array).append(_tile(view, key, GONE, -1, shot, before))
	return out


## An empty front lane: closed on narrow ground (the third lane), broken when a company has stood in it and no one is left
## to fill it, else empty.
static func _lane_state(view: Dictionary, side: int, lane: int, waiting: bool) -> StringName:
	if bool(view["narrow"]) and lane == BattleView.NARROW_CLOSED_LANE:
		return CLOSED_LANE
	if waiting:
		return EMPTY_LANE
	for lines: Array in view["held"]:
		var line: PackedInt32Array = lines[side]
		if lane < line.size() and line[lane] != BattleView.EMPTY:
			return BROKEN_LANE
	return EMPTY_LANE


## A tile with no company: {state, row, lane, hover}.
static func _slot(view: Dictionary, side: int, lane: int, state: StringName, row: StringName = FRONT) -> Dictionary:
	var title := "Empty lane"
	var why := "Filled at the start of the next round while someone waits in reserve."
	if row == BACK:
		title = "No company here"
		why = "Nothing waits behind this lane."
	elif state == BROKEN_LANE:
		title = "Broken lane"
		why = "No one is left to fill it."
	elif state == CLOSED_LANE:
		title = "Closed lane"
		why = "The ground is too narrow for a company here."
	elif not _any_held(view, side, lane):
		why = "No company has stood here."
	var where := "%s, lane %d of %d." % [str(view["name"]), lane + 1, int(view["width"])]
	return {"state": state, "row": row, "lane": lane,
		"hover": [_words(title, &"title"), _words(where, &"muted"), _words(why, &"plain")]}


static func _any_held(view: Dictionary, side: int, lane: int) -> bool:
	for lines: Array in view["held"]:
		var line: PackedInt32Array = lines[side]
		if lane < line.size() and line[lane] != BattleView.EMPTY:
			return true
	return false


## One company's tile.
static func _tile(view: Dictionary, key: int, row: StringName, lane: int, shot: Dictionary,
		before: Dictionary) -> Dictionary:
	var info: Dictionary = (view["known"] as Dictionary)[key]
	var men := value_of(shot, "men", key)
	var morale := value_of(shot, "morale", key)
	var morale_before := value_of(before, "morale", key)
	var routed_now := (shot["routed"] as PackedInt32Array).has(key) and not (before["routed"] as PackedInt32Array).has(key)
	if key == BattleView.GARRISON:
		routed_now = row == RAN and morale <= 0 and morale_before > 0
	var tile := {
		"state": COMPANY, "row": row, "lane": lane, "group": false,
		"kind": info["kind"], "name": info["name"], "family": info["family"], "figure": info["figure"],
		"men": men, "full": info["full"], "morale": morale, "morale_before": morale_before,
		"lost": maxi(value_of(before, "men", key) - men, 0),
		"moved_up": (shot["shaken"] as PackedInt32Array).has(key) and (row == FRONT or row == GONE or row == RAN),
		"ran_now": routed_now,
		"struck": (view["struck"] as Dictionary).has(key), "fired": (view["fired"] as Dictionary).has(key),
	}
	if not bool(view["seen"]):
		for field: String in ["key", "rank", "attack", "defence", "hungry"]:
			tile[field] = info[field]
		tile["rank_name"] = _rank_name(view["war"] as WarDef, int(info["rank"]))
	tile["hover"] = _hover(view, tile)
	return tile


## A witness's one tile for several companies: the figure of the kind with the most men, the men together, the morale
## weighted by men; no ids and nothing of a single company.
static func _group(view: Dictionary, keys: Array[int], row: StringName, shot: Dictionary,
		before: Dictionary) -> Dictionary:
	var known: Dictionary = view["known"]
	var men := 0
	var lost := 0
	var weighted := 0
	var weighted_before := 0
	var men_before := 0
	var by_kind: Dictionary = {}
	var lead: Dictionary = {}
	for key: int in keys:
		var info: Dictionary = known[key]
		var now := value_of(shot, "men", key)
		var was := value_of(before, "men", key)
		men += now
		men_before += was
		lost += maxi(was - now, 0)
		weighted += now * value_of(shot, "morale", key)
		weighted_before += was * value_of(before, "morale", key)
		by_kind[info["kind"]] = int(by_kind.get(info["kind"], 0)) + now
	var kinds: Array = by_kind.keys()
	kinds.sort()
	var best := 0
	for kind: int in kinds:
		if lead.is_empty() or int(by_kind[kind]) > best:
			best = int(by_kind[kind])
			for key: int in keys:
				if int((known[key] as Dictionary)["kind"]) == kind:
					lead = known[key]
					break
	var tile := {
		"state": COMPANY, "row": row, "lane": -1, "group": true,
		"kind": lead["kind"], "name": lead["name"], "family": lead["family"], "figure": lead["figure"],
		"men": men, "full": 0, "morale": weighted / men if men > 0 else 0,
		"morale_before": weighted_before / men_before if men_before > 0 else 0, "lost": lost,
		"moved_up": false, "ran_now": false, "struck": false, "fired": false,
	}
	var title := "%s · %s" % ["Reserve" if row == RESERVE else "Ran", str(view["name"])]
	var lines: Array = [_words(title, &"title"),
		_words("%s · morale %d %%" % [Words.men(men), int(tile["morale"]) / 10], &"plain")]
	if lost > 0:
		lines.append(_words("This round: %s lost" % Words.men(lost), &"bad"))
	tile["hover"] = lines
	return tile


static func _rank_name(war: WarDef, rank: int) -> String:
	return war.rank_names[rank] if rank > 0 and rank < war.rank_names.size() else ""


## The hover lines of a company: [{text, tone (&"title", &"muted", &"plain", &"good" or &"bad")}].
static func _hover(view: Dictionary, tile: Dictionary) -> Array:
	var war: WarDef = view["war"]
	var family: Dictionary = FAMILIES[0]
	for f: Dictionary in FAMILIES:
		if f["family"] == tile["family"]:
			family = f
	var out: Array = [_words("%s · %s" % [str(tile["name"]), str(view["name"])], &"title"),
		_words(_place_words(view, tile), &"muted"),
		_words("%s of %s men · morale %d %%" % [Words.number(int(tile["men"])), Words.number(int(tile["full"])),
			int(tile["morale"]) / 10], &"plain")]
	if tile.has("attack"):
		var text := "Attack %d · Defence %d" % [int(tile["attack"]), int(tile["defence"])]
		var rank := int(tile["rank"])
		if rank > 0:
			text += " · %s %s" % [str(tile["rank_name"]), BattleSigns.signed_percent(war.rank_permille[rank])]
		if bool(tile["hungry"]):
			text += " · Hungry"
		out.append(_words(text, &"plain"))
	out.append(_words("Strong against %s" % str(family["strong_words"]), &"good"))
	out.append(_words("Weak against %s" % str(family["weak_words"]), &"bad"))
	if int(tile["lost"]) > 0 or int(tile["morale"]) != int(tile["morale_before"]):
		var round_text := "This round: %s lost" % Words.men(int(tile["lost"]))
		if int(tile["morale"]) != int(tile["morale_before"]):
			round_text += ", morale %d → %d %%" % [int(tile["morale_before"]) / 10, int(tile["morale"]) / 10]
		out.append(_words(round_text, &"bad" if int(tile["lost"]) > 0 else &"plain"))
	return out


static func _place_words(view: Dictionary, tile: Dictionary) -> String:
	var lane := "lane %d of %d" % [int(tile["lane"]) + 1, int(view["width"])]
	var text := "Waiting in reserve."
	match tile["row"]:
		FRONT:
			text = "Front line, %s." % lane
		BACK:
			text = "Back row, %s: waits to step up." % lane
			if BACK_FIRST.has(tile["family"]):
				text = "Back row, %s: shoots from here." % lane
		RESERVE:
			if BACK_FIRST.has(tile["family"]):
				text = "Waiting in reserve: shoots from here."
		RAN:
			text = "Ran from the fight."
		GONE:
			text = "Destroyed this round."
	if bool(tile["moved_up"]):
		var war: WarDef = view["war"]
		text += " Came up this round: its hits count %s once." % BattleSigns.signed_percent(war.reserve_shaken_permille)
	return text


static func _words(text: String, tone: StringName) -> Dictionary:
	return {"text": text, "tone": tone}
