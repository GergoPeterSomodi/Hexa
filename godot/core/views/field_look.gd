## The plain fields of the blended close map (docs/design/map/map-blend-spec.md 4.4 and 4.5; the owner's order: "do me the unique
## tiles, start with plain fields"). A recipe a plain hex: which field pattern it shows, its turn, how full it is, its crop colour
## (one shared palette, the shell owns the colours), a seed for the shell's small jitter, and whether it is a farm hex at all.
## Pure: whole-number hashes of the map id and the hex, so the same map gives the same fields on every run; no game luck, no
## save, no format change. It reads only the hex's own facts (cover, relief, place) so fog cannot leak through it (spec 7, F3).
## Neighbours never share a pattern from the same pool: the hex grid splits into three classes that touch each other only
## (class = (q - r) mod 3 in axial coordinates), and each class draws from its own pool of patterns.
class_name FieldLook
extends RefCounted

## The rule version (spec 5.2): a change to the rule changes the pinned digest of the test, on purpose.
const RULES := 1
## The field patterns, by number. The shell draws each one.
const KIND_STRIPS := 0
const KIND_PATCHWORK := 1
const KIND_ORCHARD := 2
const KIND_HEDGED_MEADOW := 3
const KIND_FURROWS := 4
const KIND_FENCED_PASTURE := 5
const KIND_TERRACES := 6
const KIND_HEDGED_STRIPS := 7
const KINDS := 8
## Patterns a class may draw from, for farmland and for grassland (the three classes never share a pattern on farmland).
const FARM_POOLS: Array[Array] = [[0, 1, 2], [3, 4, 5], [6, 7]]
const GRASS_POOLS: Array[Array] = [[2, 3], [5, 3], [5, 2]]
## Crop colours by number (the shell's palette: wheat, straw, green crop, dark green, ploughed, fallow).
const CROPS := 6
const FARM_CROPS: Array[int] = [0, 1, 2, 3, 4, 5]
const GRASS_CROPS: Array[int] = [2, 3, 5]
## The turns of a pattern: six, thirty degrees apart.
const TURNS := 6
## Densities: 0 sparse, 1 middle, 2 full.
const DENSITIES := 3
## The recipe's fields (a PackedInt32Array of RECIPE_SIZE): kind -1 means no fields on this hex.
const R_KIND := 0
const R_TURN := 1
const R_DENSITY := 2
const R_CROP := 3
const R_SEED := 4
const R_PLOTS := 5
const RECIPE_SIZE := 6
## The hex's own geometry in map px around its centre (pointy-top, 104 x 102; the same as MapTiles.CELL).
const HALF_W := 52.0
const HALF_H := 51.0
## The six corners, in map px from the centre; corner k lies between the edges of directions k+1 and k+2 (MapData.CORNER_SIDES).
const CORNERS: Array[Vector2] = [
	Vector2(0.0, -51.0), Vector2(52.0, -25.5), Vector2(52.0, 25.5), Vector2(0.0, 51.0), Vector2(-52.0, 25.5), Vector2(-52.0, -25.5),
]
## The two corners of each edge, by direction (0 E ... 5 SE; HexGrid's numbers).
const EDGE_CORNERS: Array[Vector2i] = [Vector2i(1, 2), Vector2i(0, 1), Vector2i(5, 0), Vector2i(4, 5), Vector2i(3, 4), Vector2i(2, 3)]


## A whole number from the map id (FNV-1a, 32 bits): the seed of every field choice of the map.
static func seed_of(map_id: String) -> int:
	var h := 2166136261
	for i: int in map_id.length():
		h = ((h ^ map_id.unicode_at(i)) * 16777619) & 0xFFFFFFFF
	return h


## A stable hash of (seed, column, row, slot) in 0 .. 2^32 - 1. Whole numbers only; no call to the game's luck.
static func hash_of(seed_value: int, col: int, row: int, slot: int) -> int:
	var h := (seed_value ^ (col * 73856093) ^ (row * 19349663) ^ (slot * 83492791)) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 73244475) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 73244475) & 0xFFFFFFFF
	return (h ^ (h >> 16)) & 0xFFFFFFFF


## The class of a hex (0, 1 or 2): neighbours always differ in class.
static func class_of(hex: Vector2i) -> int:
	var q := hex.x - ((hex.y - (hex.y & 1)) >> 1)
	return posmod(q - hex.y, 3)


## The recipe of one hex of the map, with the map's seed (use seed_of once per map).
static func recipe(map: MapData, seed_value: int, hex: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(RECIPE_SIZE)
	out[R_KIND] = -1
	var i := map.index_of(hex)
	if i < 0 or map.land[i] != 1 or map.place_id[i] >= 0 or map.relief[i] > 2:
		return out
	var cover := int(map.cover[i])
	if cover != 0 and cover != 1:
		return out  # farmland (0) and grassland (1) only
	var farm := cover == 0
	var h := hash_of(seed_value, hex.x, hex.y, 0)
	# Grassland is mostly open: a little over half of its hexes show fields at all.
	if not farm and h % 9 < 4:
		return out
	var pools: Array = FARM_POOLS if farm else GRASS_POOLS
	var pool: Array = pools[class_of(hex)]
	out[R_KIND] = int(pool[hash_of(seed_value, hex.x, hex.y, 1) % pool.size()])
	out[R_TURN] = int(hash_of(seed_value, hex.x, hex.y, 2) % TURNS)
	out[R_DENSITY] = int(hash_of(seed_value, hex.x, hex.y, 3) % DENSITIES) if farm else int(hash_of(seed_value, hex.x, hex.y, 3) % 2)
	var crops: Array[int] = FARM_CROPS if farm else GRASS_CROPS
	out[R_CROP] = crops[hash_of(seed_value, hex.x, hex.y, 4) % crops.size()]
	out[R_SEED] = hash_of(seed_value, hex.x, hex.y, 5) & 0xFFFF
	out[R_PLOTS] = 3 + int(hash_of(seed_value, hex.x, hex.y, 6) % 4)
	return out


## The recipe of one hex with the seed worked out from the map's id (for one hex; a loop uses recipe() with one seed).
static func recipe_of(map: MapData, hex: Vector2i) -> PackedInt32Array:
	return recipe(map, seed_of(map.id), hex)


## Whether a recipe shows fields at all.
static func has_fields(rec: PackedInt32Array) -> bool:
	return rec.size() == RECIPE_SIZE and rec[R_KIND] >= 0


## A digest of the recipes of every hex of the map in `hexes` (the pinned test value: the same map, the same digest).
static func digest(map: MapData, seed_value: int, hexes: Array[Vector2i]) -> String:
	var acc := PackedInt32Array()
	for hex: Vector2i in hexes:
		acc.append_array(recipe(map, seed_value, hex))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(acc.to_byte_array())
	return ctx.finish().hex_encode()
