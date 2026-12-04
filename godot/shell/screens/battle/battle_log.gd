## The battle log of the battle window's right column (battle-upgrade-plan section 3.11, step 1): the last rounds fought, the newest
## first, at most BattleLook.LOG_LINES lines a round. Each round is a spot whose card gives its numbers. It shows the view's
## `short_log` (BattleWindowView) as it is, with the names the viewer is told, and reads no game.
class_name BattleLog
extends Control

const TEXT_MARGIN := 4.0

var high_contrast := false
var _title: Label = null
var _empty: Label = null
var _blocks: Array[BattleSpot] = []


func _init() -> void:
	size = Vector2(BattleLook.LOG_W, BattleLook.LOG_HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = PanelKit.label("Battle log", &"TileValue")
	_title.position = Vector2(TEXT_MARGIN, 0.0)
	_title.size = Vector2(BattleLook.LOG_W - TEXT_MARGIN * 2.0, BattleLook.LOG_HEAD_H)
	add_child(_title)
	_empty = PanelKit.label("No round fought yet.", &"TileHint")
	_empty.position = Vector2(TEXT_MARGIN, BattleLook.LOG_HEAD_H)
	_empty.size = Vector2(BattleLook.LOG_W - TEXT_MARGIN * 2.0, BattleLook.LOG_HEAD_H)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_empty)


## Shows the rounds `rounds` (the view's `short_log`, newest first) as far as the column has room.
func show_rounds(rounds: Array) -> void:
	for block: BattleSpot in _blocks:
		remove_child(block)
		block.queue_free()
	_blocks.clear()
	_empty.visible = rounds.is_empty()
	var y := BattleLook.LOG_HEAD_H + BattleLook.LOG_GAP
	var width := BattleLook.LOG_W - TEXT_MARGIN * 2.0
	for round: Variant in rounds:
		var entry := round as Dictionary
		var lines := entry.get("lines", []) as Array
		var block := BattleSpot.new()
		add_child(block)
		var texts := PackedStringArray()
		var at := 0.0
		for line: Variant in lines:
			var said := line as Dictionary
			var word := PanelKit.label(str(said["text"]), _variation(said))
			word.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			block.add_child(word)
			var height := _height_of(word, width)
			word.position = Vector2(TEXT_MARGIN, at)
			word.size = Vector2(width, height)
			at += height
			texts.append(str(said["text"]))
		if y + at > BattleLook.LOG_HEIGHT:
			remove_child(block)
			block.queue_free()
			break
		block.position = Vector2(0.0, y)
		block.size = Vector2(BattleLook.LOG_W, at)
		block.high_contrast = high_contrast
		block.set_card(BattleWords.card("Round %d" % int(entry.get("day", 0)), Array(texts)))
		_blocks.append(block)
		y += at + BattleLook.LOG_GAP


## The rounds shown (tests): one spot a round.
func blocks() -> Array[BattleSpot]:
	return _blocks.duplicate()


static func _variation(line: Dictionary) -> StringName:
	return &"TileHintBad" if StringName(str(line.get("tone", ""))) == BattleView.TONE_BAD else &"TileHint"


## The height of `word`'s text wrapped to `width`, in the font the label shows (a paragraph lays the words out as the label does).
static func _height_of(word: Label, width: float) -> float:
	var font := word.get_theme_font(&"font")
	var px := word.get_theme_font_size(&"font_size")
	var para := TextParagraph.new()
	para.add_string(word.text, font, px)
	para.set_width(width)
	var line := font.get_height(px) + float(word.get_theme_constant(&"line_spacing"))
	return ceilf(para.get_line_count() * line)
