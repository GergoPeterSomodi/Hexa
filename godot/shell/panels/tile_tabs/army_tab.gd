## The Army tab of the tile window (tile-window spec R14, R21, R22, R24, R26, R27; the approved mockups, Appendix B;
## recruitment-queue.md section 8, task RQ11). Two parts:
##   Armies here: the viewer's own armies on the hex (name, state line, men, and an open arrow that selects the army) and the
##   foreign armies in sight (named "An army of <country>", men exact, read-only: no arrow, no state line).
##   Raise a company here (own settlements only): the head line ("Men to levy ... · queue 2 of 5"), the arms banner when
##   the model gives arms (absent until M9.5), one compact CompanyRow per kind with its stepper (the companies of the kind
##   queued here), the queue's list under the rows ("Queued": one QueueRow a company in training order, each with its minus),
##   and "Show all", which asks the App for the Raise companies window. A refusal every row shares (no barracks, a full
##   queue, a siege, an enemy army) is said once under the head, on the counts' line after them, and the rows keep their own
##   small line (issue 436); the line of a missing barracks is a button that opens the Town tab.
## The 540 banner design (2026-11-26): on your own land, under all that, two pairs of placeholder boxes (TileBoxes): Garrison
## and Muster log, Orders and Supply lines. Their rows are examples (muted, "soon"), except where the game already knows the value:
## the walls and the men of the garrison (the view's Fortress row) and the move points of your army here (TileArmy).
## The window's fit (no scrollbar): the placeholders hide first (Orders and Supply lines before the others). Where the tab is
## still too tall, the company and queue rows take one line each and the "Raise a company here" title gives way to the
## counts; where it is still too tall, the army cards give way to one "Select army" button on the head line. The company rows
## and the queue's rows never hide. The fit measures the tab as with a full queue (measure_full), and nothing above a
## stepper changes height as companies are queued or withdrawn: no button moves under the pointer (the owner's decision 34).
## The tab changes the game only through Session.act (the plus queues one company, a minus withdraws one, each with its toast)
## and requests the App for the rest (app_requested). The company hover card is CompanyCard.of, given through row_hovered.
## Only the open tab exists and the window rebuilds it on each refresh, so fill builds everything once.
class_name ArmyTab
extends TileTab

const ID := &"army"
const LABEL := "Army"
const ORDER := 30
const FIGURE_ARMY := &"army"
const SELECT_TEXT := "Select"
const SHORT_ONE := "Select army"
const SHORT_MANY := "Select army (%d)"
const SHORT_FOREIGN := "Armies here (%d)"
const SHORT_NEXT := "Selects %s. On the map, Tab goes to the next army."
const RAISE_TITLE := "Raise a company here"
const QUEUE_TITLE := "Queued"
const NO_BARRACKS_TIP := "Click to open the Town tab."
const NOW_TIP := "No company can be queued here now."
const HEAD := &"TileHead"
const LAND_NOT := [&"sea", &"unexplored", &"sandbox"]
const LAND_FACTS := preload("res://shell/panels/tile_tabs/land_facts.gd")
## The example rows of the placeholder boxes (key, value).
const MUSTER_ROWS: Array = [["Last season", "Pikemen raised"], ["A year ago", "Levy of 500"], ["Two years ago", "none"]]
const SUPPLY_ROWS: Array = [["Depot", "this town"], ["Reach", "3 hexes"], ["Foraging", "poor in winter"], ["Stores", "4 seasons"]]
## The raise block's gap between its parts and between its rows, and both in a short window; the gap between queue rows; in
## logical pixels.
const BLOCK_GAP := 4
const TIGHT_GAP := 2
const QUEUE_GAP := 1
## The height of a head with room above it.
const HEAD_GAP_H := 26.0
## The "Queued" head's height in a tall window: a little less room above it, so that three armies, four kinds and a full
## queue keep the tall rows at 1920 x 1080.
const QUEUE_HEAD_GAP_H := 22.0

var _game: Game = null
var _viewer: StringName = &""
var _hex: Vector2i = HexPanelContract.NO_HEX
var _rows: Array[CompanyRow] = []
var _queue_rows: Array[QueueRow] = []
var _open: Array[Button] = []
var _show_all: KitButton = null
var _armies_block: VBoxContainer = null
var _armies_short: Button = null
var _barracks_line: Button = null
var _block: VBoxContainer = null
var _rows_box: VBoxContainer = null
var _queue_box: VBoxContainer = null
var _title: Label = null
var _queue_title: Label = null
## The stand-in for a full queue (measure_full), made at the first fit.
var _full_title: Label = null
var _full_box: VBoxContainer = null
var _head_counts: Label = null
var _counts: Label = null


## Shown on every land case but the sandbox (R14): not sea, not unexplored, not the sandbox.
static func applies(view: Dictionary) -> bool:
	return not (view.get("case", &"") in LAND_NOT)


## Dimmed with the model's reason (TileView army.reason) when the viewer can neither raise here nor sees an army here.
static func dimmed(view: Dictionary) -> String:
	var army: Dictionary = view.get("army", {})
	if bool(army.get("raise_offered", false)) or int(army.get("armies_seen", 0)) > 0:
		return ""
	return str(army.get("reason", ""))


func fill(game: Game, viewer: StringName, hex: Vector2i, view: Dictionary) -> void:
	_game = game
	_viewer = viewer
	_hex = hex
	var data := TileArmy.of(game, viewer, hex)
	var armies: Array = data.get("armies", [])
	_build_armies(armies)
	var raise: Dictionary = data.get("raise", {})
	if not raise.is_empty():
		_build_raise(raise, armies)
	if _show_all != null:
		_show_all.theme_type_variation = &"ButtonTileSmall"  # after its _ready, which sets the kind's variation
	if TileBoxes.allowed(view):
		_placeholders(game, view, armies)


## The placeholder pairs of your own land (see the module comment): real rows where the game knows the value.
func _placeholders(game: Game, view: Dictionary, armies: Array) -> void:
	var garrison := garrison_of(game, view)
	var walls: Array = ["Walls", "none", true] if garrison.is_empty() else ["Walls", garrison[0], false]
	var men: Array = ["Men", "none", true] if garrison.is_empty() else ["Men", garrison[1], false]
	var garrison_box := TileBoxes.box("Garrison", [walls, men, ["Captain", "none", true]], true)
	var points := ""
	for row: Dictionary in armies:
		if bool(row.get("own", false)) and str(row.get("points_text", "")) != "":
			points = str(row["points_text"])
			break
	var orders := TileBoxes.box("Orders", [["Standing order", "Hold", true], ["Destination", "none", true],
		["Move points", points, false] if points != "" else ["Move points", "-", true], ["Stance", "Attack", true]], true)
	add_child(TileBoxes.pair(garrison_box, TileBoxes.box("Muster log", MUSTER_ROWS, true), TileBoxes.RANK_PAIR_LOW))
	add_child(TileBoxes.pair(orders, TileBoxes.box("Supply lines", SUPPLY_ROWS, true), TileBoxes.RANK_PAIR_HIGH))


## The garrison as the view's Fortress row tells it: [walls, men] ("Town walls", "800 of 800"), or [] with no fortress here.
static func garrison_of(game: Game, view: Dictionary) -> Array:
	for raw: Variant in (view.get("land", {}) as Dictionary).get("war_rows", []) as Array:
		var cells := raw as Array
		if str(cells[0]) != LAND_FACTS.FORTRESS_ROW:
			continue
		var per := game.defs.war.garrison_per_level if game != null and game.defs != null and game.defs.war != null else 0
		var words := LAND_FACTS.fortress_words(str(cells[2]), per)
		var at := words.find(", garrison ")
		if at < 0:
			return [words, "-"]
		return [words.substr(0, at), words.substr(at + 11)]
	return []


## The rows of the armies here, for the tests: each army's row node (its open arrow sits on it, own armies only).
func open_buttons() -> Array[Button]:
	return _open.duplicate()


## The compact company rows, in display order.
func company_rows() -> Array[CompanyRow]:
	return _rows.duplicate()


## The queue's rows, in training order.
func queue_rows() -> Array[QueueRow]:
	return _queue_rows.duplicate()


## The Show all button, or null when no raise block is shown.
func show_all_button() -> KitButton:
	return _show_all


## The line of a missing barracks (a button that opens the Town tab), or null.
func barracks_button() -> Button:
	return _barracks_line


## The one button the armies give way to in a short window (hidden otherwise), or null without a raise block.
func armies_short_button() -> Button:
	return _armies_short


## A click on a plus, or the tests' call: one company queued through Session.act (the action `raise`), and its toast
## (recruitment-queue.md section 8: "Queued ... ready Summer 1481."), or the refusal's reason.
func raise_company(kind: int) -> void:
	var verdict := Session.act("raise", {"hex": _hex, "kind": kind, "count": 1})
	if bool(verdict.get("ok", false)):
		toast_requested.emit(QueueView.queued_toast(_game, kind, _hex, int(verdict.get("ready_turn", 0))), &"plain")
	else:
		toast_requested.emit(str(verdict.get("reason", "")), &"warn")


## A click on a kind's minus: the newest queued company of the kind is withdrawn. Nothing with none queued.
func withdraw_kind(kind: int) -> void:
	var m := QueueView.newest(_game, _viewer, _hex, kind)
	if m != null:
		withdraw(m.id)


## A click on a queue row's minus: that company is withdrawn through Session.act (the action `withdraw`; no confirm box),
## with its toast ("Withdrawn: ..."), or the refusal's reason.
func withdraw(muster_id: int) -> void:
	var m := Recruiting.entry(_game, muster_id)
	var words := QueueView.withdrawn_toast(_game, m) if m != null and m.tag == _viewer else ""
	var verdict := Session.act("withdraw", {"muster": muster_id})
	if bool(verdict.get("ok", false)):
		toast_requested.emit(words, &"plain")
	else:
		toast_requested.emit(str(verdict.get("reason", "")), &"warn")


func _build_armies(rows: Array) -> void:
	add_theme_constant_override(&"separation", Tokens.S1)  # the 540 banner design: a short window keeps its raise rows
	_armies_block = _column(&"ArmiesBlock", BLOCK_GAP)
	add_child(_armies_block)
	_armies_block.add_child(_head("Armies here", false))
	if rows.is_empty():
		_armies_block.add_child(PanelKit.label("No armies here", &"TileHint"))
		return
	for row: Dictionary in rows:
		_armies_block.add_child(_army_row(row))


## One army as mockup v4's small card: the figure on a wooden icon tile, the title (own name, or "An army of <country>"), one
## small line (the men, and for an own army its state), and the Select button (own armies only).
func _army_row(row: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = &"PanelTileUnit"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", Tokens.S2 + 2)
	card.add_child(line)
	line.add_child(icon_tile(self, FIGURE_ARMY))
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override(&"separation", 0)
	var name_label := PanelKit.label(_army_title(row), &"TileName")
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(name_label)
	var small := PanelKit.label(_army_line(row), &"TileHint")
	var own := bool(row.get("own", false))
	card.tooltip_text = "%s: %s%s" % [_army_title(row), small.text, "" if own else "\nNot yours: seen, not commanded."]
	# One line (the 540 banner design: a short window keeps its raise rows); the whole line is the card's tooltip.
	small.clip_text = true
	small.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(small)
	line.add_child(text)
	if own:
		line.add_child(_open_button(row))
	return card


static func _army_title(row: Dictionary) -> String:
	return str(row.get("name", "")) if bool(row.get("own", false)) else "An army of %s" % str(row.get("country", ""))


## The men, and for an own army its state and the points left.
static func _army_line(row: Dictionary) -> String:
	var parts: Array[String] = [str(row.get("men_text", ""))]
	if bool(row.get("own", false)):
		for key: String in ["state_text", "points_text"]:
			if str(row.get(key, "")) != "":
				parts.append(str(row[key]))
	return " · ".join(parts)


func _open_button(row: Dictionary) -> Button:
	var open := Button.new()
	open.theme_type_variation = &"ButtonTileAct"
	open.focus_mode = Control.FOCUS_ALL
	open.mouse_filter = Control.MOUSE_FILTER_STOP
	open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var name_text := str(row.get("name", ""))
	open.text = SELECT_TEXT
	open.tooltip_text = "Select %s" % name_text
	open.accessibility_name = "Select %s" % name_text
	open.pressed.connect(_on_open_pressed.bind(int(row["id"])))
	TileFocus.mark(open, "army:%d" % int(row["id"]), ["armies_short"])
	_open.append(open)
	return open


func _on_open_pressed(army_id: int) -> void:
	app_requested.emit(&"select_army", {"army": army_id, "hex": _hex})


## The raise block of an own settlement (recruitment-queue.md section 8): the head with Show all, the line of the counts and
## the shared refusal, the arms banner (only when the model has arms), one compact row a kind and the queue's list.
func _build_raise(raise: Dictionary, armies: Array) -> void:
	_block = _column(&"RaiseBlock", BLOCK_GAP)
	add_child(_block)
	var counts := str(raise.get("head", ""))
	_block.add_child(_head_line(counts, armies))
	_block.add_child(_status_line(counts, raise))
	var arms: Dictionary = raise.get("arms", {})
	if not arms.is_empty():
		var banner := PanelKit.label("Arms in stores %s · %s" % [str(arms.get("in_stores", "")), str(arms.get("premium_text", ""))],
			&"TileHint")
		banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_block.add_child(banner)
	_rows_box = _column(&"Companies", BLOCK_GAP)
	_block.add_child(_rows_box)
	for raw: Variant in raise.get("rows", []):
		var company := CompanyRow.make(raw as Dictionary, CompanyRow.COMPACT)
		company.plus_pressed.connect(raise_company)
		company.minus_pressed.connect(withdraw_kind)
		company.hovered.connect(_on_company_hovered.bind(company))
		company.unhovered.connect(_on_company_left)
		_rows_box.add_child(company)
		_rows.append(company)
	_build_queue(raise.get("queue", []))
	TileBoxes.step(_block, TileBoxes.RANK_TIGHT_ROWS, _set_tight)
	TileBoxes.step(_armies_block, TileBoxes.RANK_ARMIES_SHORT, _set_armies_short)


## The head line: the title, in a short window the counts in its place and the armies' one button, and Show all at the right
## (the 540 banner design: the rows keep their room in a short window).
func _head_line(counts: String, armies: Array) -> HBoxContainer:
	var head_line := HBoxContainer.new()
	head_line.name = &"RaiseHead"
	head_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_line.add_theme_constant_override(&"separation", Tokens.S2)
	_title = _head(RAISE_TITLE, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_line.add_child(_title)
	_head_counts = PanelKit.label(counts, &"TileHint")
	_head_counts.name = &"HeadCounts"
	_head_counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head_counts.clip_text = true
	_head_counts.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head_line.add_child(_head_counts)
	_armies_short = _short_button(armies)
	head_line.add_child(_armies_short)
	_show_all = KitButton.new()
	_show_all.kind = KitButton.Kind.SMALL
	_show_all.text = "Show all"
	_show_all.size_flags_horizontal = Control.SIZE_SHRINK_END
	_show_all.size_flags_vertical = Control.SIZE_SHRINK_END
	_show_all.focus_mode = Control.FOCUS_ALL
	_show_all.mouse_filter = Control.MOUSE_FILTER_STOP
	_show_all.pressed.connect(_on_show_all_pressed)
	TileFocus.mark(_show_all, "show_all")
	head_line.add_child(_show_all)
	return head_line


## The armies in one button: it selects your first army here (greyed with only foreign ones); its tooltip lists them all.
func _short_button(armies: Array) -> Button:
	var button := Button.new()
	button.name = &"ArmiesShort"
	button.theme_type_variation = &"ButtonTileSmall"
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	var lines := PackedStringArray(["Armies here:"])
	var own: Array[Dictionary] = []
	for row: Dictionary in armies:
		lines.append("%s: %s" % [_army_title(row), _army_line(row)])
		if bool(row.get("own", false)):
			own.append(row)
	if own.is_empty():
		button.text = SHORT_FOREIGN % armies.size()
		button.disabled = true
	else:
		button.text = SHORT_ONE if own.size() == 1 else SHORT_MANY % own.size()
		lines.append(SHORT_NEXT % str(own[0]["name"]))
		button.accessibility_name = "Select %s" % str(own[0]["name"])
		button.pressed.connect(_on_open_pressed.bind(int(own[0]["id"])))
	button.tooltip_text = "\n".join(lines)
	button.set_meta(&"armies", armies.size())
	TileFocus.mark(button, "armies_short")
	return button


## The queue's list under the rows (section 8): the "Queued" head and one row a company in training order; nothing, not even
## the head, with an empty queue.
func _build_queue(queue: Array) -> void:
	if queue.is_empty():
		return
	_queue_title = _head(QUEUE_TITLE, true)
	_block.add_child(_queue_title)
	_queue_box = _column(&"QueueList", QUEUE_GAP)
	_block.add_child(_queue_box)
	for i: int in queue.size():
		var row: Dictionary = queue[i]
		# The keyboard's focus after the player's own withdrawal: the row that takes its place, else the one before, else the
		# kind's minus (greyed by then: Enter does nothing). A row that goes on its own (its company is ready) hands the focus
		# to the kind's minus where that is greyed, else to the tab's button: never to a control that would act unasked.
		var minus := "minus:%d" % int(row["kind"])
		var pressed: Array = []
		for j: int in [i + 1, i - 1]:
			if j >= 0 and j < queue.size():
				pressed.append(QueueRow.focus_key(int((queue[j] as Dictionary)["id"])))
		pressed.append(minus)
		var alone := queue.filter(func(q: Dictionary) -> bool: return int(q["kind"]) == int(row["kind"])).size() == 1
		var line := QueueRow.make(row, pressed, [minus] if alone else [])
		line.withdraw_pressed.connect(withdraw)
		_queue_box.add_child(line)
		_queue_rows.append(line)


## The window's fit measures the tab as with a full queue (TileTab.measure_full), so the rows' form and the armies' follow
## the window and what stands here, never the queue's length: while `on`, a stand-in list of the queue's full size shows in
## the list's place. False without a raise block (nothing can ever be queued by this viewer here).
func measure_full(on: bool) -> bool:
	if _block == null:
		return false
	if on and _full_box == null:
		_full_title = _head(QUEUE_TITLE, true)
		_block.add_child(_full_title)
		_full_box = _column(&"QueueFull", QUEUE_GAP)
		_block.add_child(_full_box)
		for i: int in _game.defs.recruit_queue_size:
			_full_box.add_child(QueueRow.make({"id": -1 - i, "no": i + 1, "kind": 0, "name": " ", "state": ""}, [], []))
	for part: Control in [_full_title, _full_box]:
		if part != null:
			part.visible = on
	for part: Control in [_queue_title, _queue_box]:
		if part != null:
			part.visible = not on
	return true


## The short window's one-line rows (TileBoxes' step).
func _set_tight(on: bool) -> void:
	add_theme_constant_override(&"separation", TIGHT_GAP if on else Tokens.S1)
	_block.add_theme_constant_override(&"separation", TIGHT_GAP if on else BLOCK_GAP)
	_rows_box.add_theme_constant_override(&"separation", TIGHT_GAP if on else BLOCK_GAP)
	_title.visible = not on
	_head_counts.visible = on
	_counts.visible = not on
	for row: CompanyRow in _rows:
		row.set_tight(on)
	for title: Label in [_queue_title, _full_title]:
		if title != null:
			title.custom_minimum_size.y = 0.0 if on else QUEUE_HEAD_GAP_H
	for box: VBoxContainer in [_queue_box, _full_box]:
		if box != null:
			box.add_theme_constant_override(&"separation", QUEUE_GAP)
			for line: Node in box.get_children():
				(line as QueueRow).set_tight(on)


## The short window's armies (TileBoxes' step): the cards give way to the head line's button (none with no army here).
func _set_armies_short(on: bool) -> void:
	_armies_block.visible = not on
	_armies_short.visible = on and int(_armies_short.get_meta(&"armies")) > 0


## The line under the head, there in every state and one line high, so that nothing under it moves as the queue changes: the
## counts (a short window shows them on the head line), then the shared refusal after a red stop sign, the reason whole as
## the line's tooltip; with none, blank room. The line of a missing barracks is a button that opens the Town tab. Only
## words no queuing changes (a missing barracks, an occupation) may wrap.
func _status_line(counts: String, raise: Dictionary) -> HBoxContainer:
	var words := str(raise.get("shared", ""))
	var line := HBoxContainer.new()
	line.name = &"Refusal"
	line.add_theme_constant_override(&"separation", Tokens.S2)
	line.mouse_filter = Control.MOUSE_FILTER_PASS if words != "" else Control.MOUSE_FILTER_IGNORE
	line.tooltip_text = words + "\n" + NOW_TIP if words != "" else ""
	_counts = PanelKit.label(counts, &"TileHint")
	_counts.name = &"RaiseCounts"
	line.add_child(_counts)
	var stop := TileGlyph.make(TileGlyph.STOP, 16.0)
	stop.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stop.modulate.a = 1.0 if words != "" else 0.0
	line.add_child(stop)
	if bool(raise.get("no_barracks", false)):
		_barracks_line = Button.new()
		_barracks_line.name = &"NoBarracksLine"
		_barracks_line.theme_type_variation = &"ButtonTileCancel"
		_barracks_line.text = words
		_barracks_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_barracks_line.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_barracks_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_barracks_line.focus_mode = Control.FOCUS_ALL
		_barracks_line.tooltip_text = words + "\n" + NO_BARRACKS_TIP
		_barracks_line.pressed.connect(func() -> void: open_tab_requested.emit(TownTab.ID))
		TileFocus.mark(_barracks_line, "barracks_line")
		line.add_child(_barracks_line)
		return line
	var text := PanelKit.label(words if words != "" else " ", &"TileHintBad")  # a blank keeps the line's height
	if bool(raise.get("shared_wraps", false)):
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		text.clip_text = true
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	return line


static func _column(column_name: StringName, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = column_name
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", gap)
	return column


## A small-caps group head; `gap` puts room above it (a group after another).
static func _head(text: String, gap: bool) -> Label:
	var head := PanelKit.label(text, HEAD)
	head.uppercase = true
	if gap:
		head.custom_minimum_size.y = HEAD_GAP_H
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return head


func _on_show_all_pressed() -> void:
	app_requested.emit(&"raise_screen", {"hex": _hex})


## The pointer or the keyboard is on a company row: its CompanyCard, anchored to the row. A kind with no card (not raisable
## here) shows none.
func _on_company_hovered(kind: int, company: CompanyRow) -> void:
	var card := CompanyCard.of(_game, _viewer, _hex, kind)
	if card.is_empty():
		return
	row_hovered.emit(card, Rect2(company.get_global_rect()))


func _on_company_left() -> void:
	row_unhovered.emit()
