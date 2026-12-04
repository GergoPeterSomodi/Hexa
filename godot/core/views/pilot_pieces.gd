## The map pieces pilot (docs/notes/map-pieces-pilot-2026-12-04.md): which painted picture stands on a hex of the close
## map, and which code-drawn layers of MapCells that picture replaces. Pure: no nodes, no files, no engine calls. The
## shell's PilotPiecesLayer loads the pictures and places them. Off unless graphics/map_art_next is on.
## Step 1 of the map art system (docs/notes/map-system-step1-2026-12-04.md) took the woods and the mountains out of here:
## they are objects now (MapScatter, drawn by MapArtNextLayer). Towns and goods fields are still pictures (steps 2, 3).
class_name PilotPieces
extends RefCounted

const FOLDER := "res://assets/map/"
const TOWNS := 5
const FIELDS := 8
## Width of a picture in hex widths (MapTiles.CELL.x): a hamlet is smaller than a hex, a city fills one.
const TOWN_WIDTH: Array[float] = [0.55, 0.7, 0.85, 0.95, 1.0]
const FIELD_WIDTH := 1.0
## The goods families that show a field picture. The ones with a clear match take that fields-N (1 to 8, the order of
## the sheet: furrows, wheat strips, hedged patchwork, orchard, terraces, pasture, fallow, well); the rest take the hash.
const FIELD_FAMILIES: Array[String] = ["wheat", "hemp", "silk", "dyes", "vineyard", "olives", "grazing"]
const FIELD_BY_FAMILY := {"wheat": 2, "hemp": 1, "silk": 3, "vineyard": 5, "olives": 4, "grazing": 6, "dyes": 7}
const SALT_FIELD := 50
const SALT_MIRROR := 80


## The picture of a hex: {} for none, else {"file", "kind", "width", "mirror"}. A built hex shows its town or goods
## field. Anything else (hills, woods, castles, mines, harbours, timber, coast) keeps its code-drawn art or its object.
static func picture_of(map: MapData, state: MapState, hex: Vector2i) -> Dictionary:
	var i := map.index_of(hex)
	if i < 0 or map.land[i] == 0:
		return {}
	var mirror := MapTiles.pick(hex, 2, SALT_MIRROR) == 1
	var piece := MapCells.piece_of(map, state, hex)
	if piece.is_empty():
		return {}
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
	blank_ground(names)
	for k: int in MapCells.PIECE_PARTS.size():
		names[MapCells.AT_PIECE + k] = ""


## Blanks the code-drawn relief and the six tree wedges of a hex: with the map art on, MapScatter draws them instead.
static func blank_ground(names: PackedStringArray) -> void:
	names[MapCells.AT_RELIEF] = ""
	for d: int in 6:
		names[MapCells.AT_TREES + d] = ""


## Every picture file the pilot can show, relative to FOLDER (the pictures the tests and the import check read).
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for n: int in range(1, TOWNS + 1):
		out.append("settlements/town_%d.png" % n)
	for n: int in range(1, FIELDS + 1):
		out.append("fields/fields_%d.png" % n)
	return out


static func _picture(file: String, kind: String, width: float, mirror: bool) -> Dictionary:
	return {"file": file, "kind": kind, "width": width, "mirror": mirror}
