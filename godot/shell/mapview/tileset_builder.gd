## Builds the map's TileSet from the indexes the Python tile bake wrote (tools/worldmap/tileset_bake): one atlas source
## per picture size, every tile with its origin, its sort point and its rank, so nobody sets a tile property by hand.
## The TileSet is a hex grid, stacked, offset axis horizontal: cell (column, row) is the rules' hex (column, row).
##
## A season's TileSet (docs/architecture/m1-build-spec.md section 3.4) has three CLIMATE SLOTS: for source `s` of the
## index it has the sources `3 s + 0` (snow), `3 s + 1` (frost), `3 s + 2` (mild). In spring, summer and autumn the three
## slots hold the same pictures; in winter the three winter sets. A cell uses the slot of its hex's climate, so a season
## change is `layer.tile_set = other` and touches no cell. The four TileSets are committed as
## assets/tiles/tiles_<season>.tres (tools/build_tileset.gd writes them; its --check mode fails when they differ).
## The STANDING pictures (trees and relief, 2x masters, see _is_standing) are not in that TileSet: they are in
## assets/tiles/tiles_<season>_standing.tres, on cells twice as big (the same source ids), and their layers go at half
## scale (tile_map_view.gd _scale_for). So a standing picture keeps its size on the screen.
class_name TilesetBuilder
extends RefCounted

const ROOT := "res://assets/tiles/"
const HALF_ROOT := "res://assets/tiles/half/"
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const CLIMATES := 3
## The bake set behind each climate slot (snow, frost, mild) of a season.
const SETS: Dictionary[String, Array] = {
	"spring": ["spring", "spring", "spring"],
	"summer": ["summer", "summer", "summer"],
	"autumn": ["autumn", "autumn", "autumn"],
	"winter": ["winter_snow", "winter_frost", "winter_mild"],
}
const ALL_SETS: Array[String] = ["spring", "summer", "autumn", "winter_snow", "winter_frost", "winter_mild"]

## Tile name -> Vector3i(source in the index, atlas column, atlas row), the same in every set. Shared, read only.
static var _season_names: Dictionary[String, Vector3i] = {}
## The TileSet of the marks alone and the index source it holds (see marks_set).
static var _marks_set: TileSet = null
static var _marks_source := -1
## The tile that tells which source holds the marks.
const MARK_TILE := "mark/grid"

## The TileSet, or null when the index is missing.
var tile_set: TileSet = null
## The TileSet of the standing pictures (trees, relief): the same source ids, on cells twice `tile_set`'s.
var standing_set: TileSet = null
## Tile name -> Vector3i(source in the index, atlas column, atlas row).
var names: Dictionary[String, Vector3i] = {}
## 3 for a season's TileSet (the view adds the hex's climate: source id = slots * source + climate), 1 for a single set.
var slots := 1
var season := ""
var half := false
var error := ""


## One set's own folder (the folder with its last slash) as a TileSet of one slot per source: the trial's way.
static func build(folder: String) -> TilesetBuilder:
	var out := TilesetBuilder.new()
	var index := _read_index(folder, out)
	if index.is_empty():
		return out
	var tiles := _new_tile_set(index)
	var sources: Array = index["sources"]
	for s: int in sources.size():
		var source: Dictionary = sources[s]
		var texture := _texture(folder + str(source["file"]))
		if texture == null:
			out.error = "%s%s does not load" % [folder, str(source["file"])]
			continue
		_add_atlas(tiles, source, texture, tiles.get_source_count(), s, out.names)
	out.tile_set = tiles
	return out


## A season's TileSet with its three climate slots, built from the indexes and the imported pictures (what
## tools/build_tileset.gd saves). A picture that is the same file in several sets is loaded once.
## When `is_half` is true, loads 0.5x atlases from HALF_ROOT with halved cell/region/origin dimensions.
static func assemble(season_name: String, is_half: bool = false) -> TilesetBuilder:
	var out := TilesetBuilder.new()
	out.slots = CLIMATES
	out.season = season_name
	out.half = is_half
	if not SETS.has(season_name):
		out.error = "%s is not a season" % season_name
		return out
	var set_names: Array = SETS[season_name]
	var indexes: Array[Dictionary] = []
	for slot: int in CLIMATES:
		var index := _read_index(ROOT + str(set_names[slot]) + "/", out)
		if index.is_empty():
			return out
		indexes.append(index)
	var tiles := _new_tile_set(indexes[0], is_half)
	var standing := _new_tile_set(indexes[0], is_half, true)
	var count := (indexes[0]["sources"] as Array).size()
	var tex_root := HALF_ROOT if is_half else ROOT
	var textures: Dictionary[String, Texture2D] = {}  # md5 of the file -> its texture
	for s: int in count:
		for slot: int in CLIMATES:
			var sources: Array = indexes[slot]["sources"]
			var source: Dictionary = sources[s]
			var path := tex_root + str(set_names[slot]) + "/" + str(source["file"])
			var key := FileAccess.get_md5(path)
			if not textures.has(key):
				textures[key] = _texture(path)
			if textures[key] == null:
				out.error = "%s does not load" % path
				return out
			var target := standing if _is_standing(source) else tiles
			_add_atlas(target, source, textures[key], CLIMATES * s + slot, s, out.names if slot == 0 else {}, is_half)
	out.tile_set = tiles
	out.standing_set = standing
	return out


## The standing pictures are the trees and the relief: 2x masters (the bake's TEX), drawn at half scale.
static func _is_standing(source: Dictionary) -> bool:
	var rows: Array = source["tiles"]
	if rows.is_empty():
		return false
	var first := str((rows[0] as Dictionary)["name"])
	return first.begins_with("trees/") or first.begins_with("relief/")


## A season's TileSet from its committed file. Loading it loads that season's pictures (and no other season's):
## drop the builder (and the view's reference) to unload them.
static func load_season(season_name: String, is_half: bool = false) -> TilesetBuilder:
	var out := TilesetBuilder.new()
	out.slots = CLIMATES
	out.season = season_name
	out.half = is_half
	var path := tres_path(season_name, is_half)
	var standing_file := standing_path(season_name, is_half)
	for want: String in [path, standing_file]:
		if not ResourceLoader.exists(want):
			out.error = "%s is not there (tools/build_tileset.gd writes it)" % want
			return out
	out.tile_set = _take(path)
	out.standing_set = _take(standing_file)
	if _season_names.is_empty():
		var reader := TilesetBuilder.new()
		var index := _read_index(ROOT + "summer/", reader)
		var table: Dictionary[String, Vector3i] = {}
		var sources: Array = index.get("sources", [])
		for s: int in sources.size():
			var source: Dictionary = sources[s]
			var tiles: Array = source["tiles"]
			for row: Variant in tiles:
				var tile: Dictionary = row
				var at: Array = tile["at"]
				table[str(tile["name"])] = Vector3i(s, int(at[0]), int(at[1]))
		_season_names = table
		out.error = reader.error
	out.names = _season_names
	return out


## A committed TileSet, taken over from its request_season when there is one (that also lets the loader let go of it).
static func _take(path: String) -> TileSet:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as TileSet
	return load(path) as TileSet


## A TileSet of the marks source alone (the grid line, the selection ring), the same picture in every season, with the
## source at the id a season's TileSet gives its slot 0 (CLIMATES * source). The layers that hold only marks use it, so
## a season swap never rebuilds them (the grid layer has a cell on every hex). Null when the index is missing.
static func marks_set() -> TileSet:
	if _marks_set != null:
		return _marks_set
	var reader := TilesetBuilder.new()
	var folder := ROOT + "summer/"
	var index := _read_index(folder, reader)
	if index.is_empty():
		return null
	var sources: Array = index["sources"]
	for s: int in sources.size():
		var source: Dictionary = sources[s]
		var holds := false
		var rows: Array = source["tiles"]
		for row: Variant in rows:
			var tile: Dictionary = row
			holds = holds or str(tile["name"]) == MARK_TILE
		if not holds:
			continue
		var texture := _texture(folder + str(source["file"]))
		if texture == null:
			return null
		var tiles := _new_tile_set(index)
		_add_atlas(tiles, source, texture, CLIMATES * s, s, {})
		_marks_set = tiles
		_marks_source = s
		return tiles
	return null


## The index source that holds the marks (-1 before marks_set found it).
static func marks_source() -> int:
	return _marks_source


## Starts loading a season's TileSet and pictures on another thread (the swap then does not wait for the disk:
## load_season finds the resource ready). Ask a moment before the swap, e.g. when the season is about to change.
static func request_season(season_name: String, is_half: bool = false) -> void:
	for path: String in [tres_path(season_name, is_half), standing_path(season_name, is_half)]:
		if ResourceLoader.exists(path):
			ResourceLoader.load_threaded_request(path)


## Takes every season request_season asked for and load_season never took, waiting for those still loading (the App
## calls this when it leaves the tree, for the reasons at ScreenIds.finish_warming). Each request needs its own take.
static func finish_requests() -> void:
	for season_name: String in SEASONS:
		for is_half: bool in [false, true]:
			for path: String in [tres_path(season_name, is_half), standing_path(season_name, is_half)]:
				while ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
					ResourceLoader.load_threaded_get(path)


## Whether a season's TileSet has been loaded (by request_season) and waits to be taken by load_season.
static func is_loaded(season_name: String, is_half: bool = false) -> bool:
	for path: String in [tres_path(season_name, is_half), standing_path(season_name, is_half)]:
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
			return false
	return true


static func tres_path(season_name: String, is_half: bool = false) -> String:
	return ROOT + ("tiles_%s_half.tres" % season_name if is_half else "tiles_%s.tres" % season_name)


static func standing_path(season_name: String, is_half: bool = false) -> String:
	return ROOT + ("tiles_%s_standing_half.tres" if is_half else "tiles_%s_standing.tres") % season_name


## The index of a folder, or {} (and out.error says why).
static func _read_index(folder: String, out: TilesetBuilder) -> Dictionary:
	var path := folder + "index.json"
	if not FileAccess.file_exists(path):
		out.error = "%s is not there" % path
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		out.error = "%s does not read" % path
		return {}
	var index: Dictionary = parsed
	return index


static func _new_tile_set(index: Dictionary, is_half: bool = false, standing: bool = false) -> TileSet:
	var cell: Array = index["cell"]
	var tiles := TileSet.new()
	tiles.tile_shape = TileSet.TILE_SHAPE_HEXAGON
	tiles.tile_layout = TileSet.TILE_LAYOUT_STACKED
	tiles.tile_offset_axis = TileSet.TILE_OFFSET_AXIS_HORIZONTAL
	var cell_size := Vector2i(int(cell[0]), int(cell[1]))
	if is_half:
		cell_size = Vector2i(roundi(float(cell_size.x) * 0.5), roundi(float(cell_size.y) * 0.5))
	if standing:  # a standing picture is 2x its cell: its cells are double (the layer is drawn at half scale)
		cell_size = cell_size * 2
	tiles.tile_size = cell_size
	return tiles


## One atlas source of the index: every tile with its origin, sort point and rank. `table` (when not empty-literal
## {}) gets name -> (source in the index, column, row).
static func _add_atlas(tiles: TileSet, source: Dictionary, texture: Texture2D, id: int, source_in_index: int,
		table: Dictionary, is_half: bool = false) -> void:
	var region: Array = source["region"]
	var full_size := Vector2i(int(region[0]), int(region[1]))
	var size := Vector2i(roundi(float(full_size.x) * 0.5), roundi(float(full_size.y) * 0.5)) if is_half else full_size
	var full_sep := int(source["separation"])
	var sep := roundi(float(full_sep) * 0.5) if is_half else full_sep
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.separation = Vector2i(sep, sep)
	atlas.texture_region_size = size
	# The engine would make an uncompressed padded copy of every atlas (3 x 290 MB a season); the bake leaves 2 px between tiles.
	atlas.use_texture_padding = false
	tiles.add_source(atlas, id)
	var rows: Array = source["tiles"]
	for row: Variant in rows:
		var tile: Dictionary = row
		var at: Array = tile["at"]
		var anchor: Array = tile["anchor"]
		var coords := Vector2i(int(at[0]), int(at[1]))
		atlas.create_tile(coords)
		var data := atlas.get_tile_data(coords, 0)
		# The picture is drawn with its middle on the cell's middle, moved back by texture_origin: this puts the
		# picture's anchor pixel on the middle of the cell.
		var full_origin := Vector2i(int(anchor[0]) - int(full_size.x / 2.0), int(anchor[1]) - int(full_size.y / 2.0))
		data.texture_origin = Vector2i(roundi(float(full_origin.x) * 0.5), roundi(float(full_origin.y) * 0.5)) if is_half else full_origin
		var full_ysort := int(tile["y_sort"])
		data.y_sort_origin = roundi(float(full_ysort) * 0.5) if is_half else full_ysort
		data.z_index = int(tile["z"])
		table[str(tile["name"])] = Vector3i(source_in_index, coords.x, coords.y)


## The imported texture, or the PNG read as it is when the project was not imported since the bake.
static func _texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image != null:
			return ImageTexture.create_from_image(image)
	return null
