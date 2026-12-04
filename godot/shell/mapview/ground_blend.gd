## The blended ground of the close map (docs/design/map/map-blend-spec.md section 3): one map-sized quad at the bottom of the
## map with ground_blend.gdshader over one RG8 texel a hex (the cover and the tone the viewer may see, GroundSplat: the fog is
## masked in core, so the shader is never given the cover of an undiscovered hex) and the eight painted ground textures as one
## Texture2DArray. sync() is one key compare a frame and writes only the texels that moved; a season is uniforms only.
class_name GroundBlend
extends Node2D

const SHADER_PATH := "res://shell/mapview/ground_blend.gdshader"
## The picture test's colours (the weights as colours), one a cover.
const DEBUG_COLOURS: Array[Color] = [Color(1, 0, 0), Color(0, 1, 0), Color(0, 0, 1), Color(1, 1, 0), Color(1, 0, 1),
	Color(0, 1, 1), Color(1, 0.5, 0), Color(0.5, 0.5, 0.5)]
## The season as a colour factor of each cover; summer is the painted textures as they are (spring, autumn, winter: P2).
const SEASON_MUL: Dictionary[String, Array] = {}

## Texels written by sync() so far (a key that did not move writes none).
var texel_writes := 0
## Uploads of the cells texture.
var texture_updates := 0
## Rebuilds of the cover and tone bytes (a Sight refresh that moves no discovery builds none).
var rebuilds := 0

var _map: MapData = null
var _material: ShaderMaterial = null
var _cells_image: Image = null
var _cells_tex: ImageTexture = null
var _data := PackedByteArray()
var _key: Variant = null
## The viewer's discovered bytes the cells were last brought to (compared by content: the cover and tone depend on nothing else).
var _known := PackedByteArray()
var _map_size := Vector2.ZERO


func setup(map: MapData, textures: Texture2DArray) -> void:
	_map = map
	_key = null
	texel_writes = 0
	texture_updates = 0
	rebuilds = 0
	_known = PackedByteArray()
	_map_size = Vector2((float(map.cols) + 0.5) * float(MapTiles.CELL.x), float(map.rows) * MapTiles.ROW + float(MapTiles.CELL.y) - MapTiles.ROW)
	_data = PackedByteArray()
	_data.resize(map.hex_count() * 2)
	for i: int in map.hex_count():
		_data[i * 2] = GroundSplat.UNKNOWN  # nothing known until the first sync: nothing drawn
	_cells_image = Image.create_from_data(map.cols, map.rows, false, Image.FORMAT_RG8, _data)
	_cells_tex = ImageTexture.create_from_image(_cells_image)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
	_material.set_shader_parameter(&"cells", _cells_tex)
	_material.set_shader_parameter(&"ground", textures)
	_material.set_shader_parameter(&"grid_size", Vector2i(map.cols, map.rows))
	_material.set_shader_parameter(&"blend_px", GroundSplat.BLEND_PX)
	_material.set_shader_parameter(&"warp_px", GroundSplat.WARP_PX)
	_material.set_shader_parameter(&"wave_px", GroundSplat.WARP_WAVE_PX)
	_material.set_shader_parameter(&"edge_soft", GroundSplat.EDGE_SOFT)
	var debug := PackedVector3Array()
	for c: Color in DEBUG_COLOURS:
		debug.append(Vector3(c.r, c.g, c.b))
	_material.set_shader_parameter(&"debug_colours", debug)
	_material.set_shader_parameter(&"debug_weights", false)
	set_season("summer")
	material = _material
	queue_redraw()


## Brings the cells to what `game`'s player may see; one key compare when nothing moved. The cover and tone are rebuilt only
## when the viewer's discovered bytes changed (a Sight refresh that moves no discovery rebuilds nothing). Returns the texels written.
func sync(game: Game) -> int:
	if _map == null or game == null or game.map != _map:
		return 0
	var key := MapModes.discovered_key(game, game.player)
	if key == _key:
		return 0
	_key = key
	var known := MapModes.discovered_bytes(game, game.player)
	if known == _known:
		return 0
	_known = known
	rebuilds += 1
	return apply_bytes(GroundSplat.cover_bytes(game, game.player), GroundSplat.tone_bytes(game, game.player))


## Writes the cover and tone bytes (one a hex) that differ from the cells and uploads once; returns the texels written.
func apply_bytes(covers: PackedByteArray, tones: PackedByteArray) -> int:
	if _map == null or covers.size() != _map.hex_count() or tones.size() != covers.size():
		return 0
	var wrote := 0
	for i: int in covers.size():
		if _data[i * 2] != covers[i] or _data[i * 2 + 1] != tones[i]:
			_data[i * 2] = covers[i]
			_data[i * 2 + 1] = tones[i]
			wrote += 1
	if wrote > 0:
		texel_writes += wrote
		texture_updates += 1
		_cells_image.set_data(_map.cols, _map.rows, false, Image.FORMAT_RG8, _data)
		_cells_tex.update(_cells_image)
	return wrote


## Uniforms only: the colour factor of each cover for the season (no texel written, no file loaded).
func set_season(season: String) -> void:
	var mul := PackedVector3Array()
	var table: Array = SEASON_MUL.get(season, [])
	for c: int in GroundSplat.COVERS:
		mul.append((table[c] as Vector3) if c < table.size() else Vector3.ONE)
	_material.set_shader_parameter(&"cover_mul", mul)


## The weights as colours (the picture test compares them with GroundSplat.weight_rows).
func set_debug_weights(on: bool) -> void:
	_material.set_shader_parameter(&"debug_weights", on)


func material_in_use() -> ShaderMaterial:
	return _material


## The bytes the cells texture holds now (cover, tone a hex; a copy: tests).
func cell_bytes() -> PackedByteArray:
	return _data.duplicate()


func _draw() -> void:
	if _map_size.x > 0.0:
		draw_rect(Rect2(Vector2.ZERO, _map_size), Color.WHITE)
