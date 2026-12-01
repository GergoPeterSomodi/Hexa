## The live battle's part of the UI monkey (MonkeyM8 extends this, which extends MonkeyM7; battle-board-build-plan.md BB9
## and BB9b). A march or a storm of the player's now opens a battle fought round by round. While one is live every step is
## its own: the footer's keys and buttons, the question of Esc and of the close button, the menu over the
## window, the walk that leads to it and the keys that must wait. After every step a live battle has its window (or the walk
## that leads to it, or a screen over the map), the window shows it with Withdraw open exactly when the rules allow it, no
## input fights more than one round, and it never stays live through LIVE_STUCK_STEPS steps. The forced steps of the other
## parts fight a live battle to its end before they need the map.
## BB7: End season stops at the player's battles. While it waits (SeasonFlow BATTLE) the step is the wait's: the question,
## the live window, its result card or a screen over them (the menu may leave or load from there). It never stays through
## WAIT_STUCK_STEPS steps, and the parts that end a season go through its waits.
class_name MonkeyLive
extends MonkeyM7

## A battle still live after this many steps in a row is a window the player cannot leave.
const LIVE_STUCK_STEPS := 60

## A season still waiting after this many steps in a row (its battles and their result cards) is stuck.
const WAIT_STUCK_STEPS := 150
## The most frames the parts spend going through a season's waits.
const THROUGH_FRAMES := 900

## Steps in a row with a live battle.
var _m7_live_run: int = 0
## Steps in a row with a season waiting at a battle.
var _m7_wait_run: int = 0
## Questions answered on the way through a season (every other one Yes).
var _m7_answered: int = 0


# ----- the battle fought round by round (BB9) -----------------------------------------------------------------------------------


## The UI monkey's random key and its click on a visible control: virtual here, made further up the chain.
func _send_random_key(_rng: Rng, _vp: SubViewport) -> void:
	pass


func _click_visible_control(_rng: Rng, _vp: SubViewport, _app: App) -> void:
	pass


func _m7_live_up() -> bool:
	return Session.game != null and BattleLive.live(Session.game) != null


## True while a season is stopped at one of the player's battles (the flow's BATTLE).
func _m7_season_waits(app: App) -> bool:
	var waits := Session.game != null and app.requests().flow.state() == SeasonFlow.State.BATTLE
	if not waits:
		_m7_wait_run = 0
	return waits


## A season that waits is played to its end, for the parts that need it over: the question answered (Yes or No), each
## battle fought by Auto and each result card closed; the replay before a stop is skipped. The season's own replay is left to
## the caller.
func _m6_through_waits(vp: SubViewport, app: App) -> void:
	var frames := 0
	while Session.game != null and frames < THROUGH_FRAMES:
		var state := app.requests().flow.state()
		var stop := app.requests().flow.stop_replaying()
		if state != SeasonFlow.State.RUNNING and state != SeasonFlow.State.BATTLE and not stop:
			return
		if stop:
			_send_chord(vp, KEY_SPACE)
		elif state == SeasonFlow.State.BATTLE:
			var top := app.stack().top()
			if top is AutoBattlesAsk:
				_m7_answered += 1
				var choice := AutoBattlesAsk.YES if _m7_answered % 2 == 0 else AutoBattlesAsk.NO
				(top as AutoBattlesAsk).button_for(choice).pressed.emit()
			elif _m7_live_up():
				await _m7_finish_live(app)
			elif top != null:
				_send_chord(vp, KEY_ESCAPE)
		await _wait_frames(2)
		frames += 2
	if Session.game != null:
		assert_ne(app.requests().flow.state(), SeasonFlow.State.BATTLE,
			"%s: the season stays at its battle: top %s" % [_tag, str(app.stack().top())])


## One step while the season waits with no battle live: the result card, or a screen over it.
func _m7_wait_step(rng: Rng, vp: SubViewport, app: App) -> void:
	_m4_note("season wait")
	_bump("m7_wait_steps")
	var top := app.stack().top()
	var window := app.requests().war.window()
	var game := Session.game
	var turn := game.turn
	_m7_wait_run += 1
	if _m7_wait_run >= WAIT_STUCK_STEPS:
		assert_lt(_m7_wait_run, WAIT_STUCK_STEPS, "%s: a season stays waiting: top %s" % [_tag, str(top)])
		await _m6_through_waits(vp, app)
	elif window != null and top == window:
		match rng.randi_range(0, 7):
			0, 1:
				_send_chord(vp, KEY_ESCAPE)
			2:
				_send_click(vp, window.done_button().get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			3:
				_send_click(vp, window.close_button().get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			4:
				_send_chord(vp, KEY_M)
			5:
				assert_false(app.requests().flow.request_end(false), "%s: End season waits" % _tag)
				_send_chord(vp, KEY_F5)
				await _wait_frames(1)
				if Session.game == game and _m7_season_waits(app):
					assert_eq(game.turn, turn, "%s: the season stands still under the result" % _tag)
			6:
				_click_visible_control(rng, vp, app)
			_:
				_send_random_key(rng, vp)
	elif top != null:
		if rng.randi_range(0, 2) == 0:
			_click_visible_control(rng, vp, app)
		else:
			_send_chord(vp, KEY_ESCAPE)
	await _wait_frames(rng.randi_range(1, 4))
	_changed_hexes.clear()


## The End season question (BB7): Yes, No (now and then with the box), Esc, the menu over it, or a key.
func _m7_question(rng: Rng, vp: SubViewport, ask: AutoBattlesAsk) -> void:
	_bump("m7_questions")
	match rng.randi_range(0, 7):
		0, 1:
			_m4_press(vp, ask.button_for(AutoBattlesAsk.YES))
		2, 3:
			ask.box().button_pressed = rng.randi_range(0, 7) == 0
			_m4_press(vp, ask.button_for(AutoBattlesAsk.NO))
		4:
			_send_chord(vp, KEY_ESCAPE)
		5:
			_send_chord(vp, KEY_M)
		6:
			_send_chord(vp, KEY_SPACE)
		_:
			_send_random_key(rng, vp)


## True when the log from `from` holds a battle action of the player's (they are accepted while a season waits).
func _m7_battle_acted(game: Game, from: int) -> bool:
	if game == null:
		return false
	for idx: int in range(maxi(from, 0), game.action_log.size()):
		if BattleLive.ACTIONS.has(str((game.action_log[idx] as Dictionary).get("action", ""))):
			return true
	return false


## The map is not ready for the other parts' actions while a battle is live (its walk can still play with no screen up).
func _m4_ready(app: App) -> bool:
	return not _m7_live_up() and super._m4_ready(app)


## Nothing is forced under a live battle: its own steps end it.
func _m7_force(rng: Rng, vp: SubViewport, app: App) -> void:
	if not _m7_live_up():
		await super._m7_force(rng, vp, app)


## A live battle fought to its end by Auto, for the steps that need the map: its window then closes itself.
func _m7_finish_live(app: App) -> void:
	if not _m7_live_up() or app.is_starting():
		return
	Session.act("battle_auto", {"hex": BattleLive.live(Session.game).hex})
	_bump("m7_live_ends")
	await _wait_frames(3)


## The map's march and End season are not for a live battle (its window or question would take their clicks): it is
## fought to its end first. A forced step can open one and go straight on to them.
func _m6_march(rng: Rng, vp: SubViewport, app: App) -> void:
	await _m7_finish_live(app)
	await super._m6_march(rng, vp, app)


func _m6_end(rng: Rng, vp: SubViewport, app: App) -> void:
	await _m7_finish_live(app)
	await super._m6_end(rng, vp, app)


## Every screen is closed, a live battle fought to its end first (its window cannot be closed).
func _m6_clear(vp: SubViewport, app: App) -> void:
	await _m7_finish_live(app)
	await super._m6_clear(vp, app)


## One step while a battle is live: an input of the question, of the walk or the menu over the battle, or of the window.
func _m7_live_step(rng: Rng, vp: SubViewport, app: App) -> void:
	_m4_note("live battle")
	_bump("m7_live_steps")
	_m7_live_run += 1
	var game := Session.game
	var battle := BattleLive.live(game)
	var fought := game.live_battle.frames.size()
	var top := app.stack().top()
	var window := app.requests().war.window()
	if _m7_live_run >= LIVE_STUCK_STEPS:
		assert_lt(_m7_live_run, LIVE_STUCK_STEPS, "%s: a battle stays live: top %s" % [_tag, str(top)])
		await _m7_finish_live(app)
	elif window == null or top != window or not window.is_live():
		await _m7_live_around(rng, vp, app)
	else:
		await _m7_live_input(rng, vp, app, window)
	await _wait_frames(rng.randi_range(1, 4))
	if Session.game == game:
		if BattleLive.live(game) != battle:
			_bump("m7_live_ends")
		elif game.live_battle.frames.size() > fought:
			assert_eq(game.live_battle.frames.size(), fought + 1, "%s: one input fights one round at most" % _tag)
			_bump("m7_live_rounds")
	if not _m7_live_up():
		_m7_live_run = 0
	_changed_hexes.clear()  # a battle changes land by the rules, never by a works action


## The window is not on top: the walk plays, or the menu or a question is up.
func _m7_live_around(rng: Rng, vp: SubViewport, app: App) -> void:
	var top := app.stack().top()
	if top is AutoBattlesAsk:
		_m7_question(rng, vp, top as AutoBattlesAsk)
		return
	if top is Confirm:
		var pick: StringName = &"confirm" if rng.randi_range(0, 2) == 0 else &"cancel"
		var button := (top as Confirm).button_for(pick)
		if button != null and rng.randi_range(0, 3) != 0:
			_m4_press(vp, button)
		else:
			_send_chord(vp, KEY_ESCAPE)
		return
	if top != null and rng.randi_range(0, 1) == 0:  # a menu over the battle is left soon: the window gets its steps
		_send_chord(vp, KEY_ESCAPE)
		return
	match rng.randi_range(0, 5):
		0:
			_send_chord(vp, KEY_SPACE)
		1:
			_send_chord(vp, KEY_ESCAPE)
		2:
			_send_click(vp, Vector2(vp.size) * 0.5, MOUSE_BUTTON_LEFT)
		3:
			_send_random_key(rng, vp)
		4:
			if top != null:
				_click_visible_control(rng, vp, app)
		_:
			await _wait_frames(rng.randi_range(2, 12))


## One input of the live window.
func _m7_live_input(rng: Rng, vp: SubViewport, app: App, window: BattleWindow) -> void:
	match rng.randi_range(0, 15):
		0, 1, 2, 13, 14:
			_send_chord(vp, KEY_ENTER if rng.randi_range(0, 1) == 0 else KEY_SPACE)
		3, 4:
			var buttons: Array[KitButton] = [window.fight_button(), window.fight_button(), window.withdraw_button()]
			if rng.randi_range(0, 4) == 0:
				buttons = [window.auto_button()]
			var button := buttons[rng.randi_range(0, buttons.size() - 1)]
			_send_click(vp, button.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		5:
			_send_chord(vp, KEY_W, false, true)
		6:
			if rng.randi_range(0, 2) == 0:
				_send_chord(vp, KEY_A, false, true)
		7:
			_send_chord(vp, KEY_ESCAPE)
			_bump("m7_live_asks")
		8:
			_send_click(vp, window.close_button().get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
			_bump("m7_live_asks")
		9:
			_send_chord(vp, KEY_M)
		10:
			var digest := Session.game.digest()
			assert_false(app.requests().flow.request_end(false), "%s: End turn waits for the battle" % _tag)
			assert_false(app.requests().war.open_battle(_m7_latest()), "%s: no other battle opens" % _tag)
			_send_chord(vp, KEY_F5)
			await _wait_frames(2)
			assert_eq(Session.game.digest(), digest, "%s: nothing happens beside the battle" % _tag)
		11:
			_click_visible_control(rng, vp, app)
		12:
			window.advance_effects(1.0)
		_:
			_send_random_key(rng, vp)


## The war's invariants, then the live battle's.
func _m7_assert_invariants(app: App, tag: String) -> void:
	super._m7_assert_invariants(app, tag)
	var game := Session.game
	if game == null or not game.has_countries() or game.player != SAV or app.is_starting() or app.map_scene() == null:
		return
	var battle := BattleLive.live(game)
	var window := app.requests().war.window()
	# Its window comes the next frame, and after the replay before the stop and the question.
	var waiting := app.requests().flow.state() == SeasonFlow.State.BATTLE or app.requests().flow.window_held()
	if battle != null and window == null and not waiting:  # only while the walk plays, or under a screen the window waits for
		var top := app.stack().top()
		var bare := top == null or WarRequests.GIVES_WAY.has(top.screen_id)
		assert_false(bare and not app.requests().replay.live_active(), "%s: a live battle with no window" % tag)
	if window == null or not window.is_live():
		return
	assert_not_null(battle, "%s: a live window has a live battle" % tag)
	if battle != null:
		assert_eq(window.shown_hex(), battle.hex, "%s: the window shows the live battle" % tag)
		var may := Session.check("battle_day", {"hex": battle.hex, "stance": "withdraw"})
		assert_eq(window.withdraw_button().disabled, not bool(may["ok"]),
			"%s: Withdraw is open exactly when the rules allow it (%s)" % [tag, str(may["reason"])])
		_bump("m7_live_checks")
