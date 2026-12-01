## The replay (docs/architecture/m3-build-spec.md 4.5, 5.4): the same game started again and the action log played in
## order. The same seed and the same log give the same digest. M8 (4.15): an end_season record plays the AI records after it
## through a LogOrders (no AI runs), and a watch record through Game.watch. It needs a whole log (a trimmed save's is not).
## BB4: a record marked `live` opened a battle fought round by round, so it is played with the game hosting battles and the
## battle_day and battle_auto records after it fight it; every other record is played with none hosted. A log that ends
## inside such a battle gives a game with that battle live. BB2: an end_season record marked `hosted` is played with a
## LogBattleHook, so the season stops where the log's battle_wait records say; the battle_day and battle_auto records fight
## each battle and a battle_go_on record goes on. A log that ends inside a stopped season gives the game stopped there
## (no hook is left on it).
class_name Replay
extends RefCounted


## The game after the log, or null when the scenario id is not in the definitions. Records that are refused are skipped
## (the digest then differs from the original's).
static func run(map: MapData, defs: GameDefs, scenario_id: String, seed_value: int, log: Array[Dictionary]) -> Game:
	var game: Game = null
	if scenario_id.is_empty():
		game = Game.new_game(map, seed_value, defs)
	else:
		var scenario := defs.scenario(scenario_id)
		if scenario == null:
			return null
		game = Game.new_scenario(map, defs, scenario, seed_value)
	var i := 0
	while i < log.size():
		var record := log[i]
		i += 1
		var action := str(record.get("action", ""))
		var args: Dictionary = record["args"] if record.get("args") is Dictionary else {}
		match action:
			"end_season":
				# M8 (4.15): the AI's records after it are played by a LogOrders, which resumes the replay after the mark.
				var orders := LogOrders.over(log, i)
				game.orders = orders
				var hosted: Variant = record.get("hosted")
				game.battle_hook = LogBattleHook.over(log, i) if hosted is bool and bool(hosted) else null
				Season.run(game)
				game.orders = null
				i = orders.index()
			"orders_done", Season.WAIT_RECORD:  # the replay's own season writes them again
				pass
			Season.GO_ON_RECORD:
				Season.resume(game)
			"watch":
				game.watch()
			"dev_money":
				game.dev_money(StringName(str(args.get("tag", ""))), int(args.get("amount", 0)))
			"dev_goods":
				game.dev_goods(StringName(str(args.get("tag", ""))), int(args.get("good", -1)), int(args.get("amount", 0)))
			"dev_people":
				game.dev_people(_hex(args.get("hex")), int(args.get("people", 0)))
			"dev_transfer":
				game.dev_transfer(_hexes(args.get("hexes")), int(args.get("to_id", 0)))
			"dev_barracks":
				game.dev_barracks(_hex(args.get("hex")))
			"dev_muster":
				game.dev_muster(_ints(args.get("ids")))
			_:
				var live: Variant = record.get("live")
				game.hosts_battles = live is bool and bool(live)
				game.act(action, args)
				game.hosts_battles = false
	if game != null:
		game.battle_hook = null
	return game


static func _hex(raw: Variant) -> Vector2i:
	return raw as Vector2i if raw is Vector2i else People.NO_HEX


static func _ints(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array or raw is PackedInt32Array:
		for item: Variant in raw:
			if typeof(item) == TYPE_INT or typeof(item) == TYPE_FLOAT:
				out.append(int(item))
	return out


static func _hexes(raw: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if raw is Array:
		for item: Variant in raw as Array:
			if item is Vector2i:
				out.append(item as Vector2i)
	return out
