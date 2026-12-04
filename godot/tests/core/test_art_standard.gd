## The import settings of the art standard (docs/design/map/map-art-standard.md sections 7 and 12): every map atlas
## samples mipmaps, the UI kit never does (the map's mipmap filter is set on its layers only, so the UI keeps the
## default). The pixel numbers (density, edge share, ink, saturation) are checked by tools/art_check/check_map_art.py,
## which runs by hand against tools/art_check/known_breaches.txt; this file is the part GitHub runs.
extends GutTest

const TILES := "res://assets/tiles/"
const UI_FOLDERS: Array[String] = ["res://assets/ui/kit/1x", "res://assets/ui/kit/2x", "res://assets/ui/menu"]
const ATLASES: Array[String] = [
	"ground", "shade", "coast_0", "coast_1", "marks", "trees", "relief", "pieces_0", "pieces_1", "pieces_2",
]
const SEASONS: Array[String] = ["autumn", "spring", "summer", "winter_frost", "winter_mild", "winter_snow"]


func _import_text(path: String) -> String:
	return FileAccess.get_file_as_string(path + ".import")


func test_every_map_atlas_generates_mipmaps() -> void:
	for folder: String in [TILES, TILES + "half/"]:
		for season: String in SEASONS:
			for atlas: String in ATLASES:
				var path := "%s%s/%s.png" % [folder, season, atlas]
				var text := _import_text(path)
				assert_true(text.contains("mipmaps/generate=true"), "%s generates mipmaps" % path)
				assert_false(text.contains("mipmaps/generate=false"), "%s has no mipmaps-off line" % path)


func test_the_ui_kit_keeps_mipmaps_off() -> void:
	var checked := 0
	for folder: String in UI_FOLDERS:
		var dir := DirAccess.open(folder)
		assert_not_null(dir, "%s opens" % folder)
		if dir == null:
			continue
		for file_name: String in dir.get_files():
			if not file_name.ends_with(".png.import"):
				continue
			var text := FileAccess.get_file_as_string(folder + "/" + file_name)
			assert_true(text.contains("mipmaps/generate=false"), "%s/%s has no mipmaps" % [folder, file_name])
			checked += 1
	assert_gt(checked, 100, "the UI kit imports were read")
