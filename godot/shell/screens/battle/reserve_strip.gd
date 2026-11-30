## A side's reserve strip: who waits, as chips from the left with "Waiting N", and who ran, greyed from the right with
## "Ran N". The chips narrow, and then lie over one another, as the strip fills, so any number stays in sight. A witness's
## model has one tile for the whole reserve and one for all who ran, so its strip counts nothing.
class_name BattleReserveStrip
extends BattleSpot

const HEIGHT := 30.0
const CHIP_H := 28.0
const CHIP_MIN := 26.0
const CHIP_MAX := 52.0
const NOTE_ROOM := 92.0
## The room the two notes take of the strip, so the chips share the rest.
const NOTES_W := 160.0
const RAN_NOTE_W := 56.0
const NONE_TEXT := "none waiting"

var _waiting: Label = null
var _ran: Label = null
var _chips: Array[BattleCompanyTile] = []
var _shown: Array[BattleCompanyTile] = []


func _init() -> void:
	super()
	_waiting = _note()
	_ran = _note()
	_ran.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _note() -> Label:
	var label := PanelKit.label("", &"TileHint")
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(label)
	return label


## Shows the view's `reserve` and `ran` tiles of a side in the country's `colour`; `witness` for a model with groups.
func show_rows(reserve: Array, ran: Array, colour: Color, witness: bool, flee: int) -> void:
	var count := reserve.size() + ran.size()
	while _chips.size() < count:
		var chip := BattleCompanyTile.new()
		add_child(chip)
		_chips.append(chip)
	var inner := size.x - 8.0
	var room := inner - NOTES_W
	var each := room / maxf(count, 1.0)
	var width := clampf(floorf(each) - 4.0, CHIP_MIN, CHIP_MAX)
	var step := minf(width + 4.0, each)
	var left := 4.0
	var right := size.x - 4.0
	_shown.clear()
	for i: int in _chips.size():
		var chip := _chips[i]
		chip.visible = i < count
		if i >= count:
			continue
		var waits := i < reserve.size()
		var entry: Dictionary = reserve[i] if waits else ran[i - reserve.size()]
		var x := left + NOTE_ROOM + i * step if waits else right - width - 2.0 - (i - reserve.size()) * step
		chip.high_contrast = high_contrast
		chip.flee_morale = flee
		chip.position = Vector2(roundf(x), 1.0)
		chip.size = Vector2(width, CHIP_H)
		chip.show_tile(entry, BattleCompanyTile.POOL if waits else BattleCompanyTile.RAN, colour)
		chip.set_card(BattleWords.of_tile(entry))
		_shown.append(chip)
	_waiting.text = NONE_TEXT if reserve.is_empty() else "Waiting" if witness else "Waiting %d" % reserve.size()
	_waiting.position = Vector2(left + 4.0, 5.0)
	_waiting.size = Vector2(NOTE_ROOM - 4.0, 20.0)
	_ran.visible = not ran.is_empty()
	var companies := ran.filter(func(t: Dictionary) -> bool: return int(t.get("kind", -1)) >= 0).size()
	_ran.text = "Ran" if witness or companies == 0 else "Ran %d" % companies
	_ran.size = Vector2(RAN_NOTE_W, 20.0)
	var leftmost := right - width - 2.0 - maxi(ran.size() - 1, 0) * step
	_ran.position = Vector2(leftmost - RAN_NOTE_W - 4.0, 5.0)
	queue_redraw()


## The chips shown, the waiting ones first.
func chips() -> Array[BattleCompanyTile]:
	return _shown.duplicate()


func waiting_text() -> String:
	return _waiting.text


func ran_text() -> String:
	return _ran.text if _ran.visible else ""


func paint() -> void:
	var edge := ink(&"RULE") if high_contrast else Color.TRANSPARENT
	BattleDraw.box(self, Rect2(Vector2.ZERO, size), 5.0, ink(&"STRIP"), edge)
