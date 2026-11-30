## The discovery the tile view's country borders follow (fog-build-spec.md R37; issue 483): BorderLines leaves out every edge
## with an undiscovered hex on either side, so MapScene reads the viewer's discovered bytes when it builds a chunk (`known`) and,
## when the discovery moves, builds the chunks that changed again (`sync`, which brings the overlay's deep fog up to date too).
## It keeps the bytes the oldest built chunk may show; MapModes' rule, no rule of its own.
class_name BorderFog
extends RefCounted

var _game: Game = null
var _bytes := PackedByteArray()  # the discovery the built borders are at least as new as
var _key: Array = []  # MapModes.discovered_key at the last sync


## The player's discovered bytes for a chunk being built (empty without countries: every border).
func known(game: Game) -> PackedByteArray:
	if game == null or game.map == null or not game.has_countries():
		return PackedByteArray()
	var bytes := MapModes.discovered_bytes(game, game.player)
	if game != _game:
		_game = game
		_bytes = bytes
		_key = []
	return bytes


## Syncs the overlay's deep fog and queues the border chunks whose hexes' discovery moved onto `queue` (each once).
func sync(overlay: ModeOverlay, game: Game, queue: Array[Vector2i]) -> void:
	overlay.sync_discovered(game)
	if game == null or game.map == null or not game.has_countries():
		return
	var key := MapModes.discovered_key(game, game.player)
	if game == _game and key == _key:
		return
	var fresh := game != _game  # no chunk of this game is built yet: nothing to build again
	var now := known(game)
	_key = key
	if fresh or now == _bytes:
		return
	var moved: Array[Vector2i] = []
	for i: int in now.size():
		if i >= _bytes.size() or now[i] != _bytes[i]:
			moved.append(game.map.hex_of(i))
	_bytes = now
	for chunk: Vector2i in BorderLines.chunks_touched(game.map, moved):
		if not queue.has(chunk):
			queue.append(chunk)
