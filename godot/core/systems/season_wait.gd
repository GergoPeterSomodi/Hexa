## What a hosted End season holds (docs/architecture/battle-board-build-plan.md BB2, BB18): held in Game.season_wait from
## the season's beginning to its end, in memory only: never saved, never digested. The battles not yet fought stay in
## game.battles. Plain data: written only by SeasonBattles.
class_name SeasonWait
extends RefCounted

## The phase the season stopped in, until it goes on; &"" while it runs.
var phase: StringName = &""
## The battle of game.battles the season waits for, until it is fought; null otherwise.
var battle: Battle = null
## True from a stop until the stopped phase has flushed the occupation and refreshed the sight after its last battle.
var unflushed := false
## The battles walks left for the battles phase (BB18), until one is over and its hex has been looked at for a storm.
var deferred: Array[Battle] = []
