## The footer's recruit row of the tile window (recruitment-queue.md section 8, decision 8; task RQ11), under the work row:
## the company in training at the shown settlement, and only that one: its figure, name and "ready Summer 1481" or
## "waiting: ..." (in the bad tone). A press, by the pointer or the keyboard, asks the window for the Army tab. It shows on
## the player's own settlement with a queue and nowhere else: a queue is its owner's information (QueueView.training).
class_name RecruitLine
extends Button

const VARIATION := &"ButtonTileRecruit"
const BAD_VARIATION := &"ButtonTileRecruitBad"
const ICON_PX := 20
const FOCUS_KEY := "recruit"

var _figure_name: StringName = &""


func _ready() -> void:
	theme_type_variation = VARIATION
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	expand_icon = false
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_theme_constant_override(&"icon_max_width", ICON_PX)
	add_theme_constant_override(&"h_separation", Tokens.S2)
	TileFocus.mark(self, FOCUS_KEY)


## Shows the company in training at `hex` for `viewer`, or hides; true when it shows.
func refresh(game: Game, viewer: StringName, hex: Vector2i) -> bool:
	var data := QueueView.training(game, viewer, hex)
	visible = not data.is_empty()
	if not visible:
		text = ""
		tooltip_text = ""
		icon = null
		return false
	theme_type_variation = BAD_VARIATION if bool(data["bad"]) else VARIATION
	text = "%s · %s" % [str(data["name"]), str(data["text"])]
	tooltip_text = str(data["tooltip"])
	accessibility_name = "In training: %s. Open the Army tab." % text
	_figure_name = StringName(str(data["figure"]))
	icon = get_theme_icon(_figure_name, &"Kit") if has_theme_icon(_figure_name, &"Kit") else null
	return true
