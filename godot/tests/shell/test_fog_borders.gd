## Issue 483: the tile map draws no country border, castle-area line or unfogged strip over unexplored land. North Italy starts
## wholly discovered, so play shows no unexplored land there today; larger maps will, so the cases run on the thin fixture (Genoa
## discovered to its land sight alone). P: the same lines built without the player's discovery do cross the unknown.
extends GutTest

const SHADER := "res://shell/map/mode_overlay.gdshader"

var _g: Game = null
var _scene: MapScene = null


func before_each() -> void:
	_g = WarFixture.game()
	FogFixture.thin(_g, ArmyFixture.TAG, 0)
	Session.start_game(_g)
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()


func after_each() -> void:
	Session.end_game()


## The middles (rounded map px) of every edge between two land hexes of different owners, both discovered by `viewer`.
func _known_borders(viewer: StringName) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		for d: int in MapData.OWNED_EDGES:
			var j := StepCosts.neighbour_index(_g.map.cols, _g.map.rows, i, d)
			if j < 0 or _g.map.land[i] == 0 or _g.map.land[j] == 0 or _g.state.owner[i] == _g.state.owner[j]:
				continue
			if Knowledge.discovered(_g, viewer, hex) and Knowledge.discovered(_g, viewer, _g.map.hex_of(j)):
				out.append(Vector2i(((MapTiles.cell_centre(hex) + MapTiles.cell_centre(_g.map.hex_of(j))) / 2.0).round()))
	out.sort()
	return out


## The middles of the ink lines BorderLines gives over every chunk with `seen`.
func _inked(seen: PackedByteArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var palette := MapModes.palette(_g, false)
	for chunk: Vector2i in _chunks():
		for line: Dictionary in BorderLines.for_chunk(_g.map, _g.state.owner, chunk, palette, seen):
			if line["kind"] == "border":
				var points := line["points"] as PackedVector2Array
				out.append(Vector2i(((points[0] + points[1]) / 2.0).round()))
	out.sort()
	return out


func _chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in ceili(float(_g.map.rows) / EdgeLines.CHUNK):
		for x: int in ceili(float(_g.map.cols) / EdgeLines.CHUNK):
			out.append(Vector2i(x, y))
	return out


## The lines of the border meshes on the map now.
func _drawn_lines() -> int:
	var total := 0
	for chunk: Vector2i in _scene.view().border_chunks():
		total += (_scene.view().get_node("Borders/Borders_%d_%d" % [chunk.x, chunk.y]) as EdgeLineLayer).line_count()
	return total


func _wanted_lines() -> int:
	var total := 0
	var seen := MapModes.discovered_bytes(_g, ArmyFixture.TAG)
	for chunk: Vector2i in _chunks():
		total += BorderLines.for_chunk(_g.map, _g.state.owner, chunk, MapModes.palette(_g, false), seen).size()
	return total


func test_a_border_is_inked_only_between_two_discovered_hexes() -> void:
	var want := _known_borders(ArmyFixture.TAG)
	assert_gt(want.size(), 0, "the case: Genoa knows some border")
	assert_eq(_inked(MapModes.discovered_bytes(_g, ArmyFixture.TAG)), want)
	assert_gt(_inked(PackedByteArray()).size(), want.size(), "P: borders over the unknown")
	assert_eq(_inked(PackedByteArray()), _known_borders(&""), "with no discovery given, every border")


func test_the_scene_draws_the_players_known_borders_and_adds_them_on_discovery() -> void:
	var before := _wanted_lines()
	assert_eq(_drawn_lines(), before, "P: the scene's borders cross the unknown")
	var all: Array[Vector2i] = []
	for i: int in _g.map.hex_count():
		all.append(_g.map.hex_of(i))
	Sight.see_path(_g, ArmyFixture.TAG, all, 0)
	_scene._process(0.0)
	_scene.finish_loading()
	assert_gt(_wanted_lines(), before, "the case: more borders are known now")
	assert_eq(_drawn_lines(), _wanted_lines(), "P: a discovery that leaves the borders as they were")


func test_no_castle_area_or_line_lies_on_the_unknown() -> void:
	for c: Country in _g.countries:
		if c != null and c.tag != ArmyFixture.TAG:
			WarFixture.at_war(_g, ArmyFixture.TAG, c.tag)
	_g.version += 1
	var truth := AreaLines.area_bytes(_g, ArmyFixture.TAG)
	var unknown: Array[Vector2i] = []
	var inside := 0
	for i: int in _g.map.hex_count():
		if truth[i] == 1:
			inside += 1
			if not Knowledge.discovered(_g, ArmyFixture.TAG, _g.map.hex_of(i)):
				unknown.append(_g.map.hex_of(i))
	assert_gt(inside, 0, "the case: an enemy castle area reaches Genoa's known land")
	assert_eq(unknown, [] as Array[Vector2i])
	var loose := 0
	for chunk: Vector2i in _chunks():
		for line: Dictionary in AreaLines.for_chunk(_g, ArmyFixture.TAG, chunk):
			var points := line["points"] as PackedVector2Array
			var middle := (points[0] + points[1]) / 2.0
			for k: int in 2:
				var off := (points[1] - points[0]).orthogonal().normalized() * (8.0 if k == 0 else -8.0)
				var beside := MapModes.hex_at_px(middle + off)
				loose += 1 if _g.map.has(beside) and not Knowledge.discovered(_g, ArmyFixture.TAG, beside) else 0
	assert_eq(loose, 0, "P: a castle-area line along an undiscovered hex")


## "Show the castle area" from a known hex that a castle Genoa has not discovered holds: the camera stays on the hex.
func test_show_the_castle_area_goes_to_no_unexplored_castle() -> void:
	var hex := Army.NO_HEX
	var castle := Army.NO_HEX
	for i: int in _g.map.hex_count():
		var at := _g.map.hex_of(i)
		if castle != Army.NO_HEX or _g.map.land[i] == 0 or not Knowledge.discovered(_g, ArmyFixture.TAG, at):
			continue
		var truth := AreaLines.held_by(_g, at)["fortress"] as Vector2i
		if truth != Army.NO_HEX and not Knowledge.discovered(_g, ArmyFixture.TAG, truth):
			hex = at
			castle = truth
		for d: int in 6:
			var beside := _g.map.neighbour(at, d)
			var j := _g.map.index_of(beside)
			if castle == Army.NO_HEX and j >= 0 and _g.map.land[j] == 1 and _g.state.owner[i] != 0 \
					and Occupation.fortress_level(_g, at) == 0 and not Knowledge.discovered(_g, ArmyFixture.TAG, beside):
				_g.state.owner[j] = _g.state.owner[i]
				_g.state.main_use[j] = ImproveRules.CASTLE
				_g.state.level[j] = 3
				_g.war_cache.clear()
				_g.view_cache.clear()
				_g.version += 1
				if AreaLines.held_by(_g, at)["fortress"] == beside:
					hex = at
					castle = beside
	assert_ne(castle, Army.NO_HEX, "P: a known hex truly held by an unexplored castle")
	var app: App = autofree(App.new()) as App
	var war := WarRequests.new(app, RefCounted.new())
	war._scene = _scene
	war.show_castle_area(hex)
	assert_ne(_scene.selected, castle, "P: the unexplored castle selected")
	var shown := AreaLines.held_by(_g, hex, ArmyFixture.TAG)["fortress"] as Vector2i
	assert_eq(_scene.selected, hex if shown == Army.NO_HEX else shown)


## The tiles draw past the grid (a row's end half hex, art standing over the top row): the fog of the hex beside covers it.
func test_the_deep_fog_covers_the_rim_of_the_map() -> void:
	var grid := Vector2i(_g.map.cols, _g.map.rows)
	var notch := Vector2(20.0, MapTiles.cell_centre(Vector2i(0, 1)).y)
	assert_lt(MapModes.hex_at_px(notch).x, 0, "the case: the pixel is under no hex of the grid")
	assert_eq(MapModes.fog_hex_at(notch, grid), Vector2i(0, 1))
	assert_eq(MapModes.fog_hex_at(Vector2(52.0, -40.0), grid), Vector2i(0, 0))
	assert_eq(MapModes.fog_hex_at(MapTiles.cell_centre(Vector2i(3, 4)), grid), Vector2i(3, 4))
	var map_size := _scene.map_size()
	var quad := MapModes.overlay_rect(map_size)
	assert_true(quad.has_point(Vector2(-20.0, -20.0)) and quad.has_point(map_size + Vector2(20.0, 20.0)))
	var code := (load(SHADER) as Shader).code
	assert_string_contains(code, "clamp(ivec2(col, row), ivec2(0)")
	assert_string_contains(code, "texelFetch(discovered, beside, 0)")
