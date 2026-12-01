## The UR2 pictures (recruitment-queue.md 12.2, the army token look): ONE run, one window, one app at 1280 x 720 drawn at 2x
## physical pixels. Armies of the four kinds, a mixed one (small discs), a stack of three, a 12-company army with a big count,
## foreign armies in sight, a selected one (own) and a ringed foreign one, standing round Genoa on the real map. Written:
##   ur2-simple.png   zoom 1.0 (the simple form), 1280 x 720
##   ur2-full.png     zoom 1.6 (the full form), 1280 x 720
##   ur2-far.png      zoom 0.3 (the far token), 1280 x 720
##   ur2-crop-full.png    a 2x crop round the mixed army and its neighbours (full form)
##   ur2-crop-simple.png  a 2x crop round the stack, the big army and Genoa's town icon (simple form)
## Windowed:  godot --path godot -s res://tools/ui/shot_ur2_tokens.gd -- --out=DIR
## Headless it prepares the scene and exits 0 without PNGs.
extends SceneTree

const APP_SCENE_PATH := "res://shell/app/app.tscn"
const TAG := &"GEN"
const GENOA := Vector2i(8, 13)
const W := 1280
const H := 720
const SPECS: Array[Dictionary] = [
	{"name": "infantry", "kinds": [[0, 2]]},
	{"name": "missile", "kinds": [[1, 2]]},
	{"name": "cavalry", "kinds": [[2, 2]]},
	{"name": "artillery", "kinds": [[3, 2]]},
	{"name": "mixed", "kinds": [[0, 3], [2, 1], [1, 1], [3, 1]]},
	{"name": "stack", "kinds": [[0, 1]], "armies": 3},
	{"name": "foreign_infantry", "kinds": [[0, 2]], "foreign": true},
	{"name": "foreign_cavalry", "kinds": [[2, 3]], "foreign": true},
	{"name": "foreign_mixed", "kinds": [[1, 3], [3, 1]], "foreign": true},
	{"name": "foreign_ringed", "kinds": [[3, 2]], "foreign": true, "ring": true},
]
var _out := "C:/hxr/shots"


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	_run()


func _run() -> void:
	await process_frame
	quit(await _go())


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame


func _go() -> int:
	var headless := DisplayServer.get_name() == "headless"
	DirAccess.make_dir_recursive_absolute(_out)
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H) * 2
	vp.size_2d_override = Vector2i(W, H)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var app := (load(APP_SCENE_PATH) as PackedScene).instantiate()
	app.set("settings_path", "")
	app.set("allow_tree_quit", false)
	app.set("pause_tree_when_modal", false)
	app.set("skip_loading_frames", true)
	app.set("cli_args_override", PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"]))
	var s := Settings.new("macOS", true)
	s.set_value("state/help_seen", true)
	s.set_value("map/parchment", false)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("accessibility/reduce_motion", true)
	s.set_value("display/ui_scale", "200")
	s.set_value("game/autosave", "off")
	app.call("set_settings_override", s)
	vp.add_child(app)
	await _frames(4)
	var session := root.get_node("Session")
	var g: Game = session.get("game") as Game
	var scene := app.call("map_scene") as Node
	var armies := scene.get_node("MapArmies")
	var view := scene.call("view") as Node2D
	var other := ArmyFixture.other_tag(g)
	var hexes := _land_hexes(g, 12)
	var at := {}
	var selected := -1
	# Genoa itself (a town icon on the hex centre): the big army, 12 companies of 1000 men, selected.
	var big := _make(g, TAG, GENOA, [[0, 12]], 1)[0]
	for u: Unit in big.units:
		u.men = 1000
	selected = big.id
	for i: int in SPECS.size():
		var spec := SPECS[i]
		var tag: StringName = other if bool(spec.get("foreign", false)) else TAG
		var made := _make(g, tag, hexes[i], spec["kinds"] as Array, int(spec.get("armies", 1)))
		at[spec["name"]] = hexes[i]
		if bool(spec.get("ring", false)):
			at["ring_tag"] = tag
	g.version += 1
	armies.call("sync")
	armies.call("select_army", selected)
	var quiet := load("res://tools/ui/shot_ui_m6.gd") as GDScript
	await _frames(4)
	quiet.call("_quiet", app)
	var tok: Object = armies.call("tokens")
	var ringed := tok.call("token_at", at["foreign_ringed"] as Vector2i, other) as Node
	if ringed != null:
		ringed.call("set_ring", true)
	print("ur2: own tokens %d, foreign %s" % [tok.call("token_count"), str([
		tok.call("token_at", at["foreign_infantry"] as Vector2i, other) != null,
		tok.call("token_at", at["foreign_mixed"] as Vector2i, other) != null])])
	var mixed_hex := at["mixed"] as Vector2i
	var stack_hex := at["stack"] as Vector2i
	var shots := [
		["ur2-simple", centre_between(view, hexes), 1.0],
		["ur2-full", _c(view, mixed_hex), 1.6],
		["ur2-far", _c(view, GENOA), 0.3],
	]
	for shot: Array in shots:
		scene.call("frame_at", shot[1], float(shot[2]))
		await _frames(5)
		await _save(vp, "%s.png" % shot[0], headless, Rect2i())
	# The crops (2x physical): the full form round the mixed army, the simple one round the stack and Genoa.
	scene.call("frame_at", _c(view, mixed_hex), 1.6)
	await _frames(5)
	await _save(vp, "ur2-crop-full.png", headless, _crop_around(view, mixed_hex, Vector2i(760, 560)))
	scene.call("frame_at", _c(view, stack_hex), 1.0)
	await _frames(5)
	var mid := (_c(view, stack_hex) + _c(view, GENOA)) * 0.5
	scene.call("frame_at", mid, 1.0)
	await _frames(5)
	await _save(vp, "ur2-crop-simple.png", headless, _crop_between(view, stack_hex, GENOA, Vector2i(760, 560)))
	session.call("end_game")
	return 0


static func centre_between(view: Node2D, hexes: Array[Vector2i]) -> Vector2:
	var sum := Vector2.ZERO
	for h: Vector2i in hexes:
		sum += _c(view, h)
	return sum / float(hexes.size())


## The physical rect (2x) of `size` round the token of `hex` (its body, 38 logical px above the foot).
func _crop_around(view: Node2D, hex: Vector2i, size: Vector2i) -> Rect2i:
	var px := view.get_global_transform_with_canvas() * _c(view, hex) * 2.0 + Vector2(0.0, -76.0)
	return _clamp_rect(Rect2i(Vector2i(px) - Vector2i(size.x >> 1, size.y >> 1), size))


func _crop_between(view: Node2D, a: Vector2i, b: Vector2i, size: Vector2i) -> Rect2i:
	var pa := view.get_global_transform_with_canvas() * _c(view, a) * 2.0
	var pb := view.get_global_transform_with_canvas() * _c(view, b) * 2.0
	return _clamp_rect(Rect2i(Vector2i((pa + pb) * 0.5 + Vector2(0.0, -76.0)) - Vector2i(size.x >> 1, size.y >> 1), size))


static func _clamp_rect(r: Rect2i) -> Rect2i:
	r.position.x = clampi(r.position.x, 0, W * 2 - r.size.x)
	r.position.y = clampi(r.position.y, 0, H * 2 - r.size.y)
	return r


func _save(vp: SubViewport, file: String, headless: bool, crop: Rect2i) -> void:
	if headless:
		return
	var img := vp.get_texture().get_image()
	if crop.size != Vector2i.ZERO:
		img = img.get_region(crop)
	else:
		img.resize(W, H, Image.INTERPOLATE_LANCZOS)
	var path := _out.path_join(file)
	print("ur2: %s %s" % [path, "saved" if img.save_png(path) == OK else "FAILED"])


## Armies of `tag` on `hex`: one per entry of `count` for a stack, each holding the (kind, companies) pairs.
static func _make(g: Game, tag: StringName, hex: Vector2i, kinds: Array, count: int) -> Array[Army]:
	var out: Array[Army] = []
	for _n: int in count:
		var a := Armies.create(g, tag, hex, "Army")
		for pair: Array in kinds:
			Armies.add_units(g, a, int(pair[0]), int(pair[1]), g.turn - 1, hex)
		Armies.set_points(g, a, Allowance.full(g, a))
		out.append(a)
	return out


## The first `n` land hexes round Genoa (not Genoa), nearest first, on the player's own land so that they are in sight.
static func _land_hexes(g: Game, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen := {GENOA: true}
	var frontier: Array[Vector2i] = [GENOA]
	while out.size() < n and not frontier.is_empty():
		var next: Array[Vector2i] = []
		for hex: Vector2i in frontier:
			for d: int in 6:
				var beside := ImproveRules.neighbour(hex, d)
				if seen.has(beside) or not g.map.has(beside) or not g.map.is_land(beside):
					continue
				seen[beside] = true
				next.append(beside)
				if out.size() < n and Knowledge.sees(g, TAG, beside):
					out.append(beside)
		frontier = next
	return out


static func _c(view: Node2D, hex: Vector2i) -> Vector2:
	return view.call("centre_of", hex) as Vector2
