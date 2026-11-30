## The tile window (tile-window spec R11 to R17, R32 its part, R33, R34; build plan TW9): the dock panel of one tile that
## replaced the old hex panel in the swap (TW16), behind the same HexPanelContract. Its parts, top to bottom, as the owner's 540
## banner design of 2026-11-26 draws them: the header (TileHeader: the title bar with the emblem, the sub line, the chips, the short
## banner picture with its badges), the flat tab strip Town / Army / Navy (a dimmed tab shows a lock), the open tab's body, and
## the queue at the foot (issue 436 round 3, H2: on your own land and the sandbox always there, "No work under way" when idle;
## JobLine: the work under way, Cancel on your own; not shown on foreign land, at sea or on a never discovered hex). Under
## it your own settlement's company in training (RecruitLine, recruitment-queue.md decision 8). Only the open
## tab has children: the tabs are scripts of shell/panels/tile_tabs/ found by TileTabs, and a switch frees the old one (R17). On the
## Town tab, the reasons of the dimmed tabs are written before the facts (mockup v4, tab 5; on foreign land at the top, L6).
##
## One size for every tile and tab: Tokens.TILE_WINDOW_W wide and as tall as the room from its top (under the top bar) to the
## foot of the screen (the owner's decision: full height, no fixed 640, the UI not scaled up), so the window never jumps when
## another tile or tab is picked. The header, the tab strip and the queue are pinned. No scrollbar (the owner's rule): the tab body
## fits the room, and when it is short the boxes and sections a tab ranked (TileBoxes.rank) hide, the highest rank first (the
## placeholders, then the real facts; never the strips, the siege block or the raise and queue rows, which at most take
## a smaller form: TileBoxes.fit). Only when what is left still does not fit does the body scroll (a fallback; the fade
## under its last visible row, L1, shows then). The frame is the kit's gold panel_frame; the parts are TileStyle's flat boxes
## and the Tile* type variations. The parts are found by their unique names (%Title, %Strip, %TabBody...).
##
## Which tab opens (R16, D7): the last tab the player picked when it is live on the tile, else Buildings if live, else Land.
## A refresh where the open tab turns dimmed or gone falls back the same way, with no toast. A dimmed tab is drawn dimmed with
## its reason as tooltip; it is disabled, so it is not clickable and not reached by the keys (R14). A refresh keeps the
## keyboard's focus on its control (TileFocus).
##
## The window reads the game through TileView and the tabs; it changes the game only through the tabs and Session.act. Its
## signals keep the names of the old panel's, so Hud and WarRequests connect to it. Tab workers implement begin_option
## (called by begin_option here) and may emit through the window's signals by way of the tab's own connections.
class_name TileWindow
extends HexPanelContract

## The Owner link was pressed: the owner's tag (the dock shows that country).
signal country_requested(tag: StringName)
## A request for the App (the job line's Cancel, the rows' works): what, and its arguments.
signal works_requested(what: StringName, args: Dictionary)
## An App request from a tab (see TileTab.app_requested): what, and its arguments.
signal app_requested(what: StringName, args: Dictionary)
## The pointer or the keyboard is on a row: the App shows the row's card and ghost.
## The row's card (a Dictionary) and the rect to anchor it to; the host shows the hover card.
signal row_hovered(card: Dictionary, anchor: Rect2)
signal row_unhovered
## A toast from a tab (text, tone).
signal toast_requested(text: String, tone: StringName)

const TAB_TOWN := &"town"
const TAB_ARMY := &"army"
## The foot's height with a work and a company, in logical pixels: a tab measured as full is fitted to the room it leaves.
const FOOTER_FULL_H := 90.0
## The tab that opens when the last pick is not live (R16): the Town tab (Land and Buildings in one since issue 436); the old
## ids stay in the list for windows given other tabs (the tests' stubs): Buildings first, then Land.
const FALLBACK_ORDER: Array[StringName] = [&"town", &"buildings", &"land"]
## The tab strip's height and the tab body's inner margins (left, top, right, bottom), in logical pixels.
const TAB_H := 34.0
const BODY_PAD: Array[int] = [8, 6, 8, 4]
## The fade under the tab body's last visible row (L1), in logical pixels.
const FADE_H := 14.0
## The queue's words (H2): its note while a work is under way, and the idle line.
const QUEUE_BUSY := "one work at a time"
const QUEUE_IDLE := "No work under way"
## The note before the Town tab's facts when other tabs are dimmed (mockup v4, tab 5), at sea, and on a never discovered hex.
const CLOSED_NOTE := "%s closed here"
const SEA_NOTE: Array[String] = ["Nothing to build or raise at sea", "Fleets and shipyards come with the age of sail."]
const FOG_NOTE: Array[String] = ["Never discovered",
	"Nothing is shown here until one of your armies or lands sees it. Explore by marching to the edge of the map."]

## Set by the host (the Study or RaiseScreen is up): true blocks the tab keys (R32). Unset means no screen is up.
var screens_up: Callable = Callable()
## The number of rebuilds so far (tests check one refresh per burst, R17).
var rebuilds := 0
## The App's settings (game/confirm_works is read from them by the Town tab's hammer); null reads the shipped default.
var settings: Settings = null:
	set(value):
		settings = value
		_give_settings(_open_node())

@onready var _frame: VBoxContainer = %Frame
@onready var _scroll: ScrollContainer = %Scroll
@onready var _header: TileHeader = %Header
@onready var _body_pad: MarginContainer = %BodyPad
@onready var _work_band: PanelContainer = %WorkBand
@onready var _job: JobLine = %WorkBox
@onready var _tab_strip: HBoxContainer = %TabStrip
@onready var _tab_body: VBoxContainer = %TabBody
@onready var _recruit: RecruitLine = %RecruitRow

var _shown: Vector2i = NO_HEX
var _view: Dictionary = {}
var _tab_ids: Array[StringName] = []
var _dimmed: Dictionary = {}
var _open: StringName = &""
var _last_pick: StringName = &""
var _fade: Control = null
var _scripts_override: Array[GDScript] = []
var _group := ButtonGroup.new()
var _tab_buttons: Dictionary = {}
var _retired: Array[Node] = []
var _queued := false
var _fit_queued := false
var _body_fit_queued := false
## Ranked parts the last body fit hid (tests and tools).
var _fit_hidden := 0
## The focus keys (TileFocus) to give the focus to after the next body fit.
var _pending_focus: Array = []
## Where the body was scrolled before a refresh, put back after it.
var _pending_scroll := 0


func _ready() -> void:
	if not InputMap.has_action(&"study_tab_next"):
		Bindings.ensure()
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(float(Tokens.TILE_WINDOW_W), 0.0)
	visible = false
	_header.retired = _retired
	_header.owner_pressed.connect(_on_owner_pressed)
	_header.close_pressed.connect(_on_close_pressed)
	_header.app_requested.connect(func(what: StringName, args: Dictionary) -> void: app_requested.emit(what, args))
	_job.retired = _retired
	_job.ask = _ask_app
	_recruit.pressed.connect(_open_from_inside.bind(TAB_ARMY))
	TileFocus.mark(close_button(), TileFocus.CLOSE)
	for box: BoxContainer in [_frame, _tab_strip]:
		box.add_theme_constant_override(&"separation", 0)
	(%JobRow as BoxContainer).add_theme_constant_override(&"separation", Tokens.S2)
	(%Queue as BoxContainer).add_theme_constant_override(&"separation", 2)
	var names: Array[StringName] = [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]
	for i: int in names.size():
		_body_pad.add_theme_constant_override(names[i], BODY_PAD[i])
	_fade = Control.new()
	_fade.name = &"Fade"
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.draw.connect(_draw_fade)
	(%Content as Control).add_child(_fade)
	var bar := _scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_v: float) -> void: _place_fade())
	bar.changed.connect(_place_fade)
	_scroll.resized.connect(_place_fade)
	_scroll.resized.connect(_queue_body_fit)
	visibility_changed.connect(_fit_later)
	item_rect_changed.connect(_fit_later)
	# The top bar grew or shrank: only the window's parents move (item_rect_changed does not fire), so the window watches its
	# place on the screen and keeps reaching the foot of it (_notification).
	set_notify_transform(true)
	get_viewport().size_changed.connect(_fit_later)
	for pair: Array in _wiring():
		var sig: Signal = pair[0]
		var handler: Callable = pair[1]
		sig.connect(handler)


func _exit_tree() -> void:
	for pair: Array in _wiring():
		var sig: Signal = pair[0]
		var handler: Callable = pair[1]
		if sig.is_connected(handler):
			sig.disconnect(handler)
	PanelKit.free_retired(_retired)


## The signals that change what the window shows; each one queues one refresh for the end of the frame (R17).
func _wiring() -> Array:
	return [
		[Events.hex_changed, _on_event],
		[Events.owners_changed, _on_event],
		[Events.country_chosen, _on_event],
		[Events.work_started, _on_event],
		[Events.work_finished, _on_event],
		[Events.work_cancelled, _on_event],
		[Events.town_grew, _on_town_grew],
		[Events.district_declined, _on_district_declined],
		[Events.season_ended, _on_event],
		[Events.army_raised, _on_event],
		[Events.queue_changed, _on_event],
		[Events.army_disbanded, _on_event],
		[Events.army_changed, _on_event],  # an army that walks off or on changes what a queue waits for
		[Events.tax_set, _on_event],
		[Events.goods_short, _on_event],
		[Events.controllers_changed, _on_event],
		[Events.district_captured, _on_event],
		[Events.siege_started, _on_event],
		[Events.siege_progress, _on_event],
		[Events.siege_lifted, _on_event],
		[Events.battle_ended, _on_event],
		[Events.war_declared, _on_event],
		[Events.peace_made, _on_event],
	]


func _on_event(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null, _e: Variant = null) -> void:
	if _shown == NO_HEX or _queued:
		return
	_queued = true
	_flush.call_deferred()


## A town grew or a district declined: the window refreshes when it shows that hex (the old panel's rule).
func _on_town_grew(_tag: StringName, hex: Vector2i, _level: int) -> void:
	if hex == _shown:
		_on_event()


func _on_district_declined(_tag: StringName, hex: Vector2i, _level: int, _why: StringName) -> void:
	if hex == _shown:
		_on_event()


func _flush() -> void:
	if not _queued:
		return
	_queued = false
	if _shown != NO_HEX:
		_redraw()


## Runs a queued refresh now (tests and tools; the frame does it otherwise).
func flush_pending() -> void:
	_flush()


# --- the HexPanelContract -----------------------------------------------------------------------------------------------


## Shows the window for the hex: the header, the strip, the job line and the tabs, with the tab R16 picks open.
func show_hex(hex: Vector2i) -> void:
	_shown = hex
	_open = &""
	visible = true
	_pending_focus = []
	_pending_scroll = 0
	_rebuild()


## Hides the window; nothing is shown afterwards.
func clear() -> void:
	_shown = NO_HEX
	_view = {}
	_tab_ids = []
	_dimmed = {}
	_open = &""
	_tab_buttons = {}
	_pending_focus = []
	_pending_scroll = 0
	if _tab_body != null:
		_scroll.scroll_vertical = 0  # a window not yet in the tree (the map scene clears its panel when it is set) has no nodes to clear
		PanelKit.clear_children(_tab_body, _retired)
		PanelKit.clear_children(_tab_strip, _retired)
	visible = false


func shown_hex() -> Vector2i:
	return _shown


## Reads the game again for the shown hex (the header, strip, job line and tabs; the open tab refills).
func refresh() -> void:
	if _shown == NO_HEX:
		return
	_redraw()


## The shown hex read again in place: the focus and the scroll stay, and the tab is fitted at once, so nothing moves.
func _redraw() -> void:
	_keep_focus()
	var at := _scroll.scroll_vertical
	_rebuild()
	if _shown != NO_HEX and _scroll.size.y > 0.0:
		_fit_tab()
		_pending_scroll = at
		_scroll.scroll_vertical = at


# --- the tabs -----------------------------------------------------------------------------------------------------------


## The tab ids that show for the hex, in ORDER (dimmed ones included).
func tab_ids() -> Array[StringName]:
	return _tab_ids.duplicate()


## The shown tabs that are live (not dimmed) for the hex, in ORDER.
func live_tab_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _tab_ids:
		if not _dimmed.has(id):
			out.append(id)
	return out


## The open tab's id, or &"" when none is open.
func tab_open() -> StringName:
	return _open


## Opens a live tab and remembers it as the player's pick (R16). A dimmed or absent tab does nothing and returns false.
func show_tab(id: StringName) -> bool:
	if not live_tab_ids().has(id):
		return false
	_keep_focus()  # Ctrl+] from a control of the old tab keeps the keyboard in the window
	_pending_scroll = 0
	_last_pick = id
	_open = id
	_open_tab()
	return true


## Steps to the next (step 1) or previous (step -1) live tab, wrapping. Dimmed tabs are skipped.
func next_tab(step: int) -> void:
	var live := live_tab_ids()
	if live.is_empty():
		return
	var at := live.find(_open)
	var target: StringName
	if at < 0:
		target = live[0] if step > 0 else live[live.size() - 1]
	else:
		target = live[posmod(at + step, live.size())]
	show_tab(target)


## Offers a build row's option to the open tab (the Town tab implements begin_option). False when no tab takes it.
func begin_option(option: Dictionary, expensive: bool) -> bool:
	var tab := _open_node()
	if tab == null or not tab.has_method("begin_option"):
		return false
	tab.call("begin_option", option, expensive)
	return true


## Gives the window the App's settings (the open tab reads game/confirm_works from them).
func set_settings(p_settings: Settings) -> void:
	settings = p_settings


## The buttons of the work and the rows, in display order: Cancel the work first, then the open Town tab's hammers (the
## tests and the keyboard path; a built or locked row has none).
func action_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for child: Node in _job.actions_box().get_children():
		if child is KitButton:
			out.append(child as Button)
	for row: BuildingRow in building_rows():
		if row.hammer() != null:
			out.append(row.hammer())
	return out


## The building tiles of the open Town tab, in display order (empty on any other tab).
func building_rows() -> Array[BuildingRow]:
	var out: Array[BuildingRow] = []
	var tab := _open_node()
	if tab == null or not tab.has_method("row_nodes"):
		return out
	var nodes: Dictionary = tab.call("row_nodes")
	for id: Variant in nodes:
		var row := nodes[id] as BuildingRow
		if row != null and is_instance_valid(row):
			out.append(row)
	return out


## Replaces the tab registry with these scripts (tests and the monkey); an empty list restores TileTabs.all().
func use_tabs(scripts: Array[GDScript]) -> void:
	_scripts_override = scripts.duplicate()
	if _shown != NO_HEX:
		_rebuild()


## Handles the tab keys (R32): study_tab_next and _prev (Ctrl+] and [) step the live tabs, Left and Right too when the
## strip has focus; none with no hex shown or a screen up. Enter and Space on a button of the window that the keyboard has
## focused (a greyed one too) are the button's alone: they never reach the map, where they end the season. A focus a mouse
## click left behind shows nothing and takes no key from the map. True when the key was used.
func handle_key(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key := event as InputEventKey
	if _shown == NO_HEX or not is_visible_in_tree():
		return false
	if key.is_action(&"ui_accept"):
		var focus := get_viewport().gui_get_focus_owner()
		if focus == null:  # a redraw not yet fitted: the keyboard's focus is on its way back, so a quick press waits
			return _body_fit_queued and not _pending_focus.is_empty()
		return focus is BaseButton and is_ancestor_of(focus) and focus.has_focus(true)
	if not key.pressed or key.echo:
		return false
	if screens_up.is_valid() and bool(screens_up.call()):
		return false
	for step: int in [1, -1]:
		var action := &"study_tab_next" if step > 0 else &"study_tab_prev"
		if InputMap.has_action(action) and key.is_action_pressed(action, false, true):
			next_tab(step)
			return true
	if (key.keycode == KEY_LEFT or key.keycode == KEY_RIGHT) and _strip_has_focus():
		next_tab(1 if key.keycode == KEY_RIGHT else -1)
		return true
	return false


func _unhandled_key_input(event: InputEvent) -> void:
	if handle_key(event):
		get_viewport().set_input_as_handled()


func _strip_has_focus() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus != null and _tab_strip.is_ancestor_of(focus)


# --- building ----------------------------------------------------------------------------------------------------------


func _scripts() -> Array[GDScript]:
	if not _scripts_override.is_empty():
		return _scripts_override
	return TileTabs.all()


func _rebuild() -> void:
	rebuilds += 1
	var game := Session.game
	_view = TileView.of(game, Session.player_tag(), _shown)
	if _view.is_empty():
		clear()
		return
	var case_id := StringName(str(_view.get("case", "")))
	var unexplored := case_id == &"unexplored"
	var viewer := Session.player_tag()
	_header.show_view(game, _view, [] if unexplored else TileView.strip_cells(game, viewer, _shown, _view))
	_show_queue(game, case_id)
	var scripts := _scripts()
	_tab_ids = []
	_dimmed = {}
	if not unexplored:
		_tab_ids = TileTabs.shown_in(scripts, _view)
		_dimmed = TileTabs.dimmed_in(scripts, _view)
	var live := live_tab_ids()
	if not live.has(_open):
		_open = _fallback(live)
	_build_tab_strip()
	_open_tab()


## The queue at the foot (H2): on your own land and the sandbox always, the work under way in its row or the idle line; on
## foreign and unowned land only while a work of theirs is under way (no idle line, no Cancel); never at sea or on a never
## discovered hex.
func _show_queue(game: Game, case_id: StringName) -> void:
	var own := case_id == &"own" or case_id == &"sandbox"
	if own or case_id == &"foreign" or case_id == &"unowned":
		_job.refresh(game, _shown, Session.player_tag())
	else:
		_job.visible = false
	_work_band.visible = own or _job.visible
	var company := false
	if case_id == &"own":  # a queue is its owner's information (section 6)
		company = _recruit.refresh(game, Session.player_tag(), _shown)
	else:
		_recruit.visible = false
	var busy := _job.visible
	var queue_row := %QueueRow as Control
	queue_row.visible = busy
	queue_row.mouse_filter = Control.MOUSE_FILTER_PASS
	queue_row.tooltip_text = "The work under way here: %s, %s.
One work at a time on a tile." % [
		(_job.get_node("Text") as Label).text, (_job.get_node("Progress") as Label).text] if busy else ""
	# The head and its idle line give way to the company in training where no work is under way (section 8).
	((%QueueTitle as Control).get_parent() as Control).visible = busy or not company
	var note := %QueueNote as Label
	note.text = QUEUE_BUSY if busy else QUEUE_IDLE
	note.mouse_filter = Control.MOUSE_FILTER_PASS
	note.tooltip_text = "A tile does one work at a time; the next can begin when this one is done." if busy \
		else "Nothing is being built here. Click a tile with a + to begin a work."


## R16: the last pick when live, else Buildings, else Land; the first live tab when none of those is.
func _fallback(live: Array[StringName]) -> StringName:
	if live.has(_last_pick):
		return _last_pick
	for id: StringName in FALLBACK_ORDER:
		if live.has(id):
			return id
	return live[0] if not live.is_empty() else &""


func _build_tab_strip() -> void:
	PanelKit.clear_children(_tab_strip, _retired)
	_tab_buttons = {}
	_tab_strip.visible = _tab_ids.size() > 1
	for id: StringName in _tab_ids:
		var button := Button.new()
		button.text = _label_of(id)
		button.set_meta("tab_id", id)
		TileFocus.mark(button, "tab:%s" % id)
		button.theme_type_variation = &"ButtonTileTab"
		button.toggle_mode = true
		button.button_group = _group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = TAB_H
		button.clip_text = true
		button.focus_mode = Control.FOCUS_ALL
		# A disabled button keeps its tooltip only when it still takes the pointer (mouse_filter STOP).
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		var reason := str(_dimmed.get(id, ""))
		button.disabled = reason != ""
		button.tooltip_text = reason
		if button.disabled and has_theme_icon(&"lock", &"Kit"):
			button.icon = get_theme_icon(&"lock", &"Kit")  # L6: a dimmed tab says so by its shape, not only its grey
		button.pressed.connect(_on_tab_pressed.bind(id))
		_tab_strip.add_child(button)
		_tab_buttons[id] = button
	_sync_buttons()


func _open_tab() -> void:
	PanelKit.clear_children(_tab_body, _retired)
	_scroll.scroll_vertical = 0
	var script := _script_of(_open)
	if script != null and _shown != NO_HEX:
		var tab := script.new() as TileTab
		_give_settings(tab)
		_tab_body.add_child(tab)
		_wire_tab(tab)
		tab.fill(Session.game, Session.player_tag(), _shown, _view)
		if _open == TAB_TOWN:
			_closed_note(tab)
		_place_fade.call_deferred()
		_queue_body_fit()
	elif _shown != NO_HEX and StringName(str(_view.get("case", ""))) == &"unexplored":
		_tab_body.add_child(_note(FOG_NOTE[0], [FOG_NOTE[1]]))
	_sync_buttons()


## Before the Town tab's facts, inside the tab: which tabs are dimmed here and why (their tooltips' reasons, once each; mockup
## v4, tab 5); on foreign land, where there are no strips, that is at the top, under the siege block, so it is seen without
## scrolling (L6). At sea, that nothing is built or raised there.
func _closed_note(tab: TileTab) -> void:
	if StringName(str(_view.get("case", ""))) == &"sea":
		tab.add_child(_note(SEA_NOTE[0], [SEA_NOTE[1]]))
		return
	var names: Array[String] = []
	var reasons: Array[String] = []
	for id: StringName in _tab_ids:
		var reason := str(_dimmed.get(id, ""))
		if reason == "":
			continue
		names.append(_label_of(id))
		if not reasons.has(reason):
			reasons.append(reason)
	if names.is_empty():
		return
	var verb := " is" if names.size() == 1 else " are"
	var note := _note(CLOSED_NOTE % (" and ".join(names) + verb), reasons)
	tab.add_child(note)
	var facts: Node = tab.call("facts") if tab.has_method("facts") else null
	if facts != null and facts.get_parent() == tab:
		tab.move_child(note, facts.get_index())


## The closed note shown on the open tab, or null (tests).
func closed_note() -> Control:
	var tab := _open_node()
	return tab.find_child("ClosedNote", true, false) as Control if tab != null else null


## A quiet boxed note (mockup v4): its title in the name's type, then its lines in the small text.
func _note(title: String, lines: Array[String]) -> PanelContainer:
	var note := PanelContainer.new()
	note.name = &"ClosedNote"
	note.theme_type_variation = &"PanelTileNote"
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 2)
	note.add_child(column)
	column.add_child(PanelKit.label(title, &"TileName"))
	for text: String in lines:
		var line := PanelKit.label(text, &"TileHint")
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(line)
	return note


## Forwards a tab's requests to the window's signals; open_tab_requested asks for the tab (show_tab decides).
func _wire_tab(tab: TileTab) -> void:
	tab.row_hovered.connect(func(card: Dictionary, anchor: Rect2) -> void: row_hovered.emit(card, anchor))
	tab.row_unhovered.connect(func() -> void: row_unhovered.emit())
	tab.works_requested.connect(_forward_works)
	tab.toast_requested.connect(func(text: String, tone: StringName) -> void: toast_requested.emit(text, tone))
	tab.app_requested.connect(func(what: StringName, args: Dictionary) -> void: app_requested.emit(what, args))
	tab.open_tab_requested.connect(_open_from_inside)


## Opens a tab asked for from inside the window (the footer's recruit row, the Army tab's line of a missing barracks). When
## the keyboard asked and its control is gone with the old tab, the focus moves to the barracks' tile on the Town tab, else
## to the tab's button.
func _open_from_inside(id: StringName) -> void:
	var keyed := not TileFocus.take(self).is_empty()
	if show_tab(id) and keyed:
		TileFocus.on_barracks.call_deferred(self, building_rows(), _tab_buttons.get(id) as Button)


## Remembers the keyboard's focus for after the rebuild's body fit (a second rebuild before it keeps the first one's).
func _keep_focus() -> void:
	var keys := TileFocus.take(self)
	if not keys.is_empty():
		_pending_focus = keys


## A closed screen whose saved control was rebuilt meanwhile (ScreenStack) asks for the focus on the control with `key`.
func take_back_focus(key: String) -> void:
	if _shown != NO_HEX and is_visible_in_tree():
		TileFocus.give_back(self, [key], _open)


func _give_settings(tab: Node) -> void:
	if tab != null and "settings" in tab:
		tab.set("settings", settings)


func _forward_works(request: Dictionary) -> void:
	var args: Dictionary = request.get("args", {})
	works_requested.emit(StringName(str(request.get("what", ""))), args)


## The open tab's node, or null when none is open (tests and tools read the tab's own accessors through it).
func tab_node() -> Node:
	return _open_node()


func _open_node() -> Node:
	if _tab_body == null or _tab_body.get_child_count() == 0:
		return null
	var first := _tab_body.get_child(0)
	return first if first is TileTab else null


func _sync_buttons() -> void:
	for id: Variant in _tab_buttons:
		var button := _tab_buttons[id] as Button
		if button != null:
			button.set_pressed_no_signal(StringName(str(id)) == _open)


func _script_of(id: StringName) -> GDScript:
	if id == &"":
		return null
	for script: GDScript in _scripts():
		if TileTabs.id_of(script) == id:
			return script
	return null


func _label_of(id: StringName) -> String:
	var script := _script_of(id)
	if script == null:
		return str(id)
	return str(script.get_script_constant_map().get("LABEL", str(id)))


func _on_tab_pressed(id: StringName) -> void:
	show_tab(id)


# --- the header (TileHeader) --------------------------------------------------------------------------------------------


## The words of the badges shown (tests read them, in order).
func badge_texts() -> PackedStringArray:
	return _header.badge_texts()


## The header part (tests and tools read its emblem and icon buttons).
func header() -> TileHeader:
	return _header


## The close button (tests).
func close_button() -> Button:
	return %Close as Button


## The close cross's box in the button's own coordinates (tests check it is centred).
func close_glyph_rect() -> Rect2:
	return _header.close_glyph_rect()


## The close button: the App clears the selection (the map's hex, so the window and the map agree); with no App, the window
## clears itself.
func _on_close_pressed() -> void:
	if app_requested.get_connections().is_empty():
		clear()
		return
	app_requested.emit(&"close_tile", {})


func _on_owner_pressed(tag: StringName) -> void:
	if tag != &"":
		country_requested.emit(tag)


## The App's works requests: true when a listener took the request, else false and the job line acts itself.
func _ask_app(what: StringName, args: Dictionary) -> bool:
	if works_requested.get_connections().is_empty():
		return false
	works_requested.emit(what, args)
	return true


# --- the fade (L1) ------------------------------------------------------------------------------------------------------


## Lays the fade over the foot of the scroll area while more of the body lies below.
func _place_fade() -> void:
	if _fade == null or _scroll == null:
		return
	var bar := _scroll.get_v_scroll_bar()
	var more := bar.max_value - bar.page > bar.value + 1.0
	var width := _scroll.size.x - (bar.size.x if bar.visible else 0.0)
	_fade.position = _frame.position + _scroll.position + Vector2(0.0, _scroll.size.y - FADE_H)
	_fade.size = Vector2(maxf(width, 0.0), FADE_H)
	_fade.visible = more and _shown != NO_HEX
	_fade.queue_redraw()


## Whether the fade shows (tests).
func fade_shown() -> bool:
	return _fade != null and _fade.visible


func _draw_fade() -> void:
	var clear := Tokens.TILE_BODY
	clear.a = 0.0
	var size_f := _fade.size
	_fade.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size_f.x, 0.0), size_f, Vector2(0.0, size_f.y)]),
		PackedColorArray([clear, clear, Tokens.TILE_BODY, Tokens.TILE_BODY]))


# --- fit ---------------------------------------------------------------------------------------------------------------


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_node_ready():
		_fit_later()


## The window is TILE_WINDOW_W wide and as tall as the room from its top edge to the foot of the viewport.
func _fit_later() -> void:
	if not _fit_queued:
		_fit_queued = true
		_fit.call_deferred()


func _fit() -> void:
	_fit_queued = false
	if not is_inside_tree():
		return
	var top := global_position.y if visible else float(Tokens.BAR_H)
	var want := maxf(0.0, get_viewport_rect().size.y - top)
	if not is_equal_approx(custom_minimum_size.y, want):
		custom_minimum_size.y = want
		size.y = want


## Fits the open tab's body to its room at the start of the next frame (after the layout of this one).
func _queue_body_fit() -> void:
	if _body_fit_queued or not is_inside_tree():
		return
	_body_fit_queued = true
	get_tree().process_frame.connect(_fit_body, CONNECT_ONE_SHOT)


func _fit_body() -> void:
	_body_fit_queued = false
	fit_now()


## Fits the tab body to the room now (TileBoxes.fit): the ranked parts hide, highest first, until the body fits; the body
## scrolls only when it still does not (tests and tools call it after a layout; the window calls it a frame after a change).
func fit_now() -> void:
	if _shown == NO_HEX or not is_inside_tree():
		return
	var keys := _pending_focus if not _pending_focus.is_empty() else TileFocus.take(self)
	_fit_tab()
	if _pending_scroll > 0:
		_scroll.scroll_vertical = _pending_scroll
		_pending_scroll = 0
	_place_fade.call_deferred()
	_pending_focus = []
	TileFocus.give_back(self, keys, _open)  # a rebuild, or a part the fit moved, must not leave the keyboard nowhere


## The open tab fitted to its room now (TileBoxes.fit_window).
func _fit_tab() -> void:
	_fit_hidden = TileBoxes.fit_window(_open_node() as TileTab, _tab_body, _body_pad, _scroll, FOOTER_FULL_H - _work_band.size.y)


## The ranked parts the last fit hid (tests and tools).
func fit_hidden() -> int:
	return _fit_hidden


## Whether the body's scrollbar shows (the fallback when the real content alone does not fit).
func scrollbar_shown() -> bool:
	return _scroll.get_v_scroll_bar().visible and _scroll.get_v_scroll_bar().is_visible_in_tree()
