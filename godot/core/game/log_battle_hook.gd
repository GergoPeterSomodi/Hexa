## The replay's battle hook (docs/architecture/battle-board-build-plan.md BB2; spec R23): wants the battles a logged
## season stopped at, so a replay stops where the game did and the log's battle_day and battle_auto records fight them.
## Built over the log and the index just after a hosted end_season record: it reads the battle_wait records up to the
## next end_season, in their order, each naming its battle (a name is given once in a game).
class_name LogBattleHook
extends "res://core/game/battle_hook.gd"

const SEASON := "end_season"
const WAIT := "battle_wait"

var _names: PackedStringArray = []


static func over(log: Array[Dictionary], from_index: int) -> LogBattleHook:
	var out := LogBattleHook.new()
	for i: int in range(maxi(from_index, 0), log.size()):
		var action := str(log[i].get("action", ""))
		if action == SEASON:
			break
		if action == WAIT and log[i].get("args") is Dictionary:
			out._names.append(str((log[i]["args"] as Dictionary).get("name", "")))
	return out


func wants(_game: Game, battle: Battle) -> bool:
	if _names.is_empty() or _names[0] != battle.name:
		return false
	_names.remove_at(0)
	return true
