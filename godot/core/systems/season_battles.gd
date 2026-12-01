## The End season that waits at the player's battles (docs/architecture/battle-board-build-plan.md BB2, BB18; spec R18 to
## R23 and R46, as the amendments at its head leave them). A season is hosted when it begins with a BattleHook on the game
## (Game.battle_hook), a player and no AI-only game. In a hosted season:
##   - the computer's march or storm at once into a battle with the player does not fight it: the battle waits for the
##     battles phase, in its hex order (WalkNow, BB18);
##   - each battle of the player's that the hook wants stops the season before it is decided (Battles.fight_all) and
##     becomes the live battle (BattleLive), fought with battle_day and battle_auto and settled as a battle of its phase;
##     Season.resume (or Season.run_phase of the stopped phase) then goes on, in the same order;
##   - from the stop until the season goes on, every other action, End season, Save and the developer's changes are
##     refused (BattleLive.blocked).
## A season that is not hosted has no wait object and reads nothing here. The only writer of game.season_wait. No luck of
## its own; no engine calls.
class_name SeasonBattles
extends RefCounted

const OWNS: Array[String] = ["season_wait"]
## The words that refuse whatever must wait while the stopped season's battle is over and it has not gone on.
const WAIT_WORDS := "wait for the season to end"


# --- the season's beginning and end (Season) -------------------------------------------------------------------------


## Begins a season: hosted or not, decided once here. True when hosted.
static func open(game: Game) -> bool:
	var hosted_now := game.battle_hook != null and game.player != &"" and not game.ai_only
	game.season_wait = SeasonWait.new() if hosted_now else null
	return hosted_now


## The season is over.
static func close(game: Game) -> void:
	game.season_wait = null


# --- queries ---------------------------------------------------------------------------------------------------------


## True during a hosted season.
static func hosted(game: Game) -> bool:
	return game != null and game.season_wait != null


## True while the season is stopped: from a battle it waits at until it goes on, the fought battle's end included.
static func paused(game: Game) -> bool:
	return hosted(game) and (game.season_wait.battle != null or game.season_wait.phase != &"")


## The battle the season waits for (the live battle), or null: none, or fought and the season not gone on yet.
static func waiting(game: Game) -> Battle:
	return game.season_wait.battle if hosted(game) else null


## The player's battles the stopped phase has still to fight, the waited one included (spec R47's N); 0 while the season
## is not stopped. A later phase's battles (the End-turn leg's) are not known yet.
static func count(game: Game) -> int:
	if not paused(game):
		return 0
	var n := 0
	for b: Battle in game.battles:
		if concerns(game, b):
			n += 1
	return n


## True for a battle the player is a side of.
static func concerns(game: Game, battle: Battle) -> bool:
	return game.player != &"" and (battle.attacker == game.player or battle.defender == game.player)


## True when a battle a walk has just opened must wait for the battles phase (BB18): a hosted season, the player a side.
static func defers(game: Game, battle: Battle) -> bool:
	return hosted(game) and concerns(game, battle)


## "" while the season is not stopped, else the words that refuse whatever must wait for it.
static func blocked(game: Game) -> String:
	return WAIT_WORDS if paused(game) else ""


## Whether a battle of a hosted season still stands as it was opened: its armies on its hex and, for an assault, the
## fortress still the defender's. A peace of others made between the computer's attack and the battles phase can send an
## army home or hand the land over; such a battle is not fought.
static func stands(game: Game, battle: Battle) -> bool:
	for a: Army in Battles.armies_of(game, battle):
		if a.hex != battle.hex:
			return false
	return not battle.assault or Occupation.controller_tag(game, battle.hex) == battle.defender


# --- the stop and the way on (Battles.fight_all, Battles.end_live, Season.run_phase) ---------------------------------


## Stops the season at a battle of game.battles that is about to be fought, when the player is a side and the hook wants
## it: it becomes the live battle. False (nothing changed): fight it now, a battle the fight cannot take included.
static func stop_at(game: Game, battle: Battle) -> bool:
	if not hosted(game) or not concerns(game, battle) or game.battle_hook == null \
			or not game.battle_hook.wants(game, battle):
		return false
	if not bool(BattleLive.open.call(game, battle)):
		return false
	game.season_wait.battle = battle
	game.season_wait.unflushed = true
	return true


## Notes the phase that stopped; returns the battle it waits at.
static func pause(game: Game, phase: StringName) -> Battle:
	game.season_wait.phase = phase
	return game.season_wait.battle


## The waited battle has ended. True when `battle` was it: it is settled as a battle of its phase.
static func release(game: Game, battle: Battle) -> bool:
	if waiting(game) != battle or battle == null:
		return false
	game.season_wait.battle = null
	return true


## Lets the stopped season go on with `phase`. False (nothing changed): another phase stopped it, or its battle is still
## being fought.
static func go_on(game: Game, phase: StringName) -> bool:
	if not paused(game) or game.season_wait.battle != null or game.season_wait.phase != phase:
		return false
	game.season_wait.phase = &""
	return true


## True when a battle the season waited at has been settled and the phase has not flushed and refreshed since.
static func owes_flush(game: Game) -> bool:
	return hosted(game) and game.season_wait.unflushed


static func flushed(game: Game) -> void:
	if hosted(game):
		game.season_wait.unflushed = false
