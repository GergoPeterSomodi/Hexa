## One army token on the map (docs/architecture/m6-build-spec.md 6.3; L16; UR2, recruitment-queue.md 11 and 12.2, the approved
## mockup's option D): a disc in the country's colour with the figure of the army's main kind standing on it, the strength
## badge under it, a small state icon, small discs for the other kinds of a mixed army (own armies only), a "x N" mark when
## armies are stacked, and the selection halo round the disc. Zoomed far out it is the round token with a flag and the
## kind's sign instead. Its origin is the foot of the token, the centre of its hex; the disc stands above the hex centre, so
## the town icon on the centre stays in view. Sizes are on-map sizes at zoom 1 (a hex is 104 px wide). The disc, rim, halo,
## roundels, mark and flag are drawn in code (cached until something changes, no per-frame work); the figures and signs are
## the Kit pieces of UR1, scaled to their size here whatever the texture's pixel size. It shows what ArmyView.tokens says and
## changes nothing in the game. Built in code (no scene file).
class_name ArmyToken
extends Node2D

## The three forms (the mockup's detail levels): the full figure from FULL_FROM zoom up, the simple one below it, and the
## far token (flag and sign) under FAR_BELOW. The token's own size follows set_zoom.
const FORM_FULL := &"full"
const FORM_SIMPLE := &"simple"
const FORM_FAR := &"far"
const FULL_FROM := 1.25
const FAR_BELOW := 0.4

## The disc (a flat ellipse) the figure stands on: centre, radii and the lip under it (px, token space).
const BASE_CENTRE := Vector2(0.0, -27.0)
const BASE_RADII := Vector2(25.0, 8.0)
const BASE_LIP := 3.0
const BASE_RIM := 1.6
const BASE_INK := 1.8
## The figure cell (the 64 px cell, drawn at 0.8 / 0.9 of the mockup's box) and where its feet stand.
const FIGURE_SIZE := Vector2(57.0, 57.0)
const FIGURE_GROUND := -26.0
const FIGURE_FEET := 55.4 / 64.0
const FIGURE_TOP := -76.0
## The selection halo: an ink ring with a gold ring inside it, round the disc (the mockup's 15 and 9.5 px strokes).
const HALO_RADII := Vector2(28.0, 10.6)
const HALO_INK_WIDTH := 15.0
const HALO_GOLD_WIDTH := 9.5
## The strength badge under the disc (the Kit piece), its state icon at the top right, the move-points bar under the badge.
const BADGE_SIZE := Vector2(46.0, 22.0)
const BADGE_OFFSET := Vector2(0.0, -11.0)
const STATE_SIZE := Vector2(16.0, 16.0)
const STATE_OFFSET := Vector2(25.0, -70.0)
const STATE_OFFSET_FAR := Vector2(25.0, -42.0)
## The points mark (moves-build-spec.md R51): a bar under the badge, an ink slot with a fill of left over full.
const POINTS_BAR := Rect2(-18.0, 3.0, 36.0, 6.0)
const POINTS_INK := 1.5
## The strength text: 14 px in the light Studiolo text colour on the dark badge slot, with a 3 px dark ink outline.
const TEXT_INK := Tokens.TEXT
const FONT_SIZE := 14
const OUTLINE_SIZE := 3
## The other kinds of a mixed army: small discs in one tidy column clear of the figure's cell (which ends at x -28.5) and of the
## flag, the first lowest; they are ROUNDEL_STEP apart, a little more than a disc with its ink ring, so none touches another.
## The sign inside is 1.62 of the radius.
const ROUNDEL_COLUMN := -37.0
const ROUNDEL_STEP := 17.0
const ROUNDEL_SLOTS: Array[Vector2] = [Vector2(ROUNDEL_COLUMN, -24.0), Vector2(ROUNDEL_COLUMN, -24.0 - ROUNDEL_STEP),
	Vector2(ROUNDEL_COLUMN, -24.0 - 2.0 * ROUNDEL_STEP)]
const ROUNDEL_R := 6.6
const ROUNDEL_INK := 2.4
## The stack mark ("x 12"): an ink pill at the badge's right side, outside the badge box, level with its middle (the badge
## spans y -22..0, so the pill spans -18..-4) and overlapping its end by 1 px so the two read as one piece. A hex holds up to
## 12 companies, so 12 armies at most.
const STACK_FRAME := Rect2(22.0, -18.0, 24.0, 14.0)
## The stack's tiers: each army past the first (two at most) is a full disc one STACK_RISE px higher than the one in front,
## with its own lip, rim and ink, so a stack is a neat stepped platform whose edges show on both sides of the figure.
const STACK_TIERS_MAX := 2
const STACK_RISE := 4.0
const STACK_FONT_SIZE := 10
## The far token: the disc, its flag, the sign inside it.
const FAR_CENTRE := Vector2(0.0, -36.0)
const FAR_R := 13.0
const FAR_SIGN := 15.0
const FAR_FLAG: Array[Vector2] = [Vector2(10.6, -65.0), Vector2(22.0, -61.4), Vector2(10.6, -57.6)]
const FAR_POLE := [Vector2(10.0, -42.0), Vector2(10.0, -65.0)]
const FAR_HIT := Rect2(-23.0, -66.0, 46.0, 66.0)
## The rim of an own army (brass) and of a foreign one in sight (dark iron): the difference shows in grey too.
const RIM_OWN := Tokens.BRASS
const RIM_FOREIGN := Color("#3a3f46")
const POLE_WOOD := Color("#6b4a2b")
const FIGURE_FALLBACK := &"fig_infantry"
const ELLIPSE_POINTS := 40
## The figure's motion (display only, on the figure's own sprites: the cached drawing, the badge, the ring and the click areas
## never move). Idle: it breathes up IDLE_BOB px with a period of IDLE_PERIOD s and sways IDLE_SWAY rad with IDLE_SWAY_PERIOD s,
## each army at its own phase. Walking: GAIT_STEPS bounces of GAIT_BOUNCE px and a lean of GAIT_LEAN rad over one hex's walk
## (the walker's pose fraction t), so it stands at rest at both ends of the hex.
const IDLE_BOB := 1.5
const IDLE_PERIOD := 2.6
const IDLE_SWAY := 0.022
const IDLE_SWAY_PERIOD := 4.1
const GAIT_STEPS := 2.0
const GAIT_BOUNCE := 3.0
const GAIT_LEAN := 0.05
## The foot of the figure below the sprite's centre (px): the sway turns about the feet, so they stay on the disc.
const FIGURE_FOOT := Vector2(0.0, (FIGURE_FEET - 0.5) * FIGURE_SIZE.y)
## The state icon of a token's flag (ArmyView's keys): marching, waiting in winter, hungry.
const STATE_ICONS: Dictionary[StringName, StringName] = {
	&"marching": &"march", &"waiting": &"wait_snow", &"hungry": &"supply_out",
}

## The Kit icons of the window's theme, else the project's, else the Studiolo theme from disk (the first that has the icon).
static var _studiolo: Theme = null
static var _stack_style: StyleBoxFlat = null

## The army ids on the token (empty for a foreign token) and its hex and country: set by show_token.
var armies := PackedInt32Array()
var hex := Vector2i.ZERO
var tag := &""

var _colour := Color.WHITE
var _figure_name: StringName = FIGURE_FALLBACK
var _extra: Array = []
var _form: StringName = FORM_SIMPLE
var _tint: Sprite2D = null
var _figure: Sprite2D = null
var _sign: Sprite2D = null
var _badge: Sprite2D = null
var _text: Label = null
var _state: Sprite2D = null
var _top: Node2D = null
var _roundels: Array[Sprite2D] = []
var _stack_text: Label = null
var _ringed := false
var _points_left := -1
var _points_full := -1
## What the drawing last read (colour, own, stack, form, points, ring): the token is redrawn only when it changes.
var _drawn: Array = []
## The motion: the phase (0 to TAU, from the army's id), the figure's rest position, the walk fraction (-1: not walking) and
## whether the figure is off its rest now.
var _phase := 0.0
var _rest := Vector2.ZERO
var _gait := -1.0
var _moved := false


func _init() -> void:
	_tint = _sprite(&"fig_infantry_simple_tint", Vector2.ZERO, FIGURE_SIZE)
	_figure = _sprite(&"fig_infantry_simple", Vector2.ZERO, FIGURE_SIZE)
	_sign = _sprite(&"sign_infantry", FAR_CENTRE, Vector2(FAR_SIGN, FAR_SIGN))
	_badge = _sprite(&"army_badge", BADGE_OFFSET, BADGE_SIZE)
	_text = Label.new()
	_text.position = BADGE_OFFSET - BADGE_SIZE * 0.5
	_text.size = BADGE_SIZE
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_text.add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
	_text.add_theme_color_override(&"font_color", TEXT_INK)
	_text.add_theme_color_override(&"font_outline_color", Tokens.INK)
	add_child(_text)
	_state = _sprite(&"march", STATE_OFFSET, STATE_SIZE)
	_state.visible = false
	_top = _TopLayer.new(_draw_top)
	add_child(_top)
	for slot: Vector2 in ROUNDEL_SLOTS:
		var roundel := Sprite2D.new()
		roundel.position = slot
		roundel.modulate = Tokens.VELLUM_INK
		roundel.visible = false
		_top.add_child(roundel)
		_roundels.append(roundel)
	_stack_text = Label.new()
	_stack_text.position = STACK_FRAME.position
	_stack_text.size = STACK_FRAME.size
	_stack_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stack_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stack_text.add_theme_font_size_override(&"font_size", STACK_FONT_SIZE)
	_stack_text.add_theme_color_override(&"font_color", Tokens.VELLUM)
	_stack_text.visible = false
	_top.add_child(_stack_text)
	_apply_form()


## Sets the token's picture from ArmyView.tokens' dictionary and the country's colour.
func show_token(token: Dictionary, colour: Color) -> void:
	hex = token.hex as Vector2i
	tag = StringName(token.tag)
	armies = token.armies as PackedInt32Array
	_colour = colour
	var figure := StringName(token.figure)
	_figure_name = figure if figure != &"" else FIGURE_FALLBACK
	_extra = token.get("extra", []) as Array
	_phase = phase_of(armies[0] if not armies.is_empty() else hash([hex, tag]))
	_text.text = str(token.text)
	_set_icon(_state, _state_icon(token), STATE_SIZE)
	_state.visible = _state.texture != null
	_points_left = int(token.get("points_left", -1))
	_points_full = int(token.get("points_full", -1))
	_apply_form()


## The state icon's name for the token's first flag that is set, &"" for none.
static func state_name(token: Dictionary) -> StringName:
	for flag: StringName in [&"marching", &"waiting", &"hungry"]:
		if bool(token.get(flag, false)):
			return flag
	return &""


func _state_icon(token: Dictionary) -> StringName:
	var flag := state_name(token)
	return STATE_ICONS.get(flag, &"") as StringName


## Shows or hides the selection ring.
func set_ring(on: bool) -> void:
	if on != _ringed:
		_ringed = on
		_redraw_if_changed()


## The form for a camera zoom: FORM_FAR under FAR_BELOW, FORM_FULL from FULL_FROM, else FORM_SIMPLE.
static func form_for(zoom: float) -> StringName:
	if zoom <= 0.0:
		return FORM_SIMPLE
	if zoom < FAR_BELOW:
		return FORM_FAR
	return FORM_FULL if zoom >= FULL_FROM else FORM_SIMPLE


## The form now (FORM_FULL, FORM_SIMPLE or FORM_FAR).
func form() -> StringName:
	return _form


## Whether the token stands for an own army (its ids are known): the gold rim, the move bar, the stack mark, other kinds.
func is_own() -> bool:
	return not armies.is_empty()


## The armies the "x N" mark counts: 1 (no mark) for a foreign token, which carries no army ids (fog, decision 24).
func stack_count() -> int:
	return maxi(armies.size(), 1)


## The figures of the other kinds shown as small discs (names like fig_cavalry; none for a foreign token).
func extra_kinds() -> Array:
	return _extra if is_own() else []


## The figure's and the sign's Kit icon names for the main kind now (tests).
func figure_name() -> StringName:
	return _figure_name


## Takes the form's pieces: which sprites show and which textures they hold, then the redraw check.
func _apply_form() -> void:
	var far := _form == FORM_FAR
	if far:
		rest_figure()  # the far token has no figure to move
	var level := String(_form) if not far else "simple"
	var base := String(_figure_name)
	_tint.visible = not far
	_figure.visible = not far
	_sign.visible = far
	if not far:
		_set_icon(_tint, StringName("%s_%s_tint" % [base, level]), FIGURE_SIZE)
		_set_icon(_figure, StringName("%s_%s" % [base, level]), FIGURE_SIZE)
		var at := Vector2(0.0, FIGURE_GROUND - (FIGURE_FEET - 0.5) * FIGURE_SIZE.y)
		_rest = at
		if not _moved:  # a token that moves keeps its motion across a redraw of its picture
			_tint.position = at
			_figure.position = at
		_tint.modulate = _colour
	else:
		_set_icon(_sign, _sign_of(_figure_name), Vector2(FAR_SIGN, FAR_SIGN))
		_sign.modulate = _colour.lerp(Color.BLACK, 0.5)
	_state.position = STATE_OFFSET_FAR if far else STATE_OFFSET
	var shown := 0 if far else mini(extra_kinds().size(), ROUNDEL_SLOTS.size())
	for i: int in _roundels.size():
		var roundel := _roundels[i]
		roundel.visible = i < shown
		if i < shown:
			_set_icon(roundel, _sign_of(StringName(extra_kinds()[i])), Vector2.ONE * ROUNDEL_R * 1.62)
	var stack := stack_count()
	_stack_text.visible = stack > 1 and not far
	_stack_text.text = "×%d" % stack
	# A label is never smaller than its line: centre that line in the pill (a box 12 px tall would push it down).
	var line := _stack_text.get_combined_minimum_size()
	_stack_text.size = Vector2(STACK_FRAME.size.x, line.y)
	_stack_text.position = STACK_FRAME.position + Vector2(0.0, (STACK_FRAME.size.y - line.y) * 0.5)
	_redraw_if_changed()


## The far sign's name of a figure ("fig_cavalry" -> "sign_cavalry").
static func _sign_of(figure_name_: StringName) -> StringName:
	return StringName("sign_" + String(figure_name_).trim_prefix("fig_"))


## The phase (0 to TAU) of an army from its id: the golden ratio spreads neighbouring ids apart, and the same id always gets the
## same phase (never random).
static func phase_of(seed_id: int) -> float:
	return fposmod(float(seed_id) * 0.6180339887, 1.0) * TAU


## The figure's lift (px, up is negative) and lean (rad) when idle at `clock` seconds with phase `phase`.
static func idle_pose(clock: float, phase: float) -> Vector2:
	var bob := -IDLE_BOB * (0.5 + 0.5 * sin(TAU * clock / IDLE_PERIOD + phase))
	return Vector2(bob, IDLE_SWAY * sin(TAU * clock / IDLE_SWAY_PERIOD + phase * 1.7))


## The figure's lift and lean in the walk at fraction `t` (0 to 1) of a hex: a bounce a step, a lean once a hex; both are 0 at t 0 and 1.
static func gait_pose(t: float) -> Vector2:
	return Vector2(-GAIT_BOUNCE * absf(sin(PI * GAIT_STEPS * t)), GAIT_LEAN * sin(TAU * t))


## Takes the phase from `seed_id` (a walker has the id of its army, a foreign one has no ids of its own).
func set_phase_seed(seed_id: int) -> void:
	_phase = phase_of(seed_id)


## Sets the walk fraction of a walker (0 to 1 over its hex; -1 for not walking: the idle motion).
func set_gait(t: float) -> void:
	_gait = t


## Moves the figure for the shared clock `clock` (seconds), or puts it at rest when `on` is false or the token is the far form.
## Only the figure's two sprites move (position and rotation), so nothing is redrawn; a token already at rest stays untouched.
func set_motion(clock: float, on: bool) -> void:
	if not on or _form == FORM_FAR:
		rest_figure()
		return
	var pose := gait_pose(_gait) if _gait >= 0.0 else idle_pose(clock, _phase)
	var turn := FIGURE_FOOT - FIGURE_FOOT.rotated(pose.y)
	_tint.position = _rest + Vector2(0.0, pose.x) + turn
	_tint.rotation = pose.y
	_figure.position = _tint.position
	_figure.rotation = pose.y
	_moved = true


## Puts the figure back exactly on its rest (offset 0, no lean).
func rest_figure() -> void:
	if not _moved:
		return
	_moved = false
	_tint.position = _rest
	_figure.position = _rest
	_tint.rotation = 0.0
	_figure.rotation = 0.0


## How far the figure is from its rest now (px), 0 at rest (tests).
func motion_offset() -> Vector2:
	return _figure.position - _rest


## The figure's lean now (rad), 0 at rest (tests).
func motion_tilt() -> float:
	return _figure.rotation


## The token's motion phase (tests).
func motion_phase() -> float:
	return _phase


func _redraw_if_changed() -> void:
	var now: Array = [_colour, is_own(), stack_count(), _form, _points_left, _points_full, _ringed, extra_kinds().size()]
	if now != _drawn:
		_drawn = now
		queue_redraw()
		_top.queue_redraw()


func _draw() -> void:
	var far := _form == FORM_FAR
	var rim := RIM_OWN if is_own() else RIM_FOREIGN
	if _ringed:
		_draw_halo(far)
	if far:
		_draw_far(rim)
	else:
		_draw_base(rim)
	_draw_points()


## The ground disc of the near forms: the shadow, the tiers of a stack behind it, the lip, the top, the rim.
func _draw_base(rim: Color) -> void:
	var dark := _colour.lerp(Color.BLACK, 0.4)
	draw_colored_polygon(_ellipse(BASE_CENTRE + Vector2(1.0, 5.0), BASE_RADII + Vector2(2.0, -1.4)), Color(0.0, 0.0, 0.0, 0.28))
	for i: int in range(mini(stack_count() - 1, STACK_TIERS_MAX), 0, -1):  # the tiers behind, the highest first
		_draw_tier(BASE_CENTRE + Vector2(0.0, -STACK_RISE * float(i)), dark, rim)
	var lip := _ellipse(BASE_CENTRE + Vector2(0.0, BASE_LIP), BASE_RADII)
	draw_colored_polygon(lip, dark)
	draw_polyline(_closed(lip), Tokens.INK, BASE_INK)
	draw_rect(Rect2(BASE_CENTRE.x - BASE_RADII.x, BASE_CENTRE.y, BASE_RADII.x * 2.0, BASE_LIP), dark)
	for side: float in [-1.0, 1.0]:
		var x := BASE_CENTRE.x + side * BASE_RADII.x
		draw_line(Vector2(x, BASE_CENTRE.y), Vector2(x, BASE_CENTRE.y + BASE_LIP), Tokens.INK, BASE_INK)
	var top := _ellipse(BASE_CENTRE, BASE_RADII)
	draw_colored_polygon(top, _colour)
	draw_polyline(_closed(top), rim, BASE_RIM)
	draw_polyline(_ellipse_arc(BASE_CENTRE, BASE_RADII * 0.92, 215.0, 275.0), Color(1.0, 1.0, 1.0, 0.35), 1.2)


## One tier of a stack: a disc with its lip, ink edge and rim like the front one, a little darker (it is behind).
func _draw_tier(centre: Vector2, dark: Color, rim: Color) -> void:
	var lip := _ellipse(centre + Vector2(0.0, BASE_LIP), BASE_RADII)
	draw_colored_polygon(lip, dark.lerp(Color.BLACK, 0.2))
	draw_polyline(_closed(lip), Tokens.INK, BASE_INK)
	var top := _ellipse(centre, BASE_RADII)
	draw_colored_polygon(top, _colour.lerp(Color.BLACK, 0.18))
	draw_polyline(_closed(top), rim.lerp(Color.BLACK, 0.25), BASE_RIM)


## The far token: shadow, pole and flag in the country colour, the disc with its rim and the vellum face the sign sits on.
func _draw_far(rim: Color) -> void:
	draw_colored_polygon(_ellipse(FAR_CENTRE + Vector2(1.0, 11.0), Vector2(14.0, 4.0)), Color(0.0, 0.0, 0.0, 0.25))
	var pole := FAR_POLE as Array
	draw_line(pole[0] as Vector2, pole[1] as Vector2, Tokens.INK, 3.4)
	draw_line(pole[0] as Vector2, pole[1] as Vector2, POLE_WOOD, 1.6)
	var flag := PackedVector2Array(FAR_FLAG)
	draw_colored_polygon(flag, _colour)
	draw_polyline(_closed(flag), Tokens.INK, BASE_INK)
	draw_polyline(_closed(flag), Tokens.GOLD, 0.9)
	draw_circle(FAR_CENTRE, FAR_R + 1.3, Tokens.INK)
	draw_circle(FAR_CENTRE, FAR_R, _colour)
	draw_arc(FAR_CENTRE, FAR_R - 0.8, 0.0, TAU, 32, rim, BASE_RIM, true)
	draw_circle(FAR_CENTRE, 9.4 + 0.8, Tokens.INK)
	draw_circle(FAR_CENTRE, 9.4, Tokens.VELLUM)


## The selection halo: an ink ring under a gold ring, round the disc (round the far disc when far).
func _draw_halo(far: bool) -> void:
	var ring := _ellipse(FAR_CENTRE, Vector2(FAR_R + 1.0, FAR_R + 1.0)) if far else _ellipse(BASE_CENTRE + Vector2(0.0, 1.5), HALO_RADII)
	draw_polyline(_closed(ring), Tokens.INK, HALO_INK_WIDTH if not far else HALO_INK_WIDTH - 3.0)
	draw_polyline(_closed(ring), Tokens.MAP_SELECT, HALO_GOLD_WIDTH if not far else HALO_GOLD_WIDTH - 3.0)


## What the top layer draws over the figure: the small discs of the other kinds and the stack mark's frame.
func _draw_top(canvas: Node2D) -> void:
	if _form == FORM_FAR:
		return
	for i: int in mini(extra_kinds().size(), ROUNDEL_SLOTS.size()):
		canvas.draw_circle(ROUNDEL_SLOTS[i], ROUNDEL_R + ROUNDEL_INK * 0.5, Tokens.INK)
		canvas.draw_circle(ROUNDEL_SLOTS[i], ROUNDEL_R - ROUNDEL_INK * 0.5, Tokens.VELLUM)
	if stack_count() > 1:
		canvas.draw_style_box(_stack_box(), STACK_FRAME)


## The stack mark's frame: a small ink pill with a thin brass edge (made once).
static func _stack_box() -> StyleBoxFlat:
	if _stack_style == null:
		_stack_style = StyleBoxFlat.new()
		_stack_style.bg_color = Tokens.INK
		_stack_style.set_corner_radius_all(4)
		_stack_style.set_border_width_all(1)
		_stack_style.border_color = Tokens.BRASS_LO
	return _stack_style


static func _ellipse(centre: Vector2, radii: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in ELLIPSE_POINTS:
		var a := TAU * float(i) / float(ELLIPSE_POINTS)
		out.append(centre + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return out


## The points of an ellipse from `from_deg` to `to_deg` (degrees, clockwise from the right as the screen shows it).
static func _ellipse_arc(centre: Vector2, radii: Vector2, from_deg: float, to_deg: float, count: int = 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in count + 1:
		var a := deg_to_rad(lerpf(from_deg, to_deg, float(i) / float(count)))
		out.append(centre + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return out


## The outline of a polygon with its first point repeated (draw_polyline has no closed form).
static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	if out.is_empty() or out[0] != out[out.size() - 1]:
		out.append(points[0])
	return out


## The points mark: nothing on a foreign token (points -1); full is a whole green bar, part of it an amber bar of that
## share, empty an ink slot with a red outline.
func _draw_points() -> void:
	if not points_shown():
		return
	var share := clampf(float(_points_left) / float(_points_full), 0.0, 1.0)
	draw_rect(POINTS_BAR.grow(POINTS_INK), Tokens.INK)
	if _points_left <= 0:
		draw_rect(POINTS_BAR.grow(POINTS_INK), Tokens.BAD, false, 1.0)
		return
	var fill := POINTS_BAR
	fill.size.x *= share
	draw_rect(fill, Tokens.GOOD if _points_left >= _points_full else Tokens.WARN)


## Whether the points mark is up: an own token (its points are known) with a full allowance above 0.
func points_shown() -> bool:
	return _points_left >= 0 and _points_full > 0


## The mark's state: &"full", &"half" (some left), &"empty", or &"" when none is shown (tests and the pictures).
func points_state() -> StringName:
	if not points_shown():
		return &""
	if _points_left <= 0:
		return &"empty"
	return &"full" if _points_left >= _points_full else &"half"


## The mark's words, its hover text: "8 of 12 move points left this season", "" when no mark is shown.
func points_tip() -> String:
	if not points_shown():
		return ""
	return "%d of %d move points left this season" % [_points_left, _points_full]


## Whether the viewport point `screen` is over the points mark (its hover text is points_tip).
func points_hit_screen(screen: Vector2) -> bool:
	return points_shown() and POINTS_BAR.grow(POINTS_INK + 2.0).has_point(get_global_transform_with_canvas().affine_inverse() * screen)


## The mark's fill share, 0 to 1 (tests).
func points_share() -> float:
	return clampf(float(_points_left) / float(_points_full), 0.0, 1.0) if points_shown() else 0.0


## The click area of the token's body in its own space (px at zoom 1): the figure on its disc down to the badge, or the
## far token's disc, flag and badge. The small discs and the stack mark have their own areas (hit_rects).
func hit_rect() -> Rect2:
	if _form == FORM_FAR:
		return FAR_HIT
	var half := BASE_RADII.x + 1.0
	var bottom := BADGE_OFFSET.y + BADGE_SIZE.y * 0.5
	return Rect2(-half, FIGURE_TOP, half * 2.0, bottom - FIGURE_TOP)


## Every part of the click area: the body, the small discs shown, the stack mark when shown. What is drawn is what hits.
func hit_rects() -> Array[Rect2]:
	var out: Array[Rect2] = [hit_rect()]
	if _form == FORM_FAR:
		return out
	for i: int in mini(extra_kinds().size(), ROUNDEL_SLOTS.size()):
		var r := ROUNDEL_R + ROUNDEL_INK * 0.5
		out.append(Rect2(ROUNDEL_SLOTS[i] - Vector2(r, r), Vector2(r, r) * 2.0))
	if stack_count() > 1:
		out.append(STACK_FRAME)
	return out


## Whether the viewport point `screen` is in the click area; the token's scale and the camera's zoom are in the transform.
func hit_screen(screen: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * screen
	for r: Rect2 in hit_rects():
		if r.has_point(local):
			return true
	return false


## The disc's colour (the country's, in the palette in use: tests and the colour-blind check).
func plate_colour() -> Color:
	return _colour


## The disc's size on the map at zoom 1, in px (the far token's disc when far).
func plate_size() -> Vector2:
	return Vector2.ONE * FAR_R * 2.0 if _form == FORM_FAR else BASE_RADII * 2.0


## The strength text's colour (TEXT_INK) and the badge's fill under its middle (tests: the contrast of the number).
func badge_text_colour() -> Color:
	return _text.get_theme_color(&"font_color")


func badge_fill() -> Color:
	if _badge.texture == null:
		return Color.BLACK
	var img := _badge.texture.get_image()
	return img.get_pixel(img.get_width() >> 1, img.get_height() >> 1)


## The label's size in px (the badge's size: the text is centred in it).
func badge_label_size() -> Vector2:
	return _text.size


## The strength text's font size in px (FONT_SIZE).
func badge_font_size() -> int:
	return _text.get_theme_font_size(&"font_size")


## The width of the strength text in px at its font (tests: a long count must fit the badge).
func badge_text_width() -> float:
	return _text.get_theme_font(&"font").get_string_size(_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x


## Whether the selection ring is up (tests and the cursor's check).
func ringed() -> bool:
	return _ringed


## The badge's text (the men as ArmyView.token_text gives them).
func badge_text() -> String:
	return _text.text


## The stack mark's text ("x 3", "" when no mark is up).
func stack_text() -> String:
	return _stack_text.text if _stack_text.visible else ""


## The figure's texture (the kind's Kit figure, or the kind's sign when far), null when the token has none.
func figure_texture() -> Texture2D:
	return _sign.texture if _form == FORM_FAR else _figure.texture


## Whether the state icon is up (a march, a winter wait or a hungry army).
func state_shown() -> bool:
	return _state.visible


## The token's size on the screen: the art at scale 1 above zoom 0.6, and at 0.6 / zoom below it (so it keeps its size).
## It also picks the form (form_for), which changes only when a zoom crosses a limit.
func set_zoom(zoom: float) -> void:
	var s := 1.0 if zoom <= 0.0 else maxf(1.0, 0.6 / zoom)
	scale = Vector2(s, s)
	var form_now := form_for(zoom)
	if form_now != _form:
		_form = form_now
		_apply_form()


## The Kit icon named `icon_name`, from the window's theme when it has one, else the project's, else the Studiolo theme.
static func kit_icon(icon_name: StringName, from: Node = null) -> Texture2D:
	var themes: Array[Theme] = []
	if from != null and from.is_inside_tree() and from.get_window() != null and from.get_window().theme != null:
		themes.append(from.get_window().theme)
	if ThemeDB.get_project_theme() != null:
		themes.append(ThemeDB.get_project_theme())
	if _studiolo == null and ResourceLoader.exists(KitTheme.THEME_PATH):
		_studiolo = load(KitTheme.THEME_PATH) as Theme
	if _studiolo != null:
		themes.append(_studiolo)
	for theme: Theme in themes:
		if theme.has_icon(icon_name, &"Kit"):
			return theme.get_icon(icon_name, &"Kit")
	return null


func _sprite(icon_name: StringName, at: Vector2, size: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.position = at
	add_child(sprite)
	_set_icon(sprite, icon_name, size)
	return sprite


## Gives `sprite` the Kit icon `icon_name` drawn at `size` px: the scale is the size over the texture's own size.
func _set_icon(sprite: Sprite2D, icon_name: StringName, size: Vector2) -> void:
	sprite.texture = ArmyToken.kit_icon(icon_name, self)
	if sprite.texture != null and sprite.texture.get_size() != Vector2.ZERO:
		sprite.scale = size / sprite.texture.get_size()


## The layer over the figure: it draws the small discs and the stack mark's frame, and holds their signs and text.
class _TopLayer extends Node2D:
	var _drawer: Callable

	func _init(drawer: Callable) -> void:
		_drawer = drawer

	func _draw() -> void:
		_drawer.call(self)
