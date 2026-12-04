## The battle window's own colours (docs/design/battle-window-plan.md), in the standard and the high-contrast set. With
## tokens.gd, parchment_tokens.gd and kit_theme.gd the only shell UI files that hold a colour literal (tools/lint_godot.py,
## UI_STYLE_ALLOWLIST): the window's widgets ask `colour` by name, for a battle colour or a Tokens one.
class_name BattleTokens
extends RefCounted

# A company tile: its grounds, the men bar, the share lost this round, the flee mark on the morale bar.
const TILE := Color("#2f231a")
const TILE_BACK := Color("#271d16")
const TILE_RAN := Color("#1b140f")
const STRENGTH := Color("#e6d9b8")
const LOSS := Color("#e9573f")
const FLEE := Color("#ff4a35")
# The type sign's glyph, its inner rim, and the ground of a sign whose country the viewer does not know.
const GLYPH := Color("#f8eed2")
const SIGN_RIM := Color("#ffffff2a")
const SIGN_NEUTRAL := Color("#55524a")
const WHITE_FLAG := Color("#ffffff")
# The board: the reserve strip, the front line between the armies, a broken lane's ground.
const STRIP := Color("#00000040")
const FRONT_LINE := Color("#c0755a99")
const BROKEN := Color("#34140f")
# The arrow of a blow from the side.
const FLANK := Color("#ffd646")
# The field's pale ground plate, its river band and the frames of the wings.
const PLATE := Color("#d8c59a2e")
const RIVER := Color("#4f7c8a8c")
const WING := Color("#c9a86a8c")

## What differs in the high-contrast set. A name that is not here nor in Tokens.HIGH_CONTRAST is as above.
const HIGH_CONTRAST: Dictionary[String, Color] = {
	"TILE": Color("#000000"),
	"TILE_BACK": Color("#000000"),
	"TILE_RAN": Color("#000000"),
	"STRENGTH": Color("#ffffff"),
	"GLYPH": Color("#ffffff"),
	"SIGN_RIM": Color("#ffffff"),
	"STRIP": Color("#00000000"),
	"FRONT_LINE": Color("#ffd646"),
	"BROKEN": Color("#000000"),
	"PLATE": Color("#00000000"),
	"RIVER": Color("#ffd646"),
	"WING": Color("#ffd646"),
}


## The colour of a name: one of this file's or one of Tokens', the high-contrast one when `high_contrast`.
static func colour(name: StringName, high_contrast: bool = false) -> Color:
	var key := String(name)
	if high_contrast:
		if HIGH_CONTRAST.has(key):
			return HIGH_CONTRAST[key]
		if Tokens.HIGH_CONTRAST.has(key):
			return Tokens.HIGH_CONTRAST[key]
	var own: Dictionary = (BattleTokens as GDScript).get_script_constant_map()
	if own.has(key):
		return own[key]
	return (Tokens as GDScript).get_script_constant_map().get(key, Tokens.TEXT)
