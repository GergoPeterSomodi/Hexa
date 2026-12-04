## Picture driver of the mountains (docs/design/map/map-art-standard.md; the owner's order of 2026-12-04). Windowed only.
## Opens the app on north Italy and takes a ridge spot (the spot with the most crest hexes in view) at 200 %, 100 % and 50 %, twice:
## with map/ground_look = tiles (the tile relief, today's look) and with blend (MountainLayer drawn in code, the tile relief hidden).
##   godot --path godot -s res://tools/probes/probe_mountain_shots.gd -- --out=C:/hxr/shots/mountains
extends SceneTree

const APP_SCENE_PATH := "res://shell/app/app.tscn"
const GEN := &"GEN"
const FRAMES_MAX := 1200
const BASE := Vector2i(1280, 720)

var _out := ""
var _vp: SubViewport = null
var _app: Node = null
var _session: Node = null
var _settings: Settings = null
var _spot := Vector2.ZERO
var _zmax := 1.0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run()


func _run() -> void:
	await process_frame
	_session = root.get_node_or_null("Session")
	DirAccess.make_dir_recursive_absolute(_out)
	if await _open():
		_find_spot()
		for look: String in ["tiles", "blend"]:
			print("look %s" % look)
			_settings.set_value("map/ground_look", look)
			await _frames(24)
			print("look set")
			for zoom: float in [_zmax, 1.0, 0.5]:
				await _take("%s-z%d" % [look, roundi(zoom * 100.0)], zoom)
	_session.call("end_game")
	quit(0)


## The spot with the most crest hexes (relief 4 and up, with a crest edge) inside the half of the view at 200 %.
func _find_spot() -> void:
	var g: Game = _session.get("game") as Game
	var m: MapData = g.map
	var ms := _app.call("map_scene") as Node
	var rig := ms.call("camera_rig") as Node
	_zmax = float(rig.call("max_zoom"))
	var half := Vector2(BASE) * 0.5 / _zmax
	var crest: Array[Vector2] = []
	for i: int in m.hex_count():
		var hex := m.hex_of(i)
		if m.land[i] != 0 and m.relief[i] >= 4 and not MountainLook.crest_dirs(m, hex).is_empty():
			crest.append(MapTiles.cell_centre(hex))
	var best := -1
	for c: Vector2 in crest:
		var n := 0
		for d: Vector2 in crest:
			if absf(d.x - c.x) <= half.x and absf(d.y - c.y) <= half.y:
				n += 1
		if n > best:
			best = n
			_spot = c
	print("spot %s with %d crest hexes in view, zoom 200 %% is %.3f" % [str(_spot), best, _zmax])


func _take(name: String, zoom: float) -> void:
	var ms := _app.call("map_scene") as Node
	ms.call("frame_at", _spot, zoom)
	await _frames(16)
	await _shot(name, ms)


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
			["map/parchment", false], ["game/movement", "instant"], ["graphics/season_change", "instant"],
			["state/map_mode", "terrain"], ["map/ground_look", "tiles"]]:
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
