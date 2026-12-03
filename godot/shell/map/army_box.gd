## The selection box of Shift+drag on the map (ArmyGroup): a rectangle in viewport pixels, a soft fill under a dark line and a
## gold one (the colours of the selected hex's line, so high contrast has its own). It sits on a canvas layer under the HUD, never
## moves and has no animation, so reduce motion has nothing to turn off. Display only.
class_name ArmyBox
extends Control

const LINE_PX := 2.0
const INK_PX := 4.0
const FILL_ALPHA := 0.14

var _rect := Rect2()
var _line := Tokens.MAP_SELECT
var _ink := Tokens.MAP_HEX_EDGE


func _init() -> void:
	name = &"ArmyBox"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


## The colours of the standard or the high-contrast set (HexHighlight.colour).
func set_colours(line: Color, ink: Color) -> void:
	_line = line
	_ink = ink
	queue_redraw()


## The box now, in viewport pixels; an empty rectangle hides it.
func set_box(rect: Rect2) -> void:
	_rect = rect
	visible = rect.size.x > 0.0 or rect.size.y > 0.0
	queue_redraw()


## The box shown now (an empty rectangle for none), for the tests.
func box() -> Rect2:
	return _rect if visible else Rect2()


func _draw() -> void:
	if not visible:
		return
	draw_rect(_rect, Color(_line, FILL_ALPHA), true)
	draw_rect(_rect, _ink, false, INK_PX)
	draw_rect(_rect, _line, false, LINE_PX)
