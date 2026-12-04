## The map pieces pilot (docs/notes/map-pieces-pilot-2026-12-04.md): which painted picture stands on a hex of the close
## map, and which code-drawn layers of MapCells that picture replaces. Pure: no nodes, no files, no engine calls. The
## shell's PilotPiecesLayer loads the pictures and places them. Off unless graphics/map_pieces_pilot is on.
class_name PilotPieces
extends RefCounted

const FOLDER := "res://assets/map/"
const TOWNS := 5
const WOODS := 8
const FIELDS := 8
const MOUNTAINS := 8
## Width of a picture in hex widths (MapTiles.CELL.x): a hamlet is smaller than a hex, a city fills one.
const TOWN_WIDTH: Array[float] = [0.55, 0.7, 0.85, 0.95, 1.0]
const WOOD_WIDTH := 1.0
const FIELD_WIDTH := 1.0
const MOUNTAIN_WIDTH := 1.2
## The goods families that show a field picture. The ones with a clear match take that fields-N (1 to 8, the order of
## the sheet: furrows, wheat strips, hedged patchwork, orchard, terraces, pasture, fallow, well); the rest take the hash.
const FIELD_FAMILIES: Array[String] = ["wheat", "hemp", "silk", "dyes", "vineyard", "olives", "grazing"]
const FIELD_BY_FAMILY := {"wheat": 2, "hemp": 1, "silk": 3, "vineyard": 5, "olives": 4, "grazing": 6, "dyes": 7}
## The mountain pictures by height (metres, below the limit): low hill 1, two hills 2, foothill 3, snowy ridge 4,
## range 5, peak 6, saddle 7, spur 8 (the sheet's order). The hash picks one from the band's list.
const MOUNTAIN_BY_HEIGHT: Array = [[500.0, [1, 2, 8]], [1200.0, [2, 3, 7, 8]], [1800.0, [4, 5, 7, 3]], [INF, [6, 4, 5]]]
const SALT_WOOD := 60
const SALT_FIELD := 50
const SALT_MOUNTAIN := 70
const SALT_MIRROR := 80


## The picture of a hex: {} for none, else {"file", "kind", "width", "mirror"}. Priority: a built hex shows its town or
## goods field; a hill or ridge shows a mountain; a woodland cover shows a wood. Anything else (castles, mines, harbours,
## timber, coast) keeps its code-drawn art, and so does a built hex of another family.
static func picture_of(map: MapData, state: MapState, hex: Vector2i) -> Dictionary:
	var i := map.index_of(hex)
	if i < 0 or map.land[i] == 0:
		return {}
	var mirror := MapTiles.pick(hex, 2, SALT_MIRROR) == 1
	var piece := MapCells.piece_of(map, state, hex)
	if not piece.is_empty():
		var family := str(piece["family"])
		var level := int(piece["level"])
		if family == "settlements":
			if level < 1 or level > TOWNS:
				return {}
			return _picture("settlements/town_%d.png" % level, "town", TOWN_WIDTH[level - 1], mirror)
		if FIELD_FAMILIES.has(family):
			var variant: int = FIELD_BY_FAMILY[family] if FIELD_BY_FAMILY.has(family) \
				else MapTiles.pick(hex, FIELDS, SALT_FIELD) + 1
			return _picture("fields/fields_%d.png" % variant, "field", FIELD_WIDTH, mirror)
		return {}
	var relief_level := int(map.relief[i])
	var hills := relief_level >= 4 or (relief_level == 3 and MapTiles.pick(hex, 3, 3) != 0)
	if hills:
		var height := float(map.height_m[i])
		var n := mountain_for(height, hex)
		return _picture("relief/mountains_%d.png" % n, "mountain", MOUNTAIN_WIDTH, mirror)
	if MapTiles.cover_name(map.cover[i]) == "woods":
		return _picture("trees/woods_%d.png" % (MapTiles.pick(hex, WOODS, SALT_WOOD) + 1), "wood", WOOD_WIDTH, mirror)
	return {}


## The mountains-N number for a height and hex (the band's list, by hash).
static func mountain_for(height: float, hex: Vector2i) -> int:
	for band: Array in MOUNTAIN_BY_HEIGHT:
		if height < float(band[0]):
			var list: Array = band[1]
			return int(list[MapTiles.pick(hex, list.size(), SALT_MOUNTAIN)])
	return 6


## The file of a picture under FOLDER.
static func path_of(picture: Dictionary) -> String:
	return FOLDER + str(picture["file"])


## The picture's width on the map in map px (a hex is MapTiles.CELL.x wide).
static func target_width(picture: Dictionary) -> float:
	return float(picture["width"]) * float(MapTiles.CELL.x)


## Blanks the code-drawn layers that a picture replaces on its hex: the relief, the six wedges of trees and the piece
## layers (ground, shadow, back, front). Coast, ground, shade and light stay. names is MapCells.fill_hex's array.
static func blank(names: PackedStringArray, picture: Dictionary) -> void:
	if picture.is_empty():
		return
	names[MapCells.AT_RELIEF] = ""
	for d: int in 6:
		names[MapCells.AT_TREES + d] = ""
	for k: int in MapCells.PIECE_PARTS.size():
		names[MapCells.AT_PIECE + k] = ""


## Every picture file the pilot can show, relative to FOLDER (the pictures the tests and the import check read).
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for n: int in range(1, TOWNS + 1):
		out.append("settlements/town_%d.png" % n)
	for n: int in range(1, WOODS + 1):
		out.append("trees/woods_%d.png" % n)
	for n: int in range(1, FIELDS + 1):
		out.append("fields/fields_%d.png" % n)
	for n: int in range(1, MOUNTAINS + 1):
		out.append("relief/mountains_%d.png" % n)
	return out


static func _picture(file: String, kind: String, width: float, mirror: bool) -> Dictionary:
	return {"file": file, "kind": kind, "width": width, "mirror": mirror}
