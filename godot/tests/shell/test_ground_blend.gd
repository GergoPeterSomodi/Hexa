## The blended ground in the shell (docs/design/map/map-blend-spec.md sections 3, 7, 9): the textures, GroundBlend's cells (the
## fog masked, written only when the viewer's discovery moves), the setting map/ground_look and its Layers switch, and the map
## scene with "tiles" (the default: nothing made, nothing loaded, the scene as it was) and with "blend" (the node under the tile
## view, the ground layer hidden, the soft tint and veil on, all of it gone again when the setting goes back). The shaders' numbers
## are pinned to GroundSplat's: the weight rule lives twice, so a drift fails here. The picture of the shader against
## GroundSplat.weight_rows is the windowed probe tools/map/probe_ground_blend.gd.
extends GutTest

const MAP_SCENE := preload("res://shell/map/map_scene.tscn")
const GEN := &"GEN"
const SCREEN := Vector2i(1920, 1080)

var _harness: UIHarness = null
var _settings: Settings = null
var _scene: MapScene = null
var _prev_game: Game = null


func before_each() -> void:
	Bindings.reset_defaults()
	_prev_game = Session.game
	GroundTextures.override_dir = ""
	GroundTextures.loads = 0
	_harness = UIHarness.new(SCREEN)
	_harness.mount(self)
	_settings = _harness.settings
	_settings.set_value("map/parchment", false)  # the tiles show at every zoom: the ground is what is looked at
	assert_eq(Session.new_scenario("north_italy_1480", 1480, GEN), "")


func after_each() -> void:
	_scene = null
	_harness = null
	_settings = null
	GroundTextures.override_dir = ""
	Session.game = _prev_game
	Bindings.reset_defaults()


func _open() -> MapScene:
	var scene := MAP_SCENE.instantiate() as MapScene
	scene.preload_next_season = false
	scene.configure(_settings)
	_harness.viewport.add_child(scene)
	scene.finish_loading()
	await _harness.wait_frames(self, 3)
	_scene = scene
	return scene


func _blend() -> GroundBlend:
	return _scene.get_node_or_null("GroundBlend") as GroundBlend


func _soft_on() -> bool:
	var material := _scene.overlay().material as ShaderMaterial
	return material != null and material.get_shader_parameter(&"soft_on") == true  # never set: null


# ----- the textures --------------------------------------------------------------------------------------------------


func test_without_painted_files_each_cover_is_a_flat_colour_of_todays_palette() -> void:
	# An empty folder (no manifest): the painted files in assets/ must not count here.
	var empty := OS.get_temp_dir().path_join("ground_tex_empty_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(empty)
	GroundTextures.override_dir = empty
	var images := GroundTextures.load_images()
	GroundTextures.override_dir = ""
	assert_eq(images.size(), 8, "one image a cover")
	var bad: Array[String] = []
	for c: int in 8:
		var img := images[c]
		if img.get_width() != GroundTextures.FLAT_SIZE or not img.has_mipmaps() or img.get_format() != Image.FORMAT_RGBA8:
			bad.append("cover %d: %s, mipmaps %s" % [c, img.get_size(), str(img.has_mipmaps())])
		if absf(img.get_pixel(3, 3).r - GroundTextures.FLAT[c].r) > 0.01:
			bad.append("cover %d is %s" % [c, img.get_pixel(3, 3)])
	assert_eq(bad, [] as Array[String], "eight flat images of one size with mipmaps")
	assert_not_null(GroundTextures.load_array(), "and they make one Texture2DArray")


func test_a_painted_file_is_used_and_the_others_take_its_size() -> void:
	var dir := OS.get_temp_dir().path_join("ground_tex_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.4, 0.6, 1.0))
	assert_eq(img.save_png(dir.path_join("rock.png")), OK)
	var manifest := FileAccess.open(dir.path_join("manifest.json"), FileAccess.WRITE)
	manifest.store_string(JSON.stringify({"schema": "x", "covers": {"rock": {"file": "rock.png"}}}))
	manifest.close()
	GroundTextures.override_dir = dir
	var images := GroundTextures.load_images()
	assert_eq(images[MapTiles.COVERS.find("rock")].get_pixel(1, 1).to_html(false), Color(0.2, 0.4, 0.6).to_html(false), "the painted rock")
	assert_eq(images[0].get_width(), 32, "a flat cover takes the painted size")
	assert_eq(GroundTextures.load_images(true)[0].get_width(), 16, "half quality halves it")
	DirAccess.remove_absolute(dir.path_join("rock.png"))
	DirAccess.remove_absolute(dir.path_join("manifest.json"))
	DirAccess.remove_absolute(dir)


# ----- the node ------------------------------------------------------------------------------------------------------


func test_cells_hold_what_the_viewer_may_see_and_are_written_only_when_it_moves() -> void:
	var g := EconomyFixture.game(GEN)
	FogFixture.thin(g, GEN, 2)
	g.player = GEN
	g.map = g.map.duplicate() as MapData  # a map of its own, with its own cover bytes (Packed arrays are shared by a duplicate)
	g.map.cover = g.map.cover.duplicate()
	var blend := GroundBlend.new()
	add_child_autofree(blend)
	blend.setup(g.map, GroundTextures.load_array())
	assert_gt(blend.sync(g), 50, "the first sync writes the known hexes")
	var covers := GroundSplat.cover_bytes(g, GEN)
	var tones := GroundSplat.tone_bytes(g, GEN)
	var cells := blend.cell_bytes()
	var bad := 0
	for i: int in covers.size():
		bad += int(cells[i * 2] != covers[i] or cells[i * 2 + 1] != tones[i])
	assert_eq(bad, 0, "the cells are the viewer's cover and tone bytes")
	var writes := blend.texel_writes
	assert_eq(blend.sync(g), 0, "a key that did not move writes nothing")
	assert_eq(blend.texel_writes, writes)
	# a hidden hex changed under the fog: the viewer's bytes are the same, so nothing is written
	var known := MapModes.discovered_bytes(g, GEN)
	for i: int in g.map.hex_count():
		if known[i] == 0 and g.map.land[i] != 0:
			g.map.cover[i] = (int(g.map.cover[i]) + 3) % 8
	g.version += 1
	g.view_cache.clear()
	assert_eq(blend.sync(g), 0, "no texel moves for what the fog hides")
	assert_eq(blend.cell_bytes(), cells, "and the cells are the same bytes")


func test_a_sight_refresh_that_moves_no_discovery_skips_the_rebuild() -> void:
	var g := EconomyFixture.game(GEN)
	FogFixture.thin(g, GEN, 2)
	g.player = GEN
	g.map = g.map.duplicate() as MapData
	g.map.cover = g.map.cover.duplicate()
	var blend := GroundBlend.new()
	add_child_autofree(blend)
	blend.setup(g.map, GroundTextures.load_array())
	assert_gt(blend.sync(g), 50, "the first sync writes the known hexes")
	assert_eq(blend.rebuilds, 1, "and builds the cover and tone once")
	var writes := blend.texel_writes
	Sight.refresh(g)  # the army part only: the sight revision moves, the viewer's discovery does not
	g.version += 1
	g.view_cache.clear()
	assert_eq(blend.sync(g), 0, "a refresh that moves no discovery writes nothing")
	assert_eq(blend.rebuilds, 1, "and rebuilds nothing")
	assert_eq(blend.texel_writes, writes)
	FogFixture.thin(g, GEN, 3)  # a real discovery change
	assert_gt(blend.sync(g), 0, "a discovery change writes texels")
	assert_eq(blend.rebuilds, 2, "and rebuilds once")


func test_the_cells_never_hold_the_cover_of_a_dark_hex() -> void:
	var g := EconomyFixture.game(GEN)
	FogFixture.thin(g, GEN, 2)
	g.player = GEN
	var blend := GroundBlend.new()
	add_child_autofree(blend)
	blend.setup(g.map, GroundTextures.load_array())
	blend.sync(g)
	var known := MapModes.discovered_bytes(g, GEN)
	var cells := blend.cell_bytes()
	var leaks: Array[int] = []
	for i: int in known.size():
		if known[i] == 0 and (cells[i * 2] != GroundSplat.UNKNOWN or cells[i * 2 + 1] != 0):
			leaks.append(i)
	assert_eq(leaks, [] as Array[int], "an undiscovered hex is UNKNOWN with tone 0 in the texture the shader reads")
	assert_gt(known.count(0), 100, "and there are dark hexes")


# ----- the shader is the rule ----------------------------------------------------------------------------------------


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func test_the_shaders_carry_the_numbers_and_the_hash_of_core() -> void:
	var ground := _text("res://shell/mapview/ground_blend.gdshader")
	var overlay := _text("res://shell/map/mode_overlay.gdshader")
	var include := _text("res://shell/mapview/ground_noise.gdshaderinc")
	var defaults := {"blend_px": GroundSplat.BLEND_PX, "warp_px": GroundSplat.WARP_PX, "wave_px": GroundSplat.WARP_WAVE_PX,
		"edge_soft": GroundSplat.EDGE_SOFT}
	var bad: Array[String] = []
	for uniform_name: String in defaults:
		var want := "uniform float %s = %s;" % [uniform_name, ("%.1f" % float(defaults[uniform_name])) if uniform_name != "edge_soft" else "0.2"]
		if not ground.contains(want):
			bad.append("ground_blend.gdshader: %s" % want)
	for pair: Array in [["soft_blend_px", GroundSplat.BLEND_PX], ["soft_warp_px", GroundSplat.WARP_PX], ["soft_wave_px", GroundSplat.WARP_WAVE_PX]]:
		if not overlay.contains("uniform float %s = %.1f;" % [pair[0], pair[1]]):
			bad.append("mode_overlay.gdshader: %s" % pair[0])
	for text: String in ["0x27D4EB2Du", "0x165667B1u", "0x61C88647u", "0x2C1B3C6Du", "0x297A2D39u", "15u", "12u", "4294967296.0",
			"4099", "1.1773", "52.0 + blend_px", "vec2(52.0, 51.0)", "76.5", "104.0"]:
		if not include.contains(text):
			bad.append("ground_noise.gdshaderinc: %s" % text)
	var shape := _text("res://core/views/parchment_shape.gd")
	for text: String in ["0x27D4EB2D", "0x165667B1", "0x61C88647", "0x2C1B3C6D", "0x297A2D39", ">> 15", ">> 12"]:
		if not shape.contains(text):
			bad.append("parchment_shape.gd no longer has %s: GroundSplat's hash moved" % text)
	assert_eq(GroundSplat.SALT_Y, 4099, "the second noise's lattice shift")
	assert_eq(GroundSplat.UNSQUASH, 1.1773, "the squash of the cell")
	assert_eq(bad, [] as Array[String], "the shaders' numbers and hash are core's")
	assert_true(ground.contains("#include") and overlay.contains("#include \"res://shell/mapview/ground_noise.gdshaderinc\""), "both share one include")


# ----- the setting and its switch ------------------------------------------------------------------------------------


func test_the_setting_is_tiles_by_default_and_refuses_other_words() -> void:
	var s := Settings.new("Windows", false)
	assert_eq(str(s.get_value("map/ground_look")), "tiles", "the default keeps today's map")
	assert_eq(s.choices_for("map/ground_look"), ["tiles", "blend"])
	assert_eq(str(Settings.SCHEMA["map/ground_look"]["page"]), "map", "it is on the Map page")
	assert_false(s.set_value("map/ground_look", "wash"), "an unknown look is refused")
	assert_true(s.set_value("map/ground_look", "blend"))
	assert_eq(str(s.get_value("map/ground_look")), "blend")


func test_the_layers_switch_writes_the_setting() -> void:
	var popover := (load("res://shell/hud/layers_popover.tscn") as PackedScene).instantiate() as LayersPopover
	popover.configure(_settings)
	add_child_autofree(popover)
	await get_tree().process_frame
	assert_true((popover.ground_switch().get_parent() as Control).visible, "the row shows while the settings know the key")
	assert_false(popover.ground_switch().button_pressed, "tiles: off")
	var told: Array = []
	popover.layer_toggled.connect(func(key: StringName, on: bool) -> void: told.append([key, on]))
	popover.ground_switch().button_pressed = true
	assert_eq(str(_settings.get_value("map/ground_look")), "blend", "on is blend")
	assert_eq(told, [[LayersPopover.LAYER_GROUND, true]])
	_settings.set_value("map/ground_look", "tiles")
	assert_false(popover.ground_switch().button_pressed, "the switch follows the setting")


# ----- the map scene -------------------------------------------------------------------------------------------------


func test_with_tiles_the_scene_is_as_it_was() -> void:
	var children_before := PackedStringArray()
	var plain := MAP_SCENE.instantiate() as MapScene
	for child: Node in plain.get_children():
		children_before.append(child.name)
	plain.free()
	await _open()
	var names := PackedStringArray()
	for child: Node in _scene.get_children():
		if not child.name.begins_with("@") and not (child.name in ["MapPeople", "MapArmies", "MapWars", "WarMarks"]):
			names.append(child.name)
	assert_eq(names, children_before, "no node of the blend in the tree")
	assert_null(_blend(), "no GroundBlend")
	assert_eq(GroundTextures.loads, 0, "no texture was loaded")
	assert_true(_scene.view().layer("ground").visible, "the tile ground is drawn")
	assert_false(_soft_on(), "the overlay keeps its hex edges")


func test_blend_puts_the_ground_under_the_view_and_takes_it_away_again() -> void:
	await _open()
	_settings.set_value("map/ground_look", "blend")
	await _harness.wait_frames(self, 3)
	var blend := _blend()
	assert_not_null(blend, "the node is made")
	assert_lt(blend.get_index(), _scene.view().get_index(), "under the tile view, whose layers draw over it")
	assert_eq(GroundTextures.loads, 1, "the textures were loaded once")
	assert_false(_scene.view().layer("ground").visible, "the tile ground is hidden")
	assert_true(_soft_on(), "the tint and veil are soft")
	assert_eq(blend.cell_bytes().size(), Session.game.map.hex_count() * 2, "one cell a hex")
	var covers := GroundSplat.cover_bytes(Session.game, Session.game.player)
	var cells := blend.cell_bytes()
	var bad := 0
	for i: int in covers.size():
		bad += int(cells[i * 2] != covers[i])
	assert_eq(bad, 0, "the cells follow what the player may see")
	var writes := blend.texel_writes
	await _harness.wait_frames(self, 3)
	assert_eq(blend.texel_writes, writes, "nothing is written while the discovery stands")
	assert_eq(GroundTextures.loads, 1, "and nothing is loaded again")
	_settings.set_value("map/ground_look", "tiles")
	await _harness.wait_frames(self, 3)
	assert_null(_blend(), "the node is gone")
	assert_true(_scene.view().layer("ground").visible, "the tile ground is back")
	assert_false(_soft_on(), "and the hex edges")


func test_the_blend_goes_with_the_ground_under_the_parchment() -> void:
	_settings.set_value("map/parchment", true)
	await _open()
	_settings.set_value("map/ground_look", "blend")
	_scene.frame_at(_scene.map_size() / 2.0, 1.0)
	await _harness.wait_frames(self, 3)
	assert_true(_blend().visible, "shown with the close tiles")
	_scene.frame_at(_scene.map_size() / 2.0, _scene.camera_rig().min_zoom())
	await _harness.wait_frames(self, 2)
	_scene._process(1.0)
	await _harness.wait_frames(self, 2)
	assert_false(_scene.view().ground_shown(), "the parchment is solid")
	assert_false(_blend().visible, "so the blend is not drawn")
