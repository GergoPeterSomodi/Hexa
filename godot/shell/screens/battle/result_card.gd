## The battle window's result card: the winner's arms, the title, how it ended, what each army lost and has left (the
## viewer's first) and where the loser goes. For a battle no longer kept it shows what the game still knows of it: the note,
## the totals and the result. It shows BattleWindowView's `card`, or BattleView's totals.
class_name BattleResultCard
extends Control

const WIDTH := 440.0
## The card's top over the board, under the header; a taller card or a shorter window moves it up.
const TOP := 226.0
const TOP_MIN := 38.0
const PAD := Vector2(24.0, 12.0)
const ARMS_PX := Vector2(34.0, 40.0)
const TITLE_PX := 21
const HOW_PX := 20
const HEAD_PX := 17
const CELL_PX := 21
const TEXT_PX := 16
const FIRST_COLUMN := 120.0
## The type of the row of the armies' names.
const HEAD := &"SectionHead"

var high_contrast := false

var _column: VBoxContainer = null
var _shown: Array[Label] = []
var _spots: Array[BattleSpot] = []
var _retired: Array[Node] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = Vector2(WIDTH, 0.0)
	_column = VBoxContainer.new()
	_column.position = PAD
	_column.size = Vector2(WIDTH - PAD.x * 2.0, 0.0)
	_column.add_theme_constant_override(&"separation", 4)
	_column.minimum_size_changed.connect(_fit)
	add_child(_column)


func _exit_tree() -> void:
	PanelKit.free_retired(_retired)


## Shows the view's result card. `colours` and `arms` are by side index, `bottom` the side shown first; `auto_from` is the
## round Auto began at (0 when it did not).
func show_card(view: Dictionary, arms: Array[Dictionary], bottom: int, auto_from: int) -> void:
	_clear()
	var card: Dictionary = view["card"]
	var winner := BattleWindowView.ROLES.find(StringName(str(card["winner"])))
	if winner >= 0:
		_add_arms(arms[winner])
	var tone := StringName(str(card.get("tone", "plain")))
	var variation := &"TitlePanel"
	var title := _line(str(card["title"]), variation, TITLE_PX)
	title.uppercase = true
	if tone == BattleView.TONE_GOOD:
		title.add_theme_color_override(&"font_color", BattleTokens.colour(&"GOOD", high_contrast))
	elif tone == BattleView.TONE_BAD:
		title.add_theme_color_override(&"font_color", BattleTokens.colour(&"BAD", high_contrast))
	_line(str(card["how"]), &"Number", HOW_PX)
	var sides: Array[Dictionary] = []
	for side: int in [bottom, 1 - bottom]:
		sides.append((view["sides"] as Dictionary)[BattleWindowView.ROLES[side]] as Dictionary)
	_column.add_child(_row("", [BattleWords.name_of(sides[0]), BattleWords.name_of(sides[1])], HEAD, HEAD_PX,
		card, sides))
	for spec: Array in [["Men lost", "lost"], ["Men left", "left"]]:
		var numbers: PackedInt32Array = card[spec[1]]
		_column.add_child(_row(str(spec[0]), [Words.number(numbers[bottom]), Words.number(numbers[1 - bottom])],
			&"Number", CELL_PX, card, sides))
	var where := str(card.get("where", ""))
	if auto_from > 0:
		var auto := "Auto fought rounds %d to %d." % [auto_from, int(card["round"])] if auto_from < int(card["round"]) \
			else "Auto fought round %d." % auto_from
		where = ("%s %s" % [auto, where]).strip_edges()
	if where != "":
		_line(where, &"TileHint", TEXT_PX)
	_fit()


## A battle no longer kept (`view` is BattleView's totals): the note, killed and wounded a side, and the result.
func show_totals(view: Dictionary) -> void:
	_clear()
	_line(str(view.get("note", "")), &"TileHint", TEXT_PX)
	var sides: Dictionary = view.get("sides", {})
	var names: Dictionary = view.get("side_names", {})
	var refs: Array[String] = []
	for role: String in ["attacker", "defender"]:
		var list: Array = sides.get(role, [])
		refs.append(str(list[0]) if not list.is_empty() else role)
	var heads: Array = []
	for i: int in 2:
		var role: String = ["attacker", "defender"][i]
		heads.append(BattleView.sentence(str(names.get(role, role))))
	_column.add_child(_row("", heads, HEAD, HEAD_PX))
	var totals: Dictionary = view.get("totals", {})
	for key: String in ["killed", "wounded"]:
		var pair: Dictionary = totals.get(key, {})
		_column.add_child(_row(key.capitalize(), [Words.number(int(pair.get(refs[0], 0))),
			Words.number(int(pair.get(refs[1], 0)))], &"Number", CELL_PX))
	var result: Dictionary = view.get("result", {})
	_line(str(result.get("text", "")), &"Number", TEXT_PX)
	_fit()


## Every line of words on the card, in order (tests).
func words() -> PackedStringArray:
	var out := PackedStringArray()
	for label: Label in _shown:
		out.append(label.text)
	return out


## The spots of the numbers, which explain themselves.
func spots() -> Array[BattleSpot]:
	return _spots.duplicate()


func _clear() -> void:
	PanelKit.clear_children(_column, _retired)
	_shown.clear()
	_spots.clear()


func _fit() -> void:
	var height := _column.get_combined_minimum_size().y
	_column.size = Vector2(WIDTH - PAD.x * 2.0, height)
	size = Vector2(WIDTH, height + PAD.y * 2.0)
	var host := get_parent() as Control
	if host != null:
		var lowest := host.size.y - BattleWindow.FOOT_H - size.y - 8.0
		position = Vector2(roundf((host.size.x - size.x) * 0.5), roundf(maxf(minf(TOP, lowest), TOP_MIN)))
	queue_redraw()


func _add_arms(arms: Dictionary) -> void:
	if arms.is_empty():
		return
	var holder := Control.new()
	holder.custom_minimum_size = ARMS_PX
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shield := CountryArms.new()
	shield.set_country(arms)
	shield.scale = ARMS_PX / CountryArms.SIZE_LARGE
	holder.add_child(shield)
	_column.add_child(holder)


func _line(text: String, variation: StringName, px: int) -> Label:
	var label := PanelKit.label(text, variation)
	label.add_theme_font_size_override(&"font_size", px)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH - PAD.x * 2.0
	_column.add_child(label)
	_shown.append(label)
	return label


## A row of the table: a key and the two armies' cells. With a card, the cells explain that army's losses.
func _row(key: String, cells: Array, variation: StringName, px: int, card: Dictionary = {},
		sides: Array[Dictionary] = []) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var first := PanelKit.label(key, &"TileHint")
	first.add_theme_font_size_override(&"font_size", TEXT_PX)
	first.custom_minimum_size.x = FIRST_COLUMN
	row.add_child(first)
	_shown.append(first)
	var cell_w := (WIDTH - PAD.x * 2.0 - FIRST_COLUMN - Tokens.S2 * 2.0) * 0.5
	for i: int in cells.size():
		var label := PanelKit.label(str(cells[i]), variation)
		label.add_theme_font_size_override(&"font_size", px)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = cell_w
		if variation == HEAD:
			# A country's name is shown whole: it wraps onto as many lines as it needs.
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			label.clip_text = true
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_shown.append(label)
		row.add_child(label)
		if card.is_empty():
			continue
		label.custom_minimum_size.y = px + 8.0
		var spot := BattleSpot.new()
		spot.high_contrast = high_contrast
		label.add_child(spot)
		spot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		spot.set_card(BattleWords.of_result(card, sides[i]))
		_spots.append(spot)
	return row


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var frame := &"LINE" if high_contrast else &"WOOD_DARK"
	BattleDraw.box(self, area.grow(4.0), 8.0, BattleTokens.colour(frame, high_contrast), Color.TRANSPARENT)
	BattleDraw.box(self, area, 6.0, BattleTokens.colour(&"CARD_BG", high_contrast),
		BattleTokens.colour(&"BRASS", high_contrast), 2.0)
