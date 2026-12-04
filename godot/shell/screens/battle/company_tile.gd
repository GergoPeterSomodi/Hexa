## One place of the battle board: a company (its type sign on the country's colour, the men bar, the morale bar, the men it
## lost this round, a "½" mark when it came up from the reserve), a chip of the reserve strip, or an empty, broken or closed
## lane. It shows a tile of BattleWindowView as it is (BattleTiles): it reads no game and decides nothing.
class_name BattleCompanyTile
extends BattleSpot

## Where the tile stands: in a front lane, behind it, waiting in the reserve strip, or among those who ran.
const FRONT := &"front"
const BACK := &"back"
const POOL := &"pool"
const RAN := &"ran"
const SIGN_PX := {&"front": 34.0, &"back": 29.0, &"pool": 22.0, &"ran": 22.0}
const SIGN_AT := {&"front": Vector2(5, 3), &"back": Vector2(5, 3), &"pool": Vector2(3, 3), &"ran": Vector2(3, 3)}
## Under these widths a chip of the strip shows no bars, and a runner no white flag.
const BARS_FROM_PX := 38.0
const FLAG_FROM_PX := 46.0
const RAN_ALPHA := 0.62
const TEXT_PX := 16
const DELTA_PX := 17
const MARK_PX := 20.0
## Under this morale (permille) a morale bar is drawn in the warning colour.
const SHAKY_MORALE := 300

var tile: Dictionary = {}
var row: StringName = FRONT
var ground := Color.TRANSPARENT
## Under this morale a morale bar is red (the war's flee level, from the view).
var flee_morale := 100
## The strike pulse: how bright its border is, 0 to 1.
var glow := 0.0

var _word: Label = null
var _delta: Label = null
var _mark: Label = null
var _exposed: Label = null


func _init() -> void:
	super()
	_word = PanelKit.label("", &"TileHint")
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_word.add_theme_font_size_override(&"font_size", TEXT_PX)
	_word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_word)
	_delta = PanelKit.label("", &"NumberBad")
	_delta.add_theme_font_size_override(&"font_size", DELTA_PX)
	add_child(_delta)
	_exposed = PanelKit.label("Exposed", &"TileHintBad")
	_exposed.visible = false
	add_child(_exposed)
	_mark = PanelKit.label("½", &"TileValue")
	_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_mark)
	resized.connect(_place_labels)


## Shows `entry` (a company tile or a lane's slot of the view) standing in `in_row`, on the country's `colour`.
func show_tile(entry: Dictionary, in_row: StringName, colour: Color) -> void:
	tile = entry
	row = in_row
	ground = colour
	var company := is_company()
	_word.visible = not company and row == FRONT
	var state := state_of()
	_word.text = "" if company else str(state).capitalize() if row == FRONT else ""
	_word.theme_type_variation = &"TileHintBad" if state == BattleTiles.BROKEN_LANE else &"TileHint"
	var lost := int(entry.get("lost", 0)) if company else 0
	_delta.visible = lost > 0 and (row == FRONT or row == BACK)
	_delta.text = "%s%s" % [Words.MINUS, Words.number(lost)] if lost > 0 else ""
	_mark.visible = company and bool(entry.get("moved_up", false)) and (row == FRONT or row == BACK)
	# A back company behind a broken lane is exposed: its tag stands at the top right, its loss tag under it.
	_exposed.visible = company and row == BACK and bool(entry.get("exposed", false))
	_exposed.text = "Exposed" if _exposed.visible else ""
	_mark.add_theme_color_override(&"font_color", ink(&"PRIMARY_INK"))
	_sync_dim()
	_place_labels()
	queue_redraw()


## The slot's or the company's state (BattleTiles).
func state_of() -> StringName:
	return StringName(str(tile.get("state", "")))


func is_company() -> bool:
	return state_of() == BattleTiles.COMPANY


## The company's family ("" for a slot).
func family() -> StringName:
	return StringName(str(tile.get("family", "")))


## The words on the tile: the loss tag, the mark and the slot's word (tests).
func words() -> PackedStringArray:
	var out := PackedStringArray()
	for label: Label in [_word, _delta, _mark, _exposed]:
		if label.visible and label.text != "":
			out.append(label.text)
	return out


## The strike pulse's brightness.
func set_glow(amount: float) -> void:
	glow = amount
	queue_redraw()


func _set_over(on: bool) -> void:
	super(on)
	_sync_dim()
	queue_redraw()


func _sync_dim() -> void:
	var dim := is_company() and row == RAN and not bool(tile.get("ran_now", false)) and not _over
	modulate.a = RAN_ALPHA if dim and not high_contrast else 1.0


func _place_labels() -> void:
	var delta_size := _delta.get_combined_minimum_size()
	_delta.size = delta_size
	_delta.position = Vector2(size.x - delta_size.x - 8.0, 8.0 if row == FRONT else 5.0)
	_mark.size = Vector2(MARK_PX, MARK_PX)
	_mark.position = Vector2(BattleLook.FIGURE_PAD.x + BattleLook.FIGURE_MAX + 2.0, 0.0)
	if _exposed.visible:
		# The tag stands at the top right; the loss tag and the mark move down under it, side by side, so nothing overlaps.
		var tag := _exposed.get_combined_minimum_size()
		_exposed.size = tag
		_exposed.position = Vector2(size.x - tag.x - BattleLook.EXPOSED_PAD, BattleLook.EXPOSED_PAD * 0.5)
		var below := _exposed.position.y + tag.y + 2.0
		_delta.position = Vector2(_delta.position.x, below)
		_mark.position = Vector2(_delta.position.x - MARK_PX - 2.0, below)


## The figure's side: the full size, or smaller on an exposed tile so it keeps clear of the tag and of the mark.
func _figure_px() -> float:
	var px := minf(BattleLook.FIGURE_MAX, size.y - BattleLook.FIGURE_BARS)
	if _exposed.visible:
		var edge := _exposed.position.x
		if _mark.visible:
			edge = minf(edge, _mark.position.x)
		px = minf(px, edge - 2.0 - BattleLook.FIGURE_PAD.x)
	return px


func paint() -> void:
	if tile.is_empty():
		return
	var area := Rect2(Vector2.ZERO, size)
	if not is_company():
		_paint_slot(area)
		return
	var runner := row == RAN
	var back := ink(&"TILE_RAN") if runner else ink(&"TILE_BACK") if row == BACK else ink(&"TILE")
	var moved := bool(tile.get("moved_up", false)) and (row == FRONT or row == BACK)
	var ran_now := runner and bool(tile.get("ran_now", false))
	var edge := ink(&"LINE")
	var width := 1.0
	if moved:
		edge = ink(&"GOLD")
		width = 2.0
	elif ran_now:
		edge = ink(&"TEXT")
		width = 2.0
	if _over:
		edge = ink(&"BRASS_HI")
	if runner and not ran_now:
		BattleDraw.box(self, area, 6.0, back, Color.TRANSPARENT)
		BattleDraw.dashed(self, area, edge, width)
	else:
		BattleDraw.box(self, area, 6.0, back, edge, width)
	if not _paint_figure():
		_paint_sign(runner)
	if row == FRONT or row == BACK:
		_paint_bars(6.0, size.x - 6.0, 6.0 if row == FRONT else 5.0, 3.0 if row == FRONT else 2.0, 4.0)
	elif row == POOL and size.x >= BARS_FROM_PX:
		_paint_bars(28.0, size.x - 3.0, 5.0, 3.0, 5.0)
	elif runner and size.x >= FLAG_FROM_PX:
		_paint_white_flag(Vector2(size.x - 20.0, 5.0))
	if _delta.visible:
		BattleDraw.box(self, Rect2(_delta.position - Vector2(4, 0), _delta.size + Vector2(8, 0)), 5.0, ink(&"SLOT"),
			ink(&"BAD"), 1.0)
	if _mark.visible:
		var centre := _mark.position + _mark.size * 0.5
		draw_circle(centre, MARK_PX * 0.5, ink(&"PRIMARY"))
		draw_arc(centre, MARK_PX * 0.5, 0.0, TAU, 20, ink(&"INK"), 1.0, true)
	if glow > 0.0:
		var bright := ink(&"BRASS_HI")
		bright.a = glow
		BattleDraw.box(self, area.grow(2.0), 7.0, Color.TRANSPARENT, bright, 3.0)


func _paint_slot(area: Rect2) -> void:
	if row == BACK:
		BattleDraw.dashed(self, area, ink(&"LINE") if _over else ink(&"RULE"), 1.0)
		return
	var broken := state_of() == BattleTiles.BROKEN_LANE
	if broken:
		BattleDraw.box(self, area, 6.0, ink(&"BROKEN"), Color.TRANSPARENT)
	var edge := ink(&"BAD") if broken else ink(&"FAINT")
	BattleDraw.dashed(self, area, ink(&"BRASS_HI") if _over else edge, 2.0)


## The company's figure of its kind on the country's ground (the Kit's figure, tinted); false when it has none to show.
func _paint_figure() -> bool:
	if row != FRONT and row != BACK:
		return false
	var figure := str(tile.get("figure", ""))
	if figure == "":
		return false
	var base := ArmyToken.kit_icon(StringName(figure + "_simple"), self)
	if base == null:
		return false
	var px := _figure_px()
	var at := Rect2(BattleLook.FIGURE_PAD, Vector2(px, px))
	var tint := ArmyToken.kit_icon(StringName(figure + "_simple_tint"), self)
	if tint != null:
		draw_texture_rect(tint, at, false, ground)
	draw_texture_rect(base, at, false)
	return true


func _paint_sign(grey: bool) -> void:
	var px: float = SIGN_PX[row]
	var at: Vector2 = SIGN_AT[row]
	px = minf(px, size.x - 4.0)
	var colour := ground
	if grey:
		var light := colour.get_luminance() * 0.85
		colour.s = 0.0
		colour.v = light
	BattleDraw.sign_of(self, Rect2(at, Vector2(px, px)), family(), colour, type_inks())


## The three inks of a type sign in the set in use.
func type_inks() -> Dictionary:
	return {"glyph": ink(&"GLYPH"), "rim": ink(&"SIGN_RIM"), "ink": ink(&"INK")}


## The men bar over the morale bar, from `left` to `right`, `height` each with `gap` between, `foot` above the bottom edge.
## Each shows in red what this round took. A witness's group has no full strength: it shows morale only.
func _paint_bars(left: float, right: float, height: float, gap: float, foot: float) -> void:
	var morale_y := size.y - foot - height
	var full := int(tile.get("full", 0))
	var men := int(tile.get("men", 0))
	if full > 0:
		_paint_bar(Rect2(left, morale_y - gap - height, right - left, height), float(men) / full,
			float(men + int(tile.get("lost", 0))) / full, ink(&"STRENGTH"))
	var morale := int(tile.get("morale", 0))
	var colour := ink(&"BAD") if morale < flee_morale else ink(&"WARN") if morale < SHAKY_MORALE else ink(&"GOOD")
	var gone := row == RAN
	_paint_bar(Rect2(left, morale_y, right - left, height), 0.0 if gone else morale / 1000.0,
		0.0 if gone else int(tile.get("morale_before", morale)) / 1000.0, colour)


func _paint_bar(area: Rect2, share: float, share_before: float, colour: Color) -> void:
	draw_rect(area, ink(&"SLOT"))
	if share_before > share:
		draw_rect(Rect2(area.position, Vector2(area.size.x * clampf(share_before, 0.0, 1.0), area.size.y)), ink(&"LOSS"))
	if share > 0.0:
		draw_rect(Rect2(area.position, Vector2(area.size.x * clampf(share, 0.0, 1.0), area.size.y)), colour)


func _paint_white_flag(at: Vector2) -> void:
	var cloth := PackedVector2Array([at + Vector2(4, 2), at + Vector2(15, 2), at + Vector2(12, 5.5), at + Vector2(15, 9),
		at + Vector2(4, 9)])
	draw_colored_polygon(cloth, ink(&"WHITE_FLAG"))
	draw_line(at + Vector2(3, 17), at + Vector2(3, 2), ink(&"GLYPH"), 2.0, true)
