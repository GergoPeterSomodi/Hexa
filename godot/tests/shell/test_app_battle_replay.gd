## The moves before each battle of an End season (docs/architecture/battle-board-build-spec.md R44, the first REPLAY),
## through the real App in the ROOT window on a fixed clock: north Italy's 1480 game as Savoy, a computer whose only order is
## one march at once into a Savoyard army, and a standing march of Savoy's onto a Milanese army, so two battles wait in the
## battles phase. At each stop the moves so far are replayed first, the waited battle's attacker last and followed by the
## camera, and only then come the question (the first stop) and the window; the next stop and the season's replay show only
## what no replay showed; Space, the menu, a load, the main menu and the settings (instant, Fight automatically) behave.
## Planted faults (P): a window or question over the replay; the attacker standing on its hex while it walks; a walk played
## twice or never; the next battle's attacker shown before its stop; a replay that sticks after the menu, a load or Space.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const SAV := &"SAV"
const MLO := &"MLO"
const KEY := AutoBattlesAsk.SETTING
const FRAME_S := 1.0 / 60.0

var _app: App = null
var _old: Array = []
var _root_old: Array = []


func before_each() -> void:
	SimClock.reset()
	SimClock.step_s = FRAME_S
	var root := get_tree().root
	_root_old = [root.theme, root.content_scale_factor, root.content_scale_size, root.size, Engine.max_fps,
		get_tree().auto_accept_quit, Session.game]
	_old = [Session.save_dir, RunLock.path, Session.ai_enabled]
	Session.save_dir = "user://test_battle_replay_saves"
	RunLock.path = "user://test_battle_replay_running.lock"
	Session.ai_enabled = false
	Bindings.reset_defaults()


func after_each() -> void:
	SimClock.step_s = -1.0
	if _app != null:
		_app.free()
		_app = null
	get_tree().paused = false
	Session.end_game()
	for slot: String in SaveFile.SLOTS + SaveFile.AUTO_SLOTS:
		SaveFile.remove(slot, Session.save_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Session.save_dir))
	RunLock.clear()
	Session.save_dir = _old[0]
	RunLock.path = _old[1]
	Session.ai_enabled = _old[2]
	var root := get_tree().root
	root.theme = _root_old[0]
	root.content_scale_factor = _root_old[1]
	root.content_scale_size = _root_old[2]
	root.size = _root_old[3]
	Engine.max_fps = _root_old[4]
	get_tree().auto_accept_quit = _root_old[5]
	Session.game = _root_old[6]
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _frames(count: int = 3) -> void:
	for _i: int in count:
		SimClock.tick()
		await get_tree().process_frame


func _until(done: Callable, limit: int = 3000) -> bool:
	var frames := 0
	while not bool(done.call()) and frames < limit:
		SimClock.tick()
		await get_tree().process_frame
		frames += 1
	return bool(done.call())


func _up(answer: String = "ask", movement: String = "slow") -> bool:
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.use_run_lock = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=SAV", "--seed=1480"])
	var s := Settings.new("Windows", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("game/season_report", "off")
	s.set_value("graphics/season_change", "instant")
	s.set_value("game/movement", movement)
	s.set_value("game/confirm_moves", false)
	s.set_value("accessibility/reduce_motion", false)
	s.set_value(KEY, answer)
	_app.set_settings_override(s)
	get_tree().root.add_child(_app)
	var ready := await _until(func() -> bool:
		return _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting())
	assert_true(ready, "the game is up")
	await _frames()
	return ready


## Two battles for the season to come (as test_app_battle_wait): Savoy's army of front 0 marches on its enemy in the movement
## phase; the computer's one order sends the enemy of front 1 at once into Savoy's army. {} when the map gives no two fronts.
## {mine, mine_from, mine_at, theirs, theirs_at, from}.
func _arm() -> Dictionary:
	var fronts := AppFlowHelpers.two_fronts()
	assert_eq(fronts.size(), 2, "precondition: an enemy one walk from each army")
	if fronts.size() < 2:
		return {}
	var g := Session.game
	var marching := Armies.by_id(g, int(fronts[0][0]))
	assert_true(MovesFixture.standing(g, marching, fronts[0][1]), "a standing march onto the enemy")
	var held := Armies.by_id(g, int(fronts[1][0]))
	var attacker := Armies.at(g, fronts[1][1])[0]
	attacker.points = Allowance.full(g, attacker)
	var orders := SeasonWaitFixture.Orders.new()
	orders.list = [["march", {"army": attacker.id, "goal": held.hex, "tag": MLO}]]
	g.orders = orders
	var out := {"mine": marching.id, "mine_from": marching.hex, "mine_at": fronts[0][1], "theirs": attacker.id,
		"theirs_at": held.hex, "from": attacker.hex}
	g.version += 1
	_armies().sync()
	await _frames()
	return out


func _armies() -> MapArmies:
	return _app.map_scene().get_node("MapArmies") as MapArmies


func _flow() -> SeasonFlow:
	return _app.requests().flow


func _replay() -> MoveReplay:
	return _app.requests().replay


func _window() -> BattleWindow:
	return _app.requests().war.window()


func _top() -> Screen:
	return _app.stack().top()


func _top_id() -> StringName:
	return _top().screen_id if _top() != null else &""


func _key(keycode: Key, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = keycode
		ev.physical_keycode = keycode
		ev.shift_pressed = shift
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


func _press(action: StringName) -> void:
	var base := Bindings.events_for(action)[0] as InputEventKey
	for pressed: bool in [true, false]:
		var ev := base.duplicate() as InputEventKey
		ev.pressed = pressed
		get_tree().root.push_input(ev)
	await _frames(2)


func _end_season() -> void:
	await _until(func() -> bool: return SimClock.msec() >= _flow().guard_until, 600)
	await _key(KEY_SPACE)


## The replay before a battle is the one that runs.
func _stop_replay() -> bool:
	var up := await _until(func() -> bool: return _flow().stop_replaying(), 1500)
	assert_true(up, "a replay before the battle: state %d, top %s" % [_flow().state(), _top_id()])
	return up


func _question_up() -> AutoBattlesAsk:
	assert_true(await _until(func() -> bool: return _top() is AutoBattlesAsk, 1500), "the question: top %s" % _top_id())
	await _frames()
	return _top() as AutoBattlesAsk


func _live_window() -> BattleWindow:
	var up := await _until(func() -> bool:
		return _window() != null and _window().is_live() and _top() == _window(), 1500)
	assert_true(up, "the live window is up: top %s, state %d" % [_top_id(), _flow().state()])
	await _frames()
	return _window()


## Frames until the replay that runs ends, noting what it shows: {moving: army -> [[from, to]], waiting: army -> true,
## order: the armies in the order they first moved, ghosts: frames in which a foreign army stood on its hex as a token while
## its walker was drawn, early: the windows or questions seen over the replay}.
func _watch() -> Dictionary:
	var moving := {}
	var waiting := {}
	var order: Array = []
	var ghosts := 0
	var early := 0
	var game := Session.game
	var frames := 0
	while _flow().state() == SeasonFlow.State.REPLAY and frames < 3000:
		for pose: Dictionary in _replay().poses():
			var id := int(pose["army"])
			if pose["from"] == pose["to"]:
				waiting[id] = true
				continue
			var steps: Array = moving.get(id, [])
			var step := [pose["from"], pose["to"]]
			if not steps.has(step):
				steps.append(step)
			moving[id] = steps
			if not order.has(id):
				order.append(id)
		for pose: Dictionary in _replay().poses():
			var army := Armies.by_id(game, int(pose["army"]))
			if army != null and army.tag != SAV and bool(pose["shown"]):
				var token := _armies().tokens().token_at(army.hex, army.tag)
				if token != null and token.visible:
					ghosts += 1
		if _top() != null or _window() != null:
			early += 1
		await _frames(1)
		frames += 1
	return {"moving": moving, "waiting": waiting, "order": order, "ghosts": ghosts, "early": early}


## The armies a watched replay moved.
func _moved(watched: Dictionary) -> Array:
	return (watched["moving"] as Dictionary).keys()


## The army that attacks the battle `live`.
func first_army(live: Battle, s: Dictionary) -> int:
	return int(s["theirs"]) if live.attacker == MLO else int(s["mine"])


func _fight_out(window: BattleWindow) -> void:
	await _key(KEY_A, true)
	if _window() != null:
		window.done_button().pressed.emit()
	await _frames()


# ----- the replay before the question ---------------------------------------------------------------------------------------


func test_the_attack_is_walked_before_the_question_and_the_window() -> void:
	if not await _up("ask"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var game := Session.game
	var records := game.battle_records.size()
	var states: Array[int] = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end_season()
	if not await _stop_replay():
		return
	assert_true(Session.in_season() and Session.battle_wait(), "the season is stopped, not over")
	assert_eq([_app.stack().count(), _window(), game.battle_records.size(), game.live_battle.frames.size()],
		[0, null, records, 0], "P: a question or a window over the replay, or a battle decided before it")
	assert_true(_app.hud().busy_pill().text().contains("Space skips them"), "the pill says so: " + _app.hud().busy_pill().text())
	assert_true(_app.hud().busy_pill().text().contains(Calendar.date_text(game.turn, game.start_year)),
		"P: the pill names the season before")
	assert_true(_replay().active(), "the moves play")
	var watched := await _watch()
	assert_eq(watched["ghosts"], 0, "P: the attacker stands on its hex while it walks")
	assert_eq(watched["early"], 0, "P: a screen over the replay")
	assert_gt((watched["order"] as Array).size(), 0, "something walked")
	var live := BattleLive.live(game)
	var closing := int(s["theirs"]) if live.attacker == MLO else int(s["mine"])
	var other := int(s["mine"]) if live.attacker == MLO else int(s["theirs"])
	assert_eq((watched["order"] as Array).back(), closing, "the waited battle's attacker walks last")
	var steps := (watched["moving"] as Dictionary)[closing] as Array
	assert_eq((steps.back() as Array)[1], live.hex, "and onto the battle hex")
	assert_false((watched["moving"] as Dictionary).has(other), "P: the next battle's attacker walks before its stop")
	assert_eq(states, [SeasonFlow.State.RUNNING, SeasonFlow.State.BATTLE, SeasonFlow.State.REPLAY, SeasonFlow.State.BATTLE],
		"RUNNING, the stop, its replay, the stop again")
	var ask := await _question_up()
	assert_not_null(ask)
	assert_eq([_window(), _replay().active()], [null, false], "then the question")


func test_the_camera_follows_the_attacker_from_afar_and_ends_on_its_hex() -> void:
	if not await _up("ask"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var scene := _app.map_scene()
	var far := scene.view().centre_of(Vector2i(scene.view().hex_at(Vector2.ZERO).x, 2))
	scene.camera_rig().look_at(far, 1.0, true)
	await _frames(3)
	await _end_season()
	if not await _stop_replay():
		return
	var live := BattleLive.live(Session.game)
	assert_false(scene.view_hexes().has_point(live.hex), "precondition: the battle is out of view")
	await _watch()
	assert_true(scene.view_hexes().has_point(live.hex), "P: the camera did not follow the attacker to its hex")
	await _question_up()


func test_the_second_stop_plays_the_second_attacker_and_no_walk_plays_twice() -> void:
	if not await _up("ask"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var game := Session.game
	await _end_season()
	if not await _stop_replay():
		return
	var first := BattleLive.live(game)
	var first_army := int(s["theirs"]) if first.attacker == MLO else int(s["mine"])
	var second_army := int(s["mine"]) if first.attacker == MLO else int(s["theirs"])
	var second_from: Vector2i = s["from"] if second_army == int(s["theirs"]) else s["mine_from"]
	var second_at: Vector2i = s["theirs_at"] if second_army == int(s["theirs"]) else s["mine_at"]
	var walker := _armies().tokens().walker(second_army)
	assert_not_null(walker, "the army of the next battle waits where it set out")
	if walker != null:
		assert_eq(walker.position, _app.map_scene().view().centre_of(second_from), "P: it stands on its battle hex already")
	assert_true(_replay().held_sites().has(second_at), "its battle's site waits")
	var one := await _watch()
	var ask := await _question_up()
	ask.button_for(AutoBattlesAsk.NO).pressed.emit()
	var window := await _live_window()
	assert_eq(BattleLive.live(game), first)
	assert_not_null(_armies().tokens().walker(second_army), "P: the next attacker let go while the first battle is fought")
	assert_true(_replay().held_sites().has(second_at), "and its site still waits")
	await _fight_out(window)
	assert_true(await _stop_replay(), "the second stop plays its moves")
	var two := await _watch()
	assert_eq((two["order"] as Array).back(), second_army, "the second attacker walks last, onto its hex")
	assert_eq((((two["moving"] as Dictionary)[second_army] as Array).back() as Array)[1], second_at)
	assert_false((two["moving"] as Dictionary).has(first_army), "P: the first attacker walks again")
	assert_eq([two["ghosts"], two["early"], _replay().held_sites()], [0, 0, [] as Array[Vector2i]])
	assert_false(_top() is AutoBattlesAsk, "no second question")
	window = await _live_window()
	assert_ne(BattleLive.live(game), first)
	await _fight_out(window)
	assert_true(await _until(func() -> bool:
		return _flow().state() != SeasonFlow.State.BATTLE and _flow().state() != SeasonFlow.State.RUNNING, 1500))
	var three := {"moving": {}, "order": []}
	if _flow().state() == SeasonFlow.State.REPLAY:
		three = await _watch()
	var plays := {}  # "army from to" -> the replays that showed the step
	for run: Dictionary in [one, two, three]:
		for army: Variant in (run["moving"] as Dictionary):
			for step: Variant in ((run["moving"] as Dictionary)[army] as Array):
				var key := "%s %s %s" % [army, (step as Array)[0], (step as Array)[1]]
				plays[key] = int(plays.get(key, 0)) + 1
	for key: Variant in plays:
		assert_eq(plays[key], 1, "P: the step '%s' played in %d replays" % [key, plays[key]])
	assert_true((one["moving"] as Dictionary).has(first_army), "the first attacker walked at the first stop")
	assert_eq(Session.game.battle_records.size() >= 2, true)


func test_yes_after_the_first_replay_plays_the_rest_after_the_season() -> void:
	if not await _up("ask"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var game := Session.game
	var turn := game.turn
	var view := _app.map_scene()
	view.camera_rig().look_at(view.view().centre_of(Vector2i(6, 9)), 0.6, true)
	await _frames(3)
	await _end_season()
	if not await _stop_replay():
		return
	var first := BattleLive.live(game)
	var other := int(s["mine"]) if first.attacker == MLO else int(s["theirs"])
	var one := await _watch()
	assert_false((one["moving"] as Dictionary).has(other))
	var ask := await _question_up()
	ask.button_for(AutoBattlesAsk.YES).pressed.emit()
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.REPLAY, 1500),
		"the season goes on to its replay: %d" % _flow().state())
	assert_false(_flow().stop_replaying(), "the season's, not a stop's")
	assert_eq(game.turn, turn + 1)
	var rest := await _watch()
	assert_eq(_app.stack().count(), 0)
	assert_true((rest["moving"] as Dictionary).has(other), "P: the held walk is lost: it plays in the season's replay")
	assert_false((rest["moving"] as Dictionary).has(first_army(first, s)), "P: the first attacker walks again")
	await _until(func() -> bool: return _flow().state() == SeasonFlow.State.IDLE, 600)
	assert_eq(_flow().state(), SeasonFlow.State.IDLE)
	assert_eq(game.battle_records.size() >= 2, true, "both battles were fought")


# ----- skipping, the menu, a load -------------------------------------------------------------------------------------------


func test_space_skips_the_replay_and_a_second_press_answers_nothing() -> void:
	if not await _up("ask"):
		return
	if (await _arm()).is_empty():
		return
	var game := Session.game
	await _end_season()
	if not await _stop_replay():
		return
	await _frames(10)
	await _key(KEY_SPACE)
	assert_eq([_flow().state(), _replay().active(), _armies().tokens().walker_count() <= 1],
		[SeasonFlow.State.BATTLE, false, true], "the press skips the replay")
	await _key(KEY_SPACE)  # a double press
	assert_eq([_top_id(), game.battle_records.size(), BattleLive.live(game) != null],
		[&"", 0, true], "P: a second press answered the question or fought")
	var ask := await _question_up()
	assert_not_null(ask)
	assert_eq(game.battle_records.size(), 0, "nothing was decided")


func test_esc_and_the_end_plate_skip_it_too() -> void:
	if not await _up("ask"):
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	if not await _stop_replay():
		return
	await _frames(5)
	assert_false(_app.hud().date_end().end_button().disabled, "the End season plate is live to skip")
	_app.hud().date_end().end_button().pressed.emit()
	await _frames(2)
	assert_eq(_flow().state(), SeasonFlow.State.BATTLE, "the plate skipped the replay")
	await _question_up()
	_app.stack().top().finished.emit(AutoBattlesAsk.CANCEL)
	await _live_window()
	await _key(KEY_A, true)
	await _key(KEY_ESCAPE)
	if not await _stop_replay():
		return
	await _frames(5)
	await _key(KEY_ESCAPE)
	assert_eq(_flow().state(), SeasonFlow.State.BATTLE, "Esc skipped the second one")


func test_the_menu_and_help_work_over_the_replay_and_it_goes_on() -> void:
	if not await _up("ask"):
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	if not await _stop_replay():
		return
	await _frames(10)
	await _press(&"app_menu")
	assert_eq(_top_id(), &"pause_menu", "the menu opens over the replay")
	var pause := _top() as PauseMenu
	assert_true(pause.save_button().disabled, "Save waits")
	assert_eq(pause.save_button().reason_text(), "The moves are still playing", "P: the season's words for a replay")
	await _key(KEY_ESCAPE)
	await _key(KEY_F5)
	assert_true(AppFlowHelpers.has_toast(_app, "Could not save: The moves are still playing."), str(AppFlowHelpers.toasts(_app)))
	await _press(&"app_menu")
	pause = _top() as PauseMenu
	var before := _replay().poses().duplicate(true)
	await _frames(30)
	assert_eq(_replay().poses(), before, "P: the replay runs under the menu")
	await _key(KEY_ESCAPE)
	assert_eq(_top_id(), &"")
	assert_true(_flow().stop_replaying() or _flow().state() == SeasonFlow.State.BATTLE)
	var ask := await _question_up()
	assert_not_null(ask)
	assert_eq(_window(), null)


## Nothing of a wait is left: IDLE, no season, nothing on the stack, and End season plays a whole season.
func _assert_a_clean_season(words: String) -> void:
	await _frames(5)
	assert_eq([_flow().state(), Session.in_season(), BattleLive.blocked(Session.game), _app.stack().count(),
		_flow().question_pending(), _flow().window_held(), _replay().active(), _armies().tokens().walker_count(),
		_replay().held_sites()],
		[SeasonFlow.State.IDLE, false, "", 0, false, false, false, 0, [] as Array[Vector2i]],
		"P: %s: something is left of the replay" % words)
	assert_false(_app.hud().busy_pill().visible, "%s: no pill of the old season" % words)
	var turn := Session.game.turn
	Session.game.orders = null
	await _end_season()
	assert_true(await _until(func() -> bool:
		if _top() is AutoBattlesAsk:
			(_top() as AutoBattlesAsk).button_for(AutoBattlesAsk.YES).pressed.emit()
		return Session.game.turn == turn + 1 and not Session.in_season(), 1500),
		"P: %s: End season stays refused or stuck (state %d, top %s)" % [words, _flow().state(), _top_id()])
	assert_true(await _until(func() -> bool: return _flow().state() != SeasonFlow.State.RUNNING, 600))
	if _flow().state() == SeasonFlow.State.REPLAY:
		await _key(KEY_SPACE)
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.IDLE, 600))


func test_the_main_menu_from_the_replay_leaves_nothing_behind() -> void:
	if not await _up("ask"):
		return
	if (await _arm()).is_empty():
		return
	await _end_season()
	if not await _stop_replay():
		return
	await _press(&"app_menu")
	assert_eq(_top_id(), &"pause_menu")
	(_top() as PauseMenu).main_menu_button().pressed.emit()
	await _frames()
	if _top_id() == &"confirm":
		(_top() as Confirm).button_for(&"confirm").pressed.emit()
	assert_true(await _until(func() -> bool: return Session.game == null and _top_id() == &"main_menu"))
	await _frames(10)
	assert_eq([_app.stack().count(), _flow().state(), Session.in_season(), _flow().window_held(), _replay().active()],
		[1, SeasonFlow.State.IDLE, false, false, false], "P: something over the main menu")
	_app.context().request(&"new_game", {"scenario": "north_italy_1480", "seed": 1480, "country": SAV})
	assert_true(await _until(func() -> bool:
		return _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting()), "a new game")
	await _frames()
	await _assert_a_clean_season("after the menu from the replay")


func test_a_load_from_the_replay_leaves_nothing_behind() -> void:
	if not await _up("ask"):
		return
	await _key(KEY_F5)
	assert_true(await _until(func() -> bool: return Session.current_slot == SaveRows.QUICK_SLOT), "a save before")
	var saved := Session.game.digest()
	if (await _arm()).is_empty():
		return
	var game := Session.game
	await _end_season()
	if not await _stop_replay():
		return
	await _key(KEY_F9)
	if _top_id() == &"confirm":
		(_top() as Confirm).button_for(&"confirm").pressed.emit()
	assert_true(await _until(func() -> bool:
		return Session.game != game and _app.stack().count() == 0 and not _app.is_starting() \
			and _app.map_scene() != null and not _app.map_scene().is_loading()), "the load works")
	await _frames(10)
	assert_eq(Session.game.digest(), saved, "the saved game")
	await _assert_a_clean_season("after a load from the replay")


# ----- the settings -----------------------------------------------------------------------------------------------------------


func test_the_setting_auto_never_stops_to_replay_and_the_end_replay_shows_all() -> void:
	if not await _up("auto"):
		return
	var s := await _arm()
	if s.is_empty():
		return
	var game := Session.game
	var turn := game.turn
	var scene := _app.map_scene()
	scene.camera_rig().look_at(scene.view().centre_of(Vector2i(6, 9)), 0.6, true)
	await _frames(3)
	var states: Array[int] = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end_season()
	assert_true(await _until(func() -> bool: return _flow().state() == SeasonFlow.State.REPLAY, 1500))
	assert_false(_flow().stop_replaying())
	assert_eq(game.turn, turn + 1, "the season is over")
	var watched := await _watch()
	assert_eq([states.has(SeasonFlow.State.BATTLE), states.count(SeasonFlow.State.REPLAY)], [false, 1], "one replay, at the end")
	assert_true((watched["moving"] as Dictionary).has(int(s["theirs"])) or (watched["moving"] as Dictionary).has(int(s["mine"])),
		"the end replay shows the walks")


func test_the_instant_speed_plays_no_replay_at_the_stop() -> void:
	if not await _up("ask", "instant"):
		return
	if (await _arm()).is_empty():
		return
	var states: Array[int] = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end_season()
	var ask := await _question_up()
	assert_not_null(ask)
	assert_false(states.has(SeasonFlow.State.REPLAY), "P: a replay at the instant speed")
	assert_eq(_armies().tokens().walker_count(), 0, "no walker held back")


func test_reduce_motion_plays_no_replay_at_the_stop() -> void:
	if not await _up("ask"):
		return
	if (await _arm()).is_empty():
		return
	_app.settings().set_value("accessibility/reduce_motion", true)
	var states: Array[int] = []
	_flow().state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end_season()
	await _question_up()
	assert_false(states.has(SeasonFlow.State.REPLAY))
