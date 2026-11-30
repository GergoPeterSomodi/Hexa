## What a round looks like on the board while it is fought (battle board build plan 0, BB25): a short pulse (a step
## toward the enemy, a bright rim) on every tile that struck hand to hand. Cannons have no effect (the owner, 30
## November 2026), nor do crossbows, and nothing flies. It lasts LENGTH_S and is moved only by `advance`, so the
## window's clock (SimClock) drives it; under reduce motion the window never starts it.
class_name BattleEffects
extends RefCounted

## One round's effects, in seconds.
const LENGTH_S := 0.6
const PULSE_S := 0.32
const PULSE_PX := 9.0
const GLOW_S := 0.5

var _time := 0.0
var _running := false
## [tile, its resting position, toward (+1 down, -1 up)] a striker.
var _strikers: Array[Array] = []


## Starts a round: `strikers` are {tile: BattleCompanyTile, toward: int}.
func start(strikers: Array[Dictionary]) -> void:
	stop()
	for striker: Dictionary in strikers:
		var tile: BattleCompanyTile = striker["tile"]
		_strikers.append([tile, tile.position, int(striker["toward"])])
	_running = not _strikers.is_empty()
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


## Puts every tile back.
func stop() -> void:
	for striker: Array in _strikers:
		if is_instance_valid(striker[0]):
			var tile: BattleCompanyTile = striker[0]
			tile.position = striker[1]
			tile.set_glow(0.0)
	_strikers.clear()
	_time = 0.0
	_running = false


func is_running() -> bool:
	return _running


## The tiles pulsing now (tests).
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
