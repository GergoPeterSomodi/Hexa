## One army's block in the battle window's header: the arms, the name and role (a place for a general beside them, hidden
## while there is none), the men; the men by arm with the type signs; one morale bar with the flee mark; the men lost this
## round and in the whole battle. The block at the right mirrors the one at the left. It shows a side of BattleWindowView.
class_name BattleSideBlock
extends Control

const SIZE := Vector2(308.0, 140.0)
const ARMS_PX := Vector2(36.0, 42.0)
const GAP := 10.0
const NAME_PX := 22
const NAME_MIN_PX := 16
const TOTAL_PX := 30
const SIGN_PX := 26.0
const COUNT_PX := 18
const BAR_SIZE := Vector2(240.0, 20.0)
const PERCENT_PX := 22
const LOST_PX := 16
const LOST_VALUE_PX := 18
const HIT_PX := 22
const VALUE_MIN_W := 34.0

var mirrored := false
var high_contrast := false

var _name_spot: BattleSpot = null
var _arms: CountryArms = null
var _name: Label = null
var _role: Label = null
var _general: Control = null
var _total: Label = null
var _types: Array[TypeCount] = []
var _morale: MoraleBar = null
var _percent: Label = null
var _lost: BattleSpot = null
var _lost_words: Array[Label] = []


func _init(at_right: bool = false) -> void:
	mirrored = at_right
	size = SIZE
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_name()
	for i: int in BattleTiles.FAMILIES.size():
		var count := TypeCount.new()
		add_child(count)
		_types.append(count)
	_morale = MoraleBar.new()
	_morale.from_right = mirrored
	_morale.size = BAR_SIZE
	_morale.position = Vector2(SIZE.x - BAR_SIZE.x if mirrored else 0.0, 86.0)
	add_child(_morale)
	_percent = _label("", &"Number", PERCENT_PX)
	_percent.position = Vector2(0.0 if mirrored else BAR_SIZE.x + GAP, 83.0)
	_percent.size = Vector2(SIZE.x - BAR_SIZE.x - GAP, 26.0)
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
	add_child(_percent)
	_lost = BattleSpot.new()
	_lost.position = Vector2(0.0, 112.0)
	_lost.size = Vector2(SIZE.x, 28.0)
	add_child(_lost)
	for spec: Array in [["Lost", &"TileHint", LOST_PX], ["", &"Number", LOST_VALUE_PX], ["Total", &"TileHint", LOST_PX],
			["", &"Number", LOST_VALUE_PX]]:
		var word := _label(str(spec[0]), spec[1] as StringName, int(spec[2]))
		_lost.add_child(word)
		_lost_words.append(word)


func _build_name() -> void:
	_name_spot = BattleSpot.new()
	_name_spot.size = Vector2(SIZE.x, 46.0)
	add_child(_name_spot)
	_arms = CountryArms.new()
	_arms.scale = ARMS_PX / CountryArms.SIZE_LARGE
	_name_spot.add_child(_arms)
	_name = _label("", &"Number", NAME_PX)
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_spot.add_child(_name)
	_role = _label("", &"TileHint", 15)
	_role.clip_text = true
	_name_spot.add_child(_role)
	# The general's place beside the name: nothing stands in it yet (battle windows have no generals).
	_general = Control.new()
	_general.visible = false
	_general.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_spot.add_child(_general)
	_total = _label("", &"Number", TOTAL_PX)
	_name_spot.add_child(_total)


static func _label(text: String, variation: StringName, px: int) -> Label:
	var label := PanelKit.label(text, variation)
	label.add_theme_font_size_override(&"font_size", px)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## Shows `side` (a side of the view) in the country's `colour`. `arms` is CountryCard's arms dictionary ({} for a country
## the viewer does not know).
func show_side(side: Dictionary, colour: Color, arms: Dictionary, flee: int, line_up: bool) -> void:
	_arms.set_country(arms)
	_name.text = BattleWords.name_of(side)
	_role.text = BattleWords.role_of(side)
	_general.visible = not (side.get("general", {}) as Dictionary).is_empty()
	_total.text = Words.number(int(side["men"]))
	_place_name()
	_name_spot.high_contrast = high_contrast
	_name_spot.set_card(BattleWords.of_side(side))
	_show_families(side, colour)
	_morale.high_contrast = high_contrast
	_morale.show_values(int(side["front"]), int(side.get("front_before", side["front"])), flee)
	_morale.set_card(BattleWords.of_morale(side, flee, line_up))
	_percent.text = "%d %%" % roundi(int(side["front"]) / 10.0)
	_show_lost(side, line_up)


func _place_name() -> void:
	var total_w := _total.get_combined_minimum_size().x
	var name_w := SIZE.x - ARMS_PX.x - total_w - GAP * 2.0
	var font := _name.get_theme_font(&"font")
	var px := NAME_PX
	while px > NAME_MIN_PX and font.get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > name_w:
		px -= 1
	_name.add_theme_font_size_override(&"font_size", px)
	var align := HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
	_name.horizontal_alignment = align
	_role.horizontal_alignment = align
	var name_x := SIZE.x - ARMS_PX.x - GAP - name_w if mirrored else ARMS_PX.x + GAP
	_arms.position = Vector2(SIZE.x - ARMS_PX.x if mirrored else 0.0, 2.0)
	_name.position = Vector2(name_x, 0.0)
	_name.size = Vector2(name_w, 26.0)
	_role.position = Vector2(name_x, 26.0)
	_role.size = Vector2(name_w, 20.0)
	_total.position = Vector2(0.0 if mirrored else SIZE.x - total_w, 4.0)
	_total.size = Vector2(total_w, 36.0)


func _show_families(side: Dictionary, colour: Color) -> void:
	var families: Array = side.get("families", [])
	var widths: Array[float] = []
	var used := 0.0
	for i: int in _types.size():
		var count := _types[i]
		count.visible = i < families.size()
		if not count.visible:
			continue
		var family: Dictionary = families[i]
		count.high_contrast = high_contrast
		count.show_family(StringName(str(family["family"])), int(family["men"]), colour)
		count.set_card(BattleWords.of_family(side, family))
		widths.append(count.size.x)
		used += count.size.x
	var gap := (SIZE.x - used) / maxf(widths.size() - 1, 1.0)
	var x := 0.0
	for i: int in widths.size():
		_types[i].position = Vector2(roundf(x), 50.0)
		x += widths[i] + gap


func _show_lost(side: Dictionary, line_up: bool) -> void:
	var now := 0 if line_up else int((side["round"] as Dictionary)["lost"])
	var value := _lost_words[1]
	value.text = "%s%s" % [Words.MINUS, Words.number(now)] if now > 0 else "0"
	value.theme_type_variation = &"NumberBad" if now > 0 else &"Number"
	value.add_theme_font_size_override(&"font_size", HIT_PX if now > 0 else LOST_VALUE_PX)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lost_words[3].text = Words.number(int((side["total"] as Dictionary)["lost"]))
	var widths: Array[float] = []
	var used := 0.0
	for i: int in _lost_words.size():
		var width := _lost_words[i].get_combined_minimum_size().x
		if i == 1:
			width = maxf(width, VALUE_MIN_W)
		widths.append(width)
		used += width
	var gaps: Array[float] = [GAP, GAP + 8.0, GAP, 0.0]
	var x := SIZE.x - used - GAP * 3.0 - 8.0 if mirrored else 0.0
	for i: int in _lost_words.size():
		_lost_words[i].position = Vector2(roundf(x), 0.0)
		_lost_words[i].size = Vector2(widths[i], 28.0)
		x += widths[i] + gaps[i]
	_lost.high_contrast = high_contrast
	_lost.set_card(BattleWords.of_lost(side, line_up))


# --- for the tests ---------------------------------------------------------------------------------------------------


## The words of the block as shown: the name, the role, the men, the arms' counts, the morale and the losses.
func words() -> PackedStringArray:
	var out := PackedStringArray([_name.text, _role.text, _total.text])
	for count: TypeCount in _types:
		if count.visible:
			out.append(count.text())
	out.append(_percent.text)
	for word: Label in _lost_words:
		out.append(word.text)
	return out


func name_label() -> Label:
	return _name


func total_label() -> Label:
	return _total


func general_place() -> Control:
	return _general


## The block's spots, in reading order.
func spots() -> Array[BattleSpot]:
	var out: Array[BattleSpot] = [_name_spot]
	for count: TypeCount in _types:
		if count.visible:
			out.append(count)
	out.append(_morale)
	out.append(_lost)
	return out


## The men of one arm: its type sign and the count.
class TypeCount:
	extends BattleSpot

	var _family: StringName = &""
	var _ground := Color.TRANSPARENT
	var _count: Label = null

	func _init() -> void:
		super()
		_count = BattleSideBlock._label("", &"Number", BattleSideBlock.COUNT_PX)
		add_child(_count)

	func show_family(family: StringName, men: int, colour: Color) -> void:
		_family = family
		_ground = colour
		_count.text = Words.number(men)
		var width := _count.get_combined_minimum_size().x
		_count.position = Vector2(BattleSideBlock.SIGN_PX + 5.0, 0.0)
		_count.size = Vector2(width, 28.0)
		size = Vector2(BattleSideBlock.SIGN_PX + 5.0 + width, 28.0)

	func text() -> String:
		return _count.text

	func paint() -> void:
		BattleDraw.sign_of(self, Rect2(0.0, 1.0, BattleSideBlock.SIGN_PX, BattleSideBlock.SIGN_PX), _family, _ground,
			{"glyph": ink(&"GLYPH"), "rim": ink(&"SIGN_RIM"), "ink": ink(&"INK")})


## One side's front-line morale: the bar fills from the block's outer edge, the share this round took in red, the flee
## level as a red mark.
class MoraleBar:
	extends BattleSpot

	var from_right := false
	var _now := 0
	var _before := 0
	var _flee := 100

	func show_values(now: int, before: int, flee: int) -> void:
		_now = clampi(now, 0, 1000)
		_before = clampi(before, 0, 1000)
		_flee = flee
		queue_redraw()

	func values() -> Array[int]:
		return [_now, _before, _flee]

	func paint() -> void:
		BattleDraw.box(self, Rect2(Vector2.ZERO, size), 4.0, ink(&"SLOT"), ink(&"LINE"))
		var inner := Rect2(Vector2.ONE, size - Vector2.ONE * 2.0)
		if _before > _now:
			_fill(inner, _before, ink(&"LOSS"))
		var colour := ink(&"BAD") if _now < _flee else ink(&"WARN") if _now < BattleCompanyTile.SHAKY_MORALE \
			else ink(&"GOOD")
		_fill(inner, _now, colour)
		var x := inner.size.x * _flee / 1000.0
		if from_right:
			x = inner.size.x - x - 3.0
		draw_rect(Rect2(inner.position.x + x - 1.0, 0.0, 5.0, size.y), ink(&"INK"))
		draw_rect(Rect2(inner.position.x + x, 1.0, 3.0, size.y - 2.0), ink(&"FLEE"))

	func _fill(inner: Rect2, permille: int, colour: Color) -> void:
		var width := inner.size.x * permille / 1000.0
		if width <= 0.0:
			return
		var x := inner.end.x - width if from_right else inner.position.x
		draw_rect(Rect2(x, inner.position.y, width, inner.size.y), colour)
