## What a battle fought round by round holds between its rounds (docs/architecture/battle-board-build-plan.md BB4): held in
## Game.live_battle, in memory only: never saved, never digested. The Battle itself stays in game.battles; the men, the
## armies and the luck stream are the game's and change only when the battle ends (the luck as each round is fought).
## Plain data: written only by BattleLive.
class_name LiveBattle
extends RefCounted

## The battle in game.battles that is being fought.
var battle: Battle = null
## The fight's input, taken at the first round's dawn ({} before it).
var input: Dictionary = {}
## The world's luck state before the first round (0 before it).
var luck_before: int = 0
## The fight's working state, drawing from the world's luck (null before the first round).
var state: CombatState = null
## One frame a round fought (BattleRecord.FRAME_KEYS).
var frames: Array[Dictionary] = []
