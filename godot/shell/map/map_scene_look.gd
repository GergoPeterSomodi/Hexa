## The blended ground of the close map in the map scene (docs/design/map/map-blend-spec.md sections 2, 3 and 9): while the
## setting map/ground_look is "blend" it makes a GroundBlend under the tile view, hides the tile view's ground layer, keeps the
## blend's cells on what the viewer has discovered (one key compare a frame), follows the view's ground_shown (the parchment
## covers it) and the season, and gives the mode overlay's owner tint and sight veil their soft edge. With "tiles" (the default)
## nothing is made, no texture is loaded and the overlay is untouched: the scene is as it was. It holds no rules and changes no game.
class_name MapSceneLook
extends RefCounted

const SETTING := "map/ground_look"

var _scene: MapScene = null
var _blend: GroundBlend = null
var _fields: FieldLayer = null  # the plain fields, over the blended ground (spec 2; with the blend only)
var _game: Game = null  # the game the blend was set up for
var _season := ""
var _soft := false


## `scene` is a Node for the reason MapSeasons gives: MapScene creates this helper in a member initialiser.
func _init(scene: Node) -> void:
	_scene = scene as MapScene


## Once a frame (MapScene._process), with the scene's settings (null: tiles).
func tick(settings: Settings) -> void:
	var game := Session.game
	var want := settings != null and str(settings.get_value(SETTING)) == "blend" and game != null and game.map != null
	if not want:
		if _blend != null or _soft or _fields != null:
			_off()
		return
	if _blend == null or _game != game:
		_begin(game)
	_blend.sync(game)
	_blend.visible = _scene.view().ground_shown()
	_fields.sync(game)
	_fields.visible = FieldLayer.enabled and _scene.view().ground_shown()
	if _season != _scene.season:
		_season = _scene.season
		_blend.set_season(_season)
	_set_soft(true)


## The node (null while the ground is the tiles).
func blend() -> GroundBlend:
	return _blend


func _begin(game: Game) -> void:
	if _blend == null:
		_blend = GroundBlend.new()
		_blend.name = "GroundBlend"
		_scene.add_child(_blend)
		_scene.move_child(_blend, _scene.view().get_index())  # under the tile view: its layers draw over the ground
	if _fields == null:
		_fields = FieldLayer.new()
		_fields.name = "PlainFields"
		_scene.add_child(_fields)
		_scene.move_child(_fields, _scene.view().get_index())  # between the ground and the tile view: shade and trees draw over the fields
	_game = game
	_blend.setup(game.map, GroundTextures.load_array(_scene.is_half_textures()))
	_fields.setup(game.map)
	_season = ""
	_scene.view().set_layer_visible("ground", false)


func _off() -> void:
	if _blend != null:
		_blend.queue_free()
		_blend = null
		_game = null
		_scene.view().set_layer_visible("ground", true)
	if _fields != null:
		_fields.queue_free()
		_fields = null
	_set_soft(false)


## The soft edge of the Terrain tint and the sight veil: uniforms of the overlay's material (set once the overlay has one).
func _set_soft(on: bool) -> void:
	if on == _soft:
		return
	var material := _scene.overlay().material as ShaderMaterial
	if material == null:
		return
	_soft = on
	material.set_shader_parameter(&"soft_on", on)
	material.set_shader_parameter(&"soft_blend_px", GroundSplat.BLEND_PX)
	material.set_shader_parameter(&"soft_warp_px", GroundSplat.WARP_PX)
	material.set_shader_parameter(&"soft_wave_px", GroundSplat.WARP_WAVE_PX)
