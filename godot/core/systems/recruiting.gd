## Recruiting (docs/design/recruitment-queue.md sections 4 to 6): where companies are raised. The barracks: which
## settlements a new game gives one, where one may be built (Works runs the work), the finished and the developer's one,
## and its upkeep. The queue (task RQ6): the action `raise` queues companies (one Muster entry each) and `withdraw` takes one
## back with everything paid; the muster step trains the first of each settlement's queue and puts a ready company in an
## army; the developer's muster finishes entries now. The loss (task RQ7): a settlement's queue ends the moment its country
## no longer holds it (lose_unheld, called by every writer of a hex's owner, occupier or settlement), so no entry stands on
## land its country does not hold. Every ducat goes through Treasury.move (raise, refund), every good through Stores.move,
## every man through People (levy, give_back). Companies are queued at a raising place (task RQ8b, decision 26): the owner's
## current capital (Capitals) or a settlement with a barracks; the raise check, the queue's size and a saved entry all ask
## raises_here. No barracks is built on the current capital, and none stands at the start (decision 30). Writes
## `state.barracks`, `musters` and `next_muster_id` (and, through the Armies door, the armies a ready company joins) and
## nothing else. No change of owner writes the barracks: it stands through capture and passes with ceded land (section 13,
## question 4). It goes only with its settlement (drop_without_settlement).
class_name Recruiting
extends RefCounted

const OWNS: Array[String] = ["barracks", "musters", "next_muster_id"]
## The queue's saved body.
const SCHEMA := "hexa-godot/musters/1"
## The problem a refused body reports (Snapshot's word for an unreadable body).
const PROBLEM_BODY := "body"
const NO_SETTLEMENT := "no settlement here: a barracks is built in one"
const ALREADY := "a barracks stands here already"
## Why a queue or an entry waits (halt_of, wait_of): nothing; a settlement the country asked about does not hold (no entry
## stays on one: lose_unheld); a siege; an enemy army on it; behind the company in training; no room.
const WAIT_NONE := &""
const WAIT_HELD := &"held"
const WAIT_SIEGE := &"siege"
const WAIT_ENEMY := &"enemy"
const WAIT_TURN := &"turn"
const WAIT_ROOM := &"room"


## The barracks of a new scenario game: the settlements the scenario lists, whatever their size (a made-up test scenario's).
## The 1480 scenario lists none (decision 30: the capital raises without one, 4.4).
static func setup(game: Game, scenario: ScenarioDef) -> void:
	game.state.barracks.resize(game.map.hex_count())
	game.state.barracks.fill(0)
	for hex: Vector2i in scenario.barracks:
		put(game, hex)
	if game.districts != null:
		game.districts.clear()  # a hex read before its barracks stood would keep the old upkeep


## Whether a barracks stands on a hex.
static func has_barracks(game: Game, hex: Vector2i) -> bool:
	var i := game.map.index_of(hex)
	return i >= 0 and i < game.state.barracks.size() and game.state.barracks[i] != 0


## The barracks' numbers; null in a game without definitions, or with definitions that hold none.
static func def_of(game: Game) -> BarracksDef:
	return game.defs.barracks if game.defs != null else null


## The ducats a season that the barracks of hex index `i` costs in `view` (4.2: paid with the settlement's own upkeep);
## 0 with none there.
static func upkeep_at(defs: GameDefs, view: StateView, i: int) -> int:
	if defs.barracks == null or not view.barracks_at(i):
		return 0
	return defs.barracks.upkeep


## The place's rows of the build check (4.2, 4.4), the first refusal as the verdict {ok, reason}: a settlement, no barracks
## there yet, not the owner's current capital (it raises already), a town or larger (decision 30: no village exception). The
## owner, the work under way, war, the slot and the payment are Works.barracks_check's: the owner row comes first, so the
## capital row speaks only of the asker's own capital.
static func site_check(game: Game, hex: Vector2i) -> Dictionary:
	var def := def_of(game)
	if def == null:
		return _refusal("no barracks data: this game's definitions hold none")
	var i := game.map.index_of(hex)
	if i < 0 or int(game.state.main_use[i]) != ImproveRules.SETTLEMENT:
		return _refusal(NO_SETTLEMENT)
	if has_barracks(game, hex):
		return _refusal(ALREADY)
	if Capitals.is_seat(game, hex):
		return _refusal(capital_reason(game, hex))
	var small := size_reason(game, hex)
	if small != "":
		return _refusal(small)
	return {"ok": true, "reason": ""}


## "" when the size rule lets a barracks be built on the settlement of `hex` (or there are no numbers or no hex to ask
## about), else the town rule's words: the tile window locks the tile by them. The rule passes a town or larger and nothing
## smaller (decision 30). It reads the hex alone.
static func size_reason(game: Game, hex: Vector2i) -> String:
	var def := def_of(game)
	var i := game.map.index_of(hex)
	if def == null or i < 0 or int(game.state.level[i]) >= def.min_level:
		return ""
	var words: Array = FamilyIds.LEVEL_WORDS["settlements"]
	return "a barracks is built in a %s or larger" % str(words[clampi(def.min_level, 0, words.size() - 1)])


## The build check's refusal on the owner's current capital (4.4): it raises companies already.
static func capital_reason(game: Game, hex: Vector2i) -> String:
	return "%s is your capital: companies are raised there without a barracks" % Military.hex_text(game, hex)


## Whether companies are raised at the settlement of `hex` (4.4, decision 26): it is its owner's current capital or a barracks
## stands there. Asked of the owner's own land: the raise check's owner row comes first.
static func raises_here(game: Game, hex: Vector2i) -> bool:
	return has_barracks(game, hex) or Capitals.is_seat(game, hex)


## A barracks stands from now (a finished work, or the developer's): put, then a hex_changed, so that the district's
## upkeep is read again and the hex is shown anew. No level is asked (a town that shrank keeps its work). {ok, reason};
## a refusal changes nothing.
static func finish(game: Game, hex: Vector2i) -> Dictionary:
	if has_barracks(game, hex):
		return _refusal(ALREADY)
	if not put(game, hex):
		return _refusal(NO_SETTLEMENT)
	game.emit({"kind": "hex_changed", "hex": hex})
	return {"ok": true, "reason": ""}


## The raise check's refusal on a settlement that is neither the capital nor a barracks (5.5 row 2, 4.4).
static func no_barracks_reason(game: Game, hex: Vector2i) -> String:
	return "no barracks at %s: companies are raised at your capital or where a barracks stands" % Military.hex_text(game, hex)


## A barracks is a building of a settlement (4.1): where the settlement of `hex` is gone, its barracks goes with it (a save
## holds none elsewhere). Improve calls it after each change of a piece; no rule of the game takes a settlement of the map
## off it, so only a hex that is no place of the map can lose one this way.
static func drop_without_settlement(game: Game, hex: Vector2i) -> void:
	if has_barracks(game, hex) and int(game.state.main_use[game.map.index_of(hex)]) != ImproveRules.SETTLEMENT:
		game.state.barracks[game.map.index_of(hex)] = 0


## Puts a barracks on a settlement. False, with nothing changed, off the map, on a hex with no settlement and where one
## stands already. No level, owner or payment is asked: those are the building action's rules.
static func put(game: Game, hex: Vector2i) -> bool:
	var i := game.map.index_of(hex)
	if i < 0 or i >= game.state.barracks.size() or int(game.state.main_use[i]) != ImproveRules.SETTLEMENT:
		return false
	if game.state.barracks[i] != 0:
		return false
	game.state.barracks[i] = 1
	return true


# --- the queue's save and digest -------------------------------------------------------------------------------------


## {schema, next_muster_id, list: [Muster.to_dict] in id order}.
static func to_dict(game: Game) -> Dictionary:
	var list: Array = []
	for m: Muster in game.musters:
		list.append(m.to_dict())
	return {"schema": SCHEMA, "next_muster_id": game.next_muster_id, "list": list}


## Fills game.musters and next_muster_id from a saved body, or refuses with PROBLEM_BODY and changes nothing. It refuses a
## wrong schema, a next id out of int32 or below 1, an entry that fails Muster.from_dict, an id not ascending from 1 or not
## below the next id, a tag that is no country of the game, a hex that is no settlement its tag holds unoccupied (holds) or
## that has no barracks, a kind that is no UnitDef, a queued_turn before the first season or after this one, and a levy that
## is not the company's full men taken, each source once, from land on the hex and its ring. Who holds the sources is not
## asked.
static func from_dict(d: Dictionary, game: Game) -> String:
	if game == null or game.map == null or game.defs == null or str(d.get("schema", "")) != SCHEMA:
		return PROBLEM_BODY
	var next_id: Variant = Unit.int32(d.get("next_muster_id", null))
	var raw: Variant = d.get("list", null)
	if next_id == null or int(next_id) < 1 or not (raw is Array):
		return PROBLEM_BODY
	var list: Array[Muster] = []
	var last_id := 0
	for item: Variant in raw as Array:
		if not (item is Dictionary):
			return PROBLEM_BODY
		var m := Muster.from_dict(item as Dictionary)
		if m == null or m.id <= last_id or m.id >= int(next_id) or not _muster_ok(game, m):
			return PROBLEM_BODY
		last_id = m.id
		list.append(m)
	game.musters = list
	game.next_muster_id = int(next_id)
	return ""


## "next_muster_id" then each entry's digest text in id order, one per line.
static func digest(game: Game) -> String:
	var lines := PackedStringArray()
	for m: Muster in game.musters:
		lines.append(m.digest_text())
	return "%d\n%s" % [game.next_muster_id, "\n".join(lines)]


## One saved entry against the game: its tag, its settlement held by the tag and a raising place (its capital or a barracks:
## the capitals are restored with the countries, before the queue), its kind, its turn and its levy.
static func _muster_ok(game: Game, m: Muster) -> bool:
	var ud := game.defs.unit_def(m.kind)
	if Countries.by_tag(game, m.tag) == null or not holds(game, m.tag, m.hex) or not raises_here(game, m.hex) or ud == null:
		return false
	if m.queued_turn < Calendar.FIRST_TURN or m.queued_turn > game.turn:
		return false
	return _levy_ok(game, m, ud.men)


## The levy of a saved entry: every source land on the entry's hex or beside it, none twice, `men` in all.
static func _levy_ok(game: Game, m: Muster, men: int) -> bool:
	var ring: Array[Vector2i] = [m.hex]
	for d: int in 6:
		ring.append(ImproveRules.neighbour(m.hex, d))
	var seen := {}
	var total := 0
	for source: Array in m.levy:
		var spot: Vector2i = source[0]
		if not ring.has(spot) or not game.map.is_land(spot) or seen.has(spot):
			return false
		seen[spot] = true
		total += int(source[1])
	return total == men

# --- the queue: queries ------------------------------------------------------------------------------------------------


## Companies `tag` may hold queued at the settlement of `hex` (5.2, 4.4): GameDefs.recruit_queue_size at a raising place (the
## current capital or a barracks), else 0. The size is the one place a later modifier of it goes.
static func queue_size(game: Game, _tag: StringName, hex: Vector2i) -> int:
	return game.defs.recruit_queue_size if game != null and game.defs != null and raises_here(game, hex) else 0


## The seasons a company of `kind` queued by `tag` at `hex` trains (5.2: UnitDef.raise_seasons): the one place a later
## modifier of the countdown goes.
static func train_seasons(game: Game, _tag: StringName, _hex: Vector2i, kind: int) -> int:
	var ud := game.defs.unit_def(kind) if game != null and game.defs != null else null
	return clampi(ud.raise_seasons, 1, Muster.SEASONS_MAX) if ud != null else 1


## The entry with this id, or null.
static func entry(game: Game, id: int) -> Muster:
	for m: Muster in game.musters:
		if m.id == id:
			return m
	return null


## The queue of `tag` at `hex` in training order (id order): the first is the company in training.
static func queue_at(game: Game, tag: StringName, hex: Vector2i) -> Array[Muster]:
	var out: Array[Muster] = []
	for m: Muster in game.musters:
		if m.tag == tag and m.hex == hex:
			out.append(m)
	return out


## The entries of `tag`, id order.
static func of_country(game: Game, tag: StringName) -> Array[Muster]:
	var out: Array[Muster] = []
	for m: Muster in game.musters:
		if m.tag == tag:
			out.append(m)
	return out


## Whether `tag` has a place it can queue companies at now (section 6's reminder): a settlement it holds that raises
## (its capital or a barracks, raises_here) with no siege and no enemy army on it. Money, men and room in the queue are
## not asked.
static func has_usable_place(game: Game, tag: StringName) -> bool:
	var c := Countries.by_tag(game, tag)
	if c == null:
		return false
	for i: int in Territory.districts(game, c.id):
		var hex := game.map.hex_of(i)
		if raises_here(game, hex) and halt_of(game, tag, hex) == WAIT_NONE:
			return true
	return false


## The men an entry holds: the sum of its levy.
static func men_of(m: Muster) -> int:
	var total := 0
	for source: Array in m.levy:
		total += int(source[1])
	return total


## The men of `tag` in its queue (5.4: in neither the people nor an army).
static func queued_men(game: Game, tag: StringName) -> int:
	var total := 0
	for m: Muster in of_country(game, tag):
		total += men_of(m)
	return total


## Whether `tag` holds the settlement of `hex` as a queue needs it (5.6): a settlement on its own land, not occupied.
static func holds(game: Game, tag: StringName, hex: Vector2i) -> bool:
	var i := game.map.index_of(hex)
	return i >= 0 and tag != &"" and Territory.owner_tag(game, hex) == tag and not Occupation.is_occupied(game, hex) \
			and int(game.state.main_use[i]) == ImproveRules.SETTLEMENT


## Why the queue of `tag` at `hex` waits (5.6, decisions 6 and 10), or WAIT_NONE: HELD when `tag` does not hold the
## settlement (an answer about a place: an entry there is lost, it does not wait), SIEGE when it is besieged, ENEMY when an
## army of a country at war with `tag` stands on it. A foreign army that is not an enemy changes nothing.
static func halt_of(game: Game, tag: StringName, hex: Vector2i) -> StringName:
	if not holds(game, tag, hex):
		return WAIT_HELD
	if Sieges.at(game, hex) != null:
		return WAIT_SIEGE
	for a: Army in Armies.at(game, hex):
		if a.tag != tag and Wars.at_war(game, tag, a.tag):
			return WAIT_ENEMY
	return WAIT_NONE


## The state of one entry: WAIT_NONE when it trains (or is ready at the coming muster step), else what holds it: the
## settlement's halt (halt_of), TURN behind the company in training, ROOM for a company due at the coming step with no room
## on the hex now (decision 9).
static func wait_of(game: Game, m: Muster) -> StringName:
	var halt := halt_of(game, m.tag, m.hex)
	if halt != WAIT_NONE:
		return halt
	var queue := queue_at(game, m.tag, m.hex)
	if not queue.is_empty() and queue[0].id != m.id:
		return WAIT_TURN
	if m.seasons_left <= 1 and Military.room_text(game, m.tag, m.hex, 1) != "":
		return WAIT_ROOM
	return WAIT_NONE


## The turn an entry is ready in if nothing makes its queue wait: this turn plus the seasons left of the entries of its queue
## up to it (each trains in turn, decision 4); a ready one (0 left) counts as the coming season.
static func ready_turn(game: Game, m: Muster) -> int:
	var turn := game.turn
	for q: Muster in queue_at(game, m.tag, m.hex):
		turn += maxi(q.seasons_left, 1)
		if q.id == m.id:
			break
	return turn


## The turn a company of `kind` queued by `tag` at `hex` now would be ready in if nothing makes the queue wait: behind
## every entry of the queue, each trained in turn (ready_turn), then its own seasons.
static func next_ready_turn(game: Game, tag: StringName, hex: Vector2i, kind: int) -> int:
	var turn := game.turn
	for q: Muster in queue_at(game, tag, hex):
		turn += maxi(q.seasons_left, 1)
	return turn + train_seasons(game, tag, hex, kind)


# --- the queue: raise and withdraw (5.5) -------------------------------------------------------------------------------


## Whether `tag` may queue `count` companies of `kind` at `hex` now (5.5), the first refusal in the table's order: its own
## settlement, not occupied; its capital or a barracks there (4.4); the kind and its level; room in the queue (the limit replaces the old
## per-season cap); no siege and no enemy army; then men, ducats, goods and the books' limits. Room on the hex is not asked
## here (5.5: it is asked when a company is ready).
static func raise_check(game: Game, args: Dictionary) -> Dictionary:
	if not (args.get("hex") is Vector2i):
		return _refusal("no hex given")
	var kind: Variant = args.get("kind", null)
	if typeof(kind) != TYPE_INT:
		return _refusal("no kind given")
	var hex: Vector2i = args["hex"]
	var count := int(args.get("count", 1))
	var tag := StringName(str(args.get("tag", "")))
	if count < 1:
		return _refusal("count the companies: 1 or more")
	if game == null or not game.has_countries():
		return _refusal("the sandbox has no armies")
	var home := Territory.at_home_check(game, tag, hex)
	if not bool(home["ok"]):
		return _refusal(str(home["reason"]))
	if Occupation.is_occupied(game, hex):
		return _refusal("held by the %s: no men can be raised here" % Occupation.occupier_long_name(game, hex))
	var i := game.map.index_of(hex)
	if i < 0 or int(game.state.main_use[i]) != ImproveRules.SETTLEMENT:
		return _refusal("companies are raised in towns and villages: no settlement here")
	if not raises_here(game, hex):
		return _refusal(no_barracks_reason(game, hex))
	var ud := game.defs.unit_def(int(kind))
	if ud == null:
		return _refusal("no such kind of company")
	if int(game.state.level[i]) < ud.min_level:
		return _refusal("%s are raised in a %s or larger" % [ud.name, FamilyIds.LEVEL_WORDS["settlements"][ud.min_level]])
	var size := queue_size(game, tag, hex)
	var queued := queue_at(game, tag, hex).size()
	if queued + count > size:
		var left := size - queued
		if left <= 0:
			return _refusal("%s has its queue full: %d of %d companies" % [Military.hex_text(game, hex), queued, size])
		return _refusal("%s has room in the queue for %s" % [Military.hex_text(game, hex),
			"1 more company" if left == 1 else "%d more companies" % left])
	var halt := halt_of(game, tag, hex)
	if halt == WAIT_SIEGE:
		return _refusal("%s is besieged: nothing can be queued" % Military.hex_text(game, hex))
	if halt == WAIT_ENEMY:
		return _refusal("an enemy army stands at %s: nothing can be queued" % Military.hex_text(game, hex))
	var need := count * ud.men
	var have := Military.men_at_hand(game, tag, hex)
	if have < need:
		return _refusal("only %d men can be raised here this season: %d are needed" % [have, need])
	var cost := Military.cost_of(game, ud.id, count)
	if not Treasury.can_pay(game, tag, int(cost["ducats"])):
		return _refusal("not enough ducats: %d needed, %d in the treasury" % [int(cost["ducats"]),
			Countries.by_tag(game, tag).treasury])
	var short := Stores.short_of(game, tag, cost["goods"])
	if short != "":
		return _refusal(short)
	var signed := {}
	for key: Variant in cost["goods"]:
		signed[key] = -int(cost["goods"][key])
	var books := Military.books_room(game, tag, hex, -int(cost["ducats"]), signed, &"raise")
	if books != "":
		return _refusal(books)
	return {"ok": true, "reason": ""}


## Queues the companies (after checking again), one entry each in id order (5.4): the ducats and the goods are paid now (the
## flows `raise`), the men are levied once for all of them from the hex, then its ring held by `tag` in direction order, and
## the sources are shared out in order, so each entry holds exactly its kind's men and each source at most once. The first
## entry of an empty queue is in training. {ok, reason, musters: [ids], ready_turn: the first one's}.
static func raise(game: Game, args: Dictionary) -> Dictionary:
	var verdict := raise_check(game, args)
	if not bool(verdict["ok"]):
		return verdict
	var hex: Vector2i = args["hex"]
	var kind := int(args["kind"])
	var count := int(args.get("count", 1))
	var tag := StringName(str(args.get("tag", "")))
	var ud := game.defs.unit_def(kind)
	var cost := Military.cost_of(game, kind, count)
	var goods: Dictionary = cost["goods"]
	var per_unit: Dictionary = Military.cost_of(game, kind, 1)["goods"]
	for gid: int in game.defs.goods.size():
		var key := String(game.defs.good(gid).key)
		if goods.has(key):
			var moved := Stores.move(game, tag, gid, -int(goods[key]), &"raise")
			assert(moved, "the stores refused a raise the check passed")
	var paid := Treasury.move(game, tag, -int(cost["ducats"]), &"raise", hex, count)
	assert(paid, "the treasury refused a raise the check passed")
	var sources := _levy(game, tag, hex, count * ud.men)
	var ids: Array[int] = []
	for _n: int in count:
		var m := Muster.new()
		m.id = game.next_muster_id
		game.next_muster_id += 1
		m.tag = tag
		m.hex = hex
		m.kind = kind
		m.queued_turn = game.turn
		m.seasons_left = train_seasons(game, tag, hex, kind)
		m.paid = ud.cost
		m.paid_goods = per_unit.duplicate()
		m.levy.assign(_share(sources, ud.men))
		game.musters.append(m)
		ids.append(m.id)
	# The owner's own news (section 6, fog: its country is the only witness): the log, the report, what shows the money and
	# the queue.
	game.emit({"kind": "muster_queued", "tag": tag, "hex": hex, "musters": ids, "kind_id": kind, "count": count,
		"men": count * ud.men, "ducats": int(cost["ducats"]), "goods": goods, "witnesses": _owner_only(tag)})
	return {"ok": true, "reason": "", "musters": ids, "ready_turn": ready_turn(game, entry(game, ids[0]))}


## Whether `tag` may withdraw the queued company `muster` (5.5): any of its own entries on its own unoccupied settlement,
## under siege or with an enemy army there too; refused when the people, the treasury or the stores cannot take it back. An
## entry of another country reads as no entry at all (section 6, fog: no refusal may tell of another country's queue).
static func withdraw_check(game: Game, args: Dictionary) -> Dictionary:
	var raw: Variant = args.get("muster", null)
	if typeof(raw) != TYPE_INT:
		return _refusal("no queued company given")
	if game == null or not game.has_countries():
		return _refusal("the sandbox has no armies")
	var tag := StringName(str(args.get("tag", "")))
	var m := entry(game, int(raw))
	if m == null or m.tag != tag or tag == &"":
		return _refusal("no queued company %d" % int(raw))
	if halt_of(game, tag, m.hex) == WAIT_HELD:
		return _refusal("%s is not in your hands: its queue cannot be changed" % Military.hex_text(game, m.hex))
	var plan := _return_plan(game, m)
	if not bool(plan["ok"]):
		return _refusal(str(plan["reason"]))
	var books := Military.books_room(game, tag, m.hex, m.paid, m.paid_goods, &"refund")
	if books != "":
		return _refusal(books)
	return {"ok": true, "reason": ""}


## Withdraws the company (after checking again): everything back (decision 3), the ducats and goods on the flows `refund`, the
## men to their source hexes (to the settlement for a source no longer the country's), and the entry leaves the queue; the
## next one is in training. {ok, reason, men}.
static func withdraw(game: Game, args: Dictionary) -> Dictionary:
	var verdict := withdraw_check(game, args)
	if not bool(verdict["ok"]):
		return verdict
	var m := entry(game, int(args["muster"]))
	var plan: Array = _return_plan(game, m)["plan"]
	var back := Treasury.move(game, m.tag, m.paid, &"refund", m.hex)
	assert(back, "the treasury refused a refund the check passed")
	for gid: int in game.defs.goods.size():
		var key := String(game.defs.good(gid).key)
		if m.paid_goods.has(key) and int(m.paid_goods[key]) > 0:
			var moved := Stores.move(game, m.tag, gid, int(m.paid_goods[key]), &"refund")
			assert(moved, "the stores refused a refund the check passed")
	for give: Array in plan:
		var placed := People.give_back(game, give[0], give[1])
		assert(placed == int(give[1]), "the people refused men the check found room for")
	game.musters.erase(m)
	game.emit({"kind": "muster_withdrawn", "tag": m.tag, "hex": m.hex, "muster": m.id, "kind_id": m.kind, "men": men_of(m),
		"ducats": m.paid, "goods": m.paid_goods.duplicate(), "witnesses": _owner_only(m.tag)})
	return {"ok": true, "reason": "", "men": men_of(m)}


## Where a withdrawn entry's men go (5.4): each source hex while `tag` holds it and it has room, else the settlement.
## {ok, plan: [[hex, men], ...], reason}.
static func _return_plan(game: Game, m: Muster) -> Dictionary:
	var pending := {}
	var plan: Array = []
	for source: Array in m.levy:
		var spot: Vector2i = source[0]
		var men := int(source[1])
		var target := m.hex
		if Territory.owner_tag(game, spot) == m.tag and _room_for(game, spot, pending, men):
			target = spot
		elif not _room_for(game, m.hex, pending, men):
			return {"ok": false, "reason": "no room for %d people at %s" % [men, Military.hex_text(game, m.hex)], "plan": []}
		var i := game.map.index_of(target)
		pending[i] = int(pending.get(i, 0)) + men
		plan.append([target, men])
	return {"ok": true, "reason": "", "plan": plan}


static func _room_for(game: Game, hex: Vector2i, pending: Dictionary, men: int) -> bool:
	var i := game.map.index_of(hex)
	if i < 0 or i >= game.state.people.size():
		return false
	return game.state.people[i] + int(pending.get(i, 0)) + men <= People.PEOPLE_MAX


## Takes `men` from the hex, then from its ring held by `tag` in direction order (People.levy each): [[hex, men], ...] in the
## order taken, no source with 0.
static func _levy(game: Game, tag: StringName, hex: Vector2i, men: int) -> Array:
	var out: Array = []
	var left := men
	var spots: Array[Vector2i] = [hex]
	for d: int in 6:
		spots.append(ImproveRules.neighbour(hex, d))
	for spot: Vector2i in spots:
		if left <= 0:
			break
		if spot != hex and Territory.owner_tag(game, spot) != tag:
			continue
		var take := mini(left, People.available(game, spot))
		if take > 0:
			var taken := People.levy(game, tag, spot, take)
			if taken > 0:
				out.append([spot, taken])
				left -= taken
	assert(left == 0, "the raise's men were not all levied: the check counted men that cannot be taken")
	return out


## The next `men` of the levied sources, taken from the front of `sources` (which shrinks): [[hex, men], ...] in order.
static func _share(sources: Array, men: int) -> Array:
	var out: Array = []
	var left := men
	while left > 0 and not sources.is_empty():
		var source: Array = sources[0]
		var take := mini(left, int(source[1]))
		out.append([source[0], take])
		left -= take
		if take == int(source[1]):
			sources.pop_front()
		else:
			sources[0] = [source[0], int(source[1]) - take]
	return out


# --- the loss (5.4, 5.6; decisions 5 and 7) --------------------------------------------------------------------------


## The one way a queue is lost: each queue on `hex` whose country no longer holds it (holds) ends now, in the player's turn
## too. Every writer of a hex's owner, occupier or settlement calls this after its write (Territory.transfer, once all the
## hexes of the transfer have their owner; Occupation.capture; Improve's changes of a piece). The men go back to their
## source hexes whoever holds them now; what a source cannot take (no country holds it, or its people are at
## People.PEOPLE_MAX) goes to the settlement, and what neither can take is lost. The ducats and goods are gone. One
## muster_lost a queue, for its country alone (no witnesses): {tag, hex, musters: [ids], count, men, ducats, goods,
## abroad: {tag: the men who came to that other country's land}, lost: the men no hex could take}.
static func lose_unheld(game: Game, hex: Vector2i) -> void:
	if game == null or game.musters.is_empty():
		return
	var queues := {}  # tag -> its entries on the hex, id order
	for m: Muster in game.musters:
		if m.hex != hex or holds(game, m.tag, hex):
			continue
		if not queues.has(m.tag):
			var none: Array[Muster] = []
			queues[m.tag] = none
		(queues[m.tag] as Array[Muster]).append(m)
	for tag: StringName in queues:
		_lose(game, queues[tag] as Array[Muster])


## Ends one queue (its entries, id order): each source's men go home, what is left to the settlement (_send_home), the
## entries leave game.musters, and muster_lost tells the sums.
static func _lose(game: Game, queue: Array[Muster]) -> void:
	var tag := queue[0].tag
	var ids: Array[int] = []
	var goods := {}
	var abroad := {}
	var men := 0
	var ducats := 0
	var lost := 0
	for m: Muster in queue:
		ids.append(m.id)
		ducats += m.paid
		for key: Variant in m.paid_goods:
			goods[key] = int(goods.get(key, 0)) + int(m.paid_goods[key])
		for source: Array in m.levy:
			var left := int(source[1])
			men += left
			for spot: Vector2i in [source[0], m.hex]:
				var placed := _send_home(game, spot, left)
				left -= placed
				var holder := Territory.owner_tag(game, spot)
				if placed > 0 and holder != tag:
					abroad[holder] = int(abroad.get(holder, 0)) + placed
			lost += left
		game.musters.erase(m)
	game.emit({"kind": "muster_lost", "tag": tag, "hex": queue[0].hex, "musters": ids, "count": ids.size(), "men": men,
		"ducats": ducats, "goods": goods, "abroad": abroad, "lost": lost, "witnesses": _owner_only(tag)})


## As many of `men` as the hex can take, given to its people (People.give_back, the flow `returned`): the men placed; 0 for
## no men, a full hex and a hex no country holds.
static func _send_home(game: Game, hex: Vector2i, men: int) -> int:
	var i := game.map.index_of(hex)
	if i < 0 or i >= game.state.people.size():
		return 0
	var take := mini(men, People.PEOPLE_MAX - game.state.people[i])
	return People.give_back(game, hex, take) if take > 0 else 0


# --- the muster step (5.1, 5.6) and the developer's muster ------------------------------------------------------------


## The muster step, after march_on and before stats (5.1): in each queue (a country's entries at one settlement, taken in id
## order) the company in training counts down one season unless the queue waits (halt_of); at 0 it appears when the hex has
## room for it, else it holds the training place and those behind it do not train (decision 9). No luck.
static func season(game: Game) -> void:
	if game == null or game.defs == null or game.musters.is_empty():
		return
	var done := {}
	var placed := false
	for m: Muster in game.musters.duplicate():
		var key := "%s|%d,%d" % [String(m.tag), m.hex.x, m.hex.y]
		if done.has(key):
			continue
		done[key] = true
		if halt_of(game, m.tag, m.hex) != WAIT_NONE:
			continue
		if m.seasons_left > 0:
			m.seasons_left -= 1
		if m.seasons_left > 0 or Military.room_text(game, m.tag, m.hex, 1) != "":
			continue
		_place(game, m, false)
		placed = true
	if placed:
		Sight.refresh(game)


## The developer's muster (section 6, dev_muster): each named entry, in the order given, appears now on its settlement when
## that is its country's own unoccupied land with no other country's army and room for one more company; the others stay
## queued. The receiving army has no move points left this season. The ids placed, in order.
static func dev_finish(game: Game, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	if game == null or game.defs == null:
		return out
	for id: int in ids:
		var m := entry(game, id)
		if m == null or out.has(id) or halt_of(game, m.tag, m.hex) == WAIT_HELD:
			continue
		if Armies.held_by_other(game, m.tag, m.hex) or Military.room_text(game, m.tag, m.hex, 1) != "":
			continue
		_place(game, m, true)
		out.append(id)
	if not out.is_empty():
		Sight.refresh(game)
	return out


## A ready company joins the first army of its country on the hex (id order) that neither marches nor storms and did not walk
## the End-turn leg, else a new army (5.1); its men are the entry's, its raising turn this one. Nothing freezes the army: a
## new one has its full points, a joined one keeps its own, cut to its new full (a slower company); only the developer's
## (`now`) leaves it none. The entry leaves the queue, and army_raised tells of the company, with no cost (told at queuing).
static func _place(game: Game, m: Muster, now: bool) -> void:
	var army: Army = null
	for a: Army in Armies.at(game, m.hex):
		if a.tag == m.tag and a.order != Army.ORDER_MARCH and a.order != Army.ORDER_STORM \
				and StringName(game.leg_marks.get(a.id, &"")) != MovementPhase.MARK_NEXT:
			army = a
			break
	var fresh := army == null
	if fresh:
		army = Armies.create(game, m.tag, m.hex, Military.army_name(game, m.tag, m.hex))
	var ids := Armies.add_units(game, army, m.kind, 1, game.turn, m.hex)
	var full := Allowance.full(game, army)
	Armies.set_points(game, army, 0 if now else (full if fresh else mini(army.points, full)))
	game.musters.erase(m)
	game.emit({"kind": "army_raised", "tag": m.tag, "hex": m.hex, "army": army.id, "units": Array(ids), "kind_id": m.kind,
		"count": 1, "men": men_of(m), "name": army.name})


## The witness list of a queue's events: the country itself (a queue is its owner's information, section 6).
static func _owner_only(tag: StringName) -> PackedStringArray:
	return PackedStringArray([String(tag)])


static func _refusal(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
