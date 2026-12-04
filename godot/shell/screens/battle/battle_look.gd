## The sizes of the battle window's look (docs/design/battle-upgrade-plan.md section 6, step 1): the window, its field, the three
## wings of the field, the reserve columns on the left, the battle log on the right. Every place the window's parts stand in is
## a number here, so a restyle changes this file (the colours are BattleTokens'). No rule is in it: a front's width and its
## wings only name the lanes the view already has.
class_name BattleLook
extends RefCounted

## The window on a 1280 x 720 screen (logical pixels, before the screen's fit).
const WIDTH := 1200.0
const HEIGHT := 660.0
## The title bar and the footer (the frame's border is two pixels on each side).
const TITLE_H := 36.0
const FOOT_H := 54.0
const BORDER := 2.0
## The inside of the frame, and the field between the title and the footer.
const INNER_W := WIDTH - BORDER * 2.0
const FIELD_W := INNER_W
const FIELD_H := HEIGHT - BORDER * 2.0 - TITLE_H - FOOT_H
## The header of the two armies at the field's top.
const HEADER_H := 156.0
## The top of the rows, the reserve columns and the log: under the header.
const TOP := 164.0
const BOTTOM := FIELD_H - 6.0

## The reserve columns, one on the left of each army (the head's above the foot's).
const COL_X := 4.0
const COL_W := 138.0
## The battle log, on the right.
const LOG_W := 196.0
const LOG_X := FIELD_W - 4.0 - LOG_W
## The field of the lanes, between the columns and the log.
const FIELD_LEFT := COL_X + COL_W + 6.0
const FIELD_RIGHT := LOG_X - 6.0
const MIDDLE_X := (FIELD_LEFT + FIELD_RIGHT) * 0.5

## The rows of the two armies, the head's first. A company tile is FRONT_H or BACK_H tall.
const FRONT_H := 80.0
const BACK_H := 64.0
const BACK_Y: Array[float] = [186.0, 442.0]
const FRONT_Y: Array[float] = [256.0, 356.0]
## The dashed line between the two fronts, and the wing labels' height.
const LINE_Y := 346.0
const LABEL_H := 18.0
const WING_PAD := 3.0
## The label of a wing: above the head's back row, below the foot's.
const WING_LABEL_Y: Array[float] = [BACK_Y[0] - 22.0, BACK_Y[1] + BACK_H + 6.0]
## The wing frames: from the back row to the front row of an army.
const WING_TOP: Array[float] = [BACK_Y[0] - WING_PAD, FRONT_Y[1] - WING_PAD]
const WING_BOTTOM: Array[float] = [FRONT_Y[0] + FRONT_H + WING_PAD, BACK_Y[1] + BACK_H + WING_PAD]

## The reserve column of each army: the head's is the top one, the foot's the bottom one.
const COLUMN_Y: Array[float] = [TOP, 352.0]
const COLUMN_H: Array[float] = [176.0, BOTTOM - 352.0]
## A reserve chip is CHIP_H tall; a column of many chips lies them over one another by at least CHIP_MIN_STEP.
const CHIP_H := 26.0
const CHIP_STEP := 30.0
const CHIP_MIN_STEP := 6.0
const NOTE_H := 20.0
const NOTE_TOP := 2.0
const CHIPS_TOP := 26.0

## The battle log: a heading, then one block a round, the newest first, at most LOG_LINES lines a round (the view gives at
## most that many; the tests check it).
const LOG_LINES := 3
const LOG_HEAD_H := 24.0
const LOG_GAP := 6.0
const LOG_TOP := TOP
const LOG_HEIGHT := BOTTOM - TOP

## The field's ground plate: a pale flat picture behind the tiles.
const PLATE_PAD := 6.0
const PLATE_RADIUS := 8.0
const RIVER_H := 22.0

## The company tile's figure and its place: the figure is a square of the tile's height less the bars.
const FIGURE_PAD := Vector2(8.0, 3.0)
const FIGURE_MAX := 56.0
const FIGURE_BARS := 22.0
## The "Exposed" tag on a back tile of a broken lane sits at the tile's top right; its loss tag moves under it.
const EXPOSED_H := 20.0
const EXPOSED_PAD := 4.0


## A company tile's width on a front of `width` lanes: three lanes have room for wider tiles, five keep the usual width, seven
## and more are narrow.
static func tile_width(width: int) -> float:
	if width <= 3:
		return 168.0
	return 96.0 if width >= 7 else 128.0


## The lanes of each wing of a front of `width` lanes: [left, centre, right] (1, 1, 1 for three; 1, 3, 1 for five; 2, 3, 2
## for seven). Any other width keeps its outer lanes to one each.
static func wing_lanes(width: int) -> Array[int]:
	match width:
		3:
			return [1, 1, 1]
		5:
			return [1, 3, 1]
		7:
			return [2, 3, 2]
	return [1, maxi(width - 2, 1), 1]


## The reserve column's rectangle of an army at `place` (0 the head's, 1 the foot's), in the board's coordinates.
static func column_rect(place: int) -> Rect2:
	return Rect2(COL_X, COLUMN_Y[place], COL_W, COLUMN_H[place])

