## The End season battle prompt and the flow's wait (docs/architecture/moves-build-spec.md R74, D40;
## battle-board-build-plan.md BB7; battle-board-build-spec.md R44, R47): a SeasonFlow on the harness's stack with a fake
## battle window, over a season in which two standing marches of Savoy's reach Milanese armies. The season stops before the
## first battle is decided and asks once: Yes fights them all, No and Esc leave each to the window, the box keeps the
## answer as game/battles_at_end, and the Options row sets it back. The prompt itself writes a setting and nothing else.
## Planted faults (P): a prompt with no battle; a prompt with the setting auto or board; a second prompt in one season; a
## box that keeps nothing; a prompt that acts on the game; a season that goes on under its battle or its result card; a
## question that outlives its flow's season.
extends GutTest

const SETTLE_FRAMES := 5000
const KEY := AutoBattlesAsk.SETTING
const SAV := MovesFixture.SAVOY

var _harness: UIHarness = null
var _flow: SeasonFlow = null
var _asked: Array[AutoBattlesAsk] = []
var _answers: Array[StringName] = []
var _window_up := false
var _free := true
var _now: int = 1000
var _temp: String = ""
var _prev_game: Game = null
var _prev_unsaved: int = 0
var _prev_ai: bool = true


func before_each() -> void:
	_prev_game = Session.game
	_prev_unsaved = Session.unsaved_actions
	_prev_ai = Session.ai_enabled
	Bindings.reset_defaults()
	_asked = []
	_answers = []
	_window_up = false
	_free = true
	_now = 1000
	_temp = ""
	_harness = UIHarness.new()  # turns Session.ai_enabled off
	_harness.settings.set_value("accessibility/reduce_motion", true)
	_harness.settings.set_value("game/season_report", "off")
	_harness.mount(self)
	_harness.stack.theme = KitTheme.load_for(1.0)
	_flow = _make_flow()


func after_each() -> void:
	if _harness != null and _harness.stack != null:
		_harness.stack.clear()
	_harness = null
	_flow = null
	Session.end_game()
	Session.game = _prev_game
	Session.unsaved_actions = _prev_unsaved
	Session.ai_enabled = _prev_ai
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)
	if not _temp.is_empty() and FileAccess.file_exists(_temp):
		DirAccess.remove_absolute(_temp)


## A game whose next season has `battles` battles of Savoy's: standing marches that arrive in the movement phase.
func _battles(battles: int = 2) -> Game:
	var kinds: Array[StringName] = []
	for i: int in battles:
		kinds.append(SAV)
	var g := SeasonWaitFixture.field(kinds)["game"] as Game
	Session.start_game(g)
	return g


## A flow on the harness's stack and settings, with a window the test puts up and takes down.
func _make_flow() -> SeasonFlow:
	var flow := SeasonFlow.new()
	flow.settings = _harness.settings
	flow.clock = func() -> int: return _now
	flow.battle_window_up = func() -> bool: return _window_up
	flow.screen_free = func() -> bool: return _free
	flow.push_ask = func(screen: Screen) -> void:
		var ask := screen as AutoBattlesAsk
		ask.answered.connect(func(choice: StringName) -> void: _answers.append(choice))
		_asked.append(ask)
		_harness.stack.push(screen)
	add_child_autofree(flow)
	return flow


## Waits until the flow leaves RUNNING.
func _settle() -> void:
	var frames := 0
	while _flow.state() == SeasonFlow.State.RUNNING and frames < SETTLE_FRAMES:
		await get_tree().process_frame
		frames += 1
	assert_ne(_flow.state(), SeasonFlow.State.RUNNING, "the flow settles within %d frames" % SETTLE_FRAMES)


## End season, to the first stop or the season's end.
func _end() -> void:
	_now += 1000
	assert_true(_flow.request_end(), "the season begins")
	await _settle()


func _frames(count: int = 3) -> void:
	for _i: int in count:
		await get_tree().process_frame


## What the prompt must not touch: the game's digest, its version, its action log and the actions not yet saved.
func _state() -> Array:
	var g := Session.game
	return [g.digest(), g.version, g.turn, g.action_log.duplicate(true), Session.unsaved_actions]


## The waited battle fought through Session, as the window does it.
func _fight() -> void:
	var battle := BattleLive.live(Session.game)
	assert_not_null(battle)
	if battle != null:
		assert_true(bool(Session.act("battle_auto", {"hex": battle.hex})["ok"]))


# ----- the count ------------------------------------------------------------------------------------------------------------


func test_the_count_is_the_viewers_battles_of_the_stopped_phase() -> void:
	var g := _battles(2)
	assert_eq(BattlesAtEnd.count(g, SAV), 0, "P: a battle to ask about before the season")
	await _end()
	assert_eq([BattlesAtEnd.count(g, SAV), BattlesAtEnd.count(g, MovesFixture.MILAN), BattlesAtEnd.count(g, &""),
		BattlesAtEnd.count(null, SAV)], [2, 0, 0, 0], "P: a count for another country")


func test_a_season_with_no_battle_asks_nothing() -> void:
	assert_eq(Session.new_scenario("north_italy_1480", 1480), "")
	assert_true(bool(Session.act("choose_country", {"tag": &"GEN"}).get("ok", false)))
	await _end()
	assert_eq([_asked.size(), _flow.state(), Session.game.turn], [0, SeasonFlow.State.IDLE, 2])


func test_wanted_needs_a_battle_and_the_setting_ask() -> void:
	var s := Settings.new("Windows", false)
	assert_false(AutoBattlesAsk.wanted(s, 0), "no battle")
	assert_true(AutoBattlesAsk.wanted(s, 1))
	assert_true(AutoBattlesAsk.wanted(s, 3))
	assert_true(AutoBattlesAsk.wanted(null, 3))
	for value: String in ["auto", "board"]:
		assert_true(s.set_value(KEY, value))
		assert_false(AutoBattlesAsk.wanted(s, 3), "answered: " + value)


# ----- the question ---------------------------------------------------------------------------------------------------------


func test_the_question_comes_at_the_first_stop_before_anything_is_decided() -> void:
	assert_eq(AutoBattlesAsk.question(1), "Fight your battle automatically?")
	assert_eq(AutoBattlesAsk.question(3), "Fight your 3 battles automatically?")
	var g := _battles(2)
	var turn := g.turn
	await _end()
	assert_eq([_flow.state(), g.turn, g.battle_records.size(), Session.in_season(), Session.battle_to_fight()],
		[SeasonFlow.State.BATTLE, turn, 0, true, true], "P: a battle decided before the question")
	assert_eq(g.live_battle.frames.size(), 0)
	assert_eq(_asked.size(), 1)
	if _asked.is_empty():
		return
	var ask := _asked[0]
	var before := _state()
	await _frames(5)
	assert_eq(_harness.stack.top(), ask)
	assert_eq([ask.screen_id, ask.kind, ask.menu_over], [&"auto_battles_ask", Screen.Kind.MODAL, true])
	assert_eq(ask.sheet().title, "Fight your 2 battles automatically?")
	assert_eq(ask.button_for(AutoBattlesAsk.YES).text, "Yes, fight automatically")
	assert_eq(ask.button_for(AutoBattlesAsk.NO).text, "No, I will play them")
	assert_eq(ask.box().text, "Don't ask again")
	assert_false(ask.box().button_pressed, "the box starts unticked")
	assert_true(ask.box().is_visible_in_tree())
	assert_eq(_harness.viewport.gui_get_focus_owner(), ask.button_for(AutoBattlesAsk.NO), "No has the focus")
	assert_false(_flow.request_end(), "a second End season is refused")
	assert_eq(_asked.size(), 1, "and asks no second question")
	assert_eq(_state(), before, "P: the prompt acted on the game")


func test_yes_fights_them_all_and_the_season_goes_on() -> void:
	var g := _battles(2)
	var turn := g.turn
	await _end()
	_asked[0].button_for(AutoBattlesAsk.YES).pressed.emit()
	assert_eq([g.battle_records.size(), Session.battle_to_fight()], [1, false], "the waited battle is fought at once")
	await _frames(2)
	await _settle()
	assert_eq([_flow.state(), g.turn, g.battle_records.size(), _asked.size(), _harness.stack.count()],
		[SeasonFlow.State.IDLE, turn + 1, 2, 1, 0])
	assert_eq(_harness.settings.get_value(KEY), "ask", "no box, nothing kept")
	assert_eq(g.action_log.filter(func(r: Dictionary) -> bool: return r["action"] == "battle_auto").size(), 1,
		"the rest are fought by the season")


## Yes fights the battles the season of the setting auto fights.
func test_the_asked_season_equals_the_automatic_one() -> void:
	var g := _battles(2)
	assert_true(_harness.settings.set_value(KEY, "auto"))
	await _end()
	var auto := g.digest()
	assert_true(_harness.settings.set_value(KEY, "ask"))
	g = _battles(2)
	await _end()
	_asked[0].button_for(AutoBattlesAsk.YES).pressed.emit()
	await _frames(2)
	await _settle()
	assert_eq(g.digest(), auto)


func test_no_leaves_each_battle_to_the_window_and_asks_once() -> void:
	var g := _battles(2)
	var turn := g.turn
	await _end()
	_window_up = true  # the App opens the window once the question has gone
	_asked[0].button_for(AutoBattlesAsk.NO).pressed.emit()
	await _frames(5)
	assert_eq([_flow.state(), g.battle_records.size(), g.turn, _harness.stack.count()],
		[SeasonFlow.State.BATTLE, 0, turn, 0], "P: a battle fought by No")
	var first := BattleLive.live(g)
	_fight()
	await _frames(5)
	assert_eq([_flow.state(), g.turn], [SeasonFlow.State.BATTLE, turn], "P: the season goes on under the result card")
	_window_up = false
	await _frames(2)
	await _settle()
	assert_eq([_flow.state(), g.battle_records.size(), _asked.size()], [SeasonFlow.State.BATTLE, 1, 1],
		"P: a second question in one season")
	assert_ne(BattleLive.live(g), first)
	assert_eq(BattlesAtEnd.count(g, SAV), 1)
	_fight()
	await _frames(2)
	await _settle()
	assert_eq([_flow.state(), g.turn, g.battle_records.size()], [SeasonFlow.State.IDLE, turn + 1, 2])
	assert_eq(_harness.settings.get_value(KEY), "ask")


func test_the_next_season_asks_again_without_the_box() -> void:
	for season: int in 2:
		_battles(1)
		await _end()
		assert_eq(_asked.size(), season + 1)
		_asked[season].button_for(AutoBattlesAsk.YES).pressed.emit()
		await _frames(2)
		await _settle()


func test_yes_with_the_box_keeps_auto_and_stops_no_more() -> void:
	await _check_the_box_keeps(AutoBattlesAsk.YES, "auto")
	var g := _battles(2)
	await _end()
	assert_eq([_flow.state(), g.battle_records.size(), _asked.size()], [SeasonFlow.State.IDLE, 2, 1])


func test_no_with_the_box_keeps_board_and_asks_no_more() -> void:
	await _check_the_box_keeps(AutoBattlesAsk.NO, "board")
	var g := _battles(2)
	await _end()
	assert_eq([_flow.state(), g.battle_records.size(), _asked.size()], [SeasonFlow.State.BATTLE, 0, 1],
		"P: a prompt shown with the setting board")


func _check_the_box_keeps(choice: StringName, kept: String) -> void:
	_battles(1)
	await _end()
	var ask := _asked[0]
	ask.box().button_pressed = true
	assert_eq(_harness.settings.get_value(KEY), "ask", "the box alone keeps nothing")
	ask.button_for(choice).pressed.emit()
	assert_eq(_harness.settings.get_value(KEY), kept, "P: a box that keeps nothing")
	if Session.battle_to_fight():
		_fight()
	await _frames(2)
	await _settle()
	assert_eq(_flow.state(), SeasonFlow.State.IDLE)
	_temp = OS.get_temp_dir().path_join("test_auto_battles_%d.cfg" % Time.get_ticks_usec())
	assert_true(_harness.settings.save_to(_temp))
	assert_eq(Settings.load_from(_temp, "Windows", false).get_value(KEY), kept, "the setting reads back")


func test_the_setting_auto_never_stops() -> void:
	assert_true(_harness.settings.set_value(KEY, "auto"))
	var g := _battles(2)
	var turn := g.turn
	var states: Array[int] = []
	_flow.state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	await _end()
	assert_eq([g.turn, g.battle_records.size(), states.has(SeasonFlow.State.BATTLE), _asked.size()],
		[turn + 1, 2, false, 0])


## With no window to show a battle in, a season never stops.
func test_a_flow_with_no_window_never_stops() -> void:
	_flow.battle_window_up = Callable()
	var g := _battles(2)
	var turn := g.turn
	await _end()
	assert_eq([_flow.state(), g.turn, g.battle_records.size(), _asked.size()], [SeasonFlow.State.IDLE, turn + 1, 2, 0])


func test_esc_fights_nothing_and_keeps_nothing() -> void:
	var g := _battles(1)
	await _end()
	var before := _state()
	_window_up = true
	_asked[0].box().button_pressed = true
	assert_true(_harness.stack.back(), "Esc")
	await _frames(3)
	assert_eq(_answers, [AutoBattlesAsk.CANCEL] as Array[StringName])
	assert_eq([_harness.stack.count(), _flow.state(), g.battle_records.size()], [0, SeasonFlow.State.BATTLE, 0])
	assert_false(_flow.question_pending())
	assert_eq(_harness.settings.get_value(KEY), "ask", "a ticked box keeps nothing on Esc")
	assert_eq(_state(), before, "P: Esc acted on the game")


func test_the_question_waits_for_a_free_screen() -> void:
	_free = false
	_battles(1)
	await _end()
	await _frames(5)
	assert_eq([_asked.size(), _flow.question_pending(), _flow.state()], [0, true, SeasonFlow.State.BATTLE])
	_free = true
	await _frames(3)
	assert_eq([_asked.size(), _flow.question_pending()], [1, true])


func test_a_question_the_flow_dropped_starts_nothing() -> void:
	var g := _battles(1)
	await _end()
	_flow.reset()  # a new game or a load
	var before := _state()
	_asked[0].button_for(AutoBattlesAsk.YES).pressed.emit()
	await _frames(3)
	assert_eq([_flow.state(), g.battle_records.size()], [SeasonFlow.State.IDLE, 0], "P: a dropped question fought")
	assert_eq(_state(), before)


func test_abort_takes_the_question_and_the_wait_away() -> void:
	_battles(1)
	await _end()
	_flow.abort()
	await _frames(3)
	assert_eq([_flow.state(), _harness.stack.count(), _flow.question_pending()], [SeasonFlow.State.IDLE, 0, false],
		"P: a question left over a dropped season")
	_free = false
	_battles(1)
	await _end()
	_flow.abort()
	_free = true
	await _frames(3)
	assert_eq([_asked.size(), _flow.state()], [1, SeasonFlow.State.IDLE], "P: the question to come came after all")


func test_a_battle_fought_under_the_question_takes_it_away() -> void:
	var g := _battles(1)
	var turn := g.turn
	await _end()
	_fight()
	await _frames(2)
	await _settle()
	assert_eq([_harness.stack.count(), _flow.state(), g.turn], [0, SeasonFlow.State.IDLE, turn + 1])


func test_a_question_removed_unanswered_leaves_the_battle_to_the_window() -> void:
	_battles(1)
	await _end()
	_harness.stack.clear()
	await _frames(3)
	assert_eq([_flow.question_pending(), _flow.state(), _asked.size()], [false, SeasonFlow.State.BATTLE, 1])


# ----- Options --------------------------------------------------------------------------------------------------------------


func test_the_options_row_shows_and_its_words_turn_the_setting_back_to_ask() -> void:
	assert_true(_harness.settings.set_value(KEY, "auto"))
	var options := ScreenIds.make(&"options") as Options
	_harness.stack.push(options)
	await _frames(2)
	options.select_page(&"game")
	await _frames(2)
	var row := options.option_row(KEY)
	assert_not_null(row)
	assert_true(row.visible, "P: the row hidden")
	assert_true(row.is_visible_in_tree())
	var opt := row.control() as OptionButton
	var words: Array[String] = []
	for i: int in opt.item_count:
		words.append(opt.get_item_text(i))
	assert_eq(words, ["Ask me", "Fight automatically", "Play them myself"] as Array[String])
	assert_eq(opt.selected, 1, "the row shows the kept answer")
	opt.select(0)
	opt.item_selected.emit(0)
	assert_eq(_harness.settings.get_value(KEY), "ask", "turned back to ask")
	opt.select(2)
	opt.item_selected.emit(2)
	assert_eq(_harness.settings.get_value(KEY), "board")


# ----- the replay before each stop (docs/architecture/battle-board-build-spec.md R44) -----------------------------------------


## The replay of a stop, as the App wires it, with a fake in place of MoveReplay: it starts when asked and ends when the test
## says (or when the flow skips it).
func _fake_stop_replay(starts: bool = true) -> Array[StringName]:
	var speeds: Array[StringName] = []
	_harness.settings.set_value("accessibility/reduce_motion", false)
	_flow.stop_replay_start = func(speed: StringName) -> bool:
		speeds.append(speed)
		return starts
	_flow.replay_skip = func() -> void: _flow.replay_done()
	return speeds


func test_a_stop_plays_its_replay_before_the_question() -> void:
	var speeds := _fake_stop_replay()
	var states: Array[int] = []
	_flow.state_changed.connect(func(state: SeasonFlow.State) -> void: states.append(state))
	var g := _battles(2)
	await _end()
	assert_eq([_flow.state(), _flow.stop_replaying(), _asked.size(), speeds], [SeasonFlow.State.REPLAY, true, 0, [&"normal"]],
		"P: a question before the moves")
	assert_true(_flow.window_held(), "no battle window while it plays")
	assert_eq([g.battle_records.size(), Session.in_season()], [0, true], "the season is stopped, nothing is decided")
	_flow.replay_done()
	assert_eq([_flow.state(), _flow.stop_replaying()], [SeasonFlow.State.BATTLE, false])
	_now += SeasonFlow.GUARD_MS + 1
	await _frames(2)
	assert_eq([_asked.size(), _flow.question_pending()], [1, true], "then the question")
	assert_eq(states, [SeasonFlow.State.RUNNING, SeasonFlow.State.BATTLE, SeasonFlow.State.REPLAY, SeasonFlow.State.BATTLE])


func test_the_next_stop_replays_again_and_asks_nothing() -> void:
	var speeds := _fake_stop_replay()
	var g := _battles(2)
	await _end()
	_flow.replay_done()
	_now += SeasonFlow.GUARD_MS + 1
	await _frames(2)
	_window_up = true
	_asked[0].button_for(AutoBattlesAsk.NO).pressed.emit()
	await _frames(3)
	assert_false(_flow.window_held(), "the window may open once the question is answered")
	_fight()
	_window_up = false
	await _frames(3)
	assert_eq([_flow.state(), _flow.stop_replaying(), speeds.size()], [SeasonFlow.State.REPLAY, true, 2], "the second stop's replay")
	assert_true(_flow.window_held())
	_flow.replay_done()
	_now += SeasonFlow.GUARD_MS + 1
	await _frames(3)
	assert_eq([_flow.state(), _asked.size(), g.battle_records.size()], [SeasonFlow.State.BATTLE, 1, 1], "P: a second question")
	assert_false(_flow.window_held(), "the window may open")


func test_nothing_to_show_goes_straight_to_the_question() -> void:
	var speeds := _fake_stop_replay(false)
	_battles(1)
	await _end()
	await _frames(2)
	assert_eq([_flow.state(), _asked.size(), speeds.size()], [SeasonFlow.State.BATTLE, 1, 1])


func test_a_flow_with_no_stop_replay_asks_at_once() -> void:
	_battles(1)
	await _end()
	assert_eq([_flow.state(), _flow.window_held()], [SeasonFlow.State.BATTLE, true], "the question is to come")
	await _frames(2)
	assert_eq(_asked.size(), 1)


func test_the_replay_waits_for_a_free_screen() -> void:
	var speeds := _fake_stop_replay()
	_free = false
	_battles(1)
	await _end()
	await _frames(5)
	assert_eq([_flow.state(), speeds.size(), _flow.window_held()], [SeasonFlow.State.BATTLE, 0, true], "P: a replay under a screen")
	_free = true
	await _frames(3)
	assert_eq([_flow.state(), speeds.size()], [SeasonFlow.State.REPLAY, 1])


func test_the_setting_auto_plays_no_replay_at_a_stop() -> void:
	var speeds := _fake_stop_replay()
	assert_true(_harness.settings.set_value(KEY, "auto"))
	var g := _battles(2)
	await _end()
	assert_eq([speeds.size(), g.battle_records.size(), _flow.state()], [0, 2, SeasonFlow.State.IDLE])
	# Chosen while the replay is due (the menu is up): fought at once, no replay.
	assert_true(_harness.settings.set_value(KEY, "ask"))
	_free = false
	g = _battles(2)
	await _end()
	await _frames(3)
	assert_true(_harness.settings.set_value(KEY, "auto"))
	await _frames(3)
	await _settle()
	assert_eq([speeds.size(), _flow.state(), g.battle_records.size()], [0, SeasonFlow.State.IDLE, 2], "P: a replay of a stop auto passed")


func test_a_skipped_replay_holds_the_question_for_a_moment() -> void:
	_fake_stop_replay()
	_battles(1)
	await _end()
	assert_true(_flow.skip_replay())
	await _frames(3)
	assert_eq([_flow.state(), _asked.size(), _flow.window_held()], [SeasonFlow.State.BATTLE, 0, true],
		"P: a second press lands on the question")
	_now += SeasonFlow.GUARD_MS + 1
	await _frames(3)
	assert_eq([_asked.size(), _flow.question_pending()], [1, true])
	_asked[0].button_for(AutoBattlesAsk.NO).pressed.emit()
	assert_false(_flow.window_held(), "the window is not held after the question")


func test_a_replay_that_ends_by_itself_also_holds_the_question_for_a_moment() -> void:
	_fake_stop_replay()
	_battles(1)
	await _end()
	_flow.replay_done()
	await _frames(3)
	assert_eq([_asked.size(), _flow.window_held()], [0, true], "P: a late key press answers the question")
	_now += SeasonFlow.GUARD_MS + 1
	await _frames(3)
	assert_eq(_asked.size(), 1)


func test_abort_and_reset_end_the_replay_of_a_stop_clean() -> void:
	_fake_stop_replay()
	for how: String in ["abort", "reset"]:
		var g := _battles(1)
		await _end()
		assert_true(_flow.stop_replaying())
		if how == "abort":
			_flow.abort()
		else:
			_flow.reset()
		await _frames(3)
		assert_eq([_flow.state(), _flow.stop_replaying(), _flow.window_held(), _asked.size(), g.battle_records.size()],
			[SeasonFlow.State.IDLE, false, false, 0, 0], "P: %s leaves a replay or a question" % how)
		_flow.replay_done()  # a late finish is ignored
		assert_eq(_flow.state(), SeasonFlow.State.IDLE)


func test_the_replay_of_the_season_is_not_a_stops() -> void:
	_flow.replay_start = func(_speed: StringName) -> bool: return true
	_fake_stop_replay(false)
	var g := _battles(1)
	await _end()
	_asked[0].button_for(AutoBattlesAsk.YES).pressed.emit()
	await _frames(2)
	await _settle()
	assert_eq([_flow.state(), _flow.stop_replaying(), g.turn >= 2], [SeasonFlow.State.REPLAY, false, true])
