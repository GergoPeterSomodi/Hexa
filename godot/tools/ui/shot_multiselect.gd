## The multiple-selection pictures (the owner's Merge and Split in half; ArmyGroup): a Shift+drag box over three armies, the group
## selected with its panel, the merge, and the split in half, each in the standard and the high-contrast look where it matters.
## One game window holds the whole run: the input goes through the viewport like a player's (the box drag, Shift+click, Ctrl+click,
## Shift+M, Shift+X). PNGs go to DIR/multi-*.png (1280 x 720), plus a zoomed crop of the part to read.
##   godot --path godot -s res://tools/ui/shot_multiselect.gd -- --out=DIR
## Windowed only: headless (the dummy renderer) it exits 0 without PNGs.
extends SceneTree

const APP_SCENE_PATH := "res://shell/app/app.tscn"
const TAG := &"GEN"
const GENOA := Vector2i(8, 13)
const LOGICAL_W := 1280
const LOGICAL_H := 720
## The point on a token that a click selects its unit at: 25 px above the token's foot.
const TOKEN_POINT := Vector2(0.0, -25.0)
const BOX_PAD := Vector2(40.0, 50.0)

var _out_dir := ""
var _saved := 0
var _problems: Array[String] = []
var _vp: SubViewport = null
var _g: Game = null
var _armies: Node = null
var _group: Node = null
var _panel: Control = null
var _scene: Node = null
var _view: Node = null
var _sfx := ""
var _made: Array[int] = []
var _stack: Array[int] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	if _out_dir == "":
		printerr("shot_multiselect: give --out=DIR")
		quit(1)
		return
	_run()


func _run() -> void:
	await process_frame
	var code := await _capture_all()
	quit(code)


func _capture_all() -> int:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed := ResourceLoader.load(APP_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("shot_multiselect: cannot load %s" % APP_SCENE_PATH)
		return 1
	var headless := DisplayServer.get_name() == "headless"
	for contrast: bool in [false, true]:
		var ok := await _scenario(packed, contrast, headless)
		if not ok:
			printerr("shot_multiselect: scenario failed (high contrast %s)" % contrast)
			return 1
	for line: String in _problems:
		print("PROBLEM: %s" % line)
	print("shot_multiselect: saved %d pictures to %s" % [_saved, _out_dir])
	return 0


func _scenario(packed: PackedScene, contrast: bool, headless: bool) -> bool:
	var vp := SubViewport.new()
	vp.gui_embed_subwindows = true
	vp.size = Vector2i(LOGICAL_W, LOGICAL_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = false
	root.add_child(vp)
	var app := packed.instantiate()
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
	s.set_value("accessibility/high_contrast", contrast)
	s.set_value("display/ui_scale", "100")
	s.set_value("game/season_report", "full")
	s.set_value("game/autosave", "off")
	s.set_value("graphics/season_change", "instant")
	s.set_value("game/movement", "instant")
	app.call("set_settings_override", s)
	vp.add_child(app)
	await _frames(3)
	var ok := await _play(app, vp, contrast, headless)
	var session := root.get_node_or_null("Session")
	if session != null:
		session.call("end_game")
	root.remove_child(vp)
	vp.queue_free()
	await _frames(2)
	return ok


func _frames(n: int) -> void:
	for _i: int in n:
		await process_frame


func _play(app: Node, vp: SubViewport, contrast: bool, headless: bool) -> bool:
	var session := app.get_tree().root.get_node_or_null("Session")
	var g: Game = null
	for _i: int in 600:
		g = session.get("game") as Game if session != null else null
		if g != null and g.has_countries() and g.player == TAG:
			break
		await _frames(1)
	var scene: Node = app.call("map_scene")
	if g == null or scene == null or not g.has_countries() or g.player != TAG:
		printerr("shot_multiselect: no Genoa game")
		return false
	if headless:
		return true
	_calm(g)
	_vp = vp
	_g = g
	_scene = scene
	_armies = scene.get_node("MapArmies")
	_group = _armies.call("group") as Node
	_panel = (app.call("hud") as Node).call("army_panel") as Control
	_view = scene.call("view")
	_sfx = "-hc" if contrast else ""
	if not contrast and not await _shot_box():
		return false
	await _shot_group()
	await _shot_merge()
	return await _shot_split()


## 1: three own armies on neighbouring hexes, a Shift+drag box over them, then the toggles.
func _shot_box() -> bool:
	var vp := _vp
	var g := _g
	var armies := _armies
	var group := _group
	var scene := _scene
	var view := _view
	var panel := _panel
	var made := _made
	if true:
		var ring := _land_neighbours(g, GENOA, 3)
		if ring.size() < 3:
			printerr("shot_multiselect: fewer than three own land hexes beside Genoa")
			return false
		var names := [&"pikemen", &"lancers", &"knights"]
		for i: int in 3:
			var a := Armies.create(g, TAG, ring[i], "Army of %s %d" % ["Genoa", i + 1])
			Armies.add_units(g, a, _kind_id(g, names[i]), 2, g.turn - 1, ring[i])
			made.append(a.id)
		g.version += 1
		armies.call("sync")
		scene.call("frame_at", view.call("centre_of", GENOA), 1.0)
		await _frames(4)
		armies.call("sync")
		var pts: Array[Vector2] = []
		for h: Vector2i in ring:
			pts.append(_token_point(armies, h))
		var lo := pts[0]
		var hi := pts[0]
		for p: Vector2 in pts:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		lo -= BOX_PAD
		hi += BOX_PAD
		print("box %s -> %s, token points %s" % [lo, hi, pts])
		_motion(vp, lo, true)
		await _frames(1)
		_button(vp, lo, true, true)
		await _frames(1)
		_motion(vp, lo.lerp(hi, 0.5), true)
		await _frames(1)
		_motion(vp, hi, true)
		await _frames(3)
		print("box on screen: %s" % [(group.call("box") as Control).call("box")])
		var crop := Rect2(lo - Vector2(60, 60), hi - lo + Vector2(120, 120))
		_save(vp, "multi-1-box-drag", crop, 2.0)
		_button(vp, hi, false, true)
		await _frames(4)
		print("after box: group ids %s, is_group %s" % [_ids(), group.call("is_group")])
		if _ids().size() != 3:
			_problems.append("Shift+drag box selected %d armies, expected 3" % _ids().size())
		_save(vp, "multi-1b-box-selected", Rect2(), 1.0)
		await _save_panel(vp, panel, "multi-1b-box-selected-panel")
		print("panel on different hexes: merge verdict %s" % [ArmyRegroup.merge_plan(g, TAG, _ids())["reason"]])
		# toggles: Shift+click removes, Ctrl+click adds, plain click resets
		var before := _ids()
		_click(vp, pts[1], true, false)
		await _frames(3)
		var after_shift := _ids()
		_click(vp, pts[1], false, true)
		await _frames(3)
		var after_ctrl := _ids()
		_click(vp, pts[2], false, false)
		await _frames(3)
		var after_plain := _ids()
		print("toggle test: start %s | Shift+click token 2 -> %s | Ctrl+click token 2 -> %s | plain click token 3 -> %s" % [before, after_shift, after_ctrl, after_plain])
		if after_shift.size() != 2 or after_shift.has(made[1]):
			_problems.append("Shift+click on a selected token did not remove it: %s" % after_shift)
		if after_ctrl.size() != 3 or not after_ctrl.has(made[1]):
			_problems.append("Ctrl+click on an unselected token did not add it: %s" % after_ctrl)
		if after_plain.size() != 1:
			_problems.append("a plain click did not reset the group: %s" % after_plain)
		armies.call("clear_army")
		for id: int in made:
			Armies.remove(g, Armies.by_id(g, id))
		made.clear()
		g.version += 1
		armies.call("sync")
		await _frames(2)
	return true


## 2: a stack of three armies on Genoa, clicked into a group (a stack is one token).
func _shot_group() -> void:
	var vp := _vp
	var g := _g
	var armies := _armies
	var group := _group
	var scene := _scene
	var view := _view
	var panel := _panel
	var sfx := _sfx
	var contrast := sfx != ""
	var kinds := [[&"pikemen", 3, &"knights", 1], [&"lancers", 3, &"pikemen", 1], [&"knights", 2, &"bombards", 2]]
	var stack := _stack
	for i: int in 3:
		var a := Armies.create(g, TAG, GENOA, "Army of Genoa %d" % (i + 1))
		var spec: Array = kinds[i]
		Armies.add_units(g, a, _kind_id(g, spec[0]), int(spec[1]), g.turn - 1, GENOA)
		Armies.add_units(g, a, _kind_id(g, spec[2]), int(spec[3]), g.turn - 1, GENOA)
		stack.append(a.id)
	g.version += 1
	armies.call("sync")
	scene.call("frame_at", view.call("centre_of", GENOA), 1.0)
	await _frames(4)
	armies.call("sync")
	var tp := _token_point(armies, GENOA)
	_click(vp, tp, false, false)  # plain: the first army
	await _frames(3)
	_click(vp, tp, true, false)  # Shift: the next army of the stack
	await _frames(3)
	_click(vp, tp, false, true)  # Ctrl: the last army of the stack
	await _frames(4)
	print("stack group after plain, Shift, Ctrl clicks: %s (made %s)" % [_ids(), stack])
	if _ids().size() != 3:
		_problems.append("clicks on the stack token gave %d armies, expected 3" % _ids().size())
		group.call("set_ids", PackedInt32Array(stack))
		await _frames(3)
	_save(vp, "multi-2-group%s" % sfx, Rect2(), 1.0)
	await _save_panel(vp, panel, "multi-2-group-panel%s" % sfx)
	print("merge plan: %s" % [group.call("merge_plan")])
	if contrast:
		print("hc: panel visible %s" % panel.visible)



## 3: Merge (Shift+M).
func _shot_merge() -> void:
	var vp := _vp
	var g := _g
	var group := _group
	var panel := _panel
	var sfx := _sfx
	var stack := _stack
	var contrast := sfx != ""
	var companies_before := _companies(g, stack)
	_key(vp, KEY_M, true)
	await _frames(3)
	var live := 0
	for id: int in stack:
		if Armies.by_id(g, id) != null:
			live += 1
	print("after Shift+M: armies left of the three %d, selection %s, units %s" % [live, _ids(), _mix(g, _ids()[0] if not _ids().is_empty() else -1)])
	if live != 1:
		_problems.append("Shift+M left %d of the three armies (expected 1)" % live)
	_save(vp, "multi-3-merged%s" % sfx, Rect2(), 1.0)
	await _save_panel(vp, panel, "multi-3-merged-panel%s" % sfx)
	_save(vp, "multi-3-merged-toast%s" % sfx, Rect2(0, 0, 1280, 200), 1.5)
	print("companies before merge %s, after %s" % [companies_before, _mix(g, _ids()[0] if not _ids().is_empty() else -1)])



## 4: split in half (Shift+X), then both halves grouped.
func _shot_split() -> bool:
	var vp := _vp
	var g := _g
	var armies := _armies
	var group := _group
	var panel := _panel
	var sfx := _sfx
	var big := _ids()[0] if not _ids().is_empty() else -1
	if big < 0:
		return false
	await _frames(3)
	_save(vp, "multi-4-split-before%s" % sfx, Rect2(), 1.0)
	await _save_panel(vp, panel, "multi-4-split-before-panel%s" % sfx)
	var before_mix := _mix(g, big)
	var before_ids: Dictionary = {}
	for a: Army in Armies.at(g, GENOA):
		before_ids[a.id] = true
	_key(vp, KEY_X, true)
	await _frames(4)
	var halves: Array[int] = []
	for a: Army in Armies.at(g, GENOA):
		if a.tag == TAG:
			halves.append(a.id)
	print("split: before %s | halves: %s" % [before_mix, ", ".join(halves.map(func(i: int) -> String: return "#%d %s" % [i, _mix(g, i)]))])
	if halves.size() != 2:
		_problems.append("Shift+X gave %d armies on Genoa (expected 2)" % halves.size())
	_save(vp, "multi-4-split-after%s" % sfx, Rect2(), 1.0)
	await _save_panel(vp, panel, "multi-4-split-after-panel%s" % sfx)
	_save(vp, "multi-4-split-toast%s" % sfx, Rect2(0, 0, 1280, 200), 1.5)
	# the new army is selected by a click on its ... both share one token: Shift+click adds the other half
	_click(vp, _token_point(armies, GENOA), true, false)
	await _frames(4)
	print("Shift+click on the split stack: group %s" % [_ids()])
	_save(vp, "multi-4-halves-group%s" % sfx, Rect2(), 1.0)
	await _save_panel(vp, panel, "multi-4-halves-group-panel%s" % sfx)
	return true


## Saves the viewport (or `crop` of it, zoomed by `zoom`) as DIR/NAME.png.
func _save(vp: SubViewport, picture: String, crop: Rect2, zoom: float) -> void:
	var tex := vp.get_texture()
	var img := tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		_problems.append("empty image for %s" % picture)
		return
	if crop.size.x > 0.0:
		var r := Rect2i(crop).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		img = img.get_region(r)
		if zoom != 1.0:
			img.resize(int(img.get_width() * zoom), int(img.get_height() * zoom), Image.INTERPOLATE_LANCZOS)
	if img.save_png(_out_dir.path_join("%s.png" % picture)) == OK:
		_saved += 1
	else:
		_problems.append("could not save %s" % picture)


func _save_panel(vp: SubViewport, panel: Control, picture: String) -> void:
	if panel == null or not panel.visible:
		_problems.append("Army panel not visible for %s" % picture)
		return
	if picture.contains("split-") or picture.contains("halves-"):  # the Actions sit at the foot of the scroll
		for node: Node in panel.find_children("*", "ScrollContainer", true, false):
			var sc := node as ScrollContainer
			sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
		await _frames(3)
	var r := panel.get_global_rect().grow(8.0)
	_save(vp, picture, r, 2.0)


static func _companies(g: Game, ids: Array[int]) -> String:
	var parts: Array[String] = []
	for id: int in ids:
		parts.append("#%d: %s" % [id, _mix(g, id)])
	return " | ".join(parts)


## "pikemen 3, knights 1 (4)" for the units of the army.
static func _mix(g: Game, army_id: int) -> String:
	var army := Armies.by_id(g, army_id)
	if army == null:
		return "none"
	var by_kind := {}
	for u: Unit in army.units:
		var name_of := Military.unit_def(g, u.kind).name
		by_kind[name_of] = int(by_kind.get(name_of, 0)) + 1
	var parts: Array[String] = []
	for k: String in by_kind:
		parts.append("%s %d" % [k, by_kind[k]])
	return "%s (%d)" % [", ".join(parts), army.units.size()]


static func _token_point(armies: Node, hex: Vector2i) -> Vector2:
	var tokens: Node = armies.call("tokens")
	var token: Node2D = tokens.call("token_at", hex, TAG)
	if token == null:
		return Vector2.ZERO
	return token.get_global_transform_with_canvas() * TOKEN_POINT


static func _motion(vp: SubViewport, pos: Vector2, shift: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	motion.shift_pressed = shift
	if shift:
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	vp.push_input(motion)


static func _button(vp: SubViewport, pos: Vector2, pressed: bool, shift: bool, ctrl: bool = false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = pos
	ev.global_position = pos
	ev.pressed = pressed
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	vp.push_input(ev)


## A left click at `pos` with Shift or Ctrl held (or neither).
static func _click(vp: SubViewport, pos: Vector2, shift: bool, ctrl: bool) -> void:
	_motion(vp, pos, false)
	_button(vp, pos, true, shift, ctrl)
	_button(vp, pos, false, shift, ctrl)


static func _key(vp: SubViewport, code: Key, shift: bool) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		ev.shift_pressed = shift
		vp.push_input(ev)


static func _calm(g: Game) -> void:
	var d := PeopleFixture.copy_of(g.defs)
	d.weather_odds = PackedInt32Array([100, 0, 0])
	g.defs = d


static func _kind_id(g: Game, key: StringName) -> int:
	for unit: UnitDef in g.defs.units:
		if unit.key == key:
			return unit.id
	return 0


## Up to `count` own land hexes beside `from`.
static func _land_neighbours(g: Game, from: Vector2i, count: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: int in 6:
		var beside := ImproveRules.neighbour(from, d)
		if out.size() < count and g.map.has(beside) and g.map.is_land(beside) and Territory.owner_tag(g, beside) == TAG:
			out.append(beside)
	return out


## The ids of the group selection (the main army first).
func _ids() -> PackedInt32Array:
	return _group.call("ids") as PackedInt32Array
