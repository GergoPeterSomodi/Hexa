## Works: a build, an upgrade, a clearing or a barracks takes seasons (docs/architecture/m3-build-spec.md 4.3, 5.3;
## docs/design/recruitment-queue.md 4.2). The actions begin a work; the works phase (`season`) counts it down, halts it in
## a snow winter and, when it is done, puts the piece through Improve (a barracks through Recruiting). Writes
## `state.works` and `state.next_work_id` and nothing else.
class_name Works
extends RefCounted

const OWNS: Array[String] = ["works", "next_work_id"]
const BUILD := &"build"
const UPGRADE := &"upgrade"
const CLEAR := &"clear"
## A barracks beside the settlement (recruitment-queue.md 4.2): the one work that changes no piece.
const BARRACKS := &"barracks"
## The longest a ready date is searched for (seasons); a work never takes anywhere near it.
const HORIZON := 1024
## ready_turn's answer when occupation or a siege halts the work now: no date can be given (the halt may end, or not).
const NO_DATE := -1
## Why a season halts a work (halt_reason).
const HALT_WAR := &"war"
const HALT_WINTER := &"winter"
## The words of a work halted by war: said where its date would stand, and as its halt (halt_words).
const WAR_WORDS := "halted by war"
## A check's words on a hex whose work is lost (`lost`) and not yet dropped: they name neither the work nor a country.
const LOST_WORDS := "the land changed hands: no work can begin here until the season ends"


# ----- the checks ------------------------------------------------------------------------------------------------


static func build_check(game: Game, args: Dictionary) -> Dictionary:
	var hex: Variant = args.get("hex", null)
	if typeof(hex) != TYPE_VECTOR2I:
		return _refusal("no hex given")
	if typeof(args.get("family", null)) != TYPE_INT:
		return _refusal("no piece given")
	return _begin_check(game, BUILD, hex as Vector2i, _tag_of(args), int(args["family"]), args)


static func upgrade_check(game: Game, args: Dictionary) -> Dictionary:
	var hex: Variant = args.get("hex", null)
	if typeof(hex) != TYPE_VECTOR2I:
		return _refusal("no hex given")
	return _begin_check(game, UPGRADE, hex as Vector2i, _tag_of(args), 0, args)


static func clear_check(game: Game, args: Dictionary) -> Dictionary:
	var hex: Variant = args.get("hex", null)
	if typeof(hex) != TYPE_VECTOR2I:
		return _refusal("no hex given")
	return _begin_check(game, CLEAR, hex as Vector2i, _tag_of(args), 0, args)


## The barracks' check (recruitment-queue.md 4.2): the rows of every work, with Recruiting.site_check for the piece's
## (a settlement, no barracks there yet, a town or larger).
static func barracks_check(game: Game, args: Dictionary) -> Dictionary:
	var hex: Variant = args.get("hex", null)
	if typeof(hex) != TYPE_VECTOR2I:
		return _refusal("no hex given")
	return _begin_check(game, BARRACKS, hex as Vector2i, _tag_of(args), 0, args)


## Rows 2 to 9 of the check table (4.3, m4-build-spec.md 4.11); `args` is passed on to Improve's own check (row 5).
static func _begin_check(game: Game, action: StringName, hex: Vector2i, tag: StringName, family: int,
		args: Dictionary) -> Dictionary:
	if game.defs == null:
		return _refusal("no work data: this game has no definitions")
	var home := Territory.at_home_check(game, tag, hex)
	if not bool(home["ok"]):
		return home
	var under_way := game.state.work_at(hex)
	if under_way != null:
		if lost(game, under_way):
			return _refusal(LOST_WORDS)
		var when := ready_words(game, under_way)
		if when != WAR_WORDS:
			when = "ready " + when
		return _refusal("a work is under way here: %s, %s" % [_label(under_way), when])
	var held := _occupation_clash(game, hex)
	if held != "":
		return _refusal(held)
	var piece: Dictionary
	match action:
		BUILD:
			piece = Improve.build_check(game, args)
		UPGRADE:
			piece = Improve.upgrade_check(game, args)
		BARRACKS:
			piece = Recruiting.site_check(game, hex)
		_:
			piece = Improve.clear_check(game, args)
	if not bool(piece["ok"]):
		return piece
	var target_family := 0
	var target_level := 0
	if action == BUILD:
		target_family = family
		target_level = 1
	elif action == UPGRADE:
		var i := game.map.index_of(hex)
		target_family = int(game.state.main_use[i])
		target_level = int(game.state.level[i]) + 1
	var clash := pending_conflict(game, hex, target_family, target_level)
	if clash != "":
		return _refusal(clash)
	if game.has_countries():
		var total := slots(game, tag)
		if total >= 0 and in_use(game, tag) >= total:
			return _refusal("no free work slot: %d of %d in use" % [in_use(game, tag), total])
	return _payment_check(game, action, tag, target_family, target_level)


## Row 3b (M7 5.3): no work begins on occupied land or under siege; "" when it may begin.
static func _occupation_clash(game: Game, hex: Vector2i) -> String:
	if Occupation.is_occupied(game, hex):
		return "held by the %s: no work can begin on occupied land" % Occupation.occupier_long_name(game, hex)
	if Occupation.besieged(game, hex):
		return "under siege: no work can begin"
	return ""


## Rows 8 and 9 (4.11): the treasury holds the work's ducats (a free work needs no check, so a treasury below zero can
## still clear), and the stores hold its goods (the first short good in id order).
static func _payment_check(game: Game, action: StringName, tag: StringName, family: int, level_to: int) -> Dictionary:
	if not game.has_countries():
		return {"ok": true, "reason": ""}
	var cost := cost_of(game, action, family, level_to)
	var ducats := int(cost["ducats"])
	if ducats > 0 and not Treasury.can_pay(game, tag, ducats):
		var c := Countries.by_tag(game, tag)
		return _refusal("not enough ducats: %d needed, %d in the treasury" % [ducats, c.treasury if c != null else 0])
	var short := Stores.short_of(game, tag, cost["goods"] as Dictionary)
	if not short.is_empty():
		return _refusal(short)
	return {"ok": true, "reason": ""}


static func cancel_work_check(game: Game, args: Dictionary) -> Dictionary:
	var hex: Variant = args.get("hex", null)
	if typeof(hex) != TYPE_VECTOR2I:
		return _refusal("no hex given")
	var work := game.state.work_at(hex as Vector2i)
	if work == null:
		return _refusal("no work is under way here")
	var actor := _tag_of(args)
	if work.tag != actor:
		# R32: the orderer is named only on a hex the actor has discovered; else no name.
		if Sight.explored(game, actor, hex as Vector2i) or Sight.sees(game, actor, hex as Vector2i):
			return _refusal("not your work: the %s ordered it" % _long_name(game, work.tag))
		return _refusal("not your work: another country ordered it")
	return {"ok": true, "reason": ""}


# ----- the actions -----------------------------------------------------------------------------------------------


static func build(game: Game, args: Dictionary) -> Dictionary:
	var verdict := build_check(game, args)
	if bool(verdict["ok"]):
		_begin(game, BUILD, args["hex"] as Vector2i, _tag_of(args), int(args["family"]), 1)
	return verdict


static func upgrade(game: Game, args: Dictionary) -> Dictionary:
	var verdict := upgrade_check(game, args)
	if bool(verdict["ok"]):
		var hex: Vector2i = args["hex"]
		var i := game.map.index_of(hex)
		_begin(game, UPGRADE, hex, _tag_of(args), int(game.state.main_use[i]), int(game.state.level[i]) + 1)
	return verdict


static func clear(game: Game, args: Dictionary) -> Dictionary:
	var verdict := clear_check(game, args)
	if bool(verdict["ok"]):
		var hex: Vector2i = args["hex"]
		_begin(game, CLEAR, hex, _tag_of(args), int(game.state.main_use[game.map.index_of(hex)]), 0)
	return verdict


## Begins a barracks (after checking again); the work keeps the hex's family, the settlements, and no level.
static func build_barracks(game: Game, args: Dictionary) -> Dictionary:
	var verdict := barracks_check(game, args)
	if bool(verdict["ok"]):
		_begin(game, BARRACKS, args["hex"] as Vector2i, _tag_of(args), ImproveRules.SETTLEMENT, 0)
	return verdict


## The name in Actions of a work's action: build_barracks for a barracks, else the same word.
static func game_action(action: StringName) -> String:
	return "build_barracks" if action == BARRACKS else String(action)


## Appends the work (id next_work_id) and emits work_started. Nothing on the map changes.
static func _begin(game: Game, action: StringName, hex: Vector2i, tag: StringName, family: int, level_to: int) -> void:
	var work := Work.new()
	work.id = game.state.next_work_id
	game.state.next_work_id += 1
	work.tag = tag
	work.hex = hex
	work.action = action
	work.family = family
	work.level_to = level_to
	work.started_turn = game.turn
	work.seasons = seasons_for(game, action, family, level_to)
	work.seasons_left = work.seasons
	work.paid = 0
	game.state.works.append(work)
	_pay(game, work, cost_of(game, action, family, level_to))
	game.emit({"kind": "work_started", "tag": tag, "hex": hex, "work": work.to_dict()})


## Ends the work under way on the hex by order; emits work_cancelled (why order, refund).
static func cancel_work(game: Game, args: Dictionary) -> Dictionary:
	var verdict := cancel_work_check(game, args)
	if bool(verdict["ok"]):
		var work := game.state.work_at(args["hex"] as Vector2i)
		game.state.works.erase(work)
		var back := refund(game, work)
		if back > 0:
			Treasury.move(game, work.tag, back, &"refund", work.hex)
		var goods := refund_goods(game, work)
		for g: int in _good_count(game):
			var n := int(goods.get(String(game.defs.good(g).key), 0))
			if n > 0:
				Stores.move(game, work.tag, g, n, &"refund")
		_cancelled(game, work, &"order", "", back)
	return verdict


# ----- the phase -------------------------------------------------------------------------------------------------


## The works phase (4.3): every work in id order is lost, halted or advanced; a finished one puts its piece.
static func season(game: Game) -> void:
	var under_way: Array[Work] = game.state.works.duplicate()
	var gone: Dictionary = {}  # the works finished or cancelled: removed from the list once, in order, after the loop
	for work: Work in under_way:
		var why := lost_reason(game, work)
		if why != "":
			gone[work] = true
			_cancelled(game, work, &"lost", why, 0)
			continue
		if halted(game, work, game.turn):
			continue
		work.seasons_left -= 1
		if work.seasons_left > 0:
			continue
		var put := _put_piece(game, work)
		gone[work] = true
		if bool(put["ok"]):
			Occupation.trim_garrison(game, work.hex)  # a clearing that took a fortress off: its men go home (#499)
			game.emit({"kind": "work_finished", "tag": work.tag, "hex": work.hex, "work": work.to_dict()})
		else:
			_cancelled(game, work, &"blocked", str(put["reason"]), 0)
	if not gone.is_empty():
		var kept: Array[Work] = []
		for work: Work in game.state.works:
			if not gone.has(work):
				kept.append(work)
		game.state.works = kept


## The piece of a finished work. The home rule was checked at the top of the phase for this work, so the `_here` forms
## (the piece rules only) are used; the verdicts are those of Improve.build, upgrade and clear, and a barracks'
## Recruiting.finish.
static func _put_piece(game: Game, work: Work) -> Dictionary:
	match work.action:
		BUILD:
			return Improve.build_here(game, work.hex, work.family)
		UPGRADE:
			return Improve.upgrade_here(game, work.hex)
		BARRACKS:
			return Recruiting.finish(game, work.hex)
	return Improve.clear_here(game, work.hex)


## work_cancelled with the ducats given back (0 for a work lost or blocked: M3 D13).
static func _cancelled(game: Game, work: Work, why: StringName, reason: String, back: int) -> void:
	game.emit({"kind": "work_cancelled", "tag": work.tag, "hex": work.hex, "work": work.to_dict(), "why": why,
		"reason": reason, "refund": back})


## Takes the cost: the ducats through Treasury.move (&"work", at the hex) and each good in id order through Stores.move
## (&"work"); sets work.paid and work.paid_goods. Nothing for a free work.
static func _pay(game: Game, work: Work, cost: Dictionary) -> void:
	var ducats := int(cost["ducats"])
	if ducats > 0 and Treasury.move(game, work.tag, -ducats, &"work", work.hex):
		work.paid = ducats
	var goods: Dictionary = cost["goods"]
	for g: int in _good_count(game):
		var key := String(game.defs.good(g).key)
		var n := int(goods.get(key, 0))
		if n > 0 and Stores.move(game, work.tag, g, -n, &"work"):
			work.paid_goods[key] = n


# ----- facts -----------------------------------------------------------------------------------------------------


## Seasons a work takes: FamilyDef.work_seasons[level_to], clear_seasons for a clearing, BarracksDef.seasons for a
## barracks. 1 for an unknown family or no barracks numbers.
static func seasons_for(game: Game, action: StringName, family: int, level_to: int) -> int:
	if action == BARRACKS:
		var barracks := Recruiting.def_of(game)
		return barracks.seasons if barracks != null else 1
	var def: FamilyDef = game.defs.family(family) if game.defs != null else null
	if def == null:
		return 1
	if action == CLEAR:
		return def.clear_seasons
	if level_to < 1 or level_to >= def.work_seasons.size():
		return 1
	return def.work_seasons[level_to]


## Work slots of a country: defs.work_slots_base plus its settlements of level work_slots_city_level or more.
## -1 (no limit) in a game without countries or definitions.
static func slots(game: Game, tag: StringName) -> int:
	if game.defs == null or not game.has_countries():
		return -1
	var total := game.defs.work_slots_base
	var c := Countries.by_tag(game, tag)
	if c == null:
		return total
	return total + _city_count(game, c.id)


## The settlements of country `id` at work_slots_city_level or more. Counted once for the same owners, uses and levels
## (kept in a pinned slot of the view cache, keyed on the hashes of the three arrays and the threshold, so any change
## counts again); a cached count always equals a fresh one.
static func _city_count(game: Game, id: int) -> int:
	var key: Array = [hash(game.state.owner), hash(game.state.main_use), hash(game.state.level),
		game.defs.work_slots_city_level]
	var counts := game.view_cache.pinned(&"city_counts", key, func() -> Dictionary: return {}) as Dictionary
	if counts.has(id):
		return int(counts[id])
	var n := 0
	for i: int in Territory.districts(game, id):
		if int(game.state.main_use[i]) == ImproveRules.SETTLEMENT \
				and int(game.state.level[i]) >= game.defs.work_slots_city_level:
			n += 1
	counts[id] = n
	return n


## Works of `tag` under way.
static func in_use(game: Game, tag: StringName) -> int:
	var n := 0
	for w: Work in game.state.works:
		if w.tag == tag:
			n += 1
	return n


## Why `work` is lost, "" while its country holds the hex (always so in a game without countries). The next works phase
## drops a lost work (`season`); until then no screen lists it and no preview counts it. The one rule for all of them.
static func lost_reason(game: Game, work: Work) -> String:
	var home := Territory.at_home_check(game, work.tag, work.hex)
	return "" if bool(home["ok"]) else str(home["reason"])


static func lost(game: Game, work: Work) -> bool:
	return lost_reason(game, work) != ""


## Every lost work (`lost`), Work -> true: the form of the `gone` that People's checks and pending_conflict take.
static func lost_works(game: Game) -> Dictionary:
	var out: Dictionary = {}
	for work: Work in game.state.works:
		if lost(game, work):
			out[work] = true
	return out


## The work on `hex` as a screen knows it: state.work_at, null for a lost one.
static func shown_at(game: Game, hex: Vector2i) -> Work:
	var work := game.state.work_at(hex)
	return null if work == null or lost(game, work) else work


## Whether the season `turn` halts the work (halt_reason).
static func halted(game: Game, work: Work, turn: int) -> bool:
	return halt_reason(game, work, turn) != &""


## Why the season `turn` halts the work, "" when it does not. HALT_WAR: its land is occupied or besieged now (M7 5.3),
## whatever the season. Else HALT_WINTER, the winter rule: the season `turn` is Winter, the hex's climate is snow, and
## the rule is on.
static func halt_reason(game: Game, work: Work, turn: int) -> StringName:
	if Occupation.is_occupied(game, work.hex) or Occupation.besieged(game, work.hex):
		return HALT_WAR
	if game.defs == null or not game.defs.works_halt_in_snow_winter or not Calendar.is_winter(turn):
		return &""
	var i := game.map.index_of(work.hex)
	return HALT_WINTER if i >= 0 and int(game.map.climate[i]) == 0 else &""


## "halted by war", "stopped for the winter", or "" for no reason.
static func halt_words(reason: StringName) -> String:
	if reason == HALT_WAR:
		return WAR_WORDS
	return "stopped for the winter" if reason == HALT_WINTER else ""


## "" or the words of the first pair rule the target (family, level_value) breaks against a work under way within two
## hexes of `hex` (other than the work on `hex`). A clear work has no target and never clashes.
## `gone` (the preview's) is a set of works (Work -> true) to leave out: they will have finished.
static func pending_conflict(game: Game, hex: Vector2i, family: int, level_value: int, gone: Dictionary = {}) -> String:
	if family <= 0:
		return ""
	for w: Work in game.state.works:
		if gone.has(w) or w.hex == hex or not changes_piece(w) or absi(w.hex.y - hex.y) > 2:  # a row apart is a hex apart, at least
			continue
		var distance := ImproveRules.hex_distance(hex, w.hex)
		if distance < 1 or distance > 2:
			continue
		var why := ImproveRules.pair_reason(family, level_value, w.family, w.level_to, distance)
		if why != "":
			return "a work under way at (%d, %d) would break it: %s" % [w.hex.x, w.hex.y, why]
	return ""


## Whether a work puts a piece on its hex that the pair rules read: a build or an upgrade (a clearing takes one off,
## a barracks stands beside the settlement).
static func changes_piece(work: Work) -> bool:
	return work.action != CLEAR and work.action != BARRACKS


## What a cancelled work gives back: its payment when cancelled in the season it began, else 0.
static func refund(game: Game, work: Work) -> int:
	return work.paid if work.started_turn == game.turn else 0


## The goods a cancelled work gives back: its paid_goods in the season it began, else {}.
static func refund_goods(game: Game, work: Work) -> Dictionary:
	return work.paid_goods.duplicate() if work.started_turn == game.turn else {}


## The price of a work (4.11): {ducats, goods: {good key: loads}} from FamilyDef.cost[level_to] and cost_goods[level_to],
## or from BarracksDef for a barracks. A clearing is free, and so is any work in a game without countries or definitions.
static func cost_of(game: Game, action: StringName, family: int, level_to: int) -> Dictionary:
	var out := {"ducats": 0, "goods": {}}
	if action == CLEAR or game == null or game.defs == null or not game.has_countries():
		return out
	if action == BARRACKS:
		var barracks := Recruiting.def_of(game)
		if barracks != null:
			out["ducats"] = maxi(barracks.cost, 0)
			_add_goods(out["goods"] as Dictionary, barracks.cost_goods)
		return out
	var def := game.defs.family(family)
	if def == null or level_to < 1:
		return out
	if level_to < def.cost.size():
		out["ducats"] = maxi(def.cost[level_to], 0)
	if level_to < def.cost_goods.size():
		_add_goods(out["goods"] as Dictionary, def.cost_goods[level_to])
	return out


## Adds a price's goods (good key -> loads) to `goods`, the loads above 0 only.
static func _add_goods(goods: Dictionary, price: Dictionary) -> void:
	for key: Variant in price:
		if int(price[key]) > 0:
			goods[String(key)] = int(price[key])


static func _good_count(game: Game) -> int:
	return game.defs.goods.size() if game.defs != null else 0


## The season from which the work stands: walks the seasons from game.turn, skipping the halted ones.
static func ready_turn(game: Game, work: Work) -> int:
	# Occupation or a siege halts the work for as long as it lasts: no walk over the horizon can give a date (M7).
	if Occupation.is_occupied(game, work.hex) or Occupation.besieged(game, work.hex):
		return NO_DATE
	var left := work.seasons_left
	var t := game.turn
	for n: int in HORIZON:
		if not halted(game, work, t):
			left -= 1
			if left <= 0:
				return t + 1
		t += 1
	return t


## "Spring 1481", or WAR_WORDS when the work has no date (ready_turn is NO_DATE).
static func ready_words(game: Game, work: Work) -> String:
	var ready := ready_turn(game, work)
	return WAR_WORDS if ready == NO_DATE else Calendar.date_text(ready, game.start_year)


# ----- words -----------------------------------------------------------------------------------------------------


## "vineyard, first stage"; "walled town to city"; "vineyard, first to second stage"; "clearing the vineyard";
## "barracks".
static func _label(work: Work) -> String:
	if work.action == BARRACKS:
		return "barracks"
	var piece := FamilyIds.NAMES[clampi(work.family, 0, FamilyIds.COUNT - 1)]
	if work.action == CLEAR:
		return "clearing the %s" % piece
	var words: Variant = FamilyIds.LEVEL_WORDS.get(piece, null)
	if words == null:
		if work.action == BUILD:
			return "%s, first stage" % piece
		return "%s, %s to %s stage" % [piece, _stage(work.level_to - 1), _stage(work.level_to)]
	var list: Array = words
	if work.action == BUILD:
		return str(list[clampi(work.level_to, 0, list.size() - 1)])
	return "%s to %s" % [list[clampi(work.level_to - 1, 0, list.size() - 1)],
		list[clampi(work.level_to, 0, list.size() - 1)]]


## "first" for a stage level (the shared tables say "first stage").
static func _stage(level: int) -> String:
	return FamilyIds.STAGE_WORDS[clampi(level, 0, 3)].trim_suffix(" stage")


static func _long_name(game: Game, tag: StringName) -> String:
	var def := Countries.def_of(game, tag)
	if def != null and not def.long_name.is_empty():
		return def.long_name
	return String(tag)


static func _tag_of(args: Dictionary) -> StringName:
	var raw: Variant = args.get("tag", &"")
	if raw is StringName:
		return raw
	if raw is String:
		return StringName(raw as String)
	return &""


static func _refusal(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
