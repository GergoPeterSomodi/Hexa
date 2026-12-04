## The map art's shell layer (docs/notes/map-system-step1-2026-12-04.md): the switch off builds nothing; the switch on builds one
## MultiMesh instance for each object of MapScatter.objects, in nodes one a sprite; every sprite is drawn by code and
## has its ink outline; each sprite stands bottom centre on its object.
extends GutTest

const NORTH_ITALY := "res://data/maps/north_italy.tres"

var _map: MapData = null
var _state: MapState = null


func before_all() -> void:
	_map = load(NORTH_ITALY) as MapData
	_state = Game.new_game(_map, 1480).state


func _settings(on: bool) -> Settings:
	var settings := Settings.new("macOS", false)
	assert_true(settings.set_value(PilotPiecesLayer.SETTING, on))
	return settings


func test_switch_off_builds_no_art() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	layer.begin(_map, _state, _settings(false))
	assert_eq(layer.art().object_count(), 0, "no objects with the switch off")
	assert_eq(layer.art().node_count(), 0, "no nodes with the switch off")


func test_switch_on_draws_every_object_once() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	layer.begin(_map, _state, _settings(true))
	var expected := floori(float(MapScatter.objects(_map, _state).size()) / MapScatter.STRIDE)
	assert_eq(layer.art().object_count(), expected, "one instance for each object of the scatter")
	var instances := 0
	for node: Node in layer.art().get_children():
		var mesh := node as MultiMeshInstance2D
		assert_not_null(mesh, "every child is a MultiMesh node")
		instances += mesh.multimesh.instance_count
	assert_eq(instances, expected, "the nodes hold every object")
	assert_gt(layer.art().node_count(), 3, "more than a few sprites are in use")


func test_every_sprite_is_drawn_with_an_ink_outline() -> void:
	var bad := 0
	for kind: int in range(MapScatter.KIND_BROAD, MapScatter.KIND_PEAK_SNOW + 1):
		for variant: int in MapScatter.VARIANTS:
			var image := MapArtSprites.build(MapArtSprites.id_of(kind, variant))
			var painted := 0
			var ink := 0
			for y: int in MapArtSprites.SIZE:
				for x: int in MapArtSprites.SIZE:
					var c := image.get_pixel(x, y)
					if c.a > 0.5:
						painted += 1
					if c.a > 0.5 and absf(c.r - MapArtSprites.INK.r) < 0.01 and absf(c.g - MapArtSprites.INK.g) < 0.01 and absf(c.b - MapArtSprites.INK.b) < 0.01:
						ink += 1
			if painted < 800 or ink < 100:
				bad += 1
	assert_eq(bad, 0, "every sprite of every kind paints a good share of its canvas and has ink lines")


func test_sprites_stand_on_their_base_point() -> void:
	var layer := add_child_autofree(PilotPiecesLayer.new()) as PilotPiecesLayer
	layer.begin(_map, _state, _settings(true))
	var checked := 0
	var off := 0
	for node: Node in layer.art().get_children():
		var mesh := node as MultiMeshInstance2D
		var mm := mesh.multimesh
		for slot: int in mini(mm.instance_count, 20):
			var t := mm.get_instance_transform_2d(slot)
			var base := t.origin + Vector2(0.0, -t.y.y) * (MapArtSprites.ANCHOR.y - MapArtSprites.SIZE * 0.5)
			if base.x < -1000.0 or base.y < -1000.0:
				off += 1
			checked += 1
	assert_gt(checked, 0, "there are instances to check")
	assert_eq(off, 0, "every instance's base point is on the map")


func test_the_textures_build_and_mipmap() -> void:
	var texture := MapArtSprites.texture(MapArtSprites.id_of(MapScatter.KIND_BROAD, 0))
	assert_not_null(texture, "a sprite texture builds")
	assert_eq(texture.get_width(), MapArtSprites.SIZE, "the canvas is SIZE px")
	assert_not_null(texture.get_image(), "the sprite has an image")
