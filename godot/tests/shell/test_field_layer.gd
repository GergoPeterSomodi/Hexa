## The plain fields in the shell (docs/design/map/map-blend-spec.md 2 and 9; the owner's order of 2026-12-04): with the setting map/ground_look
## on "tiles" (the default) no field is made; with "blend" a PlainFields layer sits between the blended ground and the tile view; a
## discovery that moves no plain hex redraws no chunk. The drawing itself is checked by eye (the probe tools/probes/probe_blend_shots.gd,
## --plan=fields), not here.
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
	_scene = null
	_harness = null
	_settings = null
	FieldLayer.enabled = true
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


func _fields() -> FieldLayer:
	return _scene.get_node_or_null("PlainFields") as FieldLayer


func test_with_tiles_no_plain_field_is_made() -> void:
	_settings.set_value("map/ground_look", "tiles")
	await _open()
	await _harness.wait_frames(self, 2)
	assert_null(_fields(), "the default look makes no PlainFields node")


func test_blend_puts_the_fields_between_the_ground_and_the_tiles() -> void:
	_settings.set_value("map/ground_look", "blend")
	await _open()
	await _harness.wait_frames(self, 2)
	var fields := _fields()
	assert_not_null(fields, "the blend makes the PlainFields layer")
	if fields == null:
		return
	var blend := _scene.get_node_or_null("GroundBlend")
	assert_not_null(blend, "and the blended ground")
	assert_lt(blend.get_index(), fields.get_index(), "the ground is under the fields")
	assert_lt(fields.get_index(), _scene.view().get_index(), "the fields are under the tile view (its shade and trees draw over them)")
	assert_gt(fields.chunk_count(), 0, "the layer has its chunks")


func test_switching_back_to_tiles_takes_the_fields_away() -> void:
	_settings.set_value("map/ground_look", "blend")
	await _open()
	await _harness.wait_frames(self, 2)
	assert_not_null(_fields())
	_settings.set_value("map/ground_look", "tiles")
	await _harness.wait_frames(self, 2)
	assert_null(_fields(), "the node goes with the setting")


func test_a_discovery_that_moves_no_plain_hex_redraws_no_chunk() -> void:
	_settings.set_value("map/ground_look", "blend")
	await _open()
	await _harness.wait_frames(self, 2)
	var fields := _fields()
	assert_not_null(fields)
	if fields == null:
		return
	var g := Session.game
	var before := fields.redraws
	assert_eq(fields.sync(g), 0, "nothing moved since the scene's own sync")
	assert_eq(fields.redraws, before, "so no chunk is redrawn")
