## The shader against core (docs/design/map/map-blend-spec.md 3.6, the `gpu` class: windowed only, headless prints SKIP). Draws a
## hand-made fixture with GroundBlend.set_debug_weights (the weights as colours: debug colour k times weight k) into a viewport,
## reads the picture back and compares every sampled pixel with GroundSplat.weight_rows (the same colours worked out from the
## bytes): 3 steps of 255 are allowed. A pixel the shader leaves clear must be a pixel core gives no ground (a few edge pixels
## may differ by a float's width). Planted fault (--plant: the shader's blend radius is 40 px, not core's 26; must FAIL):
##   godot --path godot -s res://tools/map/probe_ground_blend.gd [-- --plant] [--out-dir=DIR]
extends SceneTree

const COLS := 10
const ROWS := 8
const STEP := 3
const TOLERANCE := 3.0 / 255.0
const MAX_EDGE_MISMATCH := 0.005

var _plant := false
var _out_dir := ""


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--plant":
			_plant = true
		elif arg.begins_with("--out-dir="):
			_out_dir = arg.substr(10)
	_run()


func _fixture() -> PackedByteArray:
	var covers := PackedByteArray()
	covers.resize(COLS * ROWS)
	for row: int in ROWS:
		for col: int in COLS:
			covers[row * COLS + col] = (col + 2 * row) % 3 if col < 5 else 4 + (col + row) % 3
		covers[row * COLS + COLS - 1] = GroundSplat.SEA
	covers[3 * COLS + 2] = GroundSplat.UNKNOWN
	covers[5 * COLS + 6] = GroundSplat.UNKNOWN
	covers[2 * COLS + 8] = GroundSplat.SEA
	return covers


func _run() -> void:
	await process_frame
	var headless := DisplayServer.get_name() == "headless"
	print("probe_ground_blend: driver=%s headless=%s plant=%s" % [RenderingServer.get_current_rendering_driver_name(), str(headless), str(_plant)])
	if headless:
		print("SKIP (headless runs no shader)")
		quit(0)
		return
	var covers := _fixture()
	var tones := PackedByteArray()
	tones.resize(COLS * ROWS)
	var map := MapData.new()
	map.allocate(COLS, ROWS)
	var size := Vector2i(int((float(COLS) + 0.5) * 104.0), int(float(ROWS) * 76.5 + 25.5))
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var blend := GroundBlend.new()
	vp.add_child(blend)
	print("setup")
	blend.setup(map, GroundTextures.load_array())
	blend.apply_bytes(covers, tones)
	blend.set_debug_weights(true)
	if _plant:
		blend.material_in_use().set_shader_parameter(&"blend_px", 40.0)
	for _i: int in 12:
		await process_frame
	print("frames drawn")
	var image := vp.get_texture().get_image()
	if _out_dir != "":
		DirAccess.make_dir_recursive_absolute(_out_dir)
		image.save_png(_out_dir.path_join("ground_blend_debug.png"))
	var rect := Rect2i(Vector2i.ZERO, size)
	var expected := GroundSplat.weight_rows(covers, COLS, ROWS, rect, STEP)
	var worst := 0.0
	var compared := 0
	var over := 0
	var edge := 0
	var total := 0
	var at := Vector2i.ZERO
	var k := 0
	var y := 0
	while y < size.y:
		var x := 0
		while x < size.x:
			var want := Color(0, 0, 0, 0)
			var sum := 0.0
			for c: int in GroundSplat.COVERS:
				var w := float(expected[k * GroundSplat.COVERS + c]) / 255.0
				sum += w
				want.r += w * GroundBlend.DEBUG_COLOURS[c].r
				want.g += w * GroundBlend.DEBUG_COLOURS[c].g
				want.b += w * GroundBlend.DEBUG_COLOURS[c].b
			var got := image.get_pixel(x, y)
			total += 1
			if (sum > 0.5) != (got.a > 0.5):
				edge += 1
			elif sum > 0.5:
				compared += 1
				var d := maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b)))
				if d > worst:
					worst = d
					at = Vector2i(x, y)
				if d > TOLERANCE:
					over += 1
			k += 1
			x += STEP
		y += STEP
	print("compared %d samples, worst difference %.1f steps of 255 at %s, over tolerance %d, coverage mismatches %d of %d (limit %.1f %%)" % [
		compared, worst * 255.0, str(at), over, edge, total, MAX_EDGE_MISMATCH * 100.0])
	var ok := compared > 1000 and over == 0 and float(edge) / float(total) <= MAX_EDGE_MISMATCH
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
