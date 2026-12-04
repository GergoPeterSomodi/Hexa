## One army's reserve column on the battle window's left (BattleLook): who waits, as chips down the column with "Waiting N" at its
## top, and who ran, greyed under "Ran N". The chips lie over one another as the column fills, so any number stays in sight
## up to the column's room; a company past the room is not drawn, and the counts always give every company. A witness's
## model has one tile for the whole reserve and one for all who ran, so its column counts nothing.
class_name BattleReserveColumn
extends BattleSpot

const NONE_TEXT := "none waiting"
const GAP := 2.0

var _waiting: Label = null
var _ran: Label = null
var _more: Label = null
var _chips: Array[BattleCompanyTile] = []
var _shown: Array[BattleCompanyTile] = []


func _init() -> void:
	super()
	_waiting = _note()
	_ran = _note()
	_more = _note()
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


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
	# The chips' tops run from CHIPS_TOP to the last chip's bottom at size.y - GAP; the ran note and its gap sit before the ran chips.
	var extra := BattleLook.NOTE_H + GAP if not ran.is_empty() else 0.0
	var span := size.y - GAP - BattleLook.CHIP_H - BattleLook.CHIPS_TOP - extra
	var shown := count
	if count > 1 and span < float(count - 1) * BattleLook.CHIP_MIN_STEP:
		# Not all fit at the least step: the first chips that do fit are drawn, and a "+N" note at the bottom counts the rest.
		span -= BattleLook.NOTE_H
		shown = clampi(floori(span / BattleLook.CHIP_MIN_STEP) + 1, 0, count - 1)
	var step := BattleLook.CHIP_STEP
	var last := shown - 1 if shown < count else count - 1
	if last > 0:
		step = clampf(span / float(last), BattleLook.CHIP_MIN_STEP, BattleLook.CHIP_STEP)
	_shown.clear()
	var y := BattleLook.CHIPS_TOP
	var ran_at := y
	for i: int in _chips.size():
		var chip := _chips[i]
		if i == reserve.size() and not ran.is_empty():
			ran_at = y
			y += BattleLook.NOTE_H + GAP
		var fits := i < shown
		chip.visible = fits
		if not fits:
			continue
		var waits := i < reserve.size()
		var entry: Dictionary = reserve[i] if waits else ran[i - reserve.size()]
		chip.high_contrast = high_contrast
		chip.flee_morale = flee
		chip.position = Vector2(2.0, roundf(y))
		chip.size = Vector2(size.x - 4.0, BattleLook.CHIP_H)
		chip.show_tile(entry, BattleCompanyTile.POOL if waits else BattleCompanyTile.RAN, colour)
		chip.set_card(BattleWords.of_tile(entry))
		_shown.append(chip)
		y += step
	_waiting.text = NONE_TEXT if reserve.is_empty() else "Waiting" if witness else "Waiting %d" % reserve.size()
	_waiting.position = Vector2(4.0, BattleLook.NOTE_TOP)
	_waiting.size = Vector2(size.x - 8.0, BattleLook.NOTE_H)
	_ran.visible = not ran.is_empty()
	var companies := ran.filter(func(t: Dictionary) -> bool: return int(t.get("kind", -1)) >= 0).size()
	_ran.text = "Ran" if witness or companies == 0 else "Ran %d" % companies
	_ran.position = Vector2(4.0, ran_at)
	_ran.size = Vector2(size.x - 8.0, BattleLook.NOTE_H)
	_more.visible = shown < count
	_more.text = "+%d" % (count - shown)
	_more.position = Vector2(4.0, size.y - BattleLook.NOTE_H)
	_more.size = Vector2(size.x - 8.0, BattleLook.NOTE_H)
	queue_redraw()


## The chips shown, the waiting ones first.
func chips() -> Array[BattleCompanyTile]:
	return _shown.duplicate()


func waiting_text() -> String:
	return _waiting.text


func ran_text() -> String:
	return _ran.text if _ran.visible else ""


## The "+N" note of the chips that are not drawn, or "" when every chip is drawn.
func hint_text() -> String:
	return _more.text if _more.visible else ""


func paint() -> void:
	var edge := ink(&"RULE") if high_contrast else Color.TRANSPARENT
	BattleDraw.box(self, Rect2(Vector2.ZERO, size), 5.0, ink(&"STRIP"), edge)
