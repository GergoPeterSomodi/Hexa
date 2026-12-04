## Probe for map-art-standard section 7 (mipmaps on the map atlases): one picture of a fixed piece of the map at 50 %
## with the map layers on plain linear sampling (the "before": no mipmap sampling, as the atlases had until now) and
## on linear sampling with mipmaps (the "after"). Same map, season, camera and frame.
##
## Run windowed (it needs a GPU frame; a headless run saves a blank picture):
##   godot --path godot -s res://tools/probes/probe_mip_shots.gd -- --out=C:/hxr/shots/art
## Writes mip-before-50.png and mip-after-50.png into --out. Exit 0 when both pictures are saved.
extends SceneTree

const COLS := 60
const ROWS := 40
const SEED := 1480
const ZOOM := 0.5
const FILL_MS := 20.0

var _out := "C:/hxr/shots/art"


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var map := FakeMap.build(COLS, ROWS, SEED)
	var state := MapState.create(map)
	var tiles := TilesetBuilder.load_season("summer")
	if tiles.tile_set == null:
		printerr("probe_mip_shots: %s" % tiles.error)
		quit(1)
		return
	var view := TileMapView.new()
	root.add_child(view)
	view.setup(tiles)
	view.set_climates(map.cols, map.climate)
	var camera := Camera2D.new()
	root.add_child(camera)
	camera.zoom = Vector2(ZOOM, ZOOM)
	var centre := Vector2(float(map.cols) * float(MapTiles.CELL.x) * 0.5, float(map.rows) * float(MapTiles.ROW) * 0.5)
	camera.position = centre
	camera.make_current()
	var provider := func(hex: Vector2i, names: PackedStringArray) -> void: MapCells.fill_hex(map, state, hex, names)
	view.begin_fill(map.cols, map.rows, provider, Vector2i(map.cols >> 1, map.rows >> 1), MapCells.LAYERS)
	while view.is_filling():
		view.fill_for(FILL_MS)
		await process_frame
	for _i in 4:
		await process_frame
	var ok := true
	ok = await _shot(view, CanvasItem.TEXTURE_FILTER_LINEAR, "mip-before-50.png") and ok
	ok = await _shot(view, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "mip-after-50.png") and ok
	quit(0 if ok else 1)


func _shot(view: TileMapView, filter: int, file_name: String) -> bool:
	_set_filter(view, filter)
	for _i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/%s" % [_out, file_name]
	var err := image.save_png(path)
	print("probe_mip_shots: %s (%s)" % [path, "saved" if err == OK else "error %d" % err])
	return err == OK


func _set_filter(node: Node, filter: int) -> void:
	if node is TileMapLayer:
		(node as TileMapLayer).texture_filter = filter as CanvasItem.TextureFilter
	for child: Node in node.get_children():
		_set_filter(child, filter)
