## The map art's shell layer (docs/notes/map-pieces-pilot-2026-12-04.md, docs/notes/map-system-step1-2026-12-04.md). A child of
## TileMapView: begin() reads the switch graphics/map_art_next when a map opens and returns the fill the view should use
## (MapCells.fill_hex, with the ground relief and tree wedges blanked, and the replaced layers blanked on a picture's
## hex). With the switch on: the scatter of trees, hills and peaks (MapArtNextLayer) and one Sprite2D per town and goods
## field picture, bottom centre on the hex centre, sorted by y. Off (the default): nothing is built, and the fill is
## MapCells.fill_hex alone, so the map is the same as before.
class_name PilotPiecesLayer
extends Node2D

const SETTING := "graphics/map_art_next"
const STAND_Z := 70  # TileMapView.STAND_Z: with the standing things

var _on := false
var _pictures: Dictionary = {}  # Vector2i -> the picture (PilotPieces.picture_of) of a hex
var _textures: Dictionary = {}  # file path -> Texture2D
var _art: MapArtNextLayer = null
var _root: Node2D = null  # the town and field sprites


func _ready() -> void:
	z_index = STAND_Z
	_art = MapArtNextLayer.new()
	add_child(_art)
	_root = Node2D.new()
	_root.y_sort_enabled = true
	add_child(_root)


## Whether the switch is on in these settings (false without settings: a scene built bare).
static func is_on(settings: Settings) -> bool:
	return settings != null and bool(settings.get_value(SETTING))


## Reads the switch for this map and returns the fill callable for TileMapView.begin_fill.
func begin(map: MapData, state: MapState, settings: Settings) -> Callable:
	_clear()
	_on = is_on(settings)
	if _on:
		_art.begin(map, state)
		for y: int in map.rows:
			for x: int in map.cols:
				var hex := Vector2i(x, y)
				var picture := PilotPieces.picture_of(map, state, hex)
				if not picture.is_empty():
					_pictures[hex] = picture
					_add_sprite(hex, picture)
	return func(hex: Vector2i, names: PackedStringArray) -> void:
		MapCells.fill_hex(map, state, hex, names)
		if _on:
			PilotPieces.blank_ground(names)
			if _pictures.has(hex):
				PilotPieces.blank(names, _pictures[hex])


## Whether the switch is on for the map last begun.
func is_on_map() -> bool:
	return _on


## The map art layer (the trees, hills and peaks of the last begun map).
func art() -> MapArtNextLayer:
	return _art


## The picture of a hex on the map last begun ({} for none).
func picture_at(hex: Vector2i) -> Dictionary:
	return _pictures.get(hex, {})


## How many town and field pictures the map last begun has (one sprite each).
func picture_count() -> int:
	return _pictures.size()


## How many sprites stand on the map (one a town or field picture).
func sprite_count() -> int:
	return _root.get_child_count()


## The node the town and field sprites are children of.
func sprite_root() -> Node2D:
	return _root


func _add_sprite(hex: Vector2i, picture: Dictionary) -> void:
	var texture := _texture(PilotPieces.path_of(picture))
	if texture == null:
		return
	var size := texture.get_size()
	var s := PilotPieces.target_width(picture) / size.x
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.centered = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.scale = Vector2(-s if bool(picture["mirror"]) else s, s)
	sprite.position = MapTiles.cell_centre(hex) - Vector2(0.0, size.y * s * 0.5)
	sprite.name = "P%d_%d" % [hex.x, hex.y]
	_root.add_child(sprite)


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		var texture := load(path) as Texture2D
		if texture == null:
			push_warning("map art: %s does not load" % path)
		_textures[path] = texture
	return _textures[path]


func _clear() -> void:
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	_art.clear()
	_pictures.clear()
	_on = false
