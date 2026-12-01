## The number of the End season battle question (docs/architecture/moves-build-spec.md R74, D40; battle-board-build-spec.md
## R47): how many of the viewer's battles wait in the season's stopped phase. Pure core/views/ code: it reads, draws no
## luck and writes nothing.
class_name BattlesAtEnd
extends RefCounted


## The viewer's battles that the stopped season has still to fight, the waited one included (SeasonBattles.count); 0 while
## no season waits at a battle, and for anyone but the player. A later phase's battles are not known yet.
static func count(game: Game, viewer: StringName) -> int:
	if game == null or viewer == &"" or viewer != game.player:
		return 0
	return SeasonBattles.count(game)
