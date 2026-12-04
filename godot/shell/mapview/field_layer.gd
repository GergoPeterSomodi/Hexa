## The plain fields of the blended close map (docs/design/map/map-blend-spec.md 2 and 4.4): one FieldChunk a block of hexes, under the
## tile view and over the blended ground, so the slope shade and the trees draw over the fields. Only known hexes show fields; when
## the viewer's discovery moves, only the chunks of the hexes that changed are redrawn. Shown only with map/ground_look = blend
## (MapSceneLook switches it); `enabled` is the picture probe's switch and is true in the game.
class_name FieldLayer
extends Node2D

const CHUNK_COLS := 16
const CHUNK_ROWS := 8
## Picture probes switch the fields off and on to compare (the game keeps this true).
static var enabled := true

## Chunks redrawn so far (a test: a discovery that moves no plain hex redraws none).
var redraws := 0

var _map: MapData = null
var _seed := 0
var _known := PackedByteArray()
var _key: Variant = null
var _chunks: Array[FieldChunk] = []
var _across := 0


func setup(map: MapData) -> void:
	for chunk: FieldChunk in _chunks:
		chunk.queue_free()
	_chunks = []
	_map = map
	_seed = FieldLook.seed_of(map.id)
	_key = null
	redraws = 0
	_known = PackedByteArray()
	_known.resize(map.hex_count())
	_known.fill(0)
	_across = ceili(float(map.cols) / float(CHUNK_COLS))
	var down := ceili(float(map.rows) / float(CHUNK_ROWS))
	for r: int in down:
		for c: int in _across:
			var chunk := FieldChunk.new()
			chunk.name = "Fields_%d_%d" % [c, r]
			chunk.setup(map, _seed, c * CHUNK_COLS, r * CHUNK_ROWS, CHUNK_COLS, CHUNK_ROWS)
			add_child(chunk)
			_chunks.append(chunk)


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
			var hex := _map.hex_of(i)
			dirty[chunk_index(hex)] = true
	_known = known
	for chunk: FieldChunk in _chunks:
		chunk.known = known
	for idx: Variant in dirty:
		_chunks[int(idx)].queue_redraw()
		redraws += 1
	return changed


## The index in _chunks of the chunk that holds `hex`.
func chunk_index(hex: Vector2i) -> int:
	return floori(float(hex.y) / float(CHUNK_ROWS)) * _across + floori(float(hex.x) / float(CHUNK_COLS))


## The chunk nodes (a test counts them).
func chunk_count() -> int:
	return _chunks.size()
