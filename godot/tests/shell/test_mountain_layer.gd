## The mountains in the shell (MountainLayer, MountainChunk, MountainDraw; docs/design/map/map-art-standard.md): with the setting
## map/ground_look on "tiles" (the default) nothing is made and the tile relief is as it was; with "blend" the mountains are drawn in
## code over the ground, the tile relief layer is hidden, and a discovery that moves no mountain hex redraws no chunk. The look itself
## is checked by eye (the probe tools/probes/probe_mountain_shots.gd), not here.
extends GutTest

const MAP_SCENE := preload("res://shell/map/map_scene.tscn")
const GEN := &"GEN"
const SCREEN := Vector2i(1920, 1080)

var _harness: UIHarness = null
var _settings: Settings = null
var _scene: MapScene = null
var _prev_game: Game = null


func before_each() -> void:
	Bindings.reset_defaults()
	_prev_game = Session.game
	_harness = UIHarness.new(SCREEN)
	_harness.mount(self)
	_settings = _harness.settings
	_settings.set_value("map/parchment", false)
	assert_eq(Session.new_scenario("north_italy_1480", 1480, GEN), "")


func after_each() -> void:
	MountainLayer.enabled = true
	_scene = null
	_harness = null
	_settings = null
	Session.game = _prev_game
	Bindings.reset_defaults()


func _open() -> MapScene:
	var scene := MAP_SCENE.instantiate() as MapScene
	scene.preload_next_season = false
	scene.configure(_settings)
	_harness.viewport.add_child(scene)
	scene.finish_loading()
	await _harness.wait_frames(self, 3)
	_scene = scene
	return scene


func _layer() -> MountainLayer:
	return _scene.get_node_or_null("MountainLayer") as MountainLayer


## Whether every chunk of the tile relief layer is drawn.
func _relief_shown() -> bool:
	for layer: TileMapLayer in _scene.view().layers_of("relief"):
		if not layer.visible:
			return false
	return true


func test_the_setting_is_tiles_by_default_and_refuses_other_words() -> void:
	var s := Settings.new("Windows", false)
	assert_eq(str(s.get_value("map/ground_look")), "tiles", "the default keeps today's map")
	assert_eq(s.choices_for("map/ground_look"), ["tiles", "blend"])
	assert_false(s.set_value("map/ground_look", "wash"), "an unknown look is refused")


func test_with_tiles_nothing_is_drawn_and_the_relief_is_the_tiles() -> void:
	await _open()
	var layer := _layer()
	assert_not_null(layer, "the layer is in the scene")
	assert_false(layer.is_on(), "off with tiles")
	assert_false(layer.visible, "not drawn")
	assert_eq(layer.chunk_count(), 0, "no chunk is made")
	assert_true(_relief_shown(), "the tile relief is shown")


func test_blend_draws_known_hexes_and_hides_the_tile_relief() -> void:
	await _open()
	_settings.set_value("map/ground_look", "blend")
	await _harness.wait_frames(self, 3)
	var layer := _layer()
	assert_true(layer.is_on(), "on with blend")
	assert_true(layer.visible, "drawn")
	assert_gt(layer.chunk_count(), 0, "chunks are made")
	assert_gt(layer.redraws, 0, "and drawn once")
	assert_false(_relief_shown(), "the tile relief is hidden")


func test_a_discovery_that_moves_no_mountain_chunk_redraws_none() -> void:
	await _open()
	_settings.set_value("map/ground_look", "blend")
	await _harness.wait_frames(self, 3)
	var layer := _layer()
	var game := Session.game
	var redraws := layer.redraws
	assert_eq(layer.sync(game), 0, "the same discovery changes nothing")
	assert_eq(layer.redraws, redraws, "and redraws nothing")


func test_going_back_to_tiles_shows_the_tile_relief_again() -> void:
	await _open()
	_settings.set_value("map/ground_look", "blend")
	await _harness.wait_frames(self, 2)
	_settings.set_value("map/ground_look", "tiles")
	await _harness.wait_frames(self, 2)
	var layer := _layer()
	assert_false(layer.is_on(), "off again")
	assert_false(layer.visible, "not drawn")
	assert_true(_relief_shown(), "the tile relief is back")


func test_settings_given_after_the_scene_is_ready_still_reach_the_layer() -> void:
	var scene := MAP_SCENE.instantiate() as MapScene
	scene.preload_next_season = false
	_harness.viewport.add_child(scene)
	scene.finish_loading()
	await _harness.wait_frames(self, 3)
	_scene = scene
	scene.configure(_settings)
	_settings.set_value("map/ground_look", "blend")
	await _harness.wait_frames(self, 3)
	assert_true(_layer().is_on(), "the layer learns the setting after the scene's ready")
	assert_false(_relief_shown(), "and hides the tile relief")
