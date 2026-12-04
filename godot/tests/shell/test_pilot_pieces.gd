## The map pieces pilot's layer (docs/notes/map-pieces-pilot-2026-12-04.md): with the switch off the fill of every hex is
## MapCells.fill_hex, byte for byte; with it on, the replaced layers of the picture hexes are blank and one sprite stands
## on each picture hex, bottom centre on the hex centre, and every picture file loads.
extends GutTest

const NORTH_ITALY := "res://data/maps/north_italy.tres"

var _map: MapData = null
var _state: MapState = null


func before_all() -> void:
	_map = load(NORTH_ITALY) as MapData
	_state = Game.new_game(_map, 1480).state


func _names() -> PackedStringArray:
	var names := PackedStringArray()
	names.resize(MapCells.LAYERS.size())
	return names


func _settings(on: bool) -> Settings:
	var settings := Settings.new("macOS", false)
	assert_true(settings.set_value(PilotPiecesLayer.SETTING, on))
	return settings


func test_switch_off_fill_is_the_plain_fill() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	var fill := layer.begin(_map, _state, _settings(false))
	assert_false(layer.is_on_map(), "the switch is off")
	assert_eq(layer.picture_count(), 0, "no pictures with the switch off")
	assert_eq(layer.sprite_count(), 0, "no sprites with the switch off")
	var differ := 0
	var plain := _names()
	var piloted := _names()
	for y: int in _map.rows:
		for x: int in _map.cols:
			var hex := Vector2i(x, y)
			MapCells.fill_hex(_map, _state, hex, plain)
			fill.call(hex, piloted)
			if plain != piloted:
				differ += 1
	assert_eq(differ, 0, "every hex fills exactly as MapCells.fill_hex does")


func test_switch_off_without_settings_is_the_plain_fill() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	layer.begin(_map, _state, null)
	assert_false(PilotPiecesLayer.is_on(null), "no settings, no pilot")
	assert_eq(layer.picture_count(), 0, "a scene built without settings draws nothing")


func test_switch_on_blanks_the_replaced_layers_and_draws_one_sprite_each() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	var fill := layer.begin(_map, _state, _settings(true))
	assert_true(layer.is_on_map(), "the switch is on")
	var count := layer.picture_count()
	assert_gt(count, 0, "north Italy has pictures")
	assert_eq(layer.sprite_count(), count, "one sprite a picture")
	var unblanked := 0
	var kept := 0
	var names := _names()
	for hex: Vector2i in _pictures_of(layer):
		fill.call(hex, names)
		if names[MapCells.AT_RELIEF] != "" or names[MapCells.AT_TREES] != "" or names[MapCells.AT_PIECE] != "":
			unblanked += 1
		if names[MapCells.AT_GROUND] != "":
			kept += 1
	assert_eq(unblanked, 0, "the relief, the trees and the piece layers of a picture hex are blank")
	assert_gt(kept, 0, "the ground of those hexes stays")


func test_every_picture_file_loads() -> void:
	var failed := 0
	for file: String in PilotPieces.files():
		var texture := load(PilotPieces.FOLDER + file) as Texture2D
		if texture == null:
			failed += 1
	assert_eq(failed, 0, "all 13 pictures load as textures")


func test_sprites_stand_bottom_centre_on_their_hex() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	layer.begin(_map, _state, _settings(true))
	assert_gt(layer.sprite_count(), 0, "there are sprites to check")
	var checked := 0
	var off := 0
	for child: Node in layer.sprite_root().get_children():
		var sprite := child as Sprite2D
		var hex := _hex_of_name(sprite.name)
		var centre := MapTiles.cell_centre(hex)
		var bottom := sprite.position.y + sprite.texture.get_height() * sprite.scale.y * 0.5
		if absf(bottom - centre.y) > 0.01 or absf(sprite.position.x - centre.x) > 0.01:
			off += 1
		checked += 1
		if checked >= 400:
			break
	assert_eq(off, 0, "every sprite's bottom centre is on its hex centre")


## The picture hexes of a layer that began a map (hexes that have a sprite).
func _pictures_of(layer: PilotPiecesLayer) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for child: Node in layer.sprite_root().get_children():
		out.append(_hex_of_name(child.name))
	return out


## The hex a sprite was named for ("P<col>_<row>").
func _hex_of_name(name: StringName) -> Vector2i:
	var parts := str(name).substr(1).split("_")
	return Vector2i(int(parts[0]), int(parts[1]))
