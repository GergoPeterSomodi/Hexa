## Whether an End season waits at the player's battles (docs/architecture/battle-board-build-plan.md BB2; spec R19, R20). A
## season that begins with a hook on the game (Game.battle_hook), a player and no AI-only game is a hosted one
## (SeasonBattles): the computer's attacks on the player wait for the battles phase, and each battle of the player's that
## the hook wants stops the season to be fought with battle_day and battle_auto. The shell sets one; with none (the
## default) every battle is fought at once or in its phase. Set `automatic` to answer "fight all automatically": the
## battles not yet reached are then fought by the season itself. The replay's hook is LogBattleHook. Not saved, not
## digested.
class_name BattleHook
extends RefCounted

## True: no more battles are asked for; the season runs through (spec R47's Yes, and the setting `auto`).
var automatic := false


## Whether the season stops at this battle of the player's, asked once, just before the battle would be fought. Changes
## nothing in the game and draws no luck.
func wants(_game: Game, _battle: Battle) -> bool:
	return not automatic
