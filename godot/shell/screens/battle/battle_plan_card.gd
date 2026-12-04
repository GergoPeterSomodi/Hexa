## One battle plan card of the battle window's footer (docs/design/battle-upgrade-plan.md 3.10; step 4): the key, the name and
## what the plan beats, drawn in the kit's parchment and brown with a thin ink outline, no picture file. Its states: normal,
## chosen (lifted by a brass outline: the plan the round is fought with), greyed (a side cannot use it: its hover card says
## why) and theirs (the other side's plan of a round fought, a red outline). A click on an enabled card picks it (`picked`);
## its hover card is the plan's maths. `picture` is the art slot: a Texture2D dropped in later is drawn in the top right corner.
class_name BattlePlanCard
extends BattleSpot

signal picked(plan: String)

const PAD := 8.0
const TEXT_PX := 15
const LINE_H := 19.0
const OUTLINE_PX := 1.0
const CHOSEN_PX := 3.0
const PICTURE_PX := 28.0

var plan := ""
var state: StringName = BattlePlans.NORMAL
var enabled := false
## The art slot (null: nothing drawn). Set by a picture file when there is one.
var picture: Texture2D = null
var _name := ""
var _line := ""
var _key := 0


## Shows a card of BattlePlans (card or shown) with its hover card; `can_pick` when a click may pick it.
func apply(data: Dictionary, can_pick: bool) -> void:
	plan = str(data["plan"])
	state = data["state"]
	_key = int(data["key"])
	_name = str(data["name"])
	_line = _short_line(data)
	enabled = can_pick and state != BattlePlans.GREYED
	set_card(BattleWords.of_plan(data))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_HELP
	queue_redraw()


## The second line: "Beats Charge", or "Beats nothing".
static func _short_line(data: Dictionary) -> String:
	var beats := str(data.get("beats", ""))
	return "Beats %s" % BattlePlanDef.name_of(beats) if beats != "" else "Beats nothing"


func paint() -> void:
	var greyed := state == BattlePlans.GREYED
	var fill := Tokens.VELLUM_DARKEST.darkened(0.12) if greyed else Tokens.VELLUM
	draw_rect(Rect2(Vector2.ZERO, size), fill)
	draw_rect(Rect2(Vector2.ZERO, size), Tokens.WOOD, false, OUTLINE_PX)
	if state == BattlePlans.CHOSEN:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0), Tokens.PRIMARY, false, CHOSEN_PX)
	elif state == BattlePlans.THEIRS:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0), Tokens.SEAL, false, CHOSEN_PX)
	var ink := Tokens.VELLUM_MUTED if greyed else Tokens.VELLUM_INK
	var font := get_theme_default_font()
	var wide := size.x - PAD * 2.0
	var top := PAD + LINE_H * 0.5
	draw_string(font, Vector2(PAD, top + 2.0), "%d  %s" % [_key, _name], HORIZONTAL_ALIGNMENT_LEFT, wide, TEXT_PX, ink)
	draw_string(font, Vector2(PAD, top + LINE_H + 2.0), _line, HORIZONTAL_ALIGNMENT_LEFT, wide, TEXT_PX, ink)
	if picture != null:
		draw_texture_rect(picture, Rect2(size.x - PICTURE_PX - 4.0, 4.0, PICTURE_PX, PICTURE_PX), false)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and enabled:
		accept_event()
		picked.emit(plan)
