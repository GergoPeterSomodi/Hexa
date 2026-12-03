## The App's M7 handlers (docs/architecture/m7-build-spec.md 6.11; B28), kept out of game_requests.gd and app.gd so those stay
## under their size limits: Storm (Ctrl+right click and Shift+O), B and every opener of the battle window (a badge, a log line, a
## report line, a notification's Go, the army panel, the Military page, the hex menu), the siege click, the castle-area item of
## the hex menu, the war alert (a war declared on the player), the declare and peace requests, the Castle areas switch's
## availability and the map's war layer (MapWars) getting its settings. GameRequests owns one (`war`) and passes the signals and
## requests on. It reads the App only through its public accessors and changes the game only through Session. The whole war UI
## answers only from milestone 7 (`milestone`, the App's Bindings.SHELL_MILESTONE), as M6's army chip does.
## It also gives the map's orders (MapArmies.orders()) the settings, the App's stack for the question of a risky move and the
## live walk's skip, and opens the window on the battle an order fought once its live walk has played (moves-build-spec.md
## R48, R53). The battle window (battle board build plan 0, BB24) replaced M7's battle dock as every opener's screen.
## A battle fought round by round (BB9) has its window opened here: whenever one is live and its walk has been shown, the
## window is put up over the map, and while one is live no other battle is opened. The battles an End season waits at (BB7)
## are such live battles; SeasonFlow asks `window` whether theirs is up. Before each it replays the moves so far
## (stop_replay_start, wired here), and no window opens until that has played.
class_name WarRequests
extends RefCounted

const SINCE := 7.0
const NO_BATTLE := "You have fought no battle."
const NOT_SEEN := "You did not see that battle."
const NO_ARMY := "Select an army first."
## The zoom a glide to a battle reaches when the view is further out than this (AppRoutes.GLIDE_ZOOM).
const GLIDE_MIN_ZOOM := 0.6
## The requests this class answers (ShellContext.request): the battle window, and a declaration or a peace for a country.
const REQUESTS: Array[StringName] = [&"battle", &"declare_war", &"peace"]
## The screens a live battle's window opens over (it closes them, or they close themselves).
const GIVES_WAY: Array[StringName] = [&"study", &"works_preview"]

## The milestone the war UI is built at: before 7 the keys, the window, the alert and the switch stay out (a test sets it).
var milestone: String = Bindings.SHELL_MILESTONE

var _app: App = null
## The owner, held weakly: GameRequests holds this object (`war`), and a strong reference back would keep the two, and all
## that GameRequests holds, alive until the engine quits.
var _req_ref: WeakRef = null
var _req: GameRequests:
	get:
		return _req_ref.get_ref() as GameRequests
var _scene: MapScene = null
var _window: BattleWindow = null
var _links: Array[Array] = []
## The record of a battle an order fought whose live walk is still playing: the window opens on it when it ends (-1: none).
var _waiting_battle := -1
## A finished battle record the walk has shown but a screen (Help, the menu, a question) still covers; it opens once the
## screen is gone (#518).
var _held_record := -1


func _init(app: Node, requests: RefCounted) -> void:
	_app = app as App
	_req_ref = weakref(requests)


## Whether the war UI is in this milestone.
func enabled() -> bool:
	return float(milestone) >= SINCE


## Connects the signals this class answers; `link` is the App's `_link(emitter, signal, handler)`.
func connect_signals(link: Callable) -> void:
	link.call(_app.hud(), &"battle_requested", open_battle)
	link.call(_app.hud(), &"confirm_requested", _push_screen)
	link.call(Events, &"battle_mark_clicked", open_battle)
	link.call(Events, &"war_declared", _on_war_declared)
	link.call(Events, &"peace_made", _on_peace_made)
	link.call(Events, &"game_started", _on_game_started)
	link.call(Events, &"game_ended", _forget_battle)
	link.call(_app.get_tree(), &"process_frame", _watch_live)
	if _req.replay != null:
		link.call(_req.replay, &"live_finished", _on_live_finished)
	if _req.flow != null:  # the season stops at the player's battles while their window can be shown (BB7)
		_req.flow.battle_window_up = func() -> bool: return window() != null
		_req.flow.screen_free = _make_room
		_req.flow.close_old_window = _close_old_window
		_req.flow.view_now = _view_now
		_req.flow.view_back = _view_back
		if _req.replay != null:
			_req.flow.stop_replay_start = func(speed: StringName) -> bool:
				return _req.replay.start_stop(speed, _req.ai_turn.replay_focus(), ReplayStop.of(Session.game))


## A request from a screen, the report, the log or the console that this class answers. False for any other.
func handle(what: StringName, args: Dictionary) -> bool:
	if not REQUESTS.has(what):
		return false
	if not enabled():
		return true
	match what:
		&"battle":
			open_battle(int(args.get("record", -1)))
		&"declare_war":
			_ask_war(StringName(str(args.get("target", &""))), "declare_war", &"")
		&"peace":
			_ask_war(StringName(str(args.get("target", &""))), "make_peace", StringName(str(args.get("terms", &""))))
	return true


# ----- the map ------------------------------------------------------------------------------------------------------------


## The map scene came: Storm and B are heard, the war layer gets the settings, the hex menu's and the marks' clicks are heard.
func bind_scene(scene: MapScene) -> void:
	unbind_scene(_scene)
	_scene = scene
	var input := scene.map_input()
	input.storm_ready = _army_selected
	_connect(input.storm_requested, _on_storm_clicked)
	_connect(input.storm_key_requested, _on_storm_key)
	_connect(input.battle_requested, open_last_battle)
	var wars := scene.get_node_or_null("MapWars") as MapWars
	if wars != null:
		wars.configure(_app.settings())
	var marks := scene.get_node_or_null("WarMarks") as WarMarks
	if marks != null:
		_connect(marks.siege_clicked, _on_siege_clicked)
	var armies := scene.get_node_or_null("MapArmies") as MapArmies
	if armies != null and armies.hex_menu() != null:
		_connect(armies.hex_menu().chosen, _on_menu_chosen)
	if armies != null:
		_connect(armies.battle_opened, _on_battle_opened)
		var orders := armies.orders()
		orders.settings = _app.settings()
		orders.ask = _push_screen
		orders.live_skip = _skip_live


func unbind_scene(scene: MapScene) -> void:
	for pair: Array in _links:
		var sig := pair[0] as Signal
		var fn := pair[1] as Callable
		if sig.is_connected(fn):
			sig.disconnect(fn)
	_links.clear()
	if scene != null and is_instance_valid(scene) and scene.map_input() != null:
		scene.map_input().storm_ready = Callable()
	var armies := scene.get_node_or_null("MapArmies") as MapArmies if scene != null and is_instance_valid(scene) else null
	if armies != null:
		armies.orders().ask = Callable()
		armies.orders().live_skip = Callable()
	if scene == _scene:
		_scene = null


func _connect(sig: Signal, fn: Callable) -> void:
	if not sig.is_connected(fn):
		sig.connect(fn)
		_links.append([sig, fn])


func _armies() -> MapArmies:
	if _scene == null or not is_instance_valid(_scene):
		return null
	return _scene.get_node_or_null("MapArmies") as MapArmies


func _army_selected() -> bool:
	var armies := _armies()
	return enabled() and armies != null and armies.selected_army() >= 0


## Ctrl+right click with an army selected (MapInput asks storm_ready first): storm at that hex.
func _on_storm_clicked(map_px: Vector2) -> void:
	if enabled() and _scene != null and _scene.view() != null:
		storm_at(_scene.view().hex_at(map_px))


## Shift+O: storm at the cursor (the order cursor with an army selected).
func _on_storm_key() -> void:
	if not enabled():
		return
	var armies := _armies()
	if armies == null or armies.selected_army() < 0:
		_toast(NO_ARMY, &"warn")
		return
	storm_at(armies.cursor_hex())


## The selected army storms the fortress at `hex` (MapArmies.storm: asked first when risky, then Session.act "storm", the toast
## and the battle's window). True when the order was given or its question is up.
func storm_at(hex: Vector2i) -> bool:
	var armies := _armies()
	if armies == null or armies.selected_army() < 0:
		return false
	return armies.storm(armies.selected_army(), hex)


## A siege dial was clicked: its hex is selected (the hex panel shows the siege).
func _on_siege_clicked(hex: Vector2i) -> void:
	if enabled() and _scene != null:
		_scene.select_hex(hex)


## A war item of the hex menu: the battle opens in the window; the castle area is shown by looking at its castle.
func _on_menu_chosen(action: Array) -> void:
	if not enabled() or action.size() < 2:
		return
	match StringName(str(action[0])):
		&"battle":
			open_battle(int(action[1]))
		&"castle_area":
			show_castle_area(action[1] as Vector2i)


## The castle that holds the land at `hex`: selected and glided to (its panel names the area and its state).
func show_castle_area(hex: Vector2i) -> void:
	var game := Session.game
	if _scene == null or game == null:
		return
	var castle := AreaLines.held_by(game, hex, Session.player_tag())["fortress"] as Vector2i
	if castle == Army.NO_HEX:
		castle = hex
	_scene.select_hex(castle)
	_scene.glide_to_hex(castle, _glide_zoom(), _reduce_motion())


# ----- the battle window --------------------------------------------------------------------------------------------------


## B: the window on the newest battle the player fought, or the toast that there is none.
func open_last_battle() -> void:
	if not enabled():
		return
	var game := Session.game
	var latest := BattleView.latest_of(game, Session.player_tag()) if game != null and game.has_countries() else -1
	if latest < 0:
		_toast(NO_BATTLE, &"plain")
		return
	open_battle(latest)


## Opens the battle window on `record`'s line-up (an open window shows it instead) and moves the camera so its hex sits in
## the free part of the map left of the window. A battle the player did not see says so and shows nothing, and while a
## battle is live no other is opened (the rules' words are said). The study (a screen that hides the map) closes first.
func open_battle(record: int) -> bool:
	var game := Session.game
	if not enabled() or game == null:
		return false
	var held := BattleLive.blocked(game)
	if held != "":
		_toast(held + ".", &"warn")
		return false
	if BattleView.of(game, Session.player_tag(), record).is_empty():
		_toast(NOT_SEEN, &"warn")
		return false
	var open := _window_up()
	if open == null or not open.show_record(record):
		return false
	_glide_beside_window(open.shown_hex())
	return true


## Opens the battle window on the live battle (an open window takes it on) and moves the camera as open_battle does.
## False with none the player is a side of.
func open_live() -> bool:
	if Session.game == null or BattleLive.live(Session.game) == null:
		return false
	var armies := _armies()
	if armies != null:
		armies.sync()  # the window stops the map's clock: the tokens show the armies as they stand now
	var open := _window_up()
	if open == null or not open.show_live():
		return false
	_glide_beside_window(open.shown_hex())
	return true


## The battle window, put on the stack when it is not there; the study closes first.
func _window_up() -> BattleWindow:
	_req.works.close_study()
	var open := window()
	if open == null:
		open = ScreenIds.make(&"battle_window") as BattleWindow
		if open != null:
			_window = open
			_app.stack().push(open)
	return open


## Every frame: a live battle always has its window. It opens once the walk that led to the battle has been shown (at once
## when none plays), over the map, the study or a works card; while another screen is up (the menu, a question, a load,
## Help, Find place) it waits, and so while the End season's replay or battle question is to come (SeasonFlow.window_held).
func _watch_live() -> void:
	if _held_record >= 0 and _screen_free(window()):
		var held := _held_record
		_held_record = -1
		open_battle(held)
	var game := Session.game
	if game == null or _scene == null or BattleLive.live(game) == null:
		return
	var open := window()
	if open != null and open.is_live():
		return
	if (_req.replay != null and _req.replay.live_active()) or (_req.flow != null and _req.flow.window_held()):
		return
	if _screen_free(open):
		open_live()


## No game is starting, and the top screen is none, the battle window `open` or one that gives way.
func _screen_free(open: BattleWindow) -> bool:
	if _app.is_starting():
		return false
	var top := _app.stack().top()
	return top == null or top == open or GIVES_WAY.has(top.screen_id)


## Room for the End season's battle question: as for the window, and the study closes.
func _make_room() -> bool:
	if not _screen_free(window()):
		return false
	_req.works.close_study()
	return true


## A season stops at a battle: a window left on an older one (opened while the countries moved) goes, so neither the
## question nor the season waits behind it.
func _close_old_window() -> void:
	var open := window()
	if open != null and not open.is_live():
		open.finished.emit(&"close")


## The map's view now: {centre, zoom}, or {} with no map.
func _view_now() -> Dictionary:
	if _scene == null or not is_instance_valid(_scene) or _scene.camera() == null:
		return {}
	return {"centre": _scene.camera().position, "zoom": _scene.camera().zoom.x}


## Puts a view of _view_now back at once.
func _view_back(view: Dictionary) -> void:
	if _scene == null or not is_instance_valid(_scene) or _scene.camera_rig() == null:
		return
	_scene.camera_rig().frame_at(view["centre"] as Vector2, float(view["zoom"]))
	_sync_paused_view()


## The battle window on the stack, or null.
func window() -> BattleWindow:
	if _window != null and is_instance_valid(_window) and _app.stack().has_screen(&"battle_window"):
		return _window
	return null


## The battle's hex goes to the middle of the strip of map left of the window. At once: the map stands still under it.
func _glide_beside_window(hex: Vector2i) -> void:
	if _scene == null or hex == Army.NO_HEX or _scene.camera_rig() == null or _scene.view() == null:
		return
	var zoom := _glide_zoom()
	var wide := _app.stack().size.x
	var free := maxf((wide - BattleWindow.WIDTH) * 0.5, 0.0)
	var shift := Vector2((wide - free) * 0.5 / maxf(zoom, 0.01), 0.0)
	_scene.camera_rig().look_at(_scene.view().centre_of(hex) + shift, zoom, true)
	_sync_paused_view()


## The window has paused the world, so nothing follows the camera's jump by itself: the parchment changes places at once
## (no cross-fade runs), the rig says the view moved (names, marks, tokens, minimap) and the place plates are laid
## again.
func _sync_paused_view() -> void:
	_scene.parchment().settle()
	_scene.camera_rig().announce_view()
	_scene.labels().follow_view()


func _glide_zoom() -> float:
	if _scene == null or _scene.camera_rig() == null:
		return -1.0
	return maxf(_scene.camera_rig().target_zoom(), GLIDE_MIN_ZOOM)


func _reduce_motion() -> bool:
	return _app.settings() != null and bool(_app.settings().get_value("accessibility/reduce_motion"))


## An order's walk fought a battle (R53): the window opens on it when the live walk has played, at once when none plays (the
## instant speed, reduce motion, nothing seen, a storm fought where the army stands).
func _on_battle_opened(record: int) -> void:
	if _req.replay != null and _req.replay.live_active():
		_waiting_battle = record
	else:
		_open_when_free(record)


## The live walk ended, by its clock or a skip: the window of the battle that waited for it opens.
func _on_live_finished(_record: int) -> void:
	if _waiting_battle < 0:
		return
	var record := _waiting_battle
	_waiting_battle = -1
	_open_when_free(record)


## Opens `record` now, or when the screen on top (Help, the menu, a question) is gone: a record never opens over another screen.
func _open_when_free(record: int) -> void:
	if _screen_free(window()):
		open_battle(record)
	else:
		_held_record = record


## A new game, a load or the game's end drops a waiting battle (a cancelled walk never finishes).
func _forget_battle() -> void:
	_waiting_battle = -1
	_held_record = -1


func _skip_live() -> bool:
	return _req.replay != null and _req.replay.skip_live()


# ----- the war alert, the country panel ---------------------------------------------------------------------------------


## A war declared on the player queues its Confirm (D44): at once when the flow is idle, else in DECISIONS.
func _on_war_declared(tag: StringName, target: StringName) -> void:
	if not enabled() or target == &"" or target != Session.player_tag():
		return
	_req.decisions.push({"kind": DecisionQueue.KIND_WAR, "tag": tag, "target": target})
	if _req.flow.state() == SeasonFlow.State.IDLE:
		_req.decisions.next(_app.context(), true)


## A peace that ends a war with the player (M8 6.4): its alert is queued, and shown at once when the flow is idle. The entry
## is the latest peace_made of this turn in the chronicle (the event carries the same fields).
func _on_peace_made(_tag: StringName, _target: StringName, _terms: StringName) -> void:
	if not enabled() or Session.game == null:
		return
	var player := Session.player_tag()
	var decision := DecisionQueue.peace_decision(_latest_peace(Session.game), player)
	if decision.is_empty():
		return
	_req.decisions.push(decision)
	if _req.flow.state() == SeasonFlow.State.IDLE:
		_req.decisions.next(_app.context(), true)


## The newest peace_made entry of the game's turn in the chronicle, or {}.
static func _latest_peace(game: Game) -> Dictionary:
	var entries := game.chronicle.of_turn(game.turn)
	for i: int in range(entries.size() - 1, -1, -1):
		if str(entries[i].get("kind", "")) == "peace_made":
			return entries[i]
	return {}


## The Castle areas switch of the Layers popover is there in a game with countries only (the sandbox has no war).
func _on_game_started() -> void:
	_forget_battle()
	var has_war := enabled() and Session.game != null and Session.game.has_countries()
	_app.hud().layers_popover().set_castle_available(has_war)


## The Confirm of the country panel's war section (a declaration or a peace) goes on the App's stack.
func _push_screen(screen: Screen) -> void:
	_app.stack().push(screen)


## The request "declare_war" or "peace": the country's panel is shown and its war section asks the Confirm of 6.7.
func _ask_war(target: StringName, action: String, terms: StringName) -> void:
	if target == &"" or Session.game == null or not Session.game.has_countries():
		return
	var verdict := Session.check(action, {"target": target} if action == "declare_war" else {"target": target, "terms": terms})
	if not bool(verdict.get("ok", false)):  # the section's button would be locked: no panel, no question, only the reason
		_toast(str(verdict.get("reason", "")), &"warn")
		return
	_app.context().request(&"country", {"tag": target})
	var panel := _app.hud().country_panel()
	if panel != null and panel.visible:
		panel.war_section().ask(action, terms)


func _toast(text: String, tone: StringName) -> void:
	_app.hud().toast(text, tone, &"")
