@warning_ignore_start("integer_division")
## The identity fixture of the fight's split (docs/architecture/battle-board-build-plan.md BB1): 500 varied battles, one a
## seed, and the digest of what each gave (frames, end, the luck state after it) on the unsplit Combat.fight. The war and
## unit numbers here are a FROZEN copy of the committed ones of 2026-11-30: never tune them, so that a later change of
## data/defs leaves the proof standing. This file reads neither data/defs nor CombatFixture. A new WarDef field that the
## fight reads gets its "off" value in war(). The stored digests are in combat_split_digests.gd.
class_name CombatSplitFixture
extends RefCounted

const SEEDS := 500
## The kinds of battle, by seed % SCENARIOS.
const SCENARIOS := 10
const OPEN := 0
const ROUGH := 1
const NARROW := 2
const WALLS := 3
const RIVER := 4
const UPHILL := 5
const WITHDRAW := 6
const FLEE := 7
const WIPE := 8
const CAP := 9
## The starting pairs of test_combat_bands.gd (pikemen a side), each on farmland and in woods.
const BAND_PAIRS: Array = [[3, 3], [4, 3], [6, 4], [4, 2], [6, 3]]
const BAND_WOODS_COVER := 350
## The four unit kinds as they were: [branch, full men, attack, defence, fire].
const UNITS: Array = [["infantry", 500, 4, 5, 0], ["missile", 500, 5, 2, 25], ["cavalry", 250, 6, 3, 0],
		["artillery", 100, 6, 1, 50]]


## One extra luck draw a day (before the first die), as a split that draws once more a day would make.
class ExtraDrawRng extends Rng:
	var dice := 0

	func randi_range(low: int, high: int) -> int:
		if low == 1 and high == 6:
			if dice % 2 == 0:
				super.randi_range(0, 1)
			dice += 1
		return super.randi_range(low, high)


## The frozen war: every number the fight and its ground read.
static func war() -> WarDef:
	var w := WarDef.new()
	var attack: Dictionary[StringName, PackedInt32Array] = {
		&"infantry": PackedInt32Array([1000, 1000, 1000]), &"missile": PackedInt32Array([1000, 900, 800]),
		&"cavalry": PackedInt32Array([1400, 700, 500]), &"artillery": PackedInt32Array([1000, 600, 2000])}
	var defence: Dictionary[StringName, PackedInt32Array] = {
		&"infantry": PackedInt32Array([1000, 1100, 1300]), &"missile": PackedInt32Array([800, 900, 900]),
		&"cavalry": PackedInt32Array([1000, 800, 800]), &"artillery": PackedInt32Array([500, 500, 800])}
	var dealt: Dictionary[StringName, int] = {&"attack": 1200, &"hold": 900, &"withdraw": 1000}
	var taken: Dictionary[StringName, int] = {&"attack": 1100, &"hold": 800, &"withdraw": 1000}
	w.fight_attack = attack
	w.fight_defence = defence
	w.stance_dealt = dealt
	w.stance_taken = taken
	w.shock_permille = 80
	w.backline_permille = 40
	w.flank_permille = 1250
	w.pikes_vs_horse_permille = 1250
	w.dice_permille = PackedInt32Array([700, 800, 900, 1100, 1200, 1400])
	w.hit_spread_permille = 500
	w.morale_per_loss = 5
	w.front_drain = 20
	w.reserve_drain = 30
	w.hunger_drain = 30
	w.reserve_shaken_permille = 500
	w.flank_morale = 100
	w.centre_shock = 250
	w.flee_morale = 100
	w.flee_pursuit_permille = 150
	w.flee_morale_left = 150
	w.withdraw_day = 2
	w.withdraw_pursuit_permille = 50
	w.withdraw_pursuit_attacker_permille = 100
	w.withdraw_morale = 250
	w.battle_days = 8
	w.wounded_share_permille = 500
	w.crossing_penalty_permille = 300
	w.uphill_penalty_permille = 50
	w.river_penalty_permille = 200
	w.relief_defence_add = PackedInt32Array([0, 0, 0, 50, 150, 300, 500])
	w.relief_rough_from = 3
	w.relief_narrow_from = 5
	w.relief_elevation = PackedInt32Array([0, 0, 0, 1, 1, 2, 2])
	w.rank_permille = PackedInt32Array([1000, 1100, 1200])
	w.rank_names = PackedStringArray(["", "Veteran", "Elite"])
	w.garrison_attack = 3
	w.garrison_defence = 3
	w.garrison_defence_per_level = 2
	w.castle_defence_permille = 250
	return w


## The battle of one seed (its kind is seed % SCENARIOS), a valid CombatInput. The same seed always gives the same input.
static func input(w: WarDef, seed_value: int) -> Dictionary:
	var pick := Rng.new()
	pick.seed_with(seed_value * 7919 + 17)
	var kind := seed_value % SCENARIOS
	# Mostly near-even armies of 1 to 8 companies, so that many battles last several days; some very uneven ones.
	var first := 1 + pick.randi_range(0, 7)
	var counts: Array = [first, clampi(first + pick.randi_range(-1, 1), 1, 8)]
	if pick.randi_range(0, 3) == 0:
		counts[1] = 1 + pick.randi_range(0, 7)
	if kind == FLEE:
		counts = [4 + pick.randi_range(0, 4), 1 + pick.randi_range(0, 2)]
	var fighters: Array = []
	var key := 1
	for side: int in 2:
		for i: int in int(counts[side]):
			fighters.append(_company(pick, kind, key, side))
			key += 1
	var cover := 0
	var rough := false
	var narrow := false
	var relief := 0
	var odds_key := "open"
	match kind:
		ROUGH:
			cover = 350
			rough = true
			odds_key = "woods"
		NARROW:
			cover = [0, 150, 250][pick.randi_range(0, 2)]
			rough = true
			narrow = pick.randi_range(0, 1) == 0
			relief = 5 + pick.randi_range(0, 1) if not narrow else pick.randi_range(0, 6)
			odds_key = "mountains"
		UPHILL:
			relief = 3 + pick.randi_range(0, 2)
			odds_key = "hills"
		WITHDRAW, FLEE, WIPE:
			cover = [0, 0, 350, 50][pick.randi_range(0, 3)]
			relief = pick.randi_range(0, 4)
	var retreat_att := pick.randi_range(0, 3) > 0
	var retreat_def := pick.randi_range(0, 2) > 0
	var stance_att := "attack"
	var stance_def := "hold"
	if kind == WITHDRAW:
		var who := pick.randi_range(0, 3)
		stance_def = "withdraw" if who != 1 else "hold"
		stance_att = "withdraw" if who == 1 or who == 2 else "attack"
		retreat_att = pick.randi_range(0, 4) > 0
		retreat_def = pick.randi_range(0, 4) > 0
	elif pick.randi_range(0, 7) == 0:
		stance_def = "withdraw"
	var out := {
		"attacker": "SAV", "defender": "MLO", "assault": false,
		"ground": Combat.make_ground(w, cover, rough, narrow, relief, odds_key),
		"crossing": kind == RIVER and pick.randi_range(0, 2) == 0,
		"uphill": kind == UPHILL or pick.randi_range(0, 9) == 0,
		"river": kind == RIVER or pick.randi_range(0, 9) == 0,
		"stance": {"att": stance_att, "def": stance_def},
		"can_retreat": {"att": retreat_att, "def": retreat_def},
		"fighters": fighters, "garrison": {},
	}
	if kind == WALLS:
		out["assault"] = true
		var level := 1 + pick.randi_range(0, 2)
		var men := 100 + pick.randi_range(0, 900)
		out["garrison"] = {"men": men, "full": 1200, "level": level, "morale": 500 + pick.randi_range(0, 500)}
		if pick.randi_range(0, 2) == 0:  # the garrison alone
			out["fighters"] = fighters.filter(func(f: Dictionary) -> bool: return int(f["side"]) == 0)
	return out


## One company of a kind of battle: a random unit with random men, morale, rank and hunger. WIPE: remnants of a few men
## against whole companies. CAP: slow companies (attack 1, defence 20) whose battle reaches the last day.
static func _company(pick: Rng, kind: int, key: int, side: int) -> Dictionary:
	var unit: Array = UNITS[0 if kind == OPEN and pick.randi_range(0, 1) == 0 else pick.randi_range(0, 3)]
	var full: int = unit[1]
	var men: int = full - pick.randi_range(0, full / 2) if pick.randi_range(0, 1) == 0 else full
	var morale: int = 1000 if pick.randi_range(0, 1) == 0 else 400 + pick.randi_range(0, 600)
	var rank: int = pick.randi_range(1, 2) if pick.randi_range(0, 3) == 0 else 0
	var hungry := pick.randi_range(0, 5) == 0
	var attack: int = unit[2]
	var defence: int = unit[3]
	var fire: int = unit[4]
	if kind == WIPE and (side == 1 or pick.randi_range(0, 2) == 0):
		men = 1 + pick.randi_range(0, 30)
		morale = 1000
	if kind == CAP:
		attack = 1
		defence = 20
		fire = 0
		morale = 1000
		men = full
		hungry = false
	return {
		"key": key, "side": side, "branch": unit[0], "men": men, "full": full, "attack": attack, "defence": defence,
		"fire": fire, "rank": rank, "morale": morale, "hungry": hungry,
	}


## A starting pair of the bands fixture: pikemen against pikemen, the attacker on Attack, the defender on Hold, no retreat.
static func band_input(w: WarDef, attackers: int, defenders: int, woods: bool) -> Dictionary:
	var fighters: Array = []
	for side: int in 2:
		var first := 1 if side == 0 else 10
		for i: int in (attackers if side == 0 else defenders):
			fighters.append({"key": first + i, "side": side, "branch": "infantry", "men": 500, "full": 500, "attack": 4,
				"defence": 5, "fire": 0, "rank": 0, "morale": 1000, "hungry": false})
	return {
		"attacker": "SAV", "defender": "MLO", "assault": false,
		"ground": Combat.make_ground(w, BAND_WOODS_COVER if woods else 0, woods, false, 0, "open"),
		"crossing": false, "uphill": false, "river": false,
		"stance": {"att": "attack", "def": "hold"}, "can_retreat": {"att": false, "def": false},
		"fighters": fighters, "garrison": {},
	}


## 64 bits (hex) of the sha-256 of a fight's frames, end and the luck state after it. The bytes keep the order of every
## key, and hold no text of a file, so line endings do not matter.
static func digest(out: Dictionary, luck_after: int) -> String:
	return _sha(var_to_bytes([out["frames"], out["end"], luck_after])).left(16)


## The digest of one seed's battle fought by Combat.fight with the given stream (a fresh one is seeded with the seed).
static func fight_digest(w: WarDef, seed_value: int, rng: Rng) -> String:
	rng.seed_with(seed_value)
	var out := Combat.fight(w, input(w, seed_value), rng)
	return digest(out, rng.get_state())


## One digest of a starting pair over the seeds 1 to SEEDS: of the digests of its fights, in seed order.
static func band_digest(w: WarDef, attackers: int, defenders: int, woods: bool) -> String:
	var battle := band_input(w, attackers, defenders, woods)
	var all := PackedStringArray()
	for seed_value: int in range(1, SEEDS + 1):
		var rng := Rng.new()
		rng.seed_with(seed_value)
		var out := Combat.fight(w, battle, rng)
		all.append(digest(out, rng.get_state()))
	return _sha(",".join(all).to_utf8_buffer()).left(16)


static func _sha(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()
