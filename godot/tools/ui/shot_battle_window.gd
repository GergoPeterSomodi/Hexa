## The battle window's pictures (battle board build plan 0, BB24 and BB25), taken in one run that keeps one game window open:
## a standalone script, like shot_ui_m6.gd, that boots the App once for each screen into an off-screen viewport, writes
## BattleSample's records into a Savoy game (Milan attacks it; one battle of two other countries it witnessed) and opens
## the window on them. The pictures:
##   bwin-3-lineup    three lanes, the line-up
##   bwin-3-smoke     a round with cannon fire, a tenth of a second in: the flash and the powder smoke, the pulse
##   bwin-3-round     the same round when the effects are over: losses, signs, dice
##   bwin-3-hover     a company's hover card
##   bwin-3-flank     two companies of horse against three of pikemen: the arrow of a blow from the side
##   bwin-3-result    the end after Auto, with the result card
##   bwin-5-round     a hand-made front of five lanes (such a record shows no signs and no smoke yet)
##   bwin-7-round     a hand-made front of seven lanes, twelve companies a side
##   bwin-7-result    its result card
##   bwin-witness     a battle Savoy only watched
##   bwin-contrast    three lanes in the high-contrast theme, with the colour-blind country colours
## The screens: 1280 x 720 at UI scale 1 (every picture), 2560 x 1440 at scale 2, and 1280 x 720 at 1.25 and 1.5.
##
## Windowed (GPU or xvfb + Mesa):
##   godot --path godot -s res://tools/ui/shot_battle_window.gd -- --out=DIR [--only=bwin-3-smoke,...] [--screen=1x,2x]
## Each picture is DIR/NAME.png at 1280 x 720, else DIR/NAME-2x.png (-125, -150). Headless it prepares every picture and
## exits 0 without writing PNGs; a picture that does not come up exits 1 and says which.
extends SceneTree

const DEFAULT_OUT_DIR := "/tmp/hexa_ui_shots_bwin"
const APP_SCENE_PATH := "res://shell/app/app.tscn"
const SAMPLE_PATH := "res://tests/fixtures/battle_sample.gd"
const VERCELLI := Vector2i(6, 9)
const SCENES: Array[String] = ["bwin-3-lineup", "bwin-3-smoke", "bwin-3-round", "bwin-3-hover", "bwin-3-flank",
	"bwin-3-result",
	"bwin-5-round", "bwin-7-round", "bwin-7-result", "bwin-witness", "bwin-contrast"]
## name -> [pixels, UI scale setting, the pictures taken ([] for all), the file's tail].
const SCREENS: Dictionary = {
	"1x": [Vector2i(1280, 720), "100", [], ""],
	"2x": [Vector2i(2560, 1440), "200", ["bwin-3-smoke", "bwin-3-round", "bwin-7-round", "bwin-3-result"], "-2x"],
	"125": [Vector2i(1280, 720), "125", ["bwin-7-round", "bwin-3-result"], "-125"],
	"150": [Vector2i(1280, 720), "150", ["bwin-7-round", "bwin-3-result"], "-150"],
}
## The round whose picture shows the cannon fire, and the seconds into its effects.
const SMOKE_ROUND := 2
const SMOKE_AT := 0.11

var _out_dir := DEFAULT_OUT_DIR
var _only: Array[String] = []
var _screens: Array[String] = ["1x", "2x", "125", "150"]


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--only="):
			_only.assign(Array(arg.substr(7).split(",", false)))
		elif arg.begins_with("--screen="):
			_screens.assign(Array(arg.substr(9).split(",", false)))
	_run()


func _run() -> void:
	await process_frame
	var code := await _capture_all()
	quit(code)


func _capture_all() -> int:
	var headless := DisplayServer.get_name() == "headless"
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var taken := 0
	for screen: String in _screens:
		if not SCREENS.has(screen):
			printerr("shot_battle_window: unknown screen '%s'" % screen)
			return 1
		var spec: Array = SCREENS[screen]
		var names: Array = spec[2] if not (spec[2] as Array).is_empty() else SCENES
		if not _only.is_empty():
			names = names.filter(func(n: String) -> bool: return _only.has(n))
		if names.is_empty():
			continue
		var env := await _boot(spec[0] as Vector2i, str(spec[1]))
		for picture: String in names:
			if not await _prepare(env, picture):
				printerr("shot_battle_window: %s did not come up on %s" % [picture, screen])
				return 1
			await _wait(4)
			if not headless:
				var image := (env["viewport"] as SubViewport).get_texture().get_image()
				var path := _out_dir.path_join("%s%s.png" % [picture, str(spec[3])])
				if image == null or image.is_empty() or image.save_png(path) != OK:
					printerr("shot_battle_window: failed saving %s" % path)
					return 1
			taken += 1
			var app := env["app"] as Node
			(app.call("stack") as Control).call("clear")
			await _wait(2)
		await _drop(env)
	print("shot_battle_window: %d pictures %s %s" % [taken, "prepared, none written, for" if headless else "saved to",
		_out_dir])
	return 0


## The App on a Savoy game in a viewport of `pixels` at the UI scale `scale`, with the pictures' records written in.
func _boot(pixels: Vector2i, scale: String) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.gui_embed_subwindows = true
	viewport.size = pixels
	var factor := scale.to_float() / 100.0
	if scale != "100":
		viewport.size_2d_override = Vector2i((Vector2(pixels) / factor).round())
		viewport.size_2d_override_stretch = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var app := (ResourceLoader.load(APP_SCENE_PATH) as PackedScene).instantiate()
	app.set("settings_path", "")
	app.set("allow_tree_quit", false)
	app.set("pause_tree_when_modal", false)
	app.set("skip_loading_frames", true)
	app.set("cli_args_override", PackedStringArray(["--new-game", "--country=SAV", "--seed=1480"]))
	var s := Settings.new("macOS", true)
	var wanted := {"state/help_seen": true, "graphics/preload_next_season": false, "display/ui_scale": scale,
		"accessibility/reduce_motion": true, "game/autosave": "off", "graphics/season_change": "instant",
		"game/movement": "instant"}
	for key: String in wanted:
		s.set_value(key, wanted[key])
	app.call("set_settings_override", s)
	viewport.add_child(app)
	for i: int in 900:
		await process_frame
		var scene := app.call("map_scene") as Node
		if scene != null and not bool(app.call("is_starting")):
			scene.call("finish_loading")
			break
	await _wait(6)
	return {"viewport": viewport, "app": app, "settings": s, "records": _records()}


func _drop(env: Dictionary) -> void:
	var session := root.get_node_or_null("Session")
	if session != null:
		session.call("end_game")
	var viewport := env["viewport"] as SubViewport
	root.remove_child(viewport)
	viewport.queue_free()
	await _wait(3)


## The battles of the pictures, written into the running game: name -> record id.
func _records() -> Dictionary:
	var game := root.get_node("Session").get("game") as Game
	var sample := load(SAMPLE_PATH) as GDScript
	var constants := sample.get_script_constant_map()
	var three: Dictionary = sample.call("long_input", game)
	var out := {}
	out["three"] = (sample.call("fought", game, three, VERCELLI, &"MLO", &"SAV", constants["LONG_SEED"]) as BattleRecord).id
	var eight: Array = constants["EIGHT"]
	var twelve: Array = constants["TWELVE"]
	out["five"] = (sample.call("wide", game, 5, eight, eight, 9, VERCELLI, &"MLO", &"SAV") as BattleRecord).id
	out["seven"] = (sample.call("wide", game, 7, twelve, twelve, 10, VERCELLI, &"MLO", &"SAV") as BattleRecord).id
	var seen: Dictionary = sample.call("long_input", game)
	out["witness"] = (sample.call("fought", game, seen, VERCELLI, &"MLO", &"GEN", constants["LONG_SEED"],
		PackedStringArray(["SAV"])) as BattleRecord).id
	var horse: Dictionary = sample.call("input_of", game, ["knights", "knights"], ["pikemen", "pikemen", "pikemen"])
	out["flank"] = (sample.call("fought", game, horse, VERCELLI, &"MLO", &"SAV") as BattleRecord).id
	return out


## Opens the window for a picture and brings it to its moment. False when it does not come up.
func _prepare(env: Dictionary, picture: String) -> bool:
	var app := env["app"] as Node
	var records: Dictionary = env["records"]
	var settings := env["settings"] as Settings
	var contrast := picture == "bwin-contrast"
	settings.set_value("accessibility/high_contrast", contrast)
	settings.set_value("accessibility/country_colours", "colour_blind" if contrast else "standard")
	settings.set_value("accessibility/reduce_motion", picture != "bwin-3-smoke")
	await _wait(2)
	var key := "three"
	if picture.begins_with("bwin-5"):
		key = "five"
	elif picture.begins_with("bwin-7"):
		key = "seven"
	elif picture == "bwin-witness":
		key = "witness"
	elif picture == "bwin-3-flank":
		key = "flank"
	var war := (app.call("requests") as Object).get("war") as Object
	if not bool(war.call("open_battle", records[key])):
		return false
	await _wait(3)
	var window := war.call("window") as Control
	if window == null:
		return false
	match picture:
		"bwin-3-smoke":
			for i: int in SMOKE_ROUND - 1:
				window.call("fight_round")
				window.call("advance_effects", 1.0)
			window.call("fight_round")
			window.set_process(false)
			window.call("advance_effects", SMOKE_AT)
			var effects := (window.call("board") as Object).get("effects") as Object
			return int(effects.call("shot_count")) > 0
		"bwin-3-round", "bwin-contrast":
			for i: int in SMOKE_ROUND:
				window.call("fight_round")
		"bwin-3-hover":
			for i: int in SMOKE_ROUND:
				window.call("fight_round")
			await _wait(2)
			var tile := (window.call("board") as Object).call("tile_at", &"front", 0, 1) as Control
			tile.mouse_entered.emit()
			return bool((window.call("hover_card") as Control).visible)
		"bwin-3-flank":
			window.call("fight_round")
			window.call("toggle_field")  # a battle this short ends at once: the card is put away to show the arrow
			var arrows: Array = (window.call("board") as Object).call("flank_arrows")
			return not arrows.is_empty()
		"bwin-3-result", "bwin-7-result":
			window.call("fight_round")
			window.call("auto")
		"bwin-5-round":
			for i: int in 5:
				window.call("fight_round")
		"bwin-7-round":
			for i: int in 6:
				window.call("fight_round")
		"bwin-witness":
			for i: int in SMOKE_ROUND:
				window.call("fight_round")
	return int(window.call("shown_record")) == int(records[key])


func _wait(frames: int) -> void:
	for i: int in frames:
		await process_frame
