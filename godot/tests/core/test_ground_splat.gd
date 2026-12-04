## The ground of the blended close map, as numbers (docs/design/map/map-blend-spec.md 3.3, 3.6): GroundSplat's weights over
## hand-made cover bytes. The weights add up to 1, the middle of every hex is its own cover alone, a border is the same from
## both sides (the weights are smooth across it), two hexes of one cover leave no border, a sea or unknown hex pulls nothing,
## the wobble is the same on every run, and a patch of weights is pinned by a digest. Each check returns what is wrong as a
## list that is asserted once.
extends GutTest

const COLS := 10
const ROWS := 8
const GRASS := 1
const ROCK := 4
const SNOW := 5
## The pinned digest of weight_rows(fixture, Rect2i(0, 0, 400, 300), 10): a change of the rule (the pull, the wobble, the
## noise or the constants) changes it, and the shader must change with it.
const WEIGHT_DIGEST := "9503949631d0d32aedba3994eb47d1ece7bbc0c9c6ce94b6e7ef252673fb5564"


## Grass on the left, rock on the right, a sea column on the far right, and one unknown hex among the grass.
func _fixture() -> PackedByteArray:
	var covers := PackedByteArray()
	covers.resize(COLS * ROWS)
	for row: int in ROWS:
		for col: int in COLS:
			covers[row * COLS + col] = GRASS if col < 5 else ROCK
		covers[row * COLS + COLS - 1] = GroundSplat.SEA
	covers[3 * COLS + 2] = GroundSplat.UNKNOWN
	covers[5 * COLS + 7] = SNOW
	return covers


func _sum(w: PackedFloat32Array) -> float:
	var total := 0.0
	for v: float in w:
		total += v
	return total


func _hexes(covers: PackedByteArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for row: int in range(1, ROWS - 1):
		for col: int in range(1, COLS - 1):
			if covers[row * COLS + col] < GroundSplat.COVERS:
				out.append(Vector2i(col, row))
	return out


func test_neighbour_is_the_hex_grids() -> void:
	var map := MapData.new()
	map.allocate(COLS, ROWS)
	var bad: Array[String] = []
	for row: int in ROWS:
		for col: int in COLS:
			for d: int in 6:
				var want := map.neighbour(Vector2i(col, row), d)
				if GroundSplat.neighbour(Vector2i(col, row), d) != want:
					bad.append("(%d,%d) direction %d: %s, not %s" % [col, row, d, GroundSplat.neighbour(Vector2i(col, row), d), want])
	assert_eq(bad, [] as Array[String], "GroundSplat.neighbour is HexGrid's")


func test_weights_add_up_to_one_on_known_land() -> void:
	var covers := _fixture()
	var bad: Array[String] = []
	var checked := 0
	for y: int in range(60, 560, 11):
		for x: int in range(40, 1000, 11):
			var px := Vector2(float(x), float(y))
			var w := GroundSplat.weights_at(covers, COLS, ROWS, px)
			var own := GroundSplat.cover_at(covers, COLS, ROWS, MapModes.hex_at_px(px))
			if own >= GroundSplat.COVERS:
				if _sum(w) != 0.0:
					bad.append("%s: no ground here, but the weights sum %f" % [px, _sum(w)])
				continue
			checked += 1
			if absf(_sum(w) - 1.0) > 0.0001:
				bad.append("%s: the weights sum %f" % [px, _sum(w)])
	assert_gt(checked, 800, "the sweep covered land")
	assert_eq(bad, [] as Array[String], "the weights add up to 1 on known land and are all 0 elsewhere")


func test_the_middle_of_every_hex_is_its_own_cover() -> void:
	var covers := _fixture()
	var bad: Array[String] = []
	for hex: Vector2i in _hexes(covers):
		var own := int(covers[hex.y * COLS + hex.x])
		for offset: Vector2 in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 5), Vector2(0, -5)]:
			var w := GroundSplat.weights_at(covers, COLS, ROWS, MapTiles.cell_centre(hex) + offset)
			if absf(w[own] - 1.0) > 0.0001:
				bad.append("%s %s: weight of its own cover %f" % [hex, offset, w[own]])
	assert_eq(bad, [] as Array[String], "within 6 px of its middle a hex is pure")


func test_a_border_is_one_half_and_smooth_from_both_sides() -> void:
	var covers := _fixture()
	var bad: Array[String] = []
	var halves := 0
	# Grass at column 4, rock at column 5 on every row: the middle of that edge is an even mix, whichever hex it is reached from.
	for row: int in range(1, ROWS - 1):
		var a := MapTiles.cell_centre(Vector2i(4, row))
		var b := MapTiles.cell_centre(Vector2i(5, row))
		var w := GroundSplat.weights_at(covers, COLS, ROWS, (a + b) * 0.5)
		if w[GRASS] > 0.1 and w[ROCK] > 0.1:
			halves += 1
		# smooth across the border: a point a pixel to either side is nearly the same mix
		for step: float in [-1.0, 1.0]:
			var near := GroundSplat.weights_at(covers, COLS, ROWS, (a + b) * 0.5 + Vector2(step, 0.0))
			for c: int in GroundSplat.COVERS:
				if absf(near[c] - w[c]) > 0.12:
					bad.append("row %d, %f px aside: cover %d jumps %f" % [row, step, c, absf(near[c] - w[c])])
	assert_gt(halves, 3, "the sweep met real mixes on the grass and rock border")
	assert_eq(bad, [] as Array[String], "no step at a border")


func test_the_weights_are_smooth_everywhere_on_land() -> void:
	var covers := _fixture()
	var worst := 0.0
	var at := Vector2.ZERO
	for y: int in range(80, 500, 7):
		for x: int in range(60, 880, 7):
			var p := Vector2(float(x), float(y))
			if GroundSplat.cover_at(covers, COLS, ROWS, MapModes.hex_at_px(p)) >= GroundSplat.COVERS \
					or GroundSplat.cover_at(covers, COLS, ROWS, MapModes.hex_at_px(p + Vector2(1, 0))) >= GroundSplat.COVERS:
				continue
			var w0 := GroundSplat.weights_at(covers, COLS, ROWS, p)
			var w1 := GroundSplat.weights_at(covers, COLS, ROWS, p + Vector2(1, 0))
			for c: int in GroundSplat.COVERS:
				if absf(w0[c] - w1[c]) > worst:
					worst = absf(w0[c] - w1[c])
					at = p
	assert_lt(worst, 0.12, "a pixel's step moves a weight by little (worst at %s)" % at)


func test_two_hexes_of_one_cover_leave_no_border() -> void:
	var covers := _fixture()
	var bad: Array[String] = []
	for row: int in range(1, ROWS - 1):
		for col: int in range(0, 3):
			if covers[row * COLS + col] != GRASS or covers[row * COLS + col + 1] != GRASS:
				continue
			var mid := (MapTiles.cell_centre(Vector2i(col, row)) + MapTiles.cell_centre(Vector2i(col + 1, row))) * 0.5
			var w := GroundSplat.weights_at(covers, COLS, ROWS, mid)
			if absf(w[GRASS] - 1.0) > 0.0001:
				bad.append("(%d,%d)|(%d,%d): grass %f" % [col, row, col + 1, row, w[GRASS]])
	assert_eq(bad, [] as Array[String], "the border of two grass hexes is all grass")


func test_sea_and_unknown_hexes_pull_nothing() -> void:
	var covers := _fixture()
	var bad: Array[String] = []
	# On the border of a known hex with the unknown one (2,3) the known hex is still all its own cover: the unknown hex pulls nothing.
	var unknown := Vector2i(2, 3)
	for d: int in 6:
		var near := GroundSplat.neighbour(unknown, d)
		if int(covers[near.y * COLS + near.x]) >= GroundSplat.COVERS:
			continue
		var mid := (MapTiles.cell_centre(unknown) + MapTiles.cell_centre(near)) * 0.5
		var toward := mid + (MapTiles.cell_centre(near) - MapTiles.cell_centre(unknown)).normalized() * 1.0
		var w := GroundSplat.weights_at(covers, COLS, ROWS, toward)
		if absf(_sum(w) - 1.0) > 0.0001 or w[int(covers[near.y * COLS + near.x])] < 0.9999:
			bad.append("beside the unknown hex, direction %d: %s" % [d, w])
	# The land beside the sea column keeps its own cover to the shore.
	for row: int in range(1, ROWS - 1):
		var land := Vector2i(COLS - 2, row)
		var edge := MapTiles.cell_centre(land) + Vector2(40.0, 0.0)
		var w := GroundSplat.weights_at(covers, COLS, ROWS, edge)
		if _sum(w) > 0.0 and w[int(covers[land.y * COLS + land.x])] < 0.9999 and covers[land.y * COLS + land.x] != SNOW:
			bad.append("shore of %s: %s" % [land, w])
	assert_eq(bad, [] as Array[String], "an unknown or sea hex shows nothing on its neighbour")


func test_the_wobble_is_stable_and_bounded() -> void:
	var worst := 0.0
	var unstable := 0
	for y: int in range(-300, 900, 37):
		for x: int in range(-300, 1300, 41):
			var p := Vector2(float(x), float(y))
			var first := GroundSplat.warp(p)
			unstable += int(GroundSplat.warp(p) != first)
			worst = maxf(worst, maxf(absf(first.x), absf(first.y)))
	assert_eq(unstable, 0, "the same point moves the same way every time")
	assert_lte(worst, GroundSplat.WARP_PX, "no point moves more than WARP_PX along an axis")
	assert_gt(worst, GroundSplat.WARP_PX * 0.6, "and the noise does reach its range")
	var outside := 0
	for salt: int in [0, GroundSplat.SALT_Y]:
		for k: int in 500:
			var n := GroundSplat.noise(Vector2(float(k) * 13.7, float(k) * -9.1), salt)
			outside += int(n < 0.0 or n >= 1.0)
	assert_eq(outside, 0, "the noise is in [0, 1)")


func test_a_patch_of_weights_is_pinned() -> void:
	var covers := _fixture()
	var rows_a := GroundSplat.weight_rows(covers, COLS, ROWS, Rect2i(0, 0, 400, 300), 10)
	var rows_b := GroundSplat.weight_rows(covers, COLS, ROWS, Rect2i(0, 0, 400, 300), 10)
	assert_eq(rows_a.size(), 40 * 30 * GroundSplat.COVERS, "8 bytes a sample")
	assert_eq(rows_a, rows_b, "the same patch twice is the same bytes")
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(rows_a)
	var digest := ctx.finish().hex_encode()
	assert_eq(digest, WEIGHT_DIGEST, "the digest of the pinned patch (update it on purpose, with the shader)")


func test_tone_follows_height_and_is_zero_without_a_known_land_hex() -> void:
	assert_eq(GroundSplat.tone_of(0), 0)
	assert_eq(GroundSplat.tone_of(850), 191, "the pale limit of the green bands")
	assert_eq(GroundSplat.tone_of(1800), 255)
	var falls := 0
	var last := -1
	for h: int in range(-50, 2500, 25):
		var t := GroundSplat.tone_of(h)
		falls += int(t < last)
		last = t
	assert_eq(falls, 0, "tone never falls as the ground rises")
	var covers := _fixture()
	var tones := PackedByteArray()
	tones.resize(COLS * ROWS)
	tones.fill(100)
	assert_eq(GroundSplat.tone_at(covers, tones, COLS, ROWS, MapTiles.cell_centre(Vector2i(8, 2)) + Vector2(60.0, 0.0)), 0.0, "no ground, no tone")
	assert_almost_eq(GroundSplat.tone_at(covers, tones, COLS, ROWS, MapTiles.cell_centre(Vector2i(3, 3))), 100.0, 0.001, "an even tone stays")
