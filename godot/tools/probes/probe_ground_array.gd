## Throw-away probe (docs/design/map/map-blend-spec.md P0 b): does a Texture2DArray work in a canvas_item shader on this
## project's renderer (Compatibility, GL)? It builds 8 layers of 1,024 x 1,024 px with mipmaps, draws a quad that reads layer
## k in the k-th eighth, reads the picture back and checks the middle of each eighth against the layer's colour, and times the
## build and the upload. Also checks a repeating read (repeat_enable) and the mip chain of a minified read.
## Windowed only (headless prints SKIP): godot --path godot -s res://tools/probes/probe_ground_array.gd
extends SceneTree

const SIZE := 1024
const SHADER := """
shader_type canvas_item;
uniform sampler2DArray tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float scale = 1.0;
void fragment() {
	float k = floor(UV.x * 8.0);
	vec2 uv = vec2(fract(UV.x * 8.0), UV.y) * scale;
	COLOR = vec4(texture(tex, vec3(uv, k)).rgb, 1.0);
}
"""


func _initialize() -> void:
	_run()


func _layer_colour(k: int) -> Color:
	return Color.from_hsv(float(k) / 8.0, 0.6, 0.8)


func _run() -> void:
	await process_frame
	var driver := RenderingServer.get_current_rendering_driver_name()
	print("probe_ground_array: driver=%s method=%s display=%s" % [driver, RenderingServer.get_current_rendering_method(), DisplayServer.get_name()])
	if DisplayServer.get_name() == "headless":
		print("SKIP (headless)")
		quit(0)
		return
	var t0 := Time.get_ticks_usec()
	var images: Array[Image] = []
	for k: int in 8:
		var img := Image.create(SIZE, SIZE, true, Image.FORMAT_RGBA8)
		img.fill(_layer_colour(k))
		img.generate_mipmaps()
		images.append(img)
	var t1 := Time.get_ticks_usec()
	var array := Texture2DArray.new()
	var err := array.create_from_images(images)
	var t2 := Time.get_ticks_usec()
	print("create_from_images err=%d layers=%d build_ms=%.1f upload_ms=%.1f mipmaps=%s" % [err, array.get_layers(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, str(images[0].has_mipmaps())])
	var rect := ColorRect.new()
	rect.size = root.get_visible_rect().size
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter(&"tex", array)
	rect.material = mat
	root.add_child(rect)
	for _i: int in 6:
		await process_frame
	var out := root.get_texture().get_image()
	var fails := 0
	for k: int in 8:
		var got := out.get_pixel(int((float(k) + 0.5) / 8.0 * out.get_width()), out.get_height() >> 1)
		var want := _layer_colour(k)
		var ok := absf(got.r - want.r) < 0.02 and absf(got.g - want.g) < 0.02 and absf(got.b - want.b) < 0.02
		if not ok:
			fails += 1
		print("layer %d got %s want %s %s" % [k, got.to_html(false), want.to_html(false), "ok" if ok else "FAIL"])
	# a minified read (scale 16: the mip chain), still the flat colour
	mat.set_shader_parameter(&"scale", 16.0)
	for _i: int in 6:
		await process_frame
	out = root.get_texture().get_image()
	var got2 := out.get_pixel(int(3.5 / 8.0 * out.get_width()), out.get_height() >> 1)
	var want2 := _layer_colour(3)
	var ok2 := absf(got2.r - want2.r) < 0.02 and absf(got2.g - want2.g) < 0.02
	print("minified read (scale 16): got %s want %s %s" % [got2.to_html(false), want2.to_html(false), "ok" if ok2 else "FAIL"])
	if not ok2:
		fails += 1
	print("video memory used (MB): %.1f" % (RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0))
	print("PASS" if fails == 0 and err == OK else "FAIL")
	quit(0 if fails == 0 else 1)
