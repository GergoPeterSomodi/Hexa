## The season flow (docs/architecture/m3-build-spec.md 6.3): End season pressed -> busy ring -> the season runs -> the
## report (Full), a toast (Brief, Off) -> back to the map with the guard, the season swap and the autosave. The App owns
## it and hands it callables for everything it does not know itself (the map, the report screen, the toasts, the
## autosave step), so it is tested with a fake clock and no scene.
## The player's battles (docs/architecture/battle-board-build-plan.md BB7; battle-board-build-spec.md R44, R47): where the
## App can show the battle window, the season stops (BATTLE) before each of them is decided. At each stop, once the screen
## is free, the moves so far are replayed first (REPLAY in the stopped season, the waited battle's attacker last; skipped as
## the season's replay is; none at the instant speed). At a season's first stop the question "Fight your N battles
## automatically?" follows (game/battles_at_end): Yes fights that battle and the later ones, No leaves each to the window,
## which the App opens on the live battle. The season goes on once the battle is fought and its window closed. With the
## setting auto it never stops, and the setting changed while a season runs or waits holds at once. A stop closes the window
## of an old battle, and the season's replay (the moves no stop has shown) starts from the view the player had at End season,
## not from where the stops left the camera. Nothing of the wait is saved; a new or loaded game drops it.
class_name SeasonFlow
extends Node

## BATTLE: the season is stopped at one of the player's battles (the question, the live window or its result card). REPLAY
## is the season's replay, or, while the season is stopped (stop_replaying), the replay that comes before a battle.
enum State { IDLE, RUNNING, REPLAY, DECISIONS, REPORT, BATTLE }

## A second End season inside this many milliseconds of the report closing is refused (a double Space); a stop's question
## and battle window wait as long after its replay is skipped, so a second press lands on neither.
const GUARD_MS := 400
const NO_SEASON_TEXT := "No season has ended yet."

## The AI's slice of a frame while the camera moved in the last CAMERA_QUIET_MS, and while it did not (M8 4.2).
const AI_SLICE_MS := 5.0
const AI_SLICE_IDLE_MS := 10.0
const CAMERA_QUIET_MS := 500
const SYNC_STEP_CAP := 1000000

signal state_changed(state: State)
## The computer's turn moved on: seats done, seats (once after the begin, then after each slice).
signal progressed(done: int, total: int)
## The computer's seats are all done: the phases run next frame (M8 K28, the pill's "The season ends").
signal phases_started

var settings: Settings = null
## () -> int, milliseconds. The App gives Time.get_ticks_msec; tests a fake.
var clock: Callable = Callable()
## (season: int, fade: bool) -> void: MapScene.show_season.
var show_season: Callable = Callable()
## (summary: Dictionary, reopened: bool) -> bool: pushes the season_report screen; true when it is up. reopened is
## true for J (the screen says "Back to the map"). A callable that is invalid or returns anything but true means no
## screen: the flow goes straight back to IDLE.
var push_report: Callable = Callable()
## (text: String, tone: StringName, key_action: StringName) -> void.
var toast: Callable = Callable()
## () -> void: the App's autosave step (thumbnail, Session.autosave_game, toast).
var autosave: Callable = Callable()
## (speed: StringName) -> bool: starts the movement replay of the season that just ended (MoveReplay.start); false means no
## replay (instant, nothing seen). An invalid callable means no replay.
var replay_start: Callable = Callable()
## () -> void: skips the running replay (MoveReplay.skip; its finished signal then calls replay_done).
var replay_skip: Callable = Callable()
## (speed: StringName) -> bool: starts the replay that comes before the waited battle (MoveReplay.start_stop); false means
## nothing to show. Set by the App (WarRequests). An invalid callable means no replay at a stop.
var stop_replay_start: Callable = Callable()
## () -> bool: skips a running live walk (MoveReplay.skip_live; moves-build-spec.md R49): End season does it first.
var live_skip: Callable = Callable()
## (on: bool) -> void: holds the map's new ribbons while the season and its replay run (Floaters.hold).
var hold_ribbons: Callable = Callable()
## (on_done: Callable) -> bool: shows the next decision of the queue (DecisionQueue.next); true when one is up, and then
## the queue calls decisions_done() when it is empty. False (or no callable) means nothing to decide: the report follows.
var decisions_start: Callable = Callable()
## (turn: int) -> Dictionary: the summary of a season; the default reads Session. Tests may replace it.
var summarize: Callable = Callable()
## () -> Dictionary: begins the season ({ok, reason}); the default is Session.begin_season. Tests inject.
var begin_season: Callable = Callable()
## (budget_ms: float) -> bool: runs AI steps for about that long; true when the turn is over (Session.step_orders).
var step_orders: Callable = Callable()
## () -> void: Session.finish_season. When set, it ends the season in one call (tests); when not, the end runs in steps.
var finish_season: Callable = Callable()
## () -> bool: one step of the season's end, true when the season is over (Session.finish_step). The steps run one a frame
## of the phases stage (issue 441), so the season-end frame holds one phase and its drain.
var finish_step: Callable = Callable()
## () -> Vector2i: (seats done, seats) (Session.orders_progress).
var orders_progress: Callable = Callable()
## () -> bool: the battle window is on the screen (a live battle, or its result card). Set by the App (WarRequests), which
## opens the window on a live battle by itself. Invalid means no window can be shown: no season stops at a battle.
var battle_window_up: Callable = Callable()
## () -> void: closes a battle window that shows no live battle, at a season's stop.
var close_old_window: Callable = Callable()
## () -> Dictionary: the map's view now ({} with no map). view_back is given it again.
var view_now: Callable = Callable()
## (view: Dictionary) -> void: puts a view of view_now back.
var view_back: Callable = Callable()
## () -> bool: no screen is in the way of the battle question (a screen that gives way is closed). Invalid: none is.
var screen_free: Callable = Callable()
## () -> int: the N of the question; the default is BattlesAtEnd.count. Tests give a stub.
var battle_count: Callable = Callable()
## (screen: Screen) -> void: puts the battle question on the App's screen stack. Invalid means nothing is asked.
var push_ask: Callable = Callable()
## The clock value before which End season is refused.
var guard_until: int = 0

var _state: State = State.IDLE
var _reopened: bool = false
## RUNNING: &"orders" (the begin and the slices), &"phases" (the season's end); &"" outside RUNNING.
var _stage: StringName = &""
var _armed := false  # the frame after End season is drawn before the season begins
var _begun := false  # begin_season ran for the season in hand
var _left := 0  # seasons still to play (count)
var _played := 0
var _camera_at := -CAMERA_QUIET_MS * 100
var _ask: AutoBattlesAsk = null  # the battle question that is up; the season waits for its answer
var _asked := false  # the season in hand has had its first stop: the question is not put again
var _question_due := false  # the question waits for the screen to be free
var _answer := AutoBattlesAsk.ASK  # the setting game/battles_at_end as the season in hand last read it
var _view: Dictionary = {}  # the map's view at End season
var _waited := false  # the run of seasons stopped at a battle: its window moved the camera
var _replay_due := false  # a stop's replay waits for the screen to be free
var _stop_replay := false  # REPLAY is a stop's: the season is not over
var _held_until := 0  # the clock value before which a stop shows no question or window after a skipped replay


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _enter_tree() -> void:
	Events.game_started.connect(reset)
	Events.game_ended.connect(reset)


func _exit_tree() -> void:
	if Events.game_started.is_connected(reset):
		Events.game_started.disconnect(reset)
	if Events.game_ended.is_connected(reset):
		Events.game_ended.disconnect(reset)


## Back to IDLE with no guard: a new game or none (a report left open must not block End season for good).
func reset() -> void:
	_stage = &""
	_reopened = false
	_ask = null
	_asked = false
	_question_due = false
	_view = {}
	_waited = false
	_drop_stop_replay()
	guard_until = 0
	_hold(false)
	_set_state(State.IDLE)


func state() -> State:
	return _state


## True when the season that begins (turn) is one the autosave setting saves at (D35): Spring, every year or every
## fifth year counted from start_year. "off" and unknown values are never due.
static func autosave_due(turn: int, start_year: int, every: String) -> bool:
	if Calendar.season_of(turn) != Calendar.SPRING:
		return false
	match every:
		"yearly":
			return true
		"five_years":
			return posmod(Calendar.year_of(turn, start_year) - start_year, 5) == 0
	return false


## Starts the season; true when it began. Refused on an echo (a held key), outside IDLE, inside the guard, or when the
## rules refuse (the reason is toasted, tone bad; so too while the season waits at a battle). The season itself runs after
## one drawn frame (the busy ring). During the movement replay the same request skips it instead and starts no season
## (M6 6.4); it returns false.
func request_end(echo: bool = false, count: int = 1) -> bool:
	if echo:
		return false
	if _state == State.REPLAY:
		skip_replay()
		return false
	if live_skip.is_valid():
		live_skip.call()  # the player's own walk lands first (R49); the season goes on
	if _state == State.BATTLE:
		_season_allowed()  # says which battle it waits for
		return false
	if _state != State.IDLE or _now() < guard_until or not _season_allowed():
		return false
	_start(count)
	return true


## What the rules say to End season; a refusal's reason is toasted.
func _season_allowed() -> bool:
	var verdict := Session.end_season_check()
	if bool(verdict.get("ok", false)):
		return true
	var reason := String(verdict.get("reason", ""))
	_toast(reason + "." if _state == State.BATTLE else reason, &"bad", &"")
	return false


## The season (or `count` seasons) begins: RUNNING.
func _start(count: int) -> void:
	_stage = &"orders"
	_armed = false
	_begun = false
	_left = maxi(count, 1)
	_played = 0
	_waited = false
	_view = view_now.call() as Dictionary if view_now.is_valid() else {}
	_set_state(State.RUNNING)
	_hold(true)
	if not is_inside_tree():  # no frames to wait for: run the season through at once (tests without a tree)
		_armed = true
		var guard := 0
		while _state == State.RUNNING and _stage != &"" and guard < SYNC_STEP_CAP:
			_tick()
			guard += 1


## The camera moved (the App connects CameraRig.view_changed): the AI's slices shrink for CAMERA_QUIET_MS.
func camera_moved() -> void:
	_camera_at = _now()


## The game ends while the season runs or waits at a battle: the hook's turn and the question are dropped and the flow is
## IDLE again.
func abort() -> void:
	if _state != State.RUNNING and _state != State.BATTLE and not stop_replaying():
		return
	_stage = &""
	_drop_ask()
	_drop_stop_replay()
	var hook := Session.ai()
	if hook != null:
		hook.clear()
	_hold(false)
	_set_state(State.IDLE)


## &"orders", &"phases", or &"" outside RUNNING.
func running_stage() -> StringName:
	return _stage if _state == State.RUNNING else &""


func _process(_delta: float) -> void:
	if _state == State.RUNNING:
		_tick()
	elif _state == State.BATTLE:
		_wait_tick()


## Skips the running movement replay (Space, Enter, Esc, a click on the map, the End season plate): true when one was.
## The replay's finished signal calls replay_done; a replay with no skip callable is ended here.
func skip_replay() -> bool:
	if _state != State.REPLAY:
		return false
	if _stop_replay:
		_held_until = _now() + GUARD_MS
	if replay_skip.is_valid():
		replay_skip.call()
	if _state == State.REPLAY:
		replay_done()
	return true


## The movement replay ended (its finished signal, or skip): after a stop's, back to the battle the season waits at; after
## the season's, the decisions, then the report as M3.
func replay_done() -> void:
	if _state != State.REPLAY:
		return
	if _stop_replay:
		_stop_replay = false
		_held_until = _now() + GUARD_MS  # a key pressed to skip it a frame late must answer nothing
		_set_state(State.BATTLE)
		_wait_tick()
		return
	_decisions()


## True while the replay before a waited battle runs.
func stop_replaying() -> bool:
	return _state == State.REPLAY and _stop_replay


## The decision queue is empty (its emptied signal): the report follows. Only from DECISIONS.
func decisions_done() -> void:
	if _state != State.DECISIONS:
		return
	_report()


## DECISIONS (M7 6.6): the queue's first Confirm is up; decisions_done follows its last answer. With nothing queued the
## state passes at once to the report.
func _decisions() -> void:
	_set_state(State.DECISIONS)
	if not (decisions_start.is_valid() and decisions_start.call(decisions_done) == true):
		_report()


## J: the report of the season that last ended. Only from IDLE.
func reopen_report() -> void:
	if _state != State.IDLE:
		return
	var game := Session.game
	if game == null or game.turn <= Calendar.FIRST_TURN:
		_toast(NO_SEASON_TEXT, &"plain", &"")
		return
	var summary := _summary(game.turn - 1)
	if summary.is_empty():
		_toast(NO_SEASON_TEXT, &"plain", &"")
		return
	_reopened = true
	_set_state(State.REPORT)
	if not _push(summary, true):
		_back_to_idle()


## The report screen closed (its on_exit, through the ctx request report_closed).
func report_closed() -> void:
	if _state != State.REPORT:
		return
	_back_to_idle()


## One frame of RUNNING: arm, begin, one AI slice, or the season's end.
func _tick() -> void:
	if Session.game == null:
		abort()
		return
	if not _armed:
		_armed = true
		return
	if not _begun:
		_begin_one()
		return
	_follow_setting()
	if _stage == &"phases":
		_finish_one()
	else:
		_slice()


func _begin_one() -> void:
	_asked = false
	var verdict := (begin_season.call() if begin_season.is_valid() else Session.begin_season(_battle_hook())) as Dictionary
	if not bool(verdict.get("ok", false)):
		if _played == 0:
			_toast(String(verdict.get("reason", "")), &"bad", &"")
		_ended()
		return
	_begun = true
	_emit_progress()


func _slice() -> void:
	var quiet := _now() - _camera_at >= CAMERA_QUIET_MS
	var budget := AI_SLICE_IDLE_MS if quiet else AI_SLICE_MS
	var done: bool = (step_orders.call(budget) if step_orders.is_valid() else Session.step_orders(budget)) == true
	_emit_progress()
	if done:
		_stage = &"phases"  # one frame shows "The season ends", then the phases run
		phases_started.emit()


func _finish_one() -> void:
	if finish_season.is_valid():
		finish_season.call()
	elif not _finish_step():
		if Session.battle_wait():
			_stop_at_battle()
		return  # the next step of the season's end runs next frame
	_played += 1
	_left -= 1
	_begun = false
	_stage = &"orders"
	if _left > 0 and Session.game != null and bool(Session.end_season_check().get("ok", false)):
		return  # the next season begins on the next tick
	_ended()


## One step of the season's end; true when the season is over.
func _finish_step() -> bool:
	if finish_step.is_valid():
		return finish_step.call() == true
	return Session.finish_step()


# ----- the player's battles ----------------------------------------------------------------------------------------------


## The new season's battle hook: null with no window to show a battle in; with the setting auto it asks for no stop.
func _battle_hook() -> BattleHook:
	if not battle_window_up.is_valid():
		return null
	var hook := BattleHook.new()
	_answer = _setting(AutoBattlesAsk.SETTING, AutoBattlesAsk.ASK)
	hook.automatic = _answer == AutoBattlesAsk.AUTO
	return hook


## The setting changed while the season runs or waits (Options, from the menu): auto asks for no further stop, board and
## ask for stops again. An unchanged setting leaves the question's Yes in force.
func _follow_setting() -> void:
	var now := _setting(AutoBattlesAsk.SETTING, AutoBattlesAsk.ASK)
	if now == _answer:
		return
	_answer = now
	Session.set_battles_automatic(now == AutoBattlesAsk.AUTO)


## The season stopped at a battle: BATTLE, the replay of the moves so far, and at the first stop of the season the question.
func _stop_at_battle() -> void:
	_question_due = not _asked
	_asked = true
	_waited = true
	_replay_due = stop_replay_start.is_valid()
	if close_old_window.is_valid():
		close_old_window.call()
	_set_state(State.BATTLE)
	_wait_tick()


## True while the question is to come or is up.
func question_pending() -> bool:
	return _question_due or _asking()


## True while the App must open no battle window: the stop's replay is to come, runs or was just skipped, or the question is
## to come or is up.
func window_held() -> bool:
	return _replay_due or _stop_replay or _now() < _held_until or question_pending()


## Puts the battle question up when it is wanted (AutoBattlesAsk.wanted).
func _put_question() -> void:
	if not push_ask.is_valid():
		return
	var battles: int = int(battle_count.call()) if battle_count.is_valid() \
		else BattlesAtEnd.count(Session.game, Session.player_tag())
	if not AutoBattlesAsk.wanted(settings, battles):
		return
	var ask := AutoBattlesAsk.make_for(battles, settings)
	if ask == null:
		return
	_ask = ask
	ask.answered.connect(_on_battles_answered.bind(ask))
	push_ask.call(ask)


## The question's answer. Yes fights the waited battle now and asks for no further stop; No, and Esc, leave it to the
## window. An answer of a question the flow has dropped is ignored.
func _on_battles_answered(choice: StringName, ask: AutoBattlesAsk) -> void:
	if ask != _ask:
		return
	_ask = null
	if choice == AutoBattlesAsk.YES and _state == State.BATTLE:
		Session.fight_season_battles()


func _asking() -> bool:
	return _ask != null and is_instance_valid(_ask) and not _ask.is_queued_for_deletion()


## Forgets the replay of a stop, the one to come or the one running (the game cancels MoveReplay itself).
func _drop_stop_replay() -> void:
	_replay_due = false
	_stop_replay = false
	_held_until = 0


## Starts the replay due at this stop; true when it runs (REPLAY, until replay_done).
func _play_so_far() -> bool:
	_replay_due = false
	if stop_replay_start.call(speed()) != true:
		return false
	_stop_replay = true
	_set_state(State.REPLAY)
	return true


## Takes the question away, or the one to come, unanswered.
func _drop_ask() -> void:
	_question_due = false
	var up := _ask if _asking() else null
	_ask = null
	if up != null:
		up.finished.emit(AutoBattlesAsk.CANCEL)


## One frame of BATTLE: the stop's replay first, once the screen is free; the season goes on once the battle is fought and
## the window of it is closed. A setting changed to auto fights a waiting battle that has no window yet, with no replay of
## the stop; one changed to board takes the question away.
func _wait_tick() -> void:
	if Session.game == null:
		abort()
		return
	_follow_setting()
	if Session.battle_to_fight():
		if _answer == AutoBattlesAsk.AUTO and not _window_shown():
			_replay_due = false
			_drop_ask()
			Session.fight_season_battles()
		elif _asking() and _answer != AutoBattlesAsk.ASK:
			_drop_ask()
		elif _replay_due:
			if _screen_free() and not _play_so_far():
				_wait_tick()
		elif _question_due and _now() >= _held_until and _screen_free():
			_question_due = false
			_put_question()
		return
	_replay_due = false
	_drop_ask()  # the battle was decided without the question
	if _window_shown():
		return  # the result card is up
	_set_state(State.RUNNING)  # the next tick goes on with the season's end


func _screen_free() -> bool:
	return not screen_free.is_valid() or screen_free.call() == true


func _window_shown() -> bool:
	return battle_window_up.is_valid() and battle_window_up.call() == true


func _emit_progress() -> void:
	var p := (orders_progress.call() if orders_progress.is_valid() else Session.orders_progress()) as Vector2i
	progressed.emit(p.x, p.y)


## The seasons are played (or the first was refused): the replay, the decisions and the report as M6 and M7.
func _ended() -> void:
	_stage = &""
	if Session.game == null:
		return
	if _waited and not _view.is_empty() and view_back.is_valid():
		view_back.call(_view)  # before the replay, which is timed by what is in view
	if _replay_begin(speed()):
		_set_state(State.REPLAY)  # replay_done (the replay's finished) goes on to the decisions and the report
		return
	if _played == 0:
		_set_state(State.DECISIONS)
		_back_to_idle()
		return
	_decisions()


## Starts the replay of the season that just ended; false when there is none to show (the replay_start callable says).
func _replay_begin(speed: StringName) -> bool:
	return replay_start.is_valid() and replay_start.call(speed) == true


## The speed of the season replay and of a live walk: instant under reduce motion, else the game/movement setting.
func speed() -> StringName:
	if _reduce_motion():
		return &"instant"
	return StringName(_setting("game/movement", "normal"))


## The walking pace of the replays and live walks in percent of the speed's seconds a step (the setting game/walk_pace, #521):
## 100 is today's, 40 makes normal as slow as `slow`, 20 is the slowest.
func pace() -> int:
	var set := int(settings.get_value("game/walk_pace")) if settings != null else 100
	return clampi(set, ReplayPlan.PACE_MIN, ReplayPlan.PACE_MAX)


func _hold(on: bool) -> void:
	if hold_ribbons.is_valid():
		hold_ribbons.call(on)


## The season is over and the next one begins at once (#523): no report screen opens by itself. A one-line toast says
## how the season went (its J key still opens the full report on demand); a serious one (an unfinished work or a danger the
## reminders rank high) is a warning toast. War declared on the player, battles and game over have their own screens.
func _report() -> void:
	var game := Session.game
	var summary := _summary(game.turn - 1) if game != null else {}
	if summary.is_empty():
		_back_to_idle()
		return
	var tone: StringName = &"warn" if bool(summary.get("serious", false)) else &"plain"
	_toast(String(summary.get("toast", "")), tone, &"game_report")
	_back_to_idle()


func _back_to_idle() -> void:
	_hold(false)
	var reopened := _reopened
	_reopened = false
	guard_until = _now() + GUARD_MS
	_set_state(State.IDLE)
	if reopened:
		return
	var game := Session.game
	if game == null:
		return
	if show_season.is_valid():
		var fade := _setting("graphics/season_change", "fade") == "fade" and not _reduce_motion()
		show_season.call(Calendar.season_of(game.turn), fade)
	if autosave.is_valid() and autosave_due(game.turn, game.start_year, _setting("game/autosave", "yearly")):
		autosave.call()


func _summary(turn: int) -> Dictionary:
	if summarize.is_valid():
		return summarize.call(turn) as Dictionary
	return SeasonSummary.of(Session.game, Session.player_tag(), turn)


func _push(summary: Dictionary, reopened: bool) -> bool:
	return push_report.is_valid() and push_report.call(summary, reopened) == true


func _toast(text: String, tone: StringName, key_action: StringName) -> void:
	if toast.is_valid():
		toast.call(text, tone, key_action)


func _now() -> int:
	return int(clock.call()) if clock.is_valid() else SimClock.msec()


func _setting(key: String, fallback: String) -> String:
	return String(settings.get_value(key)) if settings != null else fallback


func _reduce_motion() -> bool:
	return settings != null and bool(settings.get_value("accessibility/reduce_motion"))


func _set_state(next: State) -> void:
	if next == _state:
		return
	_state = next
	state_changed.emit(next)
