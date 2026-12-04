## The hit and the four phases that strike (docs/architecture/m7-build-spec.md 4.6): fire, back line, shock and flanks. Each
## phase works out its hits from the state at its start (hit and its values read only the state), then applies them together
## through apply(). Permille arithmetic in whole numbers, every division floored (GDScript int division). Pure.
@warning_ignore_start("integer_division")
class_name CombatHit
extends RefCounted

## The phases that strike (CombatState.phase while one runs).
const PHASE_FIRE := &"fire"
const PHASE_BACKLINE := &"backline"
const PHASE_SHOCK := &"shock"
const PHASE_FLANK := &"flank"
## What a factor of a hit multiplies (factors): the striker's attack, the target's defence (a defence above 1,000 lowers
## the hit), the hit itself, or the damage the target's side takes.
const ON_ATTACK := &"attack"
const ON_DEFENCE := &"defence"
const ON_HIT := &"hit"
const ON_TAKEN := &"taken"
## The factors of a branch's place in the fight tables (open ground, rough ground or walls): its attack there, and its
## defence there.
const FIT_KINDS: Dictionary = {"infantry": &"fit_foot", "missile": &"fit_shot", "cavalry": &"fit_horse",
		"artillery": &"fit_guns"}
const GUARD_KINDS: Dictionary = {"infantry": &"guard_foot", "missile": &"guard_shot", "cavalry": &"guard_horse",
		"artillery": &"guard_guns"}

## The fight column a side strikes in: the attacker is in an assault while the garrison fights, else open or rough.
static func strike_fight(st: CombatState, side: int) -> int:
	if side == CombatState.ATTACKER and st.garrison_fights():
		return 2
	return 1 if st.rough() else 0


## The fight column a side is struck in: the defender's companies in an assault meet the garrison column.
static func struck_fight(st: CombatState, side: int) -> int:
	if side == CombatState.DEFENDER and st.garrison_fights():
		return 2
	return 1 if st.rough() else 0


static func attack_value(war: WarDef, branch: String, fight: int, attack: int, rank: int) -> int:
	return attack * fit_attack(war, branch, fight) * war.rank_permille[rank] / 1000


## A branch's attack in a fight column (open, rough, assault), permille.
static func fit_attack(war: WarDef, branch: String, fight: int) -> int:
	var table: PackedInt32Array = war.fight_attack[StringName(branch)]
	return table[fight]


## A branch's defence in a fight column (open, rough, garrison), permille.
static func fit_defence(war: WarDef, branch: String, fight: int) -> int:
	var table: PackedInt32Array = war.fight_defence[StringName(branch)]
	return table[fight]


## The defence of a target company against a striker of branch striker_branch (4.6): the fight column, its rank, the ground
## (the defender's companies outside an assault), the castle (every defender's fighter in an assault) and the pikes.
static func defence_value(st: CombatState, target: Dictionary, striker_branch: String) -> int:
	var war := st.war
	var branch: String = str(target["branch"])
	var side: int = int(target["side"])
	var fit: int = fit_defence(war, branch, struck_fight(st, side))
	var dfn: int = int(target["defence"]) * fit * war.rank_permille[int(target["rank"])] / 1000
	dfn = dfn * castle_permille(st, side) / 1000
	dfn = dfn * cover_permille(st, side) / 1000
	dfn = dfn * pikes_defence_permille(war, branch, striker_branch) / 1000
	return maxi(dfn, 1)


## The walls' share of a side's defence: the defender's, per castle level, while the garrison fights; else 1,000.
static func castle_permille(st: CombatState, side: int) -> int:
	if side == CombatState.DEFENDER and st.garrison_fights() and st.castle_level > 0:
		return 1000 + st.war.castle_defence_permille * st.castle_level
	return 1000


## The ground's cover of a side's defence: the defender's, outside an assault's walls; else 1,000.
static func cover_permille(st: CombatState, side: int) -> int:
	if side == CombatState.DEFENDER and not st.garrison_fights():
		return 1000 + int(st.ground["defence"])
	return 1000


## An infantry company's defence against cavalry (pikes), else 1,000.
static func pikes_defence_permille(war: WarDef, branch: String, striker_branch: String) -> int:
	if branch == "infantry" and striker_branch == "cavalry":
		return war.pikes_vs_horse_permille
	return 1000


## What the extra of a hit is: &"flank", &"pikes" (an infantry company against cavalry) or &"" for none.
static func extra_kind(striker_branch: String, target_branch: String, flank: bool) -> StringName:
	if flank:
		return &"flank"
	if striker_branch == "infantry" and target_branch == "cavalry":
		return &"pikes"
	return &""


## The extra of a hit: a flank's, an infantry company's against cavalry (pikes), else 1,000.
static func extra_of(war: WarDef, striker_branch: String, target_branch: String, flank: bool) -> int:
	match extra_kind(striker_branch, target_branch, flank):
		&"flank":
			return war.flank_permille
		&"pikes":
			return war.pikes_vs_horse_permille
	return 1000


## The attacker's ground penalties: uphill all battle, a pass and a river on day 1 (multiplied). The defender has none.
static func ground_mult(st: CombatState, side: int) -> int:
	var g: int = 1000
	g = g * uphill_permille(st, side) / 1000
	g = g * crossing_permille(st, side) / 1000
	g = g * river_permille(st, side) / 1000
	return g


## The attacker's uphill penalty as a multiplier (all battle), else 1,000.
static func uphill_permille(st: CombatState, side: int) -> int:
	if side == CombatState.ATTACKER and st.uphill:
		return 1000 - st.war.uphill_penalty_permille
	return 1000


## The attacker's pass penalty as a multiplier (day 1), else 1,000.
static func crossing_permille(st: CombatState, side: int) -> int:
	if side == CombatState.ATTACKER and st.day == 1 and st.crossing:
		return 1000 - st.war.crossing_penalty_permille
	return 1000


## The attacker's river penalty as a multiplier (day 1), else 1,000.
static func river_permille(st: CombatState, side: int) -> int:
	if side == CombatState.ATTACKER and st.day == 1 and st.river:
		return 1000 - st.war.river_penalty_permille
	return 1000


## The multiplier of the hits of a company moved up today, else 1,000.
static func shaken_permille(st: CombatState, striker_key: int) -> int:
	return st.war.reserve_shaken_permille if st.shaken.has(striker_key) else 1000


## One hit in men (4.6): the target's full men times the base, the values, the men and the stances, the extra, the shaken
## and ground multipliers, the dice of the striker's side and one spread draw. Consumes one draw from the world stream.
static func hit(st: CombatState, striker_key: int, target_key: int, base: int, extra: int) -> int:
	var war := st.war
	var s: Dictionary = st.fighter(striker_key)
	var t: Dictionary = st.fighter(target_key)
	var ss: int = int(s["side"])
	var ts: int = int(t["side"])
	var branch_s: String = str(s["branch"])
	var att: int = attack_value(war, branch_s, strike_fight(st, ss), int(s["attack"]), int(s["rank"]))
	var dfn: int = defence_value(st, t, branch_s)
	var x: int = int(t["full"]) * base
	x = x * att / dfn
	x = x * int(s["men"]) / maxi(int(s["full"]), 1)
	x = x * int(war.stance_dealt[StringName(st.stance[ss])]) / 1000
	x = x * int(war.stance_taken[StringName(st.stance[ts])]) / 1000
	x = x * CombatPlans.taken_permille(st, ts) / 1000
	x = x * extra / 1000
	x = x * CombatPlans.hit_permille(st, ss, s) / 1000
	x = x * shaken_permille(st, striker_key) / 1000
	x = x * ground_mult(st, ss) / 1000
	x = x * int(war.dice_permille[st.rolls[ss] - 1]) / 1000
	var spread: int = st.rng.randi_range(1000 - war.hit_spread_permille, 1000 + war.hit_spread_permille)
	x = x * spread / 1000
	if st.tracing:
		st.hits_traced.append({"day": st.day, "phase": st.phase, "striker": striker_key, "target": target_key,
			"base": base, "striker_men": int(s["men"]), "spread": spread, "men": x / 1000,
			"factors": factors(st, striker_key, target_key, extra)})
	return x / 1000


## The named multipliers of a hit as the state stands, each {kind, side (whose it is: 0 attacker, 1 defender), on (ON_*),
## permille, fight (the fight column, for a fit)}; only those that change something (not 1,000). They are the hit's own:
## every multiplier of hit() but the men, the base values and the spread draw is read here through the same function hit()
## uses. A new rule that multiplies a hit gets its line here. Draws nothing.
static func factors(st: CombatState, striker_key: int, target_key: int, extra: int) -> Array[Dictionary]:
	var war := st.war
	var s: Dictionary = st.fighter(striker_key)
	var t: Dictionary = st.fighter(target_key)
	var ss: int = int(s["side"])
	var ts: int = int(t["side"])
	var bs: String = str(s["branch"])
	var bt: String = str(t["branch"])
	var sf: int = strike_fight(st, ss)
	var tf: int = struck_fight(st, ts)
	var out: Array[Dictionary] = []
	_factor(out, FIT_KINDS[bs], ss, ON_ATTACK, fit_attack(war, bs, sf), sf)
	_factor(out, _rank_kind(s), ss, ON_ATTACK, war.rank_permille[int(s["rank"])])
	_factor(out, GUARD_KINDS[bt], ts, ON_DEFENCE, fit_defence(war, bt, tf), tf)
	_factor(out, _rank_kind(t), ts, ON_DEFENCE, war.rank_permille[int(t["rank"])])
	_factor(out, &"walls", ts, ON_DEFENCE, castle_permille(st, ts))
	_factor(out, &"cover", ts, ON_DEFENCE, cover_permille(st, ts))
	_factor(out, &"pikes", ts, ON_DEFENCE, pikes_defence_permille(war, bt, bs))
	var kind: StringName = extra_kind(bs, bt, st.phase == PHASE_FLANK)
	if kind != &"":
		_factor(out, kind, ss, ON_HIT, extra)
	_factor(out, &"moved_up", ss, ON_HIT, shaken_permille(st, striker_key))
	_factor(out, &"uphill", ss, ON_HIT, uphill_permille(st, ss))
	_factor(out, &"crossing", ss, ON_HIT, crossing_permille(st, ss))
	_factor(out, &"river", ss, ON_HIT, river_permille(st, ss))
	_factor(out, &"stance", ss, ON_HIT, int(war.stance_dealt[StringName(st.stance[ss])]))
	_factor(out, &"stance_taken", ts, ON_TAKEN, int(war.stance_taken[StringName(st.stance[ts])]))
	for plan_hit: Dictionary in CombatPlans.hit_named(st, ss, s):
		_factor(out, plan_hit["kind"], ss, ON_HIT, int(plan_hit["permille"]))
	for plan_taken: Dictionary in CombatPlans.taken_named(st, ts):
		_factor(out, plan_taken["kind"], ts, ON_TAKEN, int(plan_taken["permille"]))
	_factor(out, &"die", ss, ON_HIT, int(war.dice_permille[st.rolls[ss] - 1]))
	return out


## The rank's factor kind of a fighter (rank 0 multiplies by 1,000 and is left out).
static func _rank_kind(f: Dictionary) -> StringName:
	return &"elite" if int(f["rank"]) >= 2 else &"veteran"


static func _factor(out: Array[Dictionary], kind: StringName, side: int, on: StringName, permille: int,
		fight: int = 0) -> void:
	if permille != 1000:
		out.append({"kind": kind, "side": side, "on": on, "permille": permille, "fight": fight})


## Applies hits, each [target key, men, wounded permille], in order: a hit never takes more than the target has left, the
## wounded share returns as wounded, the rest is killed, and a fighter at 0 men leaves its lane.
static func apply(st: CombatState, hits: Array) -> void:
	for h: Variant in hits:
		var hit_row: Array = h
		var key: int = int(hit_row[0])
		if not st.live(key):
			continue
		var f: Dictionary = st.fighter(key)
		var m: int = mini(int(hit_row[1]), int(f["men"]))
		if m <= 0:
			continue
		var w: int = m * int(hit_row[2]) / 1000
		var side: int = int(f["side"])
		f["men"] = int(f["men"]) - m
		st.lost_today[key] = int(st.lost_today.get(key, 0)) + m
		st.killed_day[side] += m - w
		st.killed_total[side] += m - w
		st.wounded_day[side] += w
		st.wounded_total[side] += w
		st.wounded_by_key[key] = int(st.wounded_by_key.get(key, 0)) + w
		if int(f["men"]) == 0:
			cull(st, key)


## A dead fighter leaves its lane and the routed list.
static func cull(st: CombatState, key: int) -> void:
	var side: int = st.side_of(key)
	var ln: Array = st.lanes[side]
	for lane: int in st.width:
		if int(ln[lane]) == key:
			ln[lane] = CombatState.EMPTY
	st.routed.erase(key)


## The enemy target of a shot at lane: the lane, else the first filled lane from the centre out; EMPTY when none.
static func target_at(st: CombatState, side: int, lane: int) -> int:
	var ln: Array = st.lanes[side]
	if int(ln[lane]) != CombatState.EMPTY:
		return int(ln[lane])
	for pick: int in st.order():
		if int(ln[pick]) != CombatState.EMPTY:
			return int(ln[pick])
	return CombatState.EMPTY


## Fire (4.6, W5): each ranged company in the reserve shoots. Bombards aim at the enemy centre; the k-th of a side's other
## ranged companies (crossbowmen) aims at the k-th lane from the centre out (round again past the last). An empty lane passes
## the shot to the first filled one from the centre out. The base is the company's fire permille.
static func fire(st: CombatState) -> void:
	st.phase = PHASE_FIRE
	var hits: Array = []
	for side: int in 2:
		var enemy: int = 1 - side
		var k: int = 0
		for key: int in st.reserve(side):
			var f: Dictionary = st.fighter(key)
			var fire_permille: int = int(f["fire"])
			if fire_permille <= 0:
				continue
			var target: int
			if str(f["branch"]) == "artillery":
				target = target_at(st, enemy, st.centre())
			else:
				target = target_at(st, enemy, st.order()[k % st.width])
				k += 1
			if target == CombatState.EMPTY:
				continue
			hits.append([target, hit(st, key, target, fire_permille, 1000), st.war.wounded_share_permille])
	apply(st, hits)


## Back line (4.6): a side whose centre is empty exposes its reserve; the enemy's reserve hits it at the back-line base.
static func backline(st: CombatState) -> void:
	st.phase = PHASE_BACKLINE
	var hits: Array = []
	for side: int in 2:
		var enemy: int = 1 - side
		if int((st.lanes[enemy] as Array)[st.centre()]) != CombatState.EMPTY:
			continue
		var exposed: Array = st.reserve(enemy)
		if exposed.is_empty():
			continue
		var strikers: Array = st.reserve(side)
		for i: int in strikers.size():
			var target: int = int(exposed[i % exposed.size()])
			hits.append([target, hit(st, int(strikers[i]), target, st.war.backline_permille, 1000), st.war.wounded_share_permille])
	apply(st, hits)


## Shock (4.6): each lane fights the same lane of the enemy, both ways at once.
static func shock(st: CombatState) -> void:
	st.phase = PHASE_SHOCK
	var hits: Array = []
	var war := st.war
	var att: Array = st.lanes[CombatState.ATTACKER]
	var dfn: Array = st.lanes[CombatState.DEFENDER]
	for lane: int in st.width:
		var a: int = int(att[lane])
		var d: int = int(dfn[lane])
		if a == CombatState.EMPTY or d == CombatState.EMPTY:
			continue
		var ba: String = str(st.fighter(a)["branch"])
		var bd: String = str(st.fighter(d)["branch"])
		var dmg_d: int = hit(st, a, d, war.shock_permille, extra_of(war, ba, bd, false))
		var dmg_a: int = hit(st, d, a, war.shock_permille, extra_of(war, bd, ba, false))
		hits.append([d, dmg_d, war.wounded_share_permille])
		hits.append([a, dmg_a, war.wounded_share_permille])
	apply(st, hits)


## Flanks (4.6, W4): an enemy company with nobody opposite, in any lane but the centre, strikes this side's centre, or else
## the filled lane nearest to its own (the lower index on a tie), at the flank bonus.
static func flanks(st: CombatState) -> void:
	st.phase = PHASE_FLANK
	var hits: Array = []
	var war := st.war
	for side: int in 2:
		var enemy: int = 1 - side
		for lane: int in st.width:
			if lane == st.centre():
				continue
			var runner: int = int((st.lanes[enemy] as Array)[lane])
			if runner == CombatState.EMPTY or int((st.lanes[side] as Array)[lane]) != CombatState.EMPTY:
				continue
			var where: int = nearest_filled(st, side, lane)
			if where < 0:
				continue
			var target: int = int((st.lanes[side] as Array)[where])
			var extra: int = extra_of(war, str(st.fighter(runner)["branch"]), str(st.fighter(target)["branch"]), true)
			hits.append([target, hit(st, runner, target, war.shock_permille, extra), war.wounded_share_permille])
	apply(st, hits)


## The lane a flank runner of `lane` strikes in: the centre when filled, else the nearest filled one; -1 when none stands.
static func nearest_filled(st: CombatState, side: int, lane: int) -> int:
	var ln: Array = st.lanes[side]
	var centre := st.centre()
	if int(ln[centre]) != CombatState.EMPTY:
		return centre
	var best: int = -1
	for i: int in st.width:
		if int(ln[i]) == CombatState.EMPTY:
			continue
		if best < 0 or absi(i - lane) < absi(best - lane):
			best = i
	return best
