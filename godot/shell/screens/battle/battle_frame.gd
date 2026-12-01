## The battle window's frame: the walnut ground in its brass rim, and the wooden bands of the title and the footer.
## `inner` holds the window's parts, inside the rim.
class_name BattleFrame
extends Control

var high_contrast := false
var inner: Control = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	inner = Control.new()
	inner.position = Vector2.ONE * BattleWindow.BORDER
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(inner)


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var ink := func(token: StringName) -> Color: return BattleTokens.colour(token, high_contrast)
	BattleDraw.box(self, area.grow(1.0), 6.0, ink.call(&"INK"), Color.TRANSPARENT)
	BattleDraw.box(self, area, 5.0, ink.call(&"PANEL_BG"), ink.call(&"BRASS"), 2.0)
	var wide := size.x - BattleWindow.BORDER * 2.0
	var title := Rect2(BattleWindow.BORDER, BattleWindow.BORDER, wide, BattleWindow.TITLE_H)
	draw_rect(title, ink.call(&"PANEL_HEAD"))
	draw_line(Vector2(title.position.x, title.end.y), Vector2(title.end.x, title.end.y), ink.call(&"BRASS_LO"), 1.0)
	var foot := Rect2(BattleWindow.BORDER, size.y - BattleWindow.BORDER - BattleWindow.FOOT_H, wide, BattleWindow.FOOT_H)
	draw_rect(foot, ink.call(&"PANEL_HEAD"))
	draw_line(foot.position, Vector2(foot.end.x, foot.position.y), ink.call(&"BRASS_LO"), 1.0)


## The ground and the width of the front, in the title bar.
class GroundChip:
	extends BattleSpot

	var _words: Label = null

	func _init() -> void:
		super()
		_words = PanelKit.label("", &"TileValue")
		_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_words.position = Vector2(10.0, 0.0)
		add_child(_words)

	func show_words(text_words: String) -> void:
		_words.text = text_words
		var width := _words.get_combined_minimum_size().x
		_words.size = Vector2(width, 26.0)
		size = Vector2(width + 20.0, 26.0)

	func text() -> String:
		return _words.text

	func paint() -> void:
		BattleDraw.box(self, Rect2(Vector2.ZERO, size), 13.0, ink(&"SLOT"), ink(&"LINE"))
