## What a round looks like on the board while it is fought (battle board build plan 0, BB25): a muzzle flash and a puff of
## powder smoke at every gun that fired, and a short pulse (a step toward the enemy, a bright rim) on every tile that struck
## hand to hand. Nothing for crossbows, and nothing flies. It lasts LENGTH_S and is moved only by `advance`, so the window's
## clock (SimClock) drives it; under reduce motion the window never starts it.
class_name BattleEffects
extends Control

## One round's effects, in seconds.
const LENGTH_S := 0.6
const PULSE_S := 0.32
const PULSE_PX := 9.0
const GLOW_S := 0.5
const FLASH_S := 0.17
const PUFF_S := 0.43
## The puffs of one shot: [drift x, drift y toward the enemy, radius, delay in seconds, shade].
const PUFFS: Array[Array] = [
	[0.0, 8.0, 13.0, 0.0, &"SMOKE_LIGHT"], [-17.0, 18.0, 12.0, 0.034, &"SMOKE"], [16.0, 20.0, 14.0, 0.051, &"SMOKE_LIGHT"],
	[-6.0, 34.0, 16.0, 0.091, &"SMOKE_DARK"], [22.0, 36.0, 11.0, 0.12, &"SMOKE_LIGHT"],
	[-24.0, 38.0, 10.0, 0.143, &"SMOKE"], [6.0, 50.0, 13.0, 0.17, &"SMOKE_DARK"],
]
## The flash's star, around its middle.
const STAR: Array[Vector2] = [Vector2(0, -17), Vector2(5, -6), Vector2(17, -9), Vector2(9, 1), Vector2(18, 10),
	Vector2(5, 7), Vector2(0, 18), Vector2(-5, 7), Vector2(-18, 10), Vector2(-9, 1), Vector2(-17, -9), Vector2(-5, -6)]
const SIGN_MIDDLE_PX := 34.0

var high_contrast := false
var _time := 0.0
var _running := false
## [mouth, toward (+1 down, -1 up)] a shot.
var _shots: Array[Array] = []
## [tile, its resting position, toward] a striker.
var _strikers: Array[Array] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Starts a round: `shots` and `strikers` are {tile: BattleCompanyTile, toward: int}, `origin_of` gives a tile's position
## in this control's coordinates.
func start(shots: Array[Dictionary], strikers: Array[Dictionary], origin_of: Callable) -> void:
	stop()
	for shot: Dictionary in shots:
		var tile: BattleCompanyTile = shot["tile"]
		var at: Vector2 = origin_of.call(tile)
		var toward := int(shot["toward"])
		var y := tile.size.y - 14.0 if toward > 0 else 12.0
		if tile.row != BattleCompanyTile.FRONT and tile.row != BattleCompanyTile.BACK:
			y = tile.size.y * 0.5
		_shots.append([at + Vector2(minf(SIGN_MIDDLE_PX, tile.size.x * 0.5), y), toward])
	for striker: Dictionary in strikers:
		var tile: BattleCompanyTile = striker["tile"]
		_strikers.append([tile, tile.position, int(striker["toward"])])
	_running = not (_shots.is_empty() and _strikers.is_empty())
	_apply()


## Moves the round on by `delta` seconds. True while it still plays; at its end everything is back in place.
func advance(delta: float) -> bool:
	if not _running:
		return false
	_time += delta
	if _time >= LENGTH_S:
		stop()
		return false
	_apply()
	return true


## Takes the smoke away and puts every tile back.
func stop() -> void:
	for striker: Array in _strikers:
		if is_instance_valid(striker[0]):
			var tile: BattleCompanyTile = striker[0]
			tile.position = striker[1]
			tile.set_glow(0.0)
	_shots.clear()
	_strikers.clear()
	_time = 0.0
	_running = false
	queue_redraw()


func is_running() -> bool:
	return _running


## The guns smoking now and the tiles pulsing now (tests).
func shot_count() -> int:
	return _shots.size()


func striker_tiles() -> Array[BattleCompanyTile]:
	var out: Array[BattleCompanyTile] = []
	for striker: Array in _strikers:
		out.append(striker[0] as BattleCompanyTile)
	return out


func _apply() -> void:
	var step := sin(PI * clampf(_time / PULSE_S, 0.0, 1.0))
	var glow := clampf(1.0 - _time / GLOW_S, 0.0, 1.0)
	for striker: Array in _strikers:
		var tile: BattleCompanyTile = striker[0]
		var home: Vector2 = striker[1]
		tile.position = home + Vector2(0.0, step * PULSE_PX * int(striker[2]))
		tile.set_glow(glow)
	queue_redraw()


func _draw() -> void:
	if not _running:
		return
	for shot: Array in _shots:
		var mouth: Vector2 = shot[0]
		var toward := int(shot[1])
		for puff: Array in PUFFS:
			_draw_puff(mouth, toward, puff)
		_draw_flash(mouth)


func _draw_puff(mouth: Vector2, toward: int, puff: Array) -> void:
	var t := (_time - float(puff[3])) / PUFF_S
	if t < 0.0 or t >= 1.0:
		return
	var eased := 1.0 - (1.0 - t) * (1.0 - t)
	var shade := BattleTokens.colour(puff[4] as StringName, high_contrast)
	shade.a = 0.92 * (t / 0.18 if t < 0.18 else 1.0 - (t - 0.18) / 0.82)
	var at := mouth + Vector2(float(puff[0]), float(puff[1]) * toward) * eased
	draw_circle(at, float(puff[2]) * lerpf(0.35, 1.75, eased), shade)


func _draw_flash(mouth: Vector2) -> void:
	var t := _time / FLASH_S
	if t >= 1.0:
		return
	var scale := lerpf(0.3, 1.25, t / 0.45) if t < 0.45 else lerpf(1.25, 1.4, (t - 0.45) / 0.55)
	var alpha := 1.0 if t < 0.45 else 1.0 - (t - 0.45) / 0.55
	var points := PackedVector2Array()
	for corner: Vector2 in STAR:
		points.append(mouth + corner * scale)
	var fill := BattleTokens.colour(&"FLASH", high_contrast)
	fill.a = alpha
	var edge := BattleTokens.colour(&"FLASH_EDGE", high_contrast)
	edge.a = alpha
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, edge, 3.0, true)
