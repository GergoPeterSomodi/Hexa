## Throw-away picture driver of the map blend test (docs/design/map/map-blend-spec.md P0 a and section 9). Windowed only.
## Opens the app on north Italy with Genoa, picks the same three spots as the reference pictures (close-1, ridge-1, mid-1: the
## scoring of the reference script, so the views are the same ones) and takes the pictures of a plan:
##   --plan=a      close-1 at 200 % with the owner tint, the sight veil, the slope shade and the ground fringe switched off
##                 one at a time (and all four), to show which layer makes which hex patch (P0 a)
##   --plan=judge  close-1, ridge-1 (200 %, 100 %) and mid-1 (50 %) with map/ground_look = tiles and then blend (section 9)
##   --plan=fields a plains-heavy spot (plains-1) at 200 %, 100 %, 50 %: blend without the plain fields (FieldLayer.enabled false)
##                 and with them (true), for the fields of FieldLayer (the owner's order of 2026-12-04)
## godot --path godot -s res://tools/probes/probe_blend_shots.gd -- --plan=a --out=C:/hxr/shots/blend
extends SceneTree

const APP_SCENE_PATH := "res://shell/app/app.tscn"
const GEN := &"GEN"
const GENOA := Vector2i(8, 13)
const FRAMES_MAX := 1200
const BASE := Vector2i(1280, 720)
const FRINGE_SHADER := """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.99) { discard; }
	COLOR = c;
}
"""

var _out := ""
var _plan := "a"
var _vp: SubViewport = null
var _app: Node = null
var _session: Node = null
var _settings: Settings = null
var _spots: Dictionary = {}
var _fringe_material: ShaderMaterial = null


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--plan="):
			_plan = arg.substr(7)
		elif arg.begins_with("--ground-dir="):
			GroundTextures.override_dir = arg.substr(13)
	_run()


func _run() -> void:
	await process_frame
	_session = root.get_node_or_null("Session")
	DirAccess.make_dir_recursive_absolute(_out)
	if await _open():
		_find_spots()
		if _plan == "a":
			await _plan_a()
		elif _plan == "fields":
			await _plan_fields()
		else:
			await _plan_judge()
	_session.call("end_game")
	quit(0)


func _score(g: Game, half: Vector2, relief_mode: bool) -> Array:
	var m: MapData = g.map
	var n := m.hex_count()
	var centres: Array[Vector2] = []
	var feats: Array[int] = []
	for i: int in n:
		var hex := m.hex_of(i)
		centres.append(MapTiles.cell_centre(hex))
		var f := 0
		if m.land[i] != 0:
			f |= 128
			var c := int(m.cover[i])
			if c == 2: f |= 1
			if c == 0: f |= 2
			if int(m.relief[i]) >= 2: f |= 4
			if int(m.relief[i]) >= 4: f |= 512
			if m.place_id[i] >= 0: f |= 8
			if m.coast_mask(hex) != 0: f |= 16
			for d: int in 6:
				if m.river_on(hex, d) > 0:
					f |= 32
				var e := m.edge_index(hex, d)
				if e >= 0 and m.crest[e] > 0:
					f |= 256
		feats.append(f)
	var out: Array = []
	for i: int in n:
		if feats[i] & 128 == 0:
			continue
		var seen := 0
		var land := 0
		var tot := 0
		var hi := 0
		var cr := 0
		for j: int in n:
			var d := (centres[j] - centres[i]).abs()
			if d.x > half.x or d.y > half.y:
				continue
			tot += 1
			if feats[j] & 128 != 0:
				land += 1
			seen |= feats[j]
			if feats[j] & 512 != 0: hi += 1
			if feats[j] & 256 != 0: cr += 1
		var kinds := 0
		for b: int in [1, 2, 4, 8, 16, 32]:
			if seen & b != 0:
				kinds += 1
		var sc := 0.0
		if relief_mode:
			sc = float(hi) * 3.0 + float(cr) + float(land) * 0.1
		else:
			sc = float(kinds) * 10.0 + float(land) * 0.2 - float(tot - land) * 0.5
		out.append([sc, i, seen, kinds, hi, cr])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return out


## Plains-heavy spots: the hexes with the most farmland and grassland in the window (the fields' picture).
func _plains(g: Game, half: Vector2) -> Array:
	var m: MapData = g.map
	var out: Array = []
	for i: int in m.hex_count():
		if m.land[i] == 0 or m.cover[i] > 1:
			continue
		var c := MapTiles.cell_centre(m.hex_of(i))
		var n := 0
		for j: int in m.hex_count():
			var d := (MapTiles.cell_centre(m.hex_of(j)) - c).abs()
			if d.x <= half.x and d.y <= half.y and m.land[j] != 0 and m.cover[j] <= 1 and m.place_id[j] < 0:
				n += 1
		out.append([float(n), i, 0, 0, 0, 0])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return out


func _pick(g: Game, ranked: Array, count: int, min_dist: float, max_from_genoa: float) -> Array:
	var chosen: Array = []
	var gc := MapTiles.cell_centre(GENOA)
	for r: Array in ranked:
		var c := MapTiles.cell_centre(g.map.hex_of(int(r[1])))
		if c.distance_to(gc) > max_from_genoa:
			continue
		var ok := true
		for o: Array in chosen:
			if (o[0] as Vector2).distance_to(c) < min_dist:
				ok = false
		if ok:
			chosen.append([c, r])
		if chosen.size() >= count:
			break
	return chosen


## The spots of the reference pictures: close-1 (the first of three at 200 %), mid-1 (at 50 %), ridge-1.
func _find_spots() -> void:
	var g: Game = _session.get("game") as Game
	var rig := (_app.call("map_scene") as Node).call("camera_rig") as Node
	var zc := float(rig.call("max_zoom"))
	var half_c := Vector2(BASE) * 0.5 / zc
	var close := _pick(g, _score(g, half_c, false), 3, 700.0, 2200.0)
	_spots["close-1"] = close[0][0]
	_spots["close-2"] = close[1][0]
	var half_m := Vector2(BASE) * 0.5 / 0.5
	var mids := _pick(g, _score(g, half_m, false), 2, 1500.0, 2600.0)
	_spots["mid-1"] = mids[0][0]
	var ridge := _pick(g, _score(g, half_c, true), 1, 100.0, 4000.0)
	_spots["ridge-1"] = ridge[0][0]
	var plains := _pick(g, _plains(g, half_m), 1, 100.0, 2600.0)
	_spots["plains-1"] = plains[0][0]
	_spots["zmax"] = zc
	print("spots: ", _spots)


## One picture: the spot at the zoom, the settings of `sets` (restored afterwards), the ground fringe off when asked.
func _take(name: String, spot: String, zoom: float, sets: Dictionary = {}, fringe_off: bool = false) -> void:
	var ms := _app.call("map_scene") as Node
	var kept: Dictionary = {}
	for key: String in sets:
		kept[key] = _settings.get_value(key)
		_settings.set_value(key, sets[key])
	if fringe_off:
		_set_fringe(ms, true)
	ms.call("frame_at", _spots[spot], zoom)
	await _frames(14)
	await _shot(name, ms)
	if fringe_off:
		_set_fringe(ms, false)
	for key: String in kept:
		_settings.set_value(key, kept[key])
	await _frames(3)


func _set_fringe(ms: Node, off: bool) -> void:
	if _fringe_material == null:
		_fringe_material = ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = FRINGE_SHADER
		_fringe_material.shader = shader
	var view := ms.call("view") as TileMapView
	for layer: TileMapLayer in view.layers_of("ground"):
		layer.material = _fringe_material if off else null


func _plan_a() -> void:
	var zc := float(_spots["zmax"])
	await _take("a-0-baseline", "close-1", zc)
	await _take("a-1-no-tint", "close-1", zc, {"map/owner_tint": false})
	await _take("a-2-no-veil", "close-1", zc, {"map/sight_veil": false})
	await _take("a-3-no-shade", "close-1", zc, {"graphics/relief_shading": false})
	await _take("a-4-no-fringe", "close-1", zc, {}, true)
	await _take("a-5-all-off", "close-1", zc, {"map/owner_tint": false, "map/sight_veil": false, "graphics/relief_shading": false}, true)
	await _take("a-6-tint-veil-off", "close-1", zc, {"map/owner_tint": false, "map/sight_veil": false})
	await _take("a-7-z1-baseline", "close-1", 1.0)
	await _take("a-8-z1-all-off", "close-1", 1.0, {"map/owner_tint": false, "map/sight_veil": false, "graphics/relief_shading": false}, true)


func _plan_fields() -> void:
	_settings.set_value("map/ground_look", "blend")
	await _frames(20)
	var zc := float(_spots["zmax"])
	for on: bool in [false, true]:
		FieldLayer.enabled = on
		await _frames(10)
		var tag := "on" if on else "off"
		await _take("f-%s-plains-1-z200" % tag, "plains-1", zc)
		await _take("f-%s-plains-1-z100" % tag, "plains-1", 1.0)
		await _take("f-%s-plains-1-z50" % tag, "plains-1", 0.5)
	FieldLayer.enabled = true


func _plan_judge() -> void:
	var zc := float(_spots["zmax"])
	for look: String in ["tiles", "blend"]:
		_settings.set_value("map/ground_look", look)
		await _frames(20)
		for spot: String in ["close-1", "ridge-1"]:
			await _take("j-%s-%s-z200" % [look, spot], spot, zc)
			await _take("j-%s-%s-z100" % [look, spot], spot, 1.0)
		await _take("j-%s-mid-1-z50" % look, "mid-1", 0.5)
		await _take("j-%s-close-2-z200" % look, "close-2", zc)


func _shot(name: String, ms: Node) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	var image := _vp.get_texture().get_image()
	var ok := image != null and not image.is_empty() and image.save_png(_out.path_join(name + ".png")) == OK
	print("shot %s: %s zoom %.4f size %s" % [name, "saved" if ok else "FAILED", float(ms.call("zoom")), str(image.get_size())])


func _open() -> bool:
	_vp = SubViewport.new()
	_vp.gui_embed_subwindows = true
	_vp.size = BASE
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.gui_disable_input = false
	root.add_child(_vp)
	_app = (load(APP_SCENE_PATH) as PackedScene).instantiate()
	_app.set("settings_path", "")
	_app.set("allow_tree_quit", false)
	_app.set("pause_tree_when_modal", false)
	_app.set("skip_loading_frames", true)
	_app.set("cli_args_override", PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"]))
	_settings = Settings.new("Windows", true)
	for pair: Array in [["state/help_seen", true], ["graphics/preload_next_season", false], ["game/autosave", "off"],
			["accessibility/reduce_motion", true], ["display/ui_scale", "100"],
			["map/parchment", true], ["game/movement", "instant"], ["graphics/season_change", "instant"],
			["state/map_mode", "terrain"]]:
		_settings.set_value(str(pair[0]), pair[1])
	_app.call("set_settings_override", _settings)
	_vp.add_child(_app)
	for _i: int in FRAMES_MAX:
		await process_frame
		var ms := _app.call("map_scene") as Node
		var game := _session.get("game") as Game
		if ms != null and not bool(_app.call("is_starting")) and int((_app.call("stack") as Object).call("count")) == 0 \
				and not bool(ms.call("is_loading")) and game != null and game.player == GEN:
			ms.call("finish_loading")
			await _frames(8)
			((_app.call("hud") as Node).call("toast_host") as CanvasItem).visible = false
			return true
	print("app did not come up")
	return false


func _frames(count: int) -> void:
	for _i: int in count:
		await process_frame
