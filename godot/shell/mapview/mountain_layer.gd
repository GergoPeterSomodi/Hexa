## The mountains of the close map drawn in code (docs/design/map/map-art-standard.md; the owner's order of 2026-12-04: unique ranges,
## not one peak picture stamped over and over). A MountainChunk a block of hexes, under the tile view's stand layers (z 69, the trees
## and the tile relief at 70 draw over it) and over the ground. Shown only with map/ground_look = blend: with "tiles" (the default)
## nothing is made, nothing is drawn and the tile relief is untouched, so the map is as it was. While it is on, the tile relief layer
## is hidden (its hills and ridges are drawn here instead). Only known hexes show mountains; when the viewer's discovery moves, only
## the chunks of the hexes that changed are redrawn (spec 7, F2).
class_name MountainLayer
extends Node2D

const SETTING := "map/ground_look"
const CHUNK_COLS := 16
const CHUNK_ROWS := 8
const DRAW_Z := 69
## Picture probes switch the mountains off and on to compare (the game keeps this true).
static var enabled := true

## Chunks redrawn so far (a test: a discovery that moves no mountain hex redraws none).
var redraws := 0

var _scene: MapScene = null
var _settings: Settings = null
var _on := false
var _relief_hidden := false
var _map: MapData = null
var _seed := 0
var _known := PackedByteArray()
var _key: Variant = null
var _chunks: Array[MountainChunk] = []
var _across := 0


## A layer of the scene, named MountainLayer (the scene finds it by that name).
static func make() -> MountainLayer:
	var layer := MountainLayer.new()
	layer.name = "MountainLayer"
	return layer


func _ready() -> void:
	z_index = DRAW_Z
	_scene = get_parent() as MapScene


func _exit_tree() -> void:
	if _settings != null and _settings.changed.is_connected(_on_setting_changed):
		_settings.changed.disconnect(_on_setting_changed)
	_hide_relief(false)


## The setting (null: tiles). Called by MapScene with its settings and again when the setting changes.
func read_settings(settings: Settings) -> void:
	if _settings != settings:
		if _settings != null and _settings.changed.is_connected(_on_setting_changed):
			_settings.changed.disconnect(_on_setting_changed)
		_settings = settings
		if _settings != null:
			_settings.changed.connect(_on_setting_changed)
	refresh()


## Recomputes whether the mountains are drawn (the setting and the picture probes' switch).
func refresh() -> void:
	_on = enabled and _settings != null and str(_settings.get_value(SETTING)) == "blend"
	visible = _on
	_hide_relief(_on)


## Whether the mountains are on.
func is_on() -> bool:
	return _on


## The chunk nodes (a test counts them).
func chunk_count() -> int:
	return _chunks.size()


## The index in _chunks of the chunk that holds `hex`.
func chunk_index(hex: Vector2i) -> int:
	return floori(float(hex.y) / float(CHUNK_ROWS)) * _across + floori(float(hex.x) / float(CHUNK_COLS))


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == SETTING:
		refresh()


func _process(_delta: float) -> void:
	if _scene == null:
		return
	var view := _scene.view()
	var shown := _on and view != null and view.ground_shown()
	if visible != shown:
		visible = shown
	if not _on:
		return
	var game := Session.game
	if game == null or game.map == null or game.player == &"":
		return
	if game.map != _map:
		_setup(game.map)
	sync(game)


## Brings the chunks to what `game`'s player may see: one key compare when the discovery did not move. Returns the hexes whose
## knowledge changed (the chunks of those are redrawn once each).
func sync(game: Game) -> int:
	if _map == null or game == null or game.map != _map:
		return 0
	var key := MapModes.discovered_key(game, game.player)
	if key == _key:
		return 0
	_key = key
	var known := MapModes.discovered_bytes(game, game.player)
	if known.size() != _known.size():
		return 0
	var dirty := {}
	var changed := 0
	for i: int in known.size():
		if known[i] != _known[i]:
			changed += 1
			dirty[chunk_index(_map.hex_of(i))] = true
	_known = known
	for chunk: MountainChunk in _chunks:
		chunk.known = known
	for idx: Variant in dirty:
		_chunks[int(idx)].queue_redraw()
		redraws += 1
	return changed


func _setup(map: MapData) -> void:
	for chunk: MountainChunk in _chunks:
		chunk.queue_free()
	_chunks = []
	_map = map
	_seed = MountainLook.seed_of(map.id)
	_key = null
	redraws = 0
	_known = PackedByteArray()
	_known.resize(map.hex_count())
	_known.fill(0)
	_across = ceili(float(map.cols) / float(CHUNK_COLS))
	var down := ceili(float(map.rows) / float(CHUNK_ROWS))
	for r: int in down:
		for c: int in _across:
			var chunk := MountainChunk.new()
			chunk.name = "Mountains_%d_%d" % [c, r]
			chunk.setup(map, _seed, c * CHUNK_COLS, r * CHUNK_ROWS, CHUNK_COLS, CHUNK_ROWS)
			add_child(chunk)
			_chunks.append(chunk)


## The tile view's relief layer is hidden while the mountains are drawn here, and shown again when they are not.
func _hide_relief(hide: bool) -> void:
	if _scene == null or _scene.view() == null or hide == _relief_hidden:
		return
	_relief_hidden = hide
	_scene.view().set_layer_visible("relief", not hide)
