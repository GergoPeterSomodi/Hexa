@warning_ignore_start("integer_division")
## The battle as a pure function (docs/architecture/m7-build-spec.md 4.6 and 5.3; battle-board-build-spec.md R1): begin
## makes the fight's state from the battle's input snapshot and the world's luck stream (the only draws: the dice and the
## hits), play_day fights one day with each side's orders (CombatOrders) and gives its frame, finish gives the end, and
## result the whole fight in the form a record is made from (frames, end, orders). fight(input, luck) is these with
## default orders: one frame a day and the end. replay(war, record) fights a saved
## battle again from its input, luck_before and orders, so a view or a test can check the frames. Battles builds the
## input and applies the end; this file never reads Game or an autoload. Pure.
class_name Combat
extends RefCounted

const OWNS: Array[String] = []
const GARRISON := CombatState.GARRISON
const EMPTY := CombatState.EMPTY
## The odds words run over this many permille (4.6).
const ODDS_UNIT := 1000


## The state of the battle described by input (CombatInput, validated by the caller) before its first day, drawing from rng
## (the world's luck) as its days are played. Nothing is drawn yet. The input is not changed.
static func begin(war: WarDef, input: Dictionary, rng: Rng) -> CombatState:
	return CombatInput.state(war, input, rng)


## Fights the next day with orders, [the attacker's, the defender's] (CombatOrders; {} or a missing one is the default; a
## refused one is as if not given), and returns the day's frame (BattleRecord.FRAME_KEYS). When the battle is over
## (st.is_over()) no day is fought, nothing is drawn and {} is returned. The one place a day is fought.
static func play_day(st: CombatState, orders: Array) -> Dictionary:
	if st.is_over():
		return {}
	for side: int in mini(orders.size(), 2):
		if orders[side] is Dictionary and not (orders[side] as Dictionary).is_empty():
			CombatOrders.give(st, side, orders[side] as Dictionary)
	st.day += 1
	if st.plans_on:
		CombatPlans.resolve_day(st)
	_day(st)
	return CombatDay.frame(st)


## The end of a battle that is over (BattleRecord.END_KEYS, with retreat, surrendered, returned, stormed and sacked left
## for Battles to fill). A battle that is not over has no end: it is refused with {}. Reads the state only.
static func finish(st: CombatState) -> Dictionary:
	if not st.over:
		return {}
	var men: Dictionary = {}
	var morale_out: Dictionary = {}
	var wounded: Dictionary = {}
	for f: Dictionary in st.fighters:
		var key: int = int(f["key"])
		men[key] = int(f["men"])
		morale_out[key] = int(f["morale"])
		wounded[key] = int(st.wounded_by_key.get(key, 0))
	var garrison: Dictionary = {}
	if st.has_fighter(GARRISON) and st.assault:
		garrison = {"men": int(st.fighter(GARRISON)["men"]), "morale": int(st.fighter(GARRISON)["morale"])}
	var loser_side: int = 1 - st.winner if st.winner >= 0 else 0
	var lost: Array = st.lost_whole.duplicate()
	lost.sort()
	return {
		"how": st.how, "cause": st.cause, "winner": st.winner, "loser": st.tags[loser_side], "days": st.day,
		"men": men, "morale": morale_out, "wounded": wounded,
		"killed": PackedInt32Array(st.killed_total), "wounded_total": PackedInt32Array(st.wounded_total),
		"lost_whole": PackedInt32Array(lost), "garrison": garrison, "retreat": {},
		"surrendered": PackedInt32Array(), "returned": {}, "stormed": false, "sacked": 0,
	}


## A fought battle as BattleEnd settles it and a record keeps it: {frames (as given, one a day), end (finish's),
## orders (a copy of those given, in the record's form)}. {} for a battle that is not over.
static func result(st: CombatState, frames: Array) -> Dictionary:
	if not st.over:
		return {}
	return {"frames": frames, "end": finish(st), "orders": st.orders_played.duplicate(true)}


## Fights the battle to its end with default orders. Returns result's {frames, end, orders (none)}. As begin, it takes a
## valid input.
static func fight(war: WarDef, input: Dictionary, rng: Rng) -> Dictionary:
	return _run(begin(war, input, rng), [])


## The days left of a battle, with the orders a record keeps ({day, side, orders}), then its result.
static func _run(st: CombatState, orders: Array) -> Dictionary:
	var frames: Array = []
	while not st.is_over():
		frames.append(play_day(st, orders_on(orders, st.day + 1)))
	return result(st, frames)


## [the attacker's, the defender's] orders of a day, from a list in the record's form ({day, side 0 or 1, orders}).
static func orders_on(list: Array, day: int) -> Array:
	var out: Array = [{}, {}]
	for entry: Dictionary in list:
		if int(entry["day"]) == day:
			out[int(entry["side"])] = entry["orders"]
	return out


## Fights a saved battle again from its input, its orders and luck_before (the world's luck state before its first day).
## The stream is set on a fresh Rng, so the game's own stream is not touched.
static func replay(war: WarDef, record: BattleRecord) -> Dictionary:
	var rng := Rng.new()
	rng.set_state(record.luck_before)
	return _run(begin(war, record.input, rng), record.orders)


## replay with what happened inside the days, for the battle window: {frames, end, hits: one entry a hit {day, phase,
## striker, target, base, striker_men, spread, men, factors (CombatHit.factors)}, dawns: one entry a day, the moment after
## the deploy (CombatDay.dawn_shot)}. The same fight as replay: tracing draws nothing and changes nothing. As fight, it takes
## a valid input (CombatInput.validate).
static func replay_traced(war: WarDef, record: BattleRecord) -> Dictionary:
	var rng := Rng.new()
	rng.set_state(record.luck_before)
	var st := begin(war, record.input, rng)
	st.tracing = true
	var out := _run(st, record.orders)
	out["hits"] = st.hits_traced
	out["dawns"] = st.dawns_traced
	return out


## replay_traced of the first `days` days of a record only, for the view of a battle still being fought (battle-board-
## build-spec.md R28 as its amendment of 2026-12-01): no later day is fought, so nothing of a coming round's luck is drawn
## or known. {frames, hits, dawns}. With `days` 0, `dawns` holds one moment, the line-up: both sides as day 1's deploy puts
## them, which draws nothing. The stream is a fresh Rng, as replay's.
static func trace_days(war: WarDef, record: BattleRecord, days: int) -> Dictionary:
	var rng := Rng.new()
	rng.set_state(record.luck_before)
	var st := begin(war, record.input, rng)
	st.tracing = true
	var frames: Array = []
	while frames.size() < days and not st.is_over():
		frames.append(play_day(st, orders_on(record.orders, st.day + 1)))
	if days <= 0:
		st.day = 1
		CombatDay.begin(st)
		CombatDay.deploy(st)
		st.dawns_traced.append(CombatDay.dawn_shot(st))
	return {"frames": frames, "hits": st.hits_traced, "dawns": st.dawns_traced}


static func _day(st: CombatState) -> void:
	CombatDay.begin(st)
	CombatDay.deploy(st)
	if st.tracing:
		st.dawns_traced.append(CombatDay.dawn_shot(st))
	st.rolls = PackedInt32Array([st.rng.randi_range(1, 6), st.rng.randi_range(1, 6)])
	CombatHit.fire(st)
	CombatHit.backline(st)
	CombatHit.shock(st)
	CombatHit.flanks(st)
	CombatDay.morale(st)
	CombatDay.finish(st)


## The ground of a hex for the battle (4.6): the cover's defence and its rough and narrow flags, the relief's additions and
## levels, and the odds key. The caller reads the terrain; this only adds the relief's share.
static func make_ground(war: WarDef, cover_defence: int, cover_rough: bool, cover_narrow: bool, relief: int,
		odds_key: String) -> Dictionary:
	var r: int = clampi(relief, 0, WarDef.RELIEF_LEVELS - 1)
	return {
		"defence": cover_defence + war.relief_defence_add[r],
		"relief": r,
		"rough": cover_rough or r >= war.relief_rough_from,
		"narrow": cover_narrow or r >= war.relief_narrow_from,
		"key": odds_key,
		"elevation": war.relief_elevation[r],
	}


## The strength of a company or a side for the odds (4.6): men x morale / 1,000.
static func odds_strength(men: int, morale: int) -> int:
	return men * morale / 1000


## A side's strength for the odds card: its companies by men x morale, and its garrison by its weight: with a field army of
## its side standing with it, garrison_odds_permille, else garrison_odds_alone[level]. Companies are {men, morale}.
static func odds_side(war: WarDef, companies: Array, garrison: Dictionary, with_field: bool) -> int:
	var total: int = 0
	for c: Variant in companies:
		var company: Dictionary = c
		total += odds_strength(int(company["men"]), int(company["morale"]))
	if not garrison.is_empty():
		var level: int = int(garrison["level"])
		var weight: int = war.garrison_odds_permille if with_field else int(war.garrison_odds_alone[clampi(level, 0, 3)])
		total += int(garrison["men"]) * weight / 1000
	return total


## The ratio of two strengths in permille: attack x 1,000 / defence (defence at least 1).
static func odds_ratio(attack: int, defence: int) -> int:
	return attack * ODDS_UNIT / maxi(defence, 1)


## The ground factor of the odds: the hex's key, 1,000 in an assault (the garrison's weight is in its men).
static func odds_factor(war: WarDef, ground_key: String, assault: bool) -> int:
	if assault:
		return ODDS_UNIT
	return int(war.odds_ground[StringName(ground_key)])


## The word of the odds for value (ratio x 1,000 / factor, in permille): the last band whose from is at most value.
static func odds_word(war: WarDef, value: int) -> String:
	var word: String = str(war.odds_words[0]["word"])
	for entry: Variant in war.odds_words:
		var band: Dictionary = entry
		if int(band["from"]) <= value:
			word = str(band["word"])
	return word


## The odds card's numbers for an attack and a defence strength on a ground key: ratio, factor, value and the word.
static func odds_card(war: WarDef, attack: int, defence: int, ground_key: String, assault: bool) -> Dictionary:
	var ratio: int = odds_ratio(attack, defence)
	var factor: int = odds_factor(war, ground_key, assault)
	var value: int = ratio * ODDS_UNIT / maxi(factor, 1)
	return {"ratio": ratio, "factor": factor, "value": value, "word": odds_word(war, value)}
