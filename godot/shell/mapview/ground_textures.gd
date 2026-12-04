## The eight painted ground textures as one Texture2DArray for GroundBlend (docs/design/map/map-blend-spec.md 3.4 and 8):
## the files of assets/map/ground/ (made by tools/map_bake/ground_tex.py from the image model's swatches, listed in its
## manifest.json), one layer a cover in MapTiles.COVERS order, with mipmaps. A cover whose file is missing is a flat colour of
## today's baked palette (tools/worldmap/tileset_bake/flat_tiles.py), so the blend works before the art is in.
class_name GroundTextures
extends RefCounted

const DIR := "res://assets/map/ground/"
## Today's summer ground colours by cover (MapTiles.COVERS order): the stand-ins.
const FLAT: Array[Color] = [Color8(178, 198, 98), Color8(146, 186, 86), Color8(112, 164, 78), Color8(128, 162, 98),
	Color8(170, 156, 130), Color8(172, 160, 138), Color8(150, 160, 112), Color8(234, 216, 162)]
const FLAT_SIZE := 64

## A folder (absolute path, with a manifest.json in it) read instead of the assets: for a tool or a picture run that tries
## textures that are not in the project. Empty: the project's own.
static var override_dir := ""
## How many times the images were put together (a test: with the tile ground nothing is loaded).
static var loads := 0


## The array of the eight textures; `half` halves their size (the texture quality setting). Null if the images cannot be put
## together (never expected).
static func load_array(half: bool = false) -> Texture2DArray:
	var images := load_images(half)
	var array := Texture2DArray.new()
	if array.create_from_images(images) != OK:
		return null
	return array


## The eight images, all one size and with mipmaps: the painted ones, or flat stand-ins for a missing file.
static func load_images(half: bool = false) -> Array[Image]:
	loads += 1
	var files := _files()
	var images: Array[Image] = []
	var size := 0
	for c: int in MapTiles.COVERS.size():
		var img: Image = null
		var path := str(files.get(MapTiles.COVERS[c], ""))
		if path != "" and override_dir != "":
			img = Image.load_from_file(path)
		elif path != "" and ResourceLoader.exists(path):
			var tex := ResourceLoader.load(path) as Texture2D
			img = tex.get_image() if tex != null else null
		if img != null and img.is_compressed():
			img.decompress()
		images.append(img)
		if img != null:
			size = maxi(size, img.get_width())
	if size == 0:
		size = FLAT_SIZE
	elif half:
		size = maxi(size >> 1, 8)
	for c: int in images.size():
		var img := images[c]
		if img == null:
			img = Image.create(size, size, false, Image.FORMAT_RGBA8)
			img.fill(Color(FLAT[c].r, FLAT[c].g, FLAT[c].b, 0.5))
		else:
			img.convert(Image.FORMAT_RGBA8)
			if img.get_width() != size or img.get_height() != size:
				img.resize(size, size, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		images[c] = img
	return images


## cover name -> res:// path of its texture, from the manifest (empty when there is none).
static func _files() -> Dictionary:
	var out := {}
	var dir := override_dir if override_dir != "" else DIR
	var manifest := dir.path_join("manifest.json")
	if not FileAccess.file_exists(manifest):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest))
	if parsed is Dictionary and (parsed as Dictionary).get("covers") is Dictionary:
		var covers := (parsed as Dictionary)["covers"] as Dictionary
		for cover: Variant in covers:
			out[str(cover)] = dir.path_join(str((covers[cover] as Dictionary).get("file", "")))
	return out
