## The map pieces pilot's rules (docs/notes/map-pieces-pilot-2026-12-04.md): which picture a hex of north Italy shows
## (PilotPieces.picture_of), that the choice is deterministic, that a settlement shows its own level's town, that the
## pictures exist and mipmap, and that a picture blanks only the layers it replaces.
extends GutTest

const NORTH_ITALY := "res://data/maps/north_italy.tres"

var _map: MapData = null
var _state: MapState = null


func before_all() -> void:
	_map = load(NORTH_ITALY) as MapData
	_state = Game.new_game(_map, 1480).state


## Every hex of the map and its picture ({} for none), in map order.
func _pictures() -> Dictionary:
	var out: Dictionary = {}
	for y: int in _map.rows:
		for x: int in _map.cols:
			var hex := Vector2i(x, y)
			var picture := PilotPieces.picture_of(_map, _state, hex)
			if not picture.is_empty():
				out[hex] = picture
	return out


func test_every_picture_file_exists_and_mipmaps() -> void:
	var missing := 0
	var no_mipmaps := 0
	for file: String in PilotPieces.files():
		var path := PilotPieces.FOLDER + file
		if not FileAccess.file_exists(path):
			missing += 1
		if not FileAccess.file_exists(path + ".import") or not FileAccess.get_file_as_string(path + ".import").contains("mipmaps/generate=true"):
			no_mipmaps += 1
	assert_eq(missing, 0, "every picture file is on disk")
	assert_eq(no_mipmaps, 0, "every picture imports with mipmaps (map-art-standard section 7)")
	assert_eq(PilotPieces.files().size(), 29, "5 towns, 8 woods, 8 fields, 8 mountains")


func test_the_pictures_on_north_italy_are_all_known_files() -> void:
	var known := PilotPieces.files()
	var unknown := 0
	var pictures := _pictures()
	for hex: Vector2i in pictures:
		var file := str(pictures[hex]["file"])
		if not known.has(file):
			unknown += 1
	assert_gt(pictures.size(), 0, "the map has pictures")
	assert_eq(unknown, 0, "every picture is one of the 29 files")


func test_the_choice_is_deterministic() -> void:
	var first := _pictures()
	var second := _pictures()
	assert_eq(second.size(), first.size(), "the same number of pictures on a second pass")
	var differ := 0
	for hex: Vector2i in first:
		if first[hex] != second.get(hex, {}):
			differ += 1
	assert_eq(differ, 0, "the same hex gives the same picture every time")


func test_the_kinds_on_north_italy_include_towns_woods_and_mountains() -> void:
	var kinds := {}
	for picture: Dictionary in _pictures().values():
		kinds[str(picture["kind"])] = true
	assert_true(kinds.has("wood") and kinds.has("mountain"), "woods and mountains are shown on the map")


func test_a_settlement_shows_the_town_of_its_level() -> void:
	var towns := 0
	var wrong := 0
	for hex: Vector2i in _pictures():
		var piece := MapCells.piece_of(_map, _state, hex)
		if piece.is_empty() or str(piece["family"]) != "settlements":
			continue
		var picture := PilotPieces.picture_of(_map, _state, hex)
		towns += 1
		var level := int(piece["level"])
		if str(picture["file"]) != "settlements/town_%d.png" % level or float(picture["width"]) != PilotPieces.TOWN_WIDTH[level - 1]:
			wrong += 1
	assert_gt(towns, 0, "north Italy has settlements")
	assert_eq(wrong, 0, "each settlement shows its own level's town at its width")


func test_a_built_hex_never_shows_a_wood_or_a_mountain() -> void:
	var clashes := 0
	for hex: Vector2i in _pictures():
		if MapCells.piece_of(_map, _state, hex).is_empty():
			continue
		var kind := str(PilotPieces.picture_of(_map, _state, hex)["kind"])
		if kind == "wood" or kind == "mountain":
			clashes += 1
	assert_eq(clashes, 0, "a built hex keeps its town or goods, never a wood or hill picture")


func test_mountain_bands_by_height() -> void:
	var hex := Vector2i(7, 9)
	assert_true([1, 2, 8].has(PilotPieces.mountain_for(100.0, hex)), "a low height gives a low hill, two hills or a spur")
	assert_true([2, 3, 7, 8].has(PilotPieces.mountain_for(900.0, hex)), "a middle height gives a foothill or a saddle")
	assert_true([4, 5, 7, 3].has(PilotPieces.mountain_for(1500.0, hex)), "a high height gives a ridge or a range")
	assert_true([6, 4, 5].has(PilotPieces.mountain_for(2600.0, hex)), "the highest height gives a peak")
	assert_eq(PilotPieces.mountain_for(900.0, hex), PilotPieces.mountain_for(900.0, hex), "the band choice repeats")


func test_blank_clears_only_the_replaced_layers() -> void:
	var names := PackedStringArray()
	names.resize(MapCells.LAYERS.size())
	names.fill("x")
	PilotPieces.blank(names, {})
	assert_eq(names[MapCells.AT_RELIEF], "x", "an empty picture blanks nothing")
	PilotPieces.blank(names, PilotPieces._picture("trees/woods_1.png", "wood", 1.0, false))
	assert_eq(names[MapCells.AT_RELIEF], "", "the relief is blanked")
	assert_eq(names[MapCells.AT_TREES + 5], "", "every wedge of trees is blanked")
	assert_eq(names[MapCells.AT_PIECE + 3], "", "the piece layers are blanked")
	assert_eq(names[MapCells.AT_GROUND], "x", "the ground stays")
	assert_eq(names[MapCells.AT_COAST], "x", "the coast stays")
	assert_eq(names[MapCells.AT_SHADE], "x", "the shade stays")


func test_target_width_is_the_width_of_a_hex_times_the_share() -> void:
	var picture := PilotPieces._picture("settlements/town_5.png", "town", 1.0, false)
	assert_almost_eq(PilotPieces.target_width(picture), float(MapTiles.CELL.x), 0.001, "a city is one hex wide")
	assert_almost_eq(PilotPieces.target_width(PilotPieces._picture("x.png", "t", 0.5, false)), MapTiles.CELL.x * 0.5, 0.001)
