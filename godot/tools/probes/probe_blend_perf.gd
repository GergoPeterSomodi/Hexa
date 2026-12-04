## Throw-away probe (docs/design/map/map-blend-spec.md P0 c): the frame time of the ground blend shader over a full 1080p window
## (the whole screen is blend; no game, no tiles), with every hex a random cover (the dearest case: three covers meet nearly
## everywhere) and noise textures of 1,024 px (real texture traffic). Panning the made-up Europe size (494 x 247) at zooms 2, 1,
## 0.5 and 0.25, vsync off. A flat ColorRect of the same size is the floor. Headless numbers are not valid: windowed only.
## godot --path godot -s res://tools/probes/probe_blend_perf.gd -- --size=1920x1080 --tex=1024
extends SceneTree

const COLS := 494
const ROWS := 247
const COVERS_N := COLS * ROWS
const FRAMES_WARM := 60
const FRAMES_MEASURED := 360

var _size := Vector2i(1920, 1080)
var _tex := 1024
var _world: Node2D = null
var _stack := 1
var _shots := ""
var _extra: Array[GroundBlend] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts := arg.substr(7).split("x")
			_size = Vector2i(int(parts[0]), int(parts[1]))
		elif arg.begins_with("--stack="):
			_stack = int(arg.substr(8))
		elif arg.begins_with("--shots="):
			_shots = arg.substr(8)
		elif arg.begins_with("--tex="):
			_tex = int(arg.substr(6))
	_run()


func _run() -> void:
	await process_frame
	print("probe_blend_perf: driver=%s display=%s" % [RenderingServer.get_current_rendering_driver_name(), DisplayServer.get_name()])
	if DisplayServer.get_name() == "headless":
		print("SKIP (headless numbers are not valid)")
		quit(0)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	Engine.max_fps = 0
	await process_frame
	print("window %s  viewport %s  vsync %s" % [str(DisplayServer.window_get_size()), str(root.get_visible_rect().size), str(DisplayServer.window_get_vsync_mode())])
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)

	var map := MapData.new()
	map.allocate(COLS, ROWS)
	var covers := PackedByteArray()
	var tones := PackedByteArray()
	covers.resize(COLS * ROWS)
	tones.resize(COLS * ROWS)
	for i: int in COVERS_N:
		covers[i] = int(ParchmentShape.hash01(i, 77) * 8.0) % 8
		tones[i] = int(ParchmentShape.hash01(i, 5) * 255.0)
	var images: Array[Image] = []
	var crypto := Crypto.new()
	for k: int in 8:
		var img := Image.create_from_data(_tex, _tex, false, Image.FORMAT_RGBA8, crypto.generate_random_bytes(_tex * _tex * 4))
		img.generate_mipmaps()
		images.append(img)
	var array := Texture2DArray.new()
	array.create_from_images(images)

	_world = Node2D.new()
	root.add_child(_world)
	var blend := GroundBlend.new()
	_world.add_child(blend)
	blend.setup(map, array)
	blend.apply_bytes(covers, tones)
	for _k: int in _stack - 1:  # the same pass again on top: the cost of one pass is the difference per extra pass
		var more := GroundBlend.new()
		_world.add_child(more)
		more.setup(map, array)
		more.apply_bytes(covers, tones)
		_extra.append(more)

	var flat := ColorRect.new()
	flat.size = Vector2(COLS * 104, ROWS * 77)
	flat.color = Color(0.5, 0.6, 0.3)
	flat.visible = false
	_world.add_child(flat)

	for z: float in [2.0, 1.0, 0.5, 0.25]:
		for mode: String in ["flat", "blend"]:
			blend.visible = mode == "blend"
			for more: GroundBlend in _extra:
				more.visible = mode == "blend"
			flat.visible = mode == "flat"
			await _measure(z, mode, rid)
	quit(0)


func _measure(zoom: float, mode: String, rid: RID) -> void:
	_world.scale = Vector2(zoom, zoom)
	var centre := Vector2(COLS * 52.0, ROWS * 38.0)
	var times: Array[float] = []
	var gpu: Array[float] = []
	var last := Time.get_ticks_usec()
	for f: int in FRAMES_WARM + FRAMES_MEASURED:
		_world.position = Vector2(_size) * 0.5 - (centre + Vector2(float(f) * 3.0, float(f) * 1.5)) * zoom
		await process_frame
		var now := Time.get_ticks_usec()
		if f >= FRAMES_WARM:
			times.append(float(now - last) / 1000.0)
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		last = now
	if _shots != "" and mode == "blend":
		root.get_texture().get_image().save_png(_shots.path_join("perf-blend-z%d.png" % int(zoom * 100.0)))
	times.sort()
	gpu.sort()
	var mean := 0.0
	for t: float in times:
		mean += t
	mean /= float(times.size())
	print("zoom %.2f %-5s frame ms: mean %.2f p50 %.2f p95 %.2f worst %.2f | gpu ms (render time): mean-ish p50 %.2f worst %.2f" % [
		zoom, mode, mean, times[times.size() >> 1], times[int(times.size() * 0.95)], times[times.size() - 1],
		gpu[gpu.size() >> 1], gpu[gpu.size() - 1]])
