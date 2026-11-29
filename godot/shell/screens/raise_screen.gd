## The Raise companies window (tile-window spec R27; TW14; recruitment-queue.md section 8, task RQ11). Opened for one hex
## with open_for(hex): the place, the men to levy and the queue's count, the refusal every row shares (said once under the
## head), the arms banner (only when the model gives arms), a search box, a filter (All, Can raise) and one tall CompanyRow
## per kind with its stepper, from the same TileArmy rows the Army tab uses. A plus queues one company and a minus
## withdraws the newest one of the kind, through Session.act (never by touching the state); the window refreshes when the
## game version changes and keeps the focus on its button. Esc closes it (ScreenStack pops it). It reads only what
## TileArmy gives the viewer, so a foreign or fogged hex shows no rows and no place.
class_name RaiseScreen
extends Screen

const FILTER_ALL := &"all"
const FILTER_CAN := &"can"
const NO_HEX := Vector2i(-1, -1)
const NOTHING_NOTE := "No company can be raised here."
const NO_MATCH_NOTE := "No company matches."

@onready var _frame: ModalFrame = $Center/Frame

var _hex := NO_HEX
var _data: Dictionary = {}
var _version := -1
var _head: Label = null
var _stop: Control = null
var _refusal: Label = null
var _banner: Label = null
var _search: LineEdit = null
var _filter: Segmented = null
var _rows_box: VBoxContainer = null
var _note: Label = null
var _rows: Array[CompanyRow] = []
var _retired: Array[Node] = []
var _ui_built := false


func _init() -> void:
	kind = Screen.Kind.MODAL
	screen_id = &"raise_screen"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_ensure_ui()
	_refresh()


func on_enter() -> void:
	_ensure_ui()
	_refresh()
	default_focus = get_path_to(_search)


## Esc closes the window (ScreenStack pops it).
func back() -> bool:
	return false


## Shows the window for `hex`.
func open_for(hex: Vector2i) -> void:
	_hex = hex
	if _ui_built:
		_refresh()


func shown_hex() -> Vector2i:
	return _hex


func frame() -> ModalFrame:
	_ensure_ui()
	return _frame


func head_label() -> Label:
	_ensure_ui()
	return _head


## The shared refusal under the head, "" when there is none.
func refusal_text() -> String:
	_ensure_ui()
	return _refusal.text.strip_edges()


## The arms banner label (hidden while the model gives no arms).
func banner_label() -> Label:
	_ensure_ui()
	return _banner


func search_box() -> LineEdit:
	_ensure_ui()
	return _search


func filter_bar() -> Segmented:
	_ensure_ui()
	return _filter


func note_label() -> Label:
	_ensure_ui()
	return _note


## The tall company rows now shown, in display order.
func company_rows() -> Array[CompanyRow]:
	return _rows.duplicate()


## Sets the typed text and shows the matching rows, as typing does.
func set_query(text: String) -> void:
	_ensure_ui()
	_search.text = text
	_render()


## Picks the filter (FILTER_ALL or FILTER_CAN).
func set_filter(id: StringName) -> void:
	_ensure_ui()
	_filter.select(id, true)


## A click on a plus, or the tests' call: one company of `kind_id` through Session.act, which checks again and does it or
## refuses with its words. The toast is the queuing's words, or the refusal's reason.
func raise_company(kind_id: int) -> void:
	var verdict := Session.act("raise", {"hex": _hex, "kind": kind_id, "count": 1})
	var ok := bool(verdict.get("ok", false))
	var words := QueueView.queued_toast(Session.game, kind_id, _hex, int(verdict.get("ready_turn", 0))) if ok else ""
	_tell(verdict, words)


## A click on a minus: the newest queued company of the kind is withdrawn through Session.act (no confirm box), with its
## toast. Nothing with none queued.
func withdraw_kind(kind_id: int) -> void:
	var m := QueueView.newest(Session.game, Session.player_tag(), _hex, kind_id) if Session.game != null else null
	if m == null:
		return
	var words := QueueView.withdrawn_toast(Session.game, m)
	_tell(Session.act("withdraw", {"muster": m.id}), words)


## The toast of an act (`words` when it was done, else the refusal's reason), then the window anew.
func _tell(verdict: Dictionary, words: String) -> void:
	var ok := bool(verdict.get("ok", false))
	if ctx != null:
		ctx.toast(words if ok else str(verdict.get("reason", "")), &"plain" if ok else &"warn")
	_refresh()


## Shows `raise` (a TileArmy raise block) as the content, until the next refresh reads the game again.
func show_raise(raise: Dictionary) -> void:
	_ensure_ui()
	_data = raise
	_render()


func _process(_delta: float) -> void:
	var game := Session.game
	if _ui_built and game != null and game.version != _version:
		_refresh()


func _ensure_ui() -> void:
	if _ui_built or _frame == null:
		return
	_ui_built = true
	_frame.closed.connect(_on_close_pressed)
	var body := _frame.body()
	_head = PanelKit.label("", &"Hint")
	_head.clip_text = true  # one line: nothing under it moves as the queue's count changes
	_head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(_head)
	# The shared refusal's line stands in every state (blank with none), so that no button moves when it comes or goes.
	var refusal_line := HBoxContainer.new()
	refusal_line.name = &"Refusal"
	refusal_line.add_theme_constant_override(&"separation", Tokens.S2)
	_stop = TileGlyph.make(TileGlyph.STOP, 16.0)
	_stop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	refusal_line.add_child(_stop)
	_refusal = PanelKit.label(" ", &"HintBad")
	_refusal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refusal_line.add_child(_refusal)
	body.add_child(refusal_line)
	_banner = PanelKit.label("", &"Hint")
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.visible = false
	body.add_child(_banner)
	_search = LineEdit.new()
	_search.placeholder_text = "Search companies"
	_search.clear_button_enabled = true
	_search.accessibility_name = "Search companies"
	_search.text_changed.connect(_on_query_changed)
	body.add_child(_search)
	_filter = Segmented.new()
	_filter.set_options([{"id": FILTER_ALL, "label": "All"}, {"id": FILTER_CAN, "label": "Can raise"}])
	_filter.select(FILTER_ALL)
	_filter.changed.connect(_on_filter_changed)
	body.add_child(_filter)
	_rows_box = VBoxContainer.new()
	_rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_rows_box)
	_note = PanelKit.label("", &"Hint")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_note)
	default_focus = get_path_to(_search)


## Reads the game again, then draws.
func _refresh() -> void:
	if not _ui_built:
		return
	var game := Session.game
	_version = game.version if game != null else -1
	_data = TileArmy.of(game, Session.player_tag(), _hex).get("raise", {}) if game != null else {}
	_render()


func _render() -> void:
	# The focused button's key, kept across the new rows (a mouse's focus stays unseen).
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var key := ""
	var seen := false
	if focused != null and _rows_box.is_ancestor_of(focused):
		key = str(focused.get_meta(TileFocus.KEY, ""))
		seen = focused.has_focus(true)
	PanelKit.clear_children(_rows_box, _retired)
	_rows.clear()
	var has_data := not _data.is_empty()
	_head.text = _head_text() if has_data else ""
	_head.visible = has_data
	var arms: Dictionary = _data.get("arms", {})
	_banner.visible = not arms.is_empty()
	_banner.text = ""
	if not arms.is_empty():
		_banner.text = "Arms in stores %s · %s" % [str(arms.get("in_stores", "")), str(arms.get("premium_text", ""))]
	var shared := str(_data.get("shared", ""))
	_refusal.text = shared if shared != "" else " "
	_refusal.tooltip_text = shared
	_refusal.mouse_filter = Control.MOUSE_FILTER_PASS
	var wraps := bool(_data.get("shared_wraps", false))
	_refusal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wraps else TextServer.AUTOWRAP_OFF
	_refusal.clip_text = not wraps
	_refusal.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if wraps else TextServer.OVERRUN_TRIM_ELLIPSIS
	_stop.modulate.a = 1.0 if shared != "" else 0.0
	_search.editable = has_data
	for row: Dictionary in _data.get("rows", []):
		if not _shown(row):
			continue
		var company := CompanyRow.make(row, CompanyRow.TALL)
		company.plus_pressed.connect(raise_company)
		company.minus_pressed.connect(withdraw_kind)
		_rows_box.add_child(company)
		_rows.append(company)
	_note.visible = _rows.is_empty()
	_note.text = NOTHING_NOTE if not has_data else NO_MATCH_NOTE
	if key != "":
		_refocus(key, seen)


## Gives the focus back to the button with `key`, or to the search box when its row is shown no more.
func _refocus(key: String, seen: bool) -> void:
	var button := TileFocus.find(_rows_box, key)
	(button if button != null else _search as Control).grab_focus(not seen)


## The place and the men to levy: the place name only on a hex whose raise block exists (own settlement), so a foreign or
## fogged hex gives nothing away.
func _head_text() -> String:
	var place := Military.hex_text(Session.game, _hex) if Session.game != null else ""
	var head := str(_data.get("head", ""))
	return "%s · %s" % [place, head] if place != "" else head


func _shown(row: Dictionary) -> bool:
	var query := _search.text.strip_edges().to_lower()
	if query != "" and not str(row.get("name", "")).to_lower().contains(query):
		return false
	if _filter.selected_id() == FILTER_CAN:
		return StringName(str(row.get("state", ""))) == TileArmy.STATE_READY and int(row.get("can_raise", 0)) > 0
	return true


func _on_query_changed(_text: String) -> void:
	_render()


func _on_filter_changed(_id: Variant) -> void:
	_render()


func _on_close_pressed() -> void:
	finished.emit(&"close")


func _exit_tree() -> void:
	PanelKit.free_retired(_retired)
