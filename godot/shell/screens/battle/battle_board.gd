## The battle window's board (battle-upgrade-plan section 6, step 1): both armies facing each other over the dashed front line,
## the viewer's at the foot. Each army has a reserve column on the left (the head's above, the foot's below), its back row and
## its front line, 3, 5 or 7 lanes wide in three named wings (BattleLook.wing_lanes); the battle log on the right; the pale
## ground plate behind it all; the row names, the centre mark, an arrow for each company that struck from the side, and the
## effects of a round. It places BattleWindowView's tiles and never moves one on its own. Every widget stays from round to
## round, so a keyboard's focus keeps its place. The sizes are BattleLook's, the colours BattleTokens'.
class_name BattleBoard
extends Control

const MIDDLE_X := BattleLook.MIDDLE_X
const LINE_FROM := BattleLook.FIELD_LEFT
const LINE_TO := BattleLook.FIELD_RIGHT
const LINE_Y := BattleLook.LINE_Y
const LABEL_SIZE := Vector2(58.0, 20.0)
const ROW_WORDS := {&"front": "Front", &"back": "Back"}
const NEUTRAL := -1
## A flank arrow ends this far from the struck tile's middle, toward the lane it came from; each further arrow from the same
## side onto the same company ends this much farther out.
const FLANK_LEAN := 14.0
const FLANK_SPREAD := 12.0
## The plate's bottom: under the wing label of the foot's army.
const PLATE_BOTTOM := BattleLook.WING_LABEL_Y[1] + BattleLook.LABEL_H + 4.0

var high_contrast := false
## The effects of a round, on the tiles.
var effects: BattleEffects = null

var _width := 0
var _bottom := 0
var _river := false
var _tiles: Dictionary[String, BattleCompanyTile] = {}
var _columns: Array[BattleReserveColumn] = []
var _labels: Dictionary[String, BattleSpot] = {}
var _wings: Array[BattleSpot] = []
var _centre: CentreMark = null
var _flanks: FlankArrows = null
var _log: BattleLog = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows a moment: `view` is the window's model, `rows` each side's tiles by role (the view's `sides`, or its `dawn`),
## `colours` the country colour by side index.
func show_rows(view: Dictionary, rows: Dictionary, colours: Array[Color]) -> void:
	var width := int(view["width"])
	if width != _width:
		_build(width)
	_bottom = 1 if StringName(str(view.get("viewer_side", ""))) == &"defender" else 0
	var witness := not bool(view.get("detail", true))
	var flee := int(view.get("flee_morale", 100))
	var narrow := int((view.get("ground", {}) as Dictionary).get("lanes_open", width)) < width
	_river = _has_river(view)
	for side: int in 2:
		var place := place_of(side)
		var data: Dictionary = rows[BattleWindowView.ROLES[side]]
		for row: StringName in [BattleCompanyTile.FRONT, BattleCompanyTile.BACK]:
			var entries: Array = data.get("%s_row" % row, [])
			for lane: int in _width:
				var tile := tile_at(row, side, lane)
				tile.visible = lane < entries.size()
				var front := row == BattleCompanyTile.FRONT
				tile.position = Vector2(lane_x(lane), BattleLook.FRONT_Y[place] if front else BattleLook.BACK_Y[place])
				if not tile.visible:
					continue
				tile.high_contrast = high_contrast
				tile.flee_morale = flee
				tile.show_tile(entries[lane] as Dictionary, row, colours[side])
				tile.set_card(BattleWords.of_tile(entries[lane] as Dictionary))
		var column := _columns[side]
		var box := BattleLook.column_rect(place)
		column.position = box.position
		column.size = box.size
		column.high_contrast = high_contrast
		column.show_rows(data.get("reserve", []), data.get("ran", []), colours[side], witness, flee)
		column.set_card(BattleWords.of_row(&"reserve"))
		for row_name: StringName in [&"front", &"back"]:
			var label := _labels["%s:%d" % [row_name, side]]
			var y: float = BattleLook.FRONT_Y[place] if row_name == &"front" else BattleLook.BACK_Y[place]
			var height: float = BattleLook.FRONT_H if row_name == &"front" else BattleLook.BACK_H
			label.position = Vector2(lane_x(0) - LABEL_SIZE.x - 4.0, y + (height - LABEL_SIZE.y) * 0.5)
			label.visible = row_name != &"back" or not (data.get("back_row", []) as Array).is_empty()
			label.high_contrast = high_contrast
			label.set_card(BattleWords.of_row(row_name))
	_place_wings()
	_centre.high_contrast = high_contrast
	_centre.set_card(BattleWords.of_centre(_width, narrow))
	_log.high_contrast = high_contrast
	_log.show_rounds(view.get("short_log", []) as Array)
	_show_flanks(view.get("strikes", []))
	move_child(_flanks, get_child_count() - 1)
	queue_redraw()


## 0 for the army at the head of the board, 1 for the one at its foot.
func place_of(side: int) -> int:
	return 1 if side == _bottom else 0


## The side at the foot of the board (the viewer's, else the attacker).
func bottom_side() -> int:
	return _bottom


func lanes() -> int:
	return _width


func tile_width() -> float:
	return BattleLook.tile_width(_width)


func lane_gap() -> float:
	return 8.0 if _width >= 7 else 10.0


func lane_x(lane: int) -> float:
	return MIDDLE_X - _lanes_span() * 0.5 + lane * (tile_width() + lane_gap())


func tile_at(row: StringName, side: int, lane: int) -> BattleCompanyTile:
	return _tiles.get("%s:%d:%d" % [row, side, lane])


func column_of(side: int) -> BattleReserveColumn:
	return _columns[side]


func row_label(row: StringName, side: int) -> BattleSpot:
	return _labels.get("%s:%d" % [row, side])


## The label of a wing (0 left, 1 centre, 2 right) over the army at `side`.
func wing_label(side: int, wing: int) -> BattleSpot:
	return _wings[side * 3 + wing]


func centre_mark() -> BattleSpot:
	return _centre


## The battle log of the right column.
func log_column() -> BattleLog:
	return _log


## Every company tile shown on a side: the front, the back, then the reserve column.
func company_tiles(side: int) -> Array[BattleCompanyTile]:
	var out: Array[BattleCompanyTile] = []
	for row: StringName in [BattleCompanyTile.FRONT, BattleCompanyTile.BACK]:
		for lane: int in _width:
			var tile := tile_at(row, side, lane)
			if tile.visible and tile.is_company():
				out.append(tile)
	for chip: BattleCompanyTile in _columns[side].chips():
		out.append(chip)
	return out


## The arrows shown, each [from, to] in the board's coordinates (tests).
func flank_arrows() -> Array[PackedVector2Array]:
	return _flanks.arrows.duplicate()


## The horizontal span of one wing (0 left, 1 centre, 2 right) over its lanes, with the frame's margin.
func wing_span(wing: int) -> Rect2:
	var counts := BattleLook.wing_lanes(_width)
	var first := 0
	for i: int in wing:
		first += counts[i]
	var last := first + counts[wing] - 1
	var left := lane_x(first) - BattleLook.WING_PAD
	var right := lane_x(last) + tile_width() + BattleLook.WING_PAD
	return Rect2(left, 0.0, right - left, 0.0)


## An arrow across the front line for each of the round's blows from the side: from the lane nobody faced to the near edge
## of the company struck.
func _show_flanks(strikes: Array) -> void:
	_flanks.arrows.clear()
	var blows := strikes.filter(func(s: Dictionary) -> bool:
		return StringName(str(s.get("phase", ""))) == CombatHit.PHASE_FLANK)
	for strike: Dictionary in blows:
		var from: Dictionary = strike["from"]
		var to: Dictionary = strike["to"]
		var from_lane := int(from["lane"])
		var to_lane := int(to["lane"])
		if from_lane < 0 or from_lane >= _width or to_lane < 0 or to_lane >= _width:
			continue
		var half := tile_width() * 0.5
		var lean := signf(from_lane - to_lane) * (FLANK_LEAN + FLANK_SPREAD * _nearer(blows, strike))
		var start := Vector2(lane_x(from_lane) + half, _flank_y(BattleWindowView.ROLES.find(from["side"])))
		var end := Vector2(lane_x(to_lane) + half + lean, _flank_y(BattleWindowView.ROLES.find(to["side"])))
		_flanks.arrows.append(PackedVector2Array([start, end]))
	_flanks.high_contrast = high_contrast
	_flanks.queue_redraw()


## The blows of `blows` onto the company `strike` strikes that come from the same side of it, from a nearer lane: their
## arrows end nearer its middle, so no two arrows cross or share an end.
func _nearer(blows: Array, strike: Dictionary) -> int:
	var to: Dictionary = strike["to"]
	var way := int(strike["from"]["lane"]) - int(to["lane"])
	var count := 0
	for other: Dictionary in blows:
		var step := int(other["from"]["lane"]) - int(to["lane"])
		if other["to"]["side"] == to["side"] and int(other["to"]["lane"]) == int(to["lane"]) and signi(step) == signi(way) \
				and absi(step) < absi(way):
			count += 1
	return count


## Where an arrow leaves or meets a front tile: near its edge toward the middle.
func _flank_y(side: int) -> float:
	return BattleLook.FRONT_Y[1] + 14.0 if place_of(side) == 1 else BattleLook.FRONT_Y[0] + BattleLook.FRONT_H - 14.0


## Starts the effects of the round on the tiles shown now (the dawn's): a pulse on every tile that struck hand to hand.
## Nothing for crossbows or guns.
func play_round() -> void:
	var strikers: Array[Dictionary] = []
	for side: int in 2:
		var toward := -1 if side == _bottom else 1
		for tile: BattleCompanyTile in company_tiles(side):
			if bool(tile.tile.get("struck", false)) and tile.family() != &"shot" and tile.family() != &"guns":
				strikers.append({"tile": tile, "toward": toward})
	effects.start(strikers)


func _lanes_span() -> float:
	return _width * tile_width() + maxi(_width - 1, 0) * lane_gap()


## The wing labels sit over their wings: the head's above its back row, the foot's below its back row.
func _place_wings() -> void:
	for side: int in 2:
		var place := place_of(side)
		for wing: int in 3:
			var label := wing_label(side, wing)
			var span := wing_span(wing)
			label.position = Vector2(span.position.x, BattleLook.WING_LABEL_Y[place])
			label.size = Vector2(span.size.x, BattleLook.LABEL_H)
			label.high_contrast = high_contrast
			label.set_card(BattleWords.of_wing(_wing_name(wing)))


func _wing_name(wing: int) -> String:
	return ["Left wing", "Centre", "Right wing"][wing]


func _has_river(view: Dictionary) -> bool:
	for chip: Variant in (view.get("ground", {}) as Dictionary).get("chips", []) as Array:
		if StringName(str((chip as Dictionary).get("icon", ""))) == &"river":
			return true
	return false


func _build(width: int) -> void:
	if effects != null:
		effects.stop()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_tiles.clear()
	_columns.clear()
	_labels.clear()
	_wings.clear()
	_width = width
	_centre = CentreMark.new()
	_centre.position = Vector2(MIDDLE_X - 7.0, LINE_Y - 7.0)
	_centre.size = Vector2(14.0, 14.0)
	for side: int in 2:
		for row: StringName in [&"back", &"front"]:
			var label := BattleSpot.new()
			label.size = LABEL_SIZE
			var word := PanelKit.label(str(ROW_WORDS[row]), &"TileHint")
			word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_child(word)
			add_child(label)
			_labels["%s:%d" % [row, side]] = label
		for wing: int in 3:
			var wing_spot := BattleSpot.new()
			var word := PanelKit.label(_wing_name(wing), &"TileHint")
			word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			wing_spot.add_child(word)
			add_child(wing_spot)
			_wings.append(wing_spot)
		var column := BattleReserveColumn.new()
		add_child(column)
		_columns.append(column)
		for row: StringName in [BattleCompanyTile.FRONT, BattleCompanyTile.BACK]:
			for lane: int in width:
				var tile := BattleCompanyTile.new()
				tile.size = Vector2(tile_width(), BattleLook.FRONT_H if row == BattleCompanyTile.FRONT else BattleLook.BACK_H)
				add_child(tile)
				_tiles["%s:%d:%d" % [row, side, lane]] = tile
	add_child(_centre)
	_log = BattleLog.new()
	_log.position = Vector2(BattleLook.LOG_X, BattleLook.LOG_TOP)
	add_child(_log)
	_flanks = FlankArrows.new()
	_flanks.size = size
	add_child(_flanks)
	effects = BattleEffects.new()


func _draw() -> void:
	var plate := Rect2(BattleLook.FIELD_LEFT - BattleLook.PLATE_PAD, BattleLook.TOP,
		BattleLook.FIELD_RIGHT - BattleLook.FIELD_LEFT + BattleLook.PLATE_PAD * 2.0, PLATE_BOTTOM - BattleLook.TOP)
	BattleDraw.box(self, plate, BattleLook.PLATE_RADIUS, BattleTokens.colour(&"PLATE", high_contrast), Color.TRANSPARENT)
	if _river:
		var band := Rect2(plate.position.x, LINE_Y - BattleLook.RIVER_H * 0.5, plate.size.x, BattleLook.RIVER_H)
		draw_rect(band, BattleTokens.colour(&"RIVER", high_contrast))
	if _width >= 3:
		for side: int in 2:
			var place := place_of(side)
			for wing: int in 3:
				var span := wing_span(wing)
				var frame := Rect2(span.position.x, BattleLook.WING_TOP[place], span.size.x,
					BattleLook.WING_BOTTOM[place] - BattleLook.WING_TOP[place])
				BattleDraw.box(self, frame, 6.0, Color.TRANSPARENT, BattleTokens.colour(&"WING", high_contrast), 1.0)
	draw_dashed_line(Vector2(LINE_FROM, LINE_Y), Vector2(LINE_TO, LINE_Y),
		BattleTokens.colour(&"FRONT_LINE", high_contrast), 2.0, 6.0)


## The arrows of the blows from the side, over the tiles.
class FlankArrows:
	extends Control

	const STEPS := 16

	var arrows: Array[PackedVector2Array] = []
	var high_contrast := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var gold := BattleTokens.colour(&"FLANK", high_contrast)
		var edge := BattleTokens.colour(&"INK", high_contrast)
		for arrow: PackedVector2Array in arrows:
			var from := arrow[0]
			var to := arrow[1]
			var bend := Vector2(from.x, (from.y + to.y) * 0.5)
			var path := PackedVector2Array()
			for step: int in STEPS + 1:
				var t := float(step) / STEPS
				path.append(from.lerp(bend, t).lerp(bend.lerp(to, t), t))
			draw_polyline(path, edge, 9.0, true)
			draw_polyline(path, gold, 5.0, true)
			draw_circle(to, 8.0, edge)
			draw_circle(to, 6.0, gold)


## The gold diamond in the middle of the front line.
class CentreMark:
	extends BattleSpot

	func paint() -> void:
		var middle := size * 0.5
		var points := PackedVector2Array([Vector2(middle.x, -2.0), Vector2(size.x + 2.0, middle.y),
			Vector2(middle.x, size.y + 2.0), Vector2(-2.0, middle.y)])
		draw_colored_polygon(points, ink(&"GOLD"))
		points.append(points[0])
		draw_polyline(points, ink(&"INK"), 2.0, true)
