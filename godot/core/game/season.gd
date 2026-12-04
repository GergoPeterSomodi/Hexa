## The season table (docs/architecture/m3-build-spec.md 4.2, 5.4): what happens, in order, when a season ends.
## M6's phases (m6-build-spec.md 4.10, D39): movement, supply, production, income, works, people, stats, calendar, then
## ready_units and vision in the new turn (5.0 R1). A milestone adds its rows where the spec's table puts them.
## M7 (m7-build-spec.md 4.13, thirteen): battles after movement, sieges after supply, war (the timer) after sieges and
## before production; ready_units refills, then recovers morale.
## Moves in the month (moves-build-spec.md R13, R40): ready_units also refills the move points and closes the season's moves
## (moved_from for the report, season_from cleared).
## The End-turn leg (R22a, GitHub issue 474, owner playtest 2026-11-27): march_on, after people and before stats, walks the
## standing marches that took no step in the movement phase one leg with the next season's points and rules
## (MovementPhase.next_leg, its battles fought there); ready_units keeps those points (Allowance.refill). So every End turn
## moves a marching army, after the season's supply and sieges, and the season's report, stats and battles show the leg.
## M8 (m8-build-spec.md 4.2, fourteen): ai_orders first, before movement; Game.orders (an OrdersHook, or null) gives the other
## countries' orders in it, in three calls the atomic and the sliced paths share (orders_begin, orders_step, orders_end).
## The muster step (docs/design/recruitment-queue.md 5.1, task RQ6), after march_on and before stats: the company in training
## of each settlement's queue counts down, and a ready one joins an army; the season's report and statistics then count it.
## A hosted season (BattleHook, SeasonBattles; battle-board-build-plan.md BB2): the battles and march_on phases stop before
## each of the player's battles the hook wants. run and resume then answer `waiting`; run_phase answers false. The caller
## fights the live battle (battle_day, battle_auto) and goes on with resume, or with run_phase of the same phase. The log
## says `hosted` on end_season, and gets a battle_wait record at each stop and a battle_go_on record at each way on.
## The armies' systems are called by reference (A14): a typed call from core/game into a system would make the two
## scripts need each other to parse.
class_name Season
extends RefCounted

const PHASES: Array[StringName] = [&"ai_orders", &"movement", &"battles", &"supply", &"sieges", &"war", &"production",
	&"income", &"works", &"people", &"march_on", &"muster", &"stats", &"calendar", &"ready_units", &"vision"]


## The log's record of a stop at a battle, {hex, name}, and of the stopped season going on.
const WAIT_RECORD := "battle_wait"
const GO_ON_RECORD := "battle_go_on"
const NO_WAIT := "no season waits at a battle"


## {ok, reason}: may the season end now? Not while a battle is live or a stopped season has not gone on (BattleLive).
static func end_check(game: Game) -> Dictionary:
	var held := str(BattleLive.blocked.call(game))
	if held != "":
		return {"ok": false, "reason": held}
	if game.has_countries() and game.player == &"" and not game.ai_only:
		return {"ok": false, "reason": "choose your country first"}
	return {"ok": true, "reason": ""}


## Begins the season: hosted or not (SeasonBattles.open), and the action log's end_season record.
static func begin(game: Game) -> void:
	var record := {"turn": game.turn, "action": "end_season", "args": {}}
	if bool(SeasonBattles.open.call(game)):
		record["hosted"] = true
	game.action_log.append(record)


## The hook's turn begins (nothing without a hook).
static func orders_begin(game: Game) -> void:
	if game.orders != null:
		game.orders.begin(game)


## One step of the hook's turn; true when the turn is over (always true without a hook).
static func orders_step(game: Game) -> bool:
	return game.orders == null or game.orders.step(game)


## The mark that ends the phase's records, in every game and every season (the replay's LogOrders reads up to it).
static func orders_end(game: Game) -> void:
	game.action_log.append({"turn": game.turn, "action": LogOrders.MARK, "args": {}})


## Runs a phase. False when a hosted season stops in it, at a battle that must be fought first; called again for the same
## phase once the battle is fought, it goes on where it stopped. While the season is stopped every other call is refused
## (false, nothing changed): this phase before its battle is fought, and every other phase.
static func run_phase(game: Game, phase: StringName) -> bool:
	var goes_on := bool(SeasonBattles.paused.call(game))
	if goes_on:
		if not bool(SeasonBattles.go_on.call(game, phase)):
			return false
		game.action_log.append({"turn": game.turn, "action": GO_ON_RECORD, "args": {}})
	var done := true
	match phase:
		&"ai_orders":
			orders_begin(game)
			while not orders_step(game):
				pass
			orders_end(game)
		&"movement":
			MovementPhase.season.call(game)
		&"battles":
			done = bool((Battles.fight_all if goes_on else Battles.season).call(game))
		&"supply":
			Supply.season.call(game)
		&"sieges":
			Sieges.season.call(game)
		&"war":
			Wars.season.call(game)
		&"production":
			EconomySeason.production(game)
		&"income":
			EconomySeason.income(game)
		&"works":
			Works.season(game)
		&"people":
			People.season(game)
		&"march_on":
			done = bool((Battles.fight_all if goes_on else MovementPhase.next_leg).call(game))
		&"muster":
			Recruiting.season.call(game)
		&"stats":
			Military.refill.call(game)  # the levy is part of the closed season: people equal people_end at the close
			StatsSystem.season(game)
		&"calendar":
			Calendar.season(game)
		&"ready_units":
			Armies.recover_morale.call(game)
			Allowance.refill.call(game)
			Armies.close_season.call(game)
		&"vision":
			Sight.season.call(game)
	if not done:
		var battle: Battle = SeasonBattles.pause.call(game, phase)
		game.action_log.append({"turn": game.turn, "action": WAIT_RECORD, "args": {"hex": battle.hex, "name": battle.name}})
		game.version += 1  # the views read the stopped game anew
	return done


## After the last phase. False, with nothing done, while the season is stopped at a battle: that must be fought and the
## season gone on with first.
static func finish(game: Game) -> bool:
	if bool(SeasonBattles.paused.call(game)):
		return false
	SeasonBattles.close.call(game)
	game.version += 1
	return true


## Checks, then ends the season: every phase in order. No drain (tools, tests and replay; Session drains). A hosted season
## may stop at a battle: {ok, reason, waiting: true}, to be gone on with by resume.
static func run(game: Game) -> Dictionary:
	var verdict := end_check(game)
	if not bool(verdict["ok"]):
		return verdict
	begin(game)
	return _from(game, 0, verdict)


## Goes on with a stopped season once its battle is fought, to its end or its next stop: as run. Refused (nothing changed)
## with no stopped season or while its battle is still to be fought.
static func resume(game: Game) -> Dictionary:
	if not bool(SeasonBattles.paused.call(game)):
		return {"ok": false, "reason": NO_WAIT}
	if SeasonBattles.waiting.call(game) != null:
		return {"ok": false, "reason": str(BattleLive.blocked.call(game))}
	return _from(game, PHASES.find(game.season_wait.phase), {"ok": true, "reason": ""})


static func _from(game: Game, first: int, verdict: Dictionary) -> Dictionary:
	for k: int in range(first, PHASES.size()):
		if not run_phase(game, PHASES[k]):
			verdict["waiting"] = true
			return verdict
	finish(game)
	return verdict
