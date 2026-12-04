## The fog proofs of the blended ground (docs/design/map/map-blend-spec.md section 7, F1; 3.6): on FogFixture.thin, what the
## viewer has not discovered cannot reach a byte of GroundSplat. Copy B changes every undiscovered hex of the map (its cover,
## its height, its place, its land) and the viewer's cover bytes, tone bytes and weights must not move by one byte; a hex that
## is discovered moves them. Each planted case (P) feeds a check what a leaking view would give, and the check must report it.
## Each check returns what is wrong as a list that is asserted once.
extends GutTest

const GEN := &"GEN"
## A sample every this many map px: the weights of the whole map, row by row.
const STEP := 17
## How far (map px) the weight of a hex can reach: the pull radius, the wobble and a margin.
const REACH := 52.0 + GroundSplat.BLEND_PX + GroundSplat.WARP_PX * 1.5 + 12.0


## A thin game: Genoa discovered its land sight and a ring of two hexes, the rest of the map is dark.
func _game() -> Game:
	var g := EconomyFixture.game(GEN)
	FogFixture.thin(g, GEN, 2)
	g.player = GEN
	return g


## The game's map as a copy of its own: Packed arrays are shared by a Resource.duplicate(), so the arrays a test writes are copied.
func _own_map(g: Game) -> MapData:
	var m := g.map.duplicate() as MapData
	m.land = m.land.duplicate()
	m.cover = m.cover.duplicate()
	m.height_m = m.height_m.duplicate()
	m.place_id = m.place_id.duplicate()
	return m


## A copy of the game whose undiscovered hexes hold other things: every cover moved on, the land 900 m higher, the places and
## the levels changed, and a sea hex made land. The map is a copy (the shared one is never written). Returns how many hexes.
func _changed(g: Game, known: PackedByteArray) -> Game:
	var b := _game()
	b.map = _own_map(g)
	var changed := 0
	for i: int in b.map.hex_count():
		if known[i] != 0:
			continue
		changed += 1
		if b.map.land[i] != 0:
			b.map.cover[i] = (int(b.map.cover[i]) + 3) % GroundSplat.COVERS
			b.map.height_m[i] += 900
		else:
			b.map.land[i] = 1
			b.map.cover[i] = 4
			b.map.height_m[i] = 1500
		b.map.place_id[i] = 7
		b.state.level[i] = 3
	assert_gt(changed, 200, "most of the map is dark on the thin fixture")
	return b


## What differs between two games for one viewer, by the view `cover_fn` (Callable(game) -> PackedByteArray): a list.
func _differences(a: Game, b: Game, cover_fn: Callable) -> Array[String]:
	var out: Array[String] = []
	var bytes_a := cover_fn.call(a) as PackedByteArray
	var bytes_b := cover_fn.call(b) as PackedByteArray
	if bytes_a != bytes_b:
		var count := 0
		for i: int in bytes_a.size():
			count += int(bytes_a[i] != bytes_b[i])
		out.append("%d cover bytes differ" % count)
	var tones_a := GroundSplat.tone_bytes(a, GEN)
	if tones_a != GroundSplat.tone_bytes(b, GEN):
		out.append("tone bytes differ")
	var size := Vector2i(int((float(a.map.cols) + 0.5) * 104.0), int(float(a.map.rows) * 76.5 + 102.0 - 76.5))
	var rows_a := GroundSplat.weight_rows(bytes_a, a.map.cols, a.map.rows, Rect2i(Vector2i.ZERO, size), STEP)
	var rows_b := GroundSplat.weight_rows(bytes_b, b.map.cols, b.map.rows, Rect2i(Vector2i.ZERO, size), STEP)
	if rows_a != rows_b:
		out.append("weights differ")
	return out


func _splat(g: Game) -> PackedByteArray:
	return GroundSplat.cover_bytes(g, GEN)


## The leak: the cover of every hex, unmasked (what a view that forgot the fog would give).
func _leaky(g: Game) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(g.map.hex_count())
	for i: int in out.size():
		out[i] = g.map.cover[i] if g.map.land[i] != 0 else GroundSplat.SEA
	return out


func test_cover_bytes_hide_every_undiscovered_hex() -> void:
	var g := _game()
	var known := MapModes.discovered_bytes(g, GEN)
	var covers := _splat(g)
	var bad: Array[String] = []
	var dark := 0
	var lit := 0
	for i: int in covers.size():
		if known[i] == 0:
			dark += 1
			if covers[i] != GroundSplat.UNKNOWN:
				bad.append("hex %d is not discovered but shows %d" % [i, covers[i]])
		else:
			lit += 1
			var want := g.map.cover[i] if g.map.land[i] != 0 else GroundSplat.SEA
			if covers[i] != want:
				bad.append("hex %d: %d, not %d" % [i, covers[i], want])
	assert_gt(dark, 200, "there is dark land")
	assert_gt(lit, 20, "and known land")
	assert_eq(bad, [] as Array[String], "an undiscovered hex is UNKNOWN and a known one its own cover")


func test_changing_every_undiscovered_hex_moves_no_byte_for_the_viewer() -> void:
	var a := _game()
	var known := MapModes.discovered_bytes(a, GEN)
	var b := _changed(a, known)
	assert_eq(MapModes.discovered_bytes(b, GEN), known, "the change does not touch what the viewer has discovered")
	assert_eq(_differences(a, b, _splat), [] as Array[String], "cover, tone and weights read the same on both copies")


func test_a_planted_leak_is_reported() -> void:
	var a := _game()
	var b := _changed(a, MapModes.discovered_bytes(a, GEN))
	var found := _differences(a, b, _leaky)
	assert_false(found.is_empty(), "a view that gives the real covers of dark hexes is caught")
	assert_true(found.any(func(line: String) -> bool: return line.contains("cover bytes")), "by its bytes")
	assert_true(found.any(func(line: String) -> bool: return line.contains("weights")), "and by its weights")


func test_the_check_is_not_vacuous_a_known_hex_does_move_the_viewers_bytes() -> void:
	var a := _game()
	var known := MapModes.discovered_bytes(a, GEN)
	var b := _game()
	b.map = _own_map(a)
	var changed := -1
	for i: int in b.map.hex_count():
		if known[i] != 0 and b.map.land[i] != 0:
			b.map.cover[i] = (int(b.map.cover[i]) + 3) % GroundSplat.COVERS
			b.map.height_m[i] += 900
			changed = i
			break
	assert_ne(changed, -1, "the viewer knows some land")
	assert_eq(_differences(a, b, _splat).size(), 3, "its cover, tone and weights all read differently")


## Discovering one more hex changes only it (the bytes) and the pixels within REACH of it (the weights).
func test_discovering_a_hex_changes_only_it_and_its_neighbourhood() -> void:
	var a := _game()
	var known := MapModes.discovered_bytes(a, GEN)
	var hidden := -1
	for i: int in a.map.hex_count():  # a dark land hex with a known neighbour
		if known[i] != 0 or a.map.land[i] == 0:
			continue
		for d: int in 6:
			var j := a.map.index_of(a.map.neighbour(a.map.hex_of(i), d))
			if j >= 0 and known[j] != 0 and a.map.land[j] != 0:
				hidden = i
		if hidden != -1:
			break
	assert_ne(hidden, -1, "a dark land hex touches known land")
	var before := _splat(a).duplicate()
	var c := Countries.by_tag(a, GEN)
	c.explored[hidden >> 3] = c.explored[hidden >> 3] | (1 << (hidden & 7))
	a.sight.clear()
	Sight.refresh(a)
	a.version += 1
	var after := _splat(a)
	var moved: Array[int] = []
	for i: int in after.size():
		if after[i] != before[i]:
			moved.append(i)
	assert_eq(moved, [hidden] as Array[int], "one hex gained its cover, no other byte moved")
	var centre := MapTiles.cell_centre(a.map.hex_of(hidden))
	var far := 0
	var near := 0
	for y: int in range(int(centre.y - 400.0), int(centre.y + 400.0), STEP):
		for x: int in range(int(centre.x - 400.0), int(centre.x + 400.0), STEP):
			var p := Vector2(float(x), float(y))
			var w0 := GroundSplat.weights_at(before, a.map.cols, a.map.rows, p)
			var w1 := GroundSplat.weights_at(after, a.map.cols, a.map.rows, p)
			if w0 != w1:
				if p.distance_to(centre) > REACH + 60.0:
					far += 1
				else:
					near += 1
	assert_eq(far, 0, "no weight changed beyond the reach of the new hex")
	assert_gt(near, 0, "and some did change near it")
