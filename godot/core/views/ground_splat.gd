## The ground of the blended close map (docs/design/map/map-blend-spec.md section 3): how much of each cover shows at one
## point of the map, worked out from one byte a hex, and the two byte arrays the ground shader reads. Pure core/views/ code:
## no nodes, no engine calls, no luck (whole-number hashes of lattice points, the same as ParchmentShape.hash01, so the
## shader can do the same sum). The fog is masked here, on bytes: a hex the viewer has not discovered is UNKNOWN in
## cover_bytes and tone_bytes whatever it holds, so nothing of it can reach a pixel (spec section 7, F1).
##
## For a point p of the map (map px):
##   1. p' = p + warp(p): value noise moves the point, so the borders are uneven;
##   2. the hexes near p' are the one that holds it and its six neighbours; each pulls by (1 - (d / R)^2)^2 inside R = 52 +
##      BLEND_PX (d: the distance to its centre with the squash of the cell taken out); within 52 - BLEND_PX of its middle a
##      hex is pure;
##   3. the pulls are added by cover and divided to sum 1. A sea, unknown or off-map hex pulls nothing (so the land does not
##      fade into the sea and an unknown hex shows nothing); a point whose own hex is not known land has no ground (all 0).
## The shader mirrors this (shell/mapview/ground_blend.gdshader, ground_noise.gdshaderinc) and takes the constants from here.
class_name GroundSplat
extends RefCounted

const COVERS := 8
## The cover byte of a sea hex, and of a hex the viewer has not discovered (never its real cover).
const SEA := 253
const UNKNOWN := 254
## A neighbour starts to show this far (map px) before the border; at the border it has half the say.
const BLEND_PX := 26.0
## The most a point moves (map px a side) and the wavelength of the noise that moves it.
const WARP_PX := 14.0
const WARP_WAVE_PX := 90.0
## How much of the strongest cover's weight a weaker one may lack and still show (the shader's grain step).
const EDGE_SOFT := 0.2
## The half width of a hex (flat to flat 104) and the factor that takes the cell's squash out of a distance in y.
const INRADIUS := 52.0
const UNSQUASH := 1.1773
## The salt of the second noise (a lattice shift, so the two moves do not follow each other).
const SALT_Y := 4099
const _EVEN_OFFSETS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const _ODD_OFFSETS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 1)]


## One byte a hex: the cover 0 to 7, SEA for water, UNKNOWN where the viewer has not discovered the hex. Kept until the
## viewer's discovery moves (MapModes.discovered_key) or the map changes.
static func cover_bytes(game: Game, viewer: StringName) -> PackedByteArray:
	if game == null or game.map == null:
		return PackedByteArray()
	var key := MapModes.discovered_key(game, viewer)
	return game.view_cache.pinned(&"ground_cover", key, func() -> PackedByteArray: return _make_cover(game, viewer)) as PackedByteArray


## One byte a hex: the height tone 0 to 255 (the green covers go paler to 191 at 850 m, above it the stone comes in), 0 for
## sea and for an unknown hex.
static func tone_bytes(game: Game, viewer: StringName) -> PackedByteArray:
	if game == null or game.map == null:
		return PackedByteArray()
	var key := MapModes.discovered_key(game, viewer)
	return game.view_cache.pinned(&"ground_tone", key, func() -> PackedByteArray: return _make_tone(game, viewer)) as PackedByteArray


static func _make_cover(game: Game, viewer: StringName) -> PackedByteArray:
	var map := game.map
	var known := MapModes.discovered_bytes(game, viewer)
	var n := map.hex_count()
	var out := PackedByteArray()
	out.resize(n)
	for i: int in n:
		if known[i] == 0:
			out[i] = UNKNOWN
		elif map.land[i] == 0 or map.cover[i] >= COVERS:
			out[i] = SEA
		else:
			out[i] = map.cover[i]
	return out


static func _make_tone(game: Game, viewer: StringName) -> PackedByteArray:
	var map := game.map
	var known := MapModes.discovered_bytes(game, viewer)
	var n := map.hex_count()
	var out := PackedByteArray()
	out.resize(n)
	for i: int in n:
		if known[i] != 0 and map.land[i] != 0:
			out[i] = tone_of(map.height_m[i])
	return out


## The tone byte of a height (m): 0 to 191 from 100 to 850 m (today's bands 0 to 3), 191 to 255 from 1500 to 1800 m.
static func tone_of(height_m: int) -> int:
	var low := smoothstep(100.0, 850.0, float(height_m))
	var high := smoothstep(1500.0, 1800.0, float(height_m))
	return clampi(roundi(191.0 * low + 64.0 * high), 0, 255)


## A smooth number in [0, 1) at a point: value noise of wavelength WARP_WAVE_PX on whole-number hashes of lattice points.
static func noise(px: Vector2, salt: int) -> float:
	var g := px / WARP_WAVE_PX
	var ix := floori(g.x)
	var iy := floori(g.y)
	var fx := g.x - float(ix)
	var fy := g.y - float(iy)
	var sx := fx * fx * (3.0 - 2.0 * fx)
	var sy := fy * fy * (3.0 - 2.0 * fy)
	var v00 := ParchmentShape.hash01(ix + salt, iy)
	var v10 := ParchmentShape.hash01(ix + 1 + salt, iy)
	var v01 := ParchmentShape.hash01(ix + salt, iy + 1)
	var v11 := ParchmentShape.hash01(ix + 1 + salt, iy + 1)
	return lerpf(lerpf(v00, v10, sx), lerpf(v01, v11, sx), sy)


## Where the borders really lie: the point moved by up to WARP_PX along each axis.
static func warp(px: Vector2) -> Vector2:
	return Vector2((noise(px, 0) * 2.0 - 1.0) * WARP_PX, (noise(px, SALT_Y) * 2.0 - 1.0) * WARP_PX)


## The neighbour of a hex in direction d (0 E, 1 NE, 2 NW, 3 W, 4 SW, 5 SE): HexGrid's, with the odd rows shifted right.
static func neighbour(hex: Vector2i, d: int) -> Vector2i:
	return hex + (_ODD_OFFSETS[d] if (hex.y & 1) == 1 else _EVEN_OFFSETS[d])


## The pull of a hex whose middle is `dist` (map px, squash taken out) from the point.
static func pull(dist: float) -> float:
	var r := INRADIUS + BLEND_PX
	if dist >= r:
		return 0.0
	var t := 1.0 - (dist / r) * (dist / r)
	return t * t


## The cover byte at a hex of the grid; UNKNOWN past it.
static func cover_at(covers: PackedByteArray, cols: int, rows: int, hex: Vector2i) -> int:
	if hex.x < 0 or hex.y < 0 or hex.x >= cols or hex.y >= rows:
		return UNKNOWN
	return covers[hex.y * cols + hex.x]


## The weight of each of the 8 covers at a point of the map: they add up to 1, or all 0 where the point's own hex is not known
## land (sea, unknown, off the map: no ground).
static func weights_at(covers: PackedByteArray, cols: int, rows: int, px: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(COVERS)
	if cover_at(covers, cols, rows, MapModes.hex_at_px(px)) >= COVERS:
		return out
	var moved := px + warp(px)
	var at := MapModes.hex_at_px(moved)
	var total := 0.0
	for k: int in 7:
		var hex := at if k == 0 else neighbour(at, k - 1)
		var cover := cover_at(covers, cols, rows, hex)
		if cover >= COVERS:
			continue
		var centre := MapTiles.cell_centre(hex)
		var delta := moved - centre
		var w := pull(Vector2(delta.x, delta.y * UNSQUASH).length())
		out[cover] += w
		total += w
	if total <= 0.0:  # cannot happen (the point's own hex is near); the point's own hex, whole
		out[cover_at(covers, cols, rows, MapModes.hex_at_px(px))] = 1.0
		return out
	for c: int in COVERS:
		out[c] /= total
	return out


## The blended tone (0 to 255, as a float) at a point: the same pulls, over the known land hexes only.
static func tone_at(covers: PackedByteArray, tones: PackedByteArray, cols: int, rows: int, px: Vector2) -> float:
	if cover_at(covers, cols, rows, MapModes.hex_at_px(px)) >= COVERS:
		return 0.0
	var moved := px + warp(px)
	var at := MapModes.hex_at_px(moved)
	var total := 0.0
	var sum := 0.0
	for k: int in 7:
		var hex := at if k == 0 else neighbour(at, k - 1)
		if cover_at(covers, cols, rows, hex) >= COVERS:
			continue
		var delta := moved - MapTiles.cell_centre(hex)
		var w := pull(Vector2(delta.x, delta.y * UNSQUASH).length())
		sum += w * float(tones[hex.y * cols + hex.x])
		total += w
	return sum / total if total > 0.0 else 0.0


## The weights of a patch of the map as bytes: one sample every `step` map px over `rect` (map px; x then y), taken at the
## middle of the pixel whose corner it is, 8 bytes a sample (round(weight * 255)), row by row. What the tests and the
## picture check (tools/map/probe_ground_blend.gd, the shader against core) read.
static func weight_rows(covers: PackedByteArray, cols: int, rows: int, rect: Rect2i, step: int) -> PackedByteArray:
	var out := PackedByteArray()
	var y := rect.position.y
	while y < rect.end.y:
		var x := rect.position.x
		while x < rect.end.x:
			var w := weights_at(covers, cols, rows, Vector2(float(x) + 0.5, float(y) + 0.5))
			for c: int in COVERS:
				out.append(roundi(w[c] * 255.0))
			x += step
		y += step
	return out
