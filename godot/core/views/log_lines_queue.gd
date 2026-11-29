## The words about the recruitment queue (docs/design/recruitment-queue.md sections 6 and 8, task RQ10): the log's lines of
## muster_queued, muster_withdrawn and muster_lost, the line of a company that is ready (the player's own army_raised),
## and the pieces the season report and the reminders share. All of it is the owner's own news: LogLines gives another
## viewer no line. Money and goods are told when a company is queued, withdrawn or lost, never when it is ready. LogLines
## calls this (a split of LogLines, which would pass 800 lines). Pure core/views/ code that reads the chronicle entry (and,
## for a waiting queue, the state), so a line is the same live and after a load.
class_name LogLinesQueue
extends RefCounted

const QUEUED := "muster_queued"
const WITHDRAWN := "muster_withdrawn"
const LOST := "muster_lost"
const KINDS: Array[String] = [QUEUED, WITHDRAWN, LOST]


static func is_queue_kind(kind: String) -> bool:
	return KINDS.has(kind)


## The companies an entry of a queue kind is about: its `count`, 1 for a withdrawal (one company each).
static func count_of(entry: Dictionary) -> int:
	return 1 if str(entry.get("kind", "")) == WITHDRAWN else int(entry.get("count", 0))


## "2 companies of pikemen" for the entry's kind (`kind_id`); "2 companies" without one.
static func companies(game: Game, entry: Dictionary, count: int) -> String:
	var def: UnitDef = null
	if game != null and game.defs != null and entry.has("kind_id"):
		def = game.defs.unit_def(int(entry["kind_id"]))
	return Words.units(count, def)


## "1 company of pikemen ready at Turin (5, 9)." (`entry`: an army_raised, or the sum of several).
static func ready_text(game: Game, entry: Dictionary, count: int) -> String:
	return "%s ready %s." % [companies(game, entry, count), Words.at(game, entry.get("hex", WorksView.NO_HEX) as Vector2i)]


## The line of a queue kind for its own country: {keyword, tone, text, hex, notify, floating}; {} for an entry with no hex.
## Only a lost queue notifies.
static func line(game: Game, entry: Dictionary) -> Dictionary:
	if not (entry.get("hex", null) is Vector2i):
		return {}
	var hex := entry["hex"] as Vector2i
	var kind := str(entry.get("kind", ""))
	var men := Words.number(int(entry.get("men", 0)))
	match kind:
		QUEUED:
			var paid := signed_cost(game, entry, -1)
			return _line("Queued", "plain", "You queued %s %s: %s, %s men." % [companies(game, entry, count_of(entry)),
				Words.at(game, hex), paid, men], hex, false)
		WITHDRAWN:
			var back := signed_cost(game, entry, 1)
			return _line("Withdrawn", "plain", "You withdrew %s %s: %s, %s men go home." % [companies(game, entry,
				count_of(entry)), Words.at(game, hex), back, men], hex, false)
		LOST:
			return _line("Queue lost", "bad", lost_text(game, entry), hex, true)
	return {}


## "Vercelli's queue was lost: 3 companies, 75 ducats, 3 iron; 1,500 men went home." (a hex with no name: "The queue at
## (3, 8) was lost: ..."). Men no hex could take are counted apart: "...; 1,300 men went home, 200 were lost."
static func lost_text(game: Game, entry: Dictionary) -> String:
	var hex := entry["hex"] as Vector2i
	var place := Improve.place_name(game, hex)
	var head := "%s's queue" % place if place != "" else "The queue at (%d, %d)" % [hex.x, hex.y]
	var parts := PackedStringArray([Words.plural(int(entry.get("count", 0)), "company", "companies"),
		Words.ducats(int(entry.get("ducats", 0)))])
	for good: Array in _goods(game, entry):
		parts.append(Words.loads(int(good[1]), str(good[0])))
	var lost := int(entry.get("lost", 0))
	var home := int(entry.get("men", 0)) - lost
	var men := PackedStringArray()
	if home > 0:
		men.append("%s went home" % Words.men(home))
	if lost > 0:
		men.append("%s were lost" % (Words.men(lost) if home <= 0 else Words.number(lost)))
	return "%s was lost: %s; %s." % [head, ", ".join(parts), ", ".join(men)]


## Why the queue of a settlement waits, in the words of section 8: "under siege", "an enemy army is here", "no room (8 of
## 8)" (the country's own companies on the hex of the stack limit); "" for a state that is no such wait.
static func waiting_words(game: Game, tag: StringName, hex: Vector2i, wait: StringName) -> String:
	match wait:
		Recruiting.WAIT_SIEGE:
			return "under siege"
		Recruiting.WAIT_ENEMY:
			return "an enemy army is here"
		Recruiting.WAIT_ROOM:
			return "no room (%d of %d)" % [Armies.units_at(game, tag, hex), Military.stack_limit(game, tag)]
	return ""


## "−25 ducats, −1 iron" (sign -1) or "+25 ducats, +1 iron" (sign 1): the entry's ducats, then its goods in id order (also
## the tile window's stepper, queue rows and toasts, QueueView).
static func signed_cost(game: Game, entry: Dictionary, way: int) -> String:
	var parts := PackedStringArray([Words.signed_ducats(way * int(entry.get("ducats", 0)))])
	for good: Array in _goods(game, entry):
		parts.append("%s %s" % [Words.signed(way * int(good[1])), str(good[0]).to_lower()])
	return ", ".join(parts)


## [[good name, loads], ...] of the entry's `goods` ({good key: loads}), in good id order, none with 0.
static func _goods(game: Game, entry: Dictionary) -> Array:
	var out: Array = []
	var held: Variant = entry.get("goods", null)
	if game == null or game.defs == null or not (held is Dictionary):
		return out
	for gid: int in game.defs.goods.size():
		var def := game.defs.good(gid)
		var loads := int((held as Dictionary).get(String(def.key), 0))
		if loads != 0:
			out.append([def.name, loads])
	return out


static func _line(keyword: String, tone: String, text: String, hex: Vector2i, notify: bool) -> Dictionary:
	return {"keyword": keyword, "tone": tone, "text": text, "hex": hex, "notify": notify, "floating": keyword}
