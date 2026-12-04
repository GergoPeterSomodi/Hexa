## The head of the battle window: the two armies' blocks (the one at the board's foot at the left) and between them the
## round, both dice and up to three modifier signs from the view's one list, the most worth a look first.
class_name BattleHeader
extends Control

const SIZE := Vector2(BattleLook.FIELD_W, BattleLook.HEADER_H)
## The blocks stand at the header's two edges.
const SIDE_EDGE := 14.0
const SIDE_Y := 6.0
const MIDDLE := Rect2(BattleLook.MIDDLE_X - 102.0, 4.0, 204.0, 150.0)
const SIGNS_SHOWN := 3
const DIE_CELL := Vector2(80.0, 36.0)
const DIE_PX := 36.0
const CHIP_H := 24.0
const CHIP_ARMS := Vector2(16.0, 19.0)
const ROUND_PX := 18
const MULT_PX := 17

var high_contrast := false

var _blocks: Array[BattleSideBlock] = []
var _round: BattleSpot = null
var _round_words: Label = null
var _dice: Array[Die] = []
var _signs: Array[SignChip] = []


func _init() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for at: int in 2:
		var block := BattleSideBlock.new(at == 1)
		var x := SIDE_EDGE if at == 0 else SIZE.x - SIDE_EDGE - BattleSideBlock.SIZE.x
		block.position = Vector2(x, SIDE_Y)
		add_child(block)
		_blocks.append(block)
	_round = BattleSpot.new()
	_round.position = MIDDLE.position
	_round.size = Vector2(MIDDLE.size.x, 24.0)
	add_child(_round)
	_round_words = PanelKit.label("", &"TitlePanel")
	_round_words.uppercase = true
	_round_words.add_theme_font_size_override(&"font_size", ROUND_PX)
	_round_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_round.add_child(_round_words)
	var x := MIDDLE.position.x + (MIDDLE.size.x - DIE_CELL.x * 2.0 - 16.0) * 0.5
	for at: int in 2:
		var die := Die.new()
		die.position = Vector2(x + at * (DIE_CELL.x + 16.0), MIDDLE.position.y + 28.0)
		die.size = DIE_CELL
		add_child(die)
		_dice.append(die)
	for i: int in SIGNS_SHOWN:
		var chip := SignChip.new()
		add_child(chip)
		_signs.append(chip)


## Shows the round of `view`: the middle at once. `sides_from` is the model the armies' numbers are read from (the round
## before while a round's effects play). `colours` and `arms` are by side index; `bottom` is the side at the left.
func show_view(view: Dictionary, sides_from: Dictionary, colours: Array[Color], arms: Array[Dictionary],
		bottom: int) -> void:
	var flee := int(view.get("flee_morale", 100))
	var order: Array[int] = [bottom, 1 - bottom]
	for at: int in 2:
		var side := order[at]
		var block := _blocks[at]
		block.high_contrast = high_contrast
		var numbers: Dictionary = (sides_from["sides"] as Dictionary)[BattleWindowView.ROLES[side]]
		block.show_side(numbers, colours[side], arms[side], flee, bool(sides_from.get("line_up", false)))
	var line_up := bool(view.get("line_up", false))
	_round_words.text = "Line-up" if line_up else "Round %d" % int(view["day"])
	_round.high_contrast = high_contrast
	var most := int(view.get("days_max", 0))
	_round.set_card(BattleWords.of_round(int(view["day"]), int(view["days"]), line_up, most))
	for at: int in 2:
		var side: Dictionary = (view["sides"] as Dictionary)[BattleWindowView.ROLES[order[at]]]
		_dice[at].high_contrast = high_contrast
		_dice[at].show_die(side["die"] as Dictionary)
		_dice[at].set_card(BattleWords.of_die(side))
	var signs: Array = view.get("signs", [])
	var y := MIDDLE.position.y + 69.0
	for i: int in _signs.size():
		var chip := _signs[i]
		chip.visible = i < signs.size()
		if not chip.visible:
			continue
		var entry: Dictionary = signs[i]
		var side := int(entry["side_index"])
		chip.high_contrast = high_contrast
		chip.show_sign(entry, arms[side])
		chip.position = Vector2(roundf(MIDDLE.position.x + (MIDDLE.size.x - chip.size.x) * 0.5), y + i * (CHIP_H + 2.0))
		chip.set_card(BattleWords.of_sign((view["sides"] as Dictionary)[BattleWindowView.ROLES[side]] as Dictionary, entry))


## The block at the left (0) or at the right (1).
func block(at: int) -> BattleSideBlock:
	return _blocks[at]


func round_text() -> String:
	return _round_words.text


func round_spot() -> BattleSpot:
	return _round


func die_at(at: int) -> Die:
	return _dice[at]


## The signs shown, in order.
func sign_chips() -> Array[SignChip]:
	var out: Array[SignChip] = []
	for chip: SignChip in _signs:
		if chip.visible:
			out.append(chip)
	return out


## A side's die of the round and its multiplier; blank before round 1.
class Die:
	extends BattleSpot

	## The pips of each face on a grid of three by three.
	const PIPS: Array[Array] = [[], [4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8]]

	var roll := 0
	var _mult: Label = null

	func _init() -> void:
		super()
		_mult = PanelKit.label("", &"Number")
		_mult.add_theme_font_size_override(&"font_size", BattleHeader.MULT_PX)
		_mult.position = Vector2(BattleHeader.DIE_PX + 5.0, 0.0)
		_mult.size = Vector2(BattleHeader.DIE_CELL.x - BattleHeader.DIE_PX - 5.0, BattleHeader.DIE_PX)
		_mult.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_mult)

	func show_die(die: Dictionary) -> void:
		roll = clampi(int(die["roll"]), 0, 6)
		_mult.text = str(die["text"]) if roll > 0 else "–"
		queue_redraw()

	func text() -> String:
		return _mult.text

	func paint() -> void:
		var unit := BattleHeader.DIE_PX / 28.0
		BattleDraw.box(self, Rect2(unit, unit, 26.0 * unit, 26.0 * unit), 5.0 * unit,
			ink(&"VELLUM") if roll > 0 else ink(&"BUTTON_OFF"), ink(&"LINE") if high_contrast else ink(&"INK"), 1.5)
		var pip := ink(&"VELLUM_INK") if not high_contrast else ink(&"TEXT")
		for spot: int in PIPS[roll]:
			draw_circle(Vector2(7 + (spot % 3) * 7, 7 + floori(spot / 3.0) * 7) * unit, 2.6 * unit, pip)


## One modifier sign: the side's arms and its words, in the tone of whether it helps.
class SignChip:
	extends BattleSpot

	const VARIATIONS := {&"good": &"TileHintGood", &"bad": &"TileHintBad", &"warn": &"TileHintWarn"}

	var kind: StringName = &""
	var tone: StringName = &""
	var _arms: CountryArms = null
	var _words: Label = null

	func _init() -> void:
		super()
		_arms = CountryArms.new()
		_arms.small = true
		_arms.scale = BattleHeader.CHIP_ARMS / CountryArms.SIZE_SMALL
		_arms.position = Vector2(6.0, 3.0)
		add_child(_arms)
		_words = PanelKit.label("", &"TileHintGood")
		_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_words)

	func show_sign(entry: Dictionary, arms: Dictionary) -> void:
		kind = StringName(str(entry["kind"]))
		tone = StringName(str(entry["tone"]))
		_arms.set_country(arms)
		_words.theme_type_variation = VARIATIONS.get(tone, &"TileText")
		_words.text = str(entry["label"])
		var from := 6.0 + BattleHeader.CHIP_ARMS.x + 6.0 if not arms.is_empty() else 10.0
		var width := _words.get_combined_minimum_size().x
		_words.position = Vector2(from, 0.0)
		_words.size = Vector2(width, BattleHeader.CHIP_H)
		size = Vector2(from + width + 10.0, BattleHeader.CHIP_H)

	func text() -> String:
		return _words.text

	func paint() -> void:
		BattleDraw.box(self, Rect2(Vector2.ZERO, size), BattleHeader.CHIP_H * 0.5, ink(&"SLOT"),
			ink(&"WARN") if tone == &"warn" else ink(&"LINE"))
