## Probe for the map pieces pilot (docs/notes/map-pieces-pilot-2026-12-04.md): one picture of the real north Italy map
## at close zoom with graphics/map_pieces_pilot on or off, centred on Genoa, Milan or the highest hex of the map.
## Run windowed (a headless run saves a blank picture), one window at a time:
##   godot --path godot -s res://tools/probes/probe_pieces_pilot.gd -- --on=1 --at=genoa --out=C:/hxr/shots/pieces
## Writes <out>/pilot-<on|off>-<at>.png. --zoom=1.5 by default. Exit 0 when the picture is saved.
## A -s script compiles before the autoloads and the shell classes exist, so the map scene, the settings and the
## session are reached by path and by call (load, root.get_node, call, get), never by name.
extends SceneTree

const ZOOM_DEFAULT := 1.5
const MAP_ID := "north_italy"
const START_SEED := 1480
const PILOT_KEY := "graphics/map_pieces_pilot"
const TOWNS := {"genoa": Vector2i(8, 13), "milan": Vector2i(9, 9)}

var _out := "C:/hxr/shots/pieces"
var _on := true
var _at := "genoa"
var _zoom := ZOOM_DEFAULT


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--on="):
			_on = arg.substr(5) == "1"
		elif arg.begins_with("--at="):
			_at = arg.substr(5)
		elif arg.begins_with("--zoom="):
			_zoom = float(arg.substr(7))
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var session: Object = root.get_node("Session")
	session.call("new_game", MAP_ID, START_SEED)
	var settings_script: GDScript = load("res://shell/app/settings.gd")
	var settings: Object = settings_script.new("Windows", false)
	settings.call("set_value", PILOT_KEY, _on)
	var packed: PackedScene = load("res://shell/map/map_scene.tscn")
	var scene: Node2D = packed.instantiate()
	scene.set("preload_next_season", false)
	scene.call("configure", settings)
	root.add_child(scene)
	while bool(scene.call("is_loading")):
		await process_frame
	var hex: Vector2i = TOWNS.get(_at, Vector2i.ZERO)
	if _at == "alps":
		hex = _highest_hex(session.get("game").map)
	scene.call("frame_at", MapTiles.cell_centre(hex), _zoom)
	for _i in 6:
		await process_frame
	var image := root.get_texture().get_image()
	var path := "%s/pilot-%s-%s.png" % [_out, "on" if _on else "off", _at]
	var ok := image.save_png(path) == OK
	print("probe_pieces_pilot: %s %s hex %s zoom %s" % [path, "saved" if ok else "FAILED", hex, _zoom])
	quit(0 if ok else 1)


## The hex of the highest ground on the map (a mountain area to look at).
func _highest_hex(map: MapData) -> Vector2i:
	var best := 0
	for i: int in map.height_m.size():
		if map.height_m[i] > map.height_m[best]:
			best = i
	return map.hex_of(best)
