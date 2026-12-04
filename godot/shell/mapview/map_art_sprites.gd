## The map art's sprites (docs/notes/map-system-step1-2026-12-04.md): every tree, hill and peak picture is drawn here by
## code, once per process, as a flat picture with a 2 px dark ink outline, two-tone faces (lit from the upper left, the
## shadow side lower right) and a canvas of SIZE px with the base point ANCHOR. Sprite id = kind * VARIANTS + variant.
## Nothing is loaded from disk: the pictures are part of the code.
class_name MapArtSprites
extends RefCounted

const SIZE := 96
const ANCHOR := Vector2(48.0, 90.0)  # the base point of a standing thing, on the canvas
const INK := Color(0.12, 0.11, 0.09)
const INK_W := 2.0
## Map px per canvas px of each kind (1.0 scale): a tree about 26 px, a hill about 36 px, a peak about 48 px wide.
const SCALE_OF: Dictionary = {
	MapScatter.KIND_BROAD: 0.42, MapScatter.KIND_CONIFER: 0.42, MapScatter.KIND_OLIVE: 0.4,
	MapScatter.KIND_CYPRESS: 0.4, MapScatter.KIND_HILL: 0.4, MapScatter.KIND_PEAK_GREEN: 0.5,
	MapScatter.KIND_PEAK_ROCK: 0.5, MapScatter.KIND_PEAK_SNOW: 0.5,
}
const BROAD_LIT := Color(0.42, 0.64, 0.25)
const BROAD_DARK := Color(0.24, 0.45, 0.17)
const CONIFER_LIT := Color(0.24, 0.52, 0.29)
const CONIFER_DARK := Color(0.12, 0.31, 0.18)
const OLIVE_LIT := Color(0.56, 0.61, 0.36)
const OLIVE_DARK := Color(0.40, 0.46, 0.25)
const CYPRESS_LIT := Color(0.25, 0.46, 0.27)
const CYPRESS_DARK := Color(0.11, 0.26, 0.14)
const TRUNK := Color(0.42, 0.29, 0.17)
const HILL_LIT := Color(0.50, 0.68, 0.35)
const HILL_DARK := Color(0.31, 0.50, 0.24)
const GREEN_LIT := Color(0.56, 0.69, 0.42)
const GREEN_DARK := Color(0.36, 0.50, 0.26)
const ROCK_LIT := Color(0.71, 0.68, 0.62)
const ROCK_DARK := Color(0.49, 0.46, 0.40)
const SNOW_LIT := Color(0.96, 0.97, 0.98)
const SNOW_DARK := Color(0.77, 0.82, 0.87)

static var _cache: Dictionary = {}  # sprite id -> Texture2D


## The texture of a sprite id (built on first use, then kept for the process).
static func texture(id: int) -> Texture2D:
	if not _cache.has(id):
		var image := build(id)
		image.generate_mipmaps()
		_cache[id] = ImageTexture.create_from_image(image)
	return _cache[id]


## The map px per canvas px of a kind.
static func scale_of(kind: int) -> float:
	return float(SCALE_OF.get(kind, 0.4))


## The sprite id of an object's kind and variant.
static func id_of(kind: int, variant: int) -> int:
	return kind * MapScatter.VARIANTS + variant


## The picture of a sprite id, as an Image (not cached: the tests and the probe draw it again).
static func build(id: int) -> Image:
	var kind := floori(float(id) / MapScatter.VARIANTS)
	var v := id % MapScatter.VARIANTS
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	match kind:
		MapScatter.KIND_BROAD:
			_broad(image, v)
		MapScatter.KIND_CONIFER:
			_conifer(image, v)
		MapScatter.KIND_OLIVE:
			_olive(image, v)
		MapScatter.KIND_CYPRESS:
			_cypress(image, v)
		MapScatter.KIND_HILL:
			_hill(image, v)
		MapScatter.KIND_PEAK_ROCK:
			_peak(image, v, ROCK_LIT, ROCK_DARK, false)
		MapScatter.KIND_PEAK_SNOW:
			_peak(image, v, ROCK_LIT, ROCK_DARK, true)
		_:
			_peak(image, v, GREEN_LIT, GREEN_DARK, false)
	return image


static func _broad(image: Image, v: int) -> void:
	var cy := 40.0 + 2.0 * v
	_rect(image, 44.0, 62.0, 52.0, 90.0, TRUNK)
	_ellipse_pass(image, 48.0, cy, 30.0 - v, 28.0, BROAD_LIT, BROAD_DARK)
	_ellipse_pass(image, 33.0 + 2.0 * v, cy + 12.0, 14.0, 13.0, BROAD_LIT, BROAD_DARK)


static func _conifer(image: Image, v: int) -> void:
	var apex := 6.0 + float(v)
	_rect(image, 44.0, 76.0, 52.0, 92.0, TRUNK)
	var tiers: Array = [[46.0, 18.0], [64.0, 26.0], [82.0, 32.0]]
	for tier: Array in tiers:
		_tri(image, Vector2(48.0, apex + (float(tier[0]) - 46.0) * 0.45), float(tier[0]), float(tier[1]),
			CONIFER_LIT, CONIFER_DARK)


static func _olive(image: Image, v: int) -> void:
	_rect(image, 46.0, 64.0, 50.0, 90.0, TRUNK)
	_ellipse_pass(image, 48.0 + float(v) * 2.0, 52.0, 34.0, 20.0, OLIVE_LIT, OLIVE_DARK)
	_ellipse_pass(image, 60.0, 44.0, 14.0, 10.0, OLIVE_LIT, OLIVE_DARK)


static func _cypress(image: Image, v: int) -> void:
	_rect(image, 46.0, 80.0, 50.0, 92.0, TRUNK)
	_ellipse_pass(image, 48.0, 44.0 + float(v), 14.0, 38.0, CYPRESS_LIT, CYPRESS_DARK)


static func _hill(image: Image, v: int) -> void:
	_ellipse_pass(image, 46.0 - float(v) * 3.0, 80.0, 42.0, 26.0, HILL_LIT, HILL_DARK)
	_ellipse_pass(image, 74.0, 84.0, 20.0 + float(v), 15.0, HILL_LIT, HILL_DARK)


## A peak: a triangle with a shoulder beside it, a snow cap on the snowy kind. v moves the apex.
static func _peak(image: Image, v: int, lit: Color, dark: Color, snow: bool) -> void:
	var apex := Vector2(40.0 + float(v) * 6.0, 8.0 + float(v) * 4.0)
	_tri(image, Vector2(70.0, 40.0), 90.0, 24.0, lit, dark)
	_tri(image, apex, 90.0, 40.0, lit, dark)
	if snow:
		_snow_cap(image, apex)


## Two passes: the ink outline (the shape grown by INK_W), then the faces.
static func _ellipse_pass(image: Image, cx: float, cy: float, rx: float, ry: float, lit: Color, dark: Color) -> void:
	_ellipse(image, cx, cy, rx + INK_W, ry + INK_W, INK, INK)
	_ellipse(image, cx, cy, rx, ry, lit, dark)


static func _ellipse(image: Image, cx: float, cy: float, rx: float, ry: float, lit: Color, dark: Color) -> void:
	for y: int in range(maxi(0, int(cy - ry) - 1), mini(SIZE, int(cy + ry) + 2)):
		for x: int in range(maxi(0, int(cx - rx) - 1), mini(SIZE, int(cx + rx) + 2)):
			var dx := (float(x) + 0.5 - cx) / rx
			var dy := (float(y) + 0.5 - cy) / ry
			if dx * dx + dy * dy > 1.0:
				continue
			var upper_left := (float(x) - cx) + (float(y) - cy) < 0.0
			image.set_pixel(x, y, lit if upper_left else dark)


## A triangle with its apex at apex, its base at base_y, half width hw at the base. The left face is lit.
static func _tri(image: Image, apex: Vector2, base_y: float, hw: float, lit: Color, dark: Color) -> void:
	_tri_pass(image, apex, base_y, hw + INK_W, INK, INK)
	_tri_pass(image, apex, base_y, hw, lit, dark)


static func _tri_pass(image: Image, apex: Vector2, base_y: float, hw: float, lit: Color, dark: Color) -> void:
	for y: int in range(maxi(0, int(apex.y) - 3), mini(SIZE, int(base_y) + 3)):
		var t := clampf((float(y) + 0.5 - apex.y) / maxf(base_y - apex.y, 1.0), 0.0, 1.0)
		var half := hw * t
		for x: int in range(maxi(0, int(apex.x - half) - 1), mini(SIZE, int(apex.x + half) + 2)):
			if absf(float(x) + 0.5 - apex.x) > half:
				continue
			image.set_pixel(x, y, lit if float(x) + 0.5 < apex.x else dark)


static func _snow_cap(image: Image, apex: Vector2) -> void:
	for y: int in range(maxi(0, int(apex.y)), mini(SIZE, int(apex.y) + 30)):
		var t := clampf((float(y) + 0.5 - apex.y) / maxf(90.0 - apex.y, 1.0), 0.0, 1.0)
		var half := 40.0 * t
		var cap := apex.y + 24.0 + 3.0 * sin(float(y) * 0.8)
		for x: int in range(maxi(0, int(apex.x - half) - 1), mini(SIZE, int(apex.x + half) + 2)):
			if float(y) + 0.5 >= cap or absf(float(x) + 0.5 - apex.x) > half - 1.0:
				continue
			image.set_pixel(x, y, SNOW_LIT if float(x) + 0.5 < apex.x else SNOW_DARK)


static func _rect(image: Image, x0: float, y0: float, x1: float, y1: float, colour: Color) -> void:
	for y: int in range(maxi(0, int(y0)), mini(SIZE, int(y1))):
		for x: int in range(maxi(0, int(x0)), mini(SIZE, int(x1))):
			image.set_pixel(x, y, colour)
