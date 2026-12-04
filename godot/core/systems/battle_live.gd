## The battle fought round by round (docs/architecture/battle-board-build-plan.md BB4; battle-board-build-spec.md R9, R10,
## R12 to R17, as the amendments of its head leave them). The player's own march or storm opens it instead of fighting it
## at once (WalkNow), only while the shell says it can host one (Game.hosts_battles). Nothing is fought or drawn at the
## opening: each battle_day fights one round, battle_auto the rest, and the last round settles the battle as one fought at
## once is (Battles.end_live). A hosted End season opens the player's battles the same way (SeasonBattles). While it is
## live, every other action, End season, Save and the developer's changes are refused (guard), so its luck draws follow
## one another on the world's stream and with default orders it is the battle Battles.fight_now fights. It is held in
## memory (LiveBattle): never saved, never digested. A replay opens it where the action log's record says `live`
## (Replay). The computer's side gives no order in this version. Integer maths; no engine calls; the only luck is the
## fight's.
class_name BattleLive
extends RefCounted

const OWNS: Array[String] = ["live_battle"]
const ACTION_DAY := "battle_day"
const ACTION_AUTO := "battle_auto"
## The only actions a live battle allows.
const ACTIONS: Array[String] = [ACTION_DAY, ACTION_AUTO]
## The guard's words, with the battle's name ("Finish the Battle of Cerano, 1481 first").
const HELD_WORDS := "Finish the %s first"
const NO_HEX := "no hex given"
const NO_BATTLE := "no battle is fought there"
const NOT_YOURS := "not your battle"
const NOT_LIVE := "that battle is not fought round by round"
## CombatOrders.NO_RETREAT with the place ("... from Cerano").
const FROM_WORDS := "%s from %s"


# --- the opening -----------------------------------------------------------------------------------------------------


## Whether a battle that a walk of `tag` opens now is fought round by round: the shell hosts battles, `tag` is the player's
## country (never in an AI-only game) and no battle is live.
static func hosts(game: Game, tag: StringName) -> bool:
	return game != null and game.hosts_battles and not game.ai_only and game.player != &"" and tag == game.player \
		and live(game) == null


## Makes a battle of game.battles the live one and emits battle_live. Nothing is fought or drawn. False (nothing changed)
## for a battle the fight cannot take: the caller fights it at once, which ends it as a draw.
static func open(game: Game, battle: Battle) -> bool:
	if game == null or battle == null or game.map == null or game.defs == null or game.defs.war == null:
		return false
	if not CombatInput.validate(game.defs.war, input_for(game, battle), game.defs.units.size()).is_empty():
		return false
	var held := LiveBattle.new()
	held.battle = battle
	game.live_battle = held
	game.emit({"kind": "battle_live", "tag": game.player, "hex": battle.hex,
		"witnesses": PackedStringArray([String(game.player)])})
	return true


# --- queries ---------------------------------------------------------------------------------------------------------


## The live battle, or null.
static func live(game: Game) -> Battle:
	return game.live_battle.battle if game != null and game.battle_held() else null


## "" when nothing waits, else the words that refuse whatever must wait: for the live battle's end, or for a stopped
## season to go on (SeasonBattles).
static func blocked(game: Game) -> String:
	var battle := live(game)
	return HELD_WORDS % battle.name if battle != null else SeasonBattles.blocked(game)


## Game's check of an action while a battle may be live: {ok, reason}. Only battle_day and battle_auto pass one.
static func guard(game: Game, action: String) -> Dictionary:
	var held := "" if ACTIONS.has(action) else blocked(game)
	return {"ok": held == "", "reason": held}


## Combat's input of a battle fought round by round: Battles.input_of, with `own_retreat` where a side can flee but has no
## hex of its own land to fall back to (an ordered Withdraw is then refused). With the key absent, the record of such a
## battle is that of one fought at once.
static func input_for(game: Game, battle: Battle) -> Dictionary:
	var out := Battles.input_of(game, battle)
	var can: Dictionary = out["can_retreat"]
	var own := {}
	for side: int in 2:
		var key := "att" if side == Battles.SIDE_ATTACKER else "def"
		var tag := battle.attacker if side == Battles.SIDE_ATTACKER else battle.defender
		var armies: Array[Army] = []
		for a: Army in Battles.armies_of(game, battle):
			if a.tag == tag:
				armies.append(a)
		own[key] = bool(can[key]) and BattleRetreat.has_own_spot(game, tag, armies, battle.hex)
	if own != can:
		out["own_retreat"] = own
	return out


## The record of the live battle as far as it is fought, for a view (spec R28): id -1, the input (the one the first round
## will take before it), the luck state before the first round, the frames and orders so far and an empty end. A new
## object and a copy of everything in it; reads only. Null with no live battle.
static func record_so_far(game: Game) -> BattleRecord:
	var battle := live(game)
	if battle == null:
		return null
	var held := game.live_battle
	var fought := held.state != null
	var orders: Array = held.state.orders_played if fought else []
	return BattleEnd.record_of(game, battle, held.input if fought else input_for(game, battle),
		{"frames": held.frames.duplicate(true), "end": {}, "orders": orders},
		held.luck_before if fought else game.luck.world.get_state(), -1)


# --- one round -------------------------------------------------------------------------------------------------------


## Fights the next round of the live battle with the player's orders (CombatOrders; {} the default): the one place a live
## round is fought. The first takes the input and the luck state. Emits battle_day; the last round settles the battle
## (battle_fought and battle_ended) and none is live after it. {day (the round fought), ended, record (its id once ended,
## else -1)}. Called with a live battle and orders its check allows.
static func play_day(game: Game, orders: Dictionary) -> Dictionary:
	var held := game.live_battle
	var battle := held.battle
	if held.state == null:
		held.input = input_for(game, battle)
		held.luck_before = game.luck.world.get_state()
		held.state = Combat.begin(game.defs.war, held.input, game.luck.world)
	var both: Array = [{}, {}]
	both[_side_of(battle, game.player)] = orders
	var frame := Combat.play_day(held.state, both)
	held.frames.append(frame)
	game.emit({"kind": "battle_day", "tag": battle.attacker, "hex": battle.hex, "others": [battle.defender],
		"day": held.state.day, "killed": PackedInt32Array(frame["killed"] as PackedInt32Array),
		"wounded": PackedInt32Array(frame["wounded"] as PackedInt32Array),
		"witnesses": BattleEnd.witnesses(game, battle.hex, battle.attacker, battle.defender)})
	var out := {"day": held.state.day, "ended": held.state.is_over(), "record": -1}
	if held.state.is_over():
		game.live_battle = null
		out["record"] = Battles.end_live(game, battle, held.input, Combat.result(held.state, held.frames), held.luck_before)
	return out


# --- the actions (Actions: battle_day, battle_auto) ------------------------------------------------------------------


## battle_day {hex, stance (absent, or "withdraw"), plan (absent, or one of BattlePlanDef.ALL), tag}: may the next round be
## fought so? {ok, reason}. Changes nothing.
static func day_check(game: Game, args: Dictionary) -> Dictionary:
	var verdict := _battle_check(game, args)
	if not bool(verdict["ok"]):
		return verdict
	var battle := live(game)
	var held := game.live_battle
	# Before the first round the check reads a state that is never fought, on a stream of its own.
	var st := held.state if held.state != null \
		else Combat.begin(game.defs.war, input_for(game, battle), Rng.new())
	var said := CombatOrders.check(st, _side_of(battle, game.player), _orders_of(args))
	if bool(said["ok"]):
		return said
	var reason := str(said["reason"])
	var place := Battles.place_name(game, battle.hex)
	if reason == CombatOrders.NO_RETREAT and place != "":
		reason = FROM_WORDS % [reason, place]
	return _refusal(reason)


## Fights one round: {ok, reason, day, ended, record} (see play_day).
static func battle_day(game: Game, args: Dictionary) -> Dictionary:
	var verdict := day_check(game, args)
	if not bool(verdict["ok"]):
		return verdict
	verdict.merge(play_day(game, _orders_of(args)))
	return verdict


## battle_auto {hex, tag}: may the rest of the battle be fought at once? {ok, reason}. Changes nothing.
static func auto_check(game: Game, args: Dictionary) -> Dictionary:
	return _battle_check(game, args)


## Fights every round left with default orders (it never withdraws the player's army): {ok, reason, day (the last),
## ended, record}.
static func battle_auto(game: Game, args: Dictionary) -> Dictionary:
	var verdict := auto_check(game, args)
	if not bool(verdict["ok"]):
		return verdict
	var battle := live(game)
	while live(game) == battle:
		verdict.merge(play_day(game, {}), true)
	return verdict


## The checks both actions share: a hex with a battle, the player's country on a side of it, and that battle the live one.
static func _battle_check(game: Game, args: Dictionary) -> Dictionary:
	var hex: Variant = args.get("hex", null)
	if not (hex is Vector2i):
		return _refusal(NO_HEX)
	var battle := Battles.at(game, hex as Vector2i)
	if battle == null:
		return _refusal(NO_BATTLE)
	var tag := StringName(str(args.get("tag", "")))
	if tag != game.player or (tag != battle.attacker and tag != battle.defender):
		return _refusal(NOT_YOURS)
	if live(game) != battle:
		return _refusal(NOT_LIVE)
	return {"ok": true, "reason": ""}


## The orders a battle_day names: {} with nothing given, else {stance} and/or {plan}.
static func _orders_of(args: Dictionary) -> Dictionary:
	return CombatOrders.normal({CombatOrders.STANCE: args.get("stance", null), CombatOrders.PLAN: args.get("plan", null)})


## The state the window reads the plans of the coming round from: the live fight, or for the look before round 1 a fight
## begun on a stream of its own (it is never fought). Changes nothing.
static func plan_state(game: Game) -> CombatState:
	var battle := live(game)
	if battle == null:
		return null
	var held := game.live_battle
	return held.state if held.state != null else Combat.begin(game.defs.war, input_for(game, battle), Rng.new())


static func _side_of(battle: Battle, tag: StringName) -> int:
	return Battles.SIDE_ATTACKER if tag == battle.attacker else Battles.SIDE_DEFENDER


static func _refusal(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
