## The fog part of the UI monkey (test_ui_monkey.gd extends this, which extends MonkeyM8): the player sees only what the fog build
## lets it see (docs/architecture/fog-build-spec.md 3.4, 4, 7; plan section 4, FG18). A fog seed plays with every M8 action and
## the fog step: the pointer hovers, or a click lands, on a random undiscovered hex on screen (the hover card and the hex panel
## open on it). A thin seed (FogFixture.thin at FOG_THIN_RADIUS on the player's country, applied once the country is picked, at the
## end of a step) makes the deep fog where most of the map is undiscovered.
## Invariants, every frame of a fog seed: on a sample of undiscovered hexes HexCard.of gives only "Unexplored" (no owner), PeopleView.at
## is not shown, and no army token of another country stands there; the hover card and the hex panel, when they show an undiscovered
## hex, carry no visible text that names its owner; each foreign army out of sight is in no view (ArmyView.visible false, no token,
## no Knowledge.armies_seen entry). The parchment map (map-overview-build-spec.md R12 to R15), once it has read the state on show:
## its textures hold the unknown owner and no good on the sampled undiscovered hexes, and the owners (light fog too) and the Goods
## mode's districts exactly on a sample of discovered ones; nothing its names have laid out is of, or on, an undiscovered hex. Not
## covered here: the log and the reports (their rule, Knowledge.witnessed, is tested in tests/core/test_fog_views.gd).
class_name MonkeyFog
extends MonkeyM8

## The fog counters a thin fog seed must raise above 0: the sampled dark hexes, the text checks of a dark card or panel, the
## hidden armies, the frames the parchment's textures were checked. Every fog seed must raise the last two.
const FOG_REQUIRED: Array[String] = ["fog_hexes", "fog_dark", "fog_armies_hidden", "fog_parchment"]
## The frames the parchment's laid-out names were checked (they are laid out only while the parchment shows, which the
## random input decides: counted, not required).
const FOG_NAMES_COUNTER := "fog_parchment_names"
## Undiscovered hexes sampled per frame by the model check.
const FOG_SAMPLE := 16
## The thin seed's radius around the country's land sight (FogFixture.thin).
const FOG_THIN_RADIUS := 2
## The share of the steps that are fog steps (the rest are the M8 and earlier steps).
const FOG_STEP_PERCENT := 15
## Random picks tried for a dark hex on screen before a fog step gives up.
const FOG_PICK_TRIES := 40

## The fog actions are on (a fog seed), and the seed's thin flag.
var _fog: bool = false
var _fog_thin: bool = false
## The game the pick was checked on (the thin fixture is applied once per game), and the sample cursors over the hexes
## (the undiscovered ones; the discovered ones of the parchment check).
var _fog_game: Game = null
var _fog_cursor: int = 0
var _fog_lit_cursor: int = 0
## True from the start of a fog seed's run to the next one (the base counters that follow real frame time are not asserted on it).
var _fog_run: bool = false


## Starts the fog counters on a fog seed (after the M8 ones).
func _fog_begin(on: bool, thin: bool) -> void:
	_fog = on
	_fog_run = on
	_fog_thin = thin
	_fog_game = null
	_fog_cursor = 0
	_fog_lit_cursor = 0
	if on:
		for key: String in FOG_REQUIRED:
			_n[key] = 0
		_n["fog_thins"] = 0
		_n[FOG_NAMES_COUNTER] = 0


## The M8 end check. Every M8 counter is asserted as the base does, except m8_skips on the thin seed (1505): the forced
## skip found no replay to skip on it in the runs of issue 457 (its walks are mostly out of sight), so the other fog and M8
## seeds hold the skip.
func _m8_end(on: bool, seed_value: int) -> void:
	if not (on and _fog_run):
		super._m8_end(on, seed_value)
		return
	_m8 = false
	gut.p("monkey m8 seed %d counters: %s" % [seed_value, JSON.stringify(_n)])
	for key: String in M8_REQUIRED + M8_MAIN:
		if key == "m8_skips" and _fog_thin:
			continue
		assert_gt(int(_n[key]), 0, "seed %d: the monkey did %s" % [seed_value, key])


## Stops the fog actions and checks that each fog counter was raised (a thin seed thinned its country once).
func _fog_end(on: bool, seed_value: int) -> void:
	_fog = false
	if not on:
		return
	gut.p("monkey fog seed %d counters: %s" % [seed_value, JSON.stringify(_n)])
	# The normal seed starts with every hex discovered in the small map, so only the thin seed must raise the hex counters (FG18).
	var required: Array[String] = []
	if _fog_thin:
		required.append_array(FOG_REQUIRED)
	else:
		required.append_array(["fog_armies_hidden", "fog_parchment"])
	for key: String in required:
		assert_gt(int(_n[key]), 0, "seed %d: the fog monkey did %s" % [seed_value, key])
	if _fog_thin:
		assert_gt(int(_n["fog_thins"]), 0, "seed %d: the thin seed thinned the player's country (once per game: a load is a new game)" % seed_value)


## After a step with a fog seed: the thin fixture on the first look at a picked game (a thin seed), then the fog invariants.
## The thinning is the last act of its step, so the next step's digest starts from the thinned game.
func _fog_after_step(app: App, seed_value: int, step: int) -> void:
	# The map syncs its tokens and the panels refresh a frame or two after a change (a sight change moves them in _process and
	# on deferred signals): the invariants read after two frames, so a lag of a frame is not a leak; a token still there after
	# that is.
	if not _fog:
		return
	var game := Session.game
	if game == null or not game.has_countries() or game.player == &"" or app.is_starting() or app.map_scene() == null:
		return
	if game != _fog_game:
		_fog_game = game
		if _fog_thin:
			FogFixture.thin(game, game.player, FOG_THIN_RADIUS)
			_bump("fog_thins")
		return
	await _wait_frames(2)
	if Session.game != game or app.map_scene() == null:
		return
	_fog_assert(app, game, "seed %d step %d" % [seed_value, step])


## The M8 step of a seed: on a fog seed a quarter of these are fog steps (a Confirm on the stack is always the M8 step's to answer).
func _m8_step(rng: Rng, vp: SubViewport, app: App) -> void:
	# A replay in progress is skipped by Space on a fog seed, as the M8 replay step does, and counted: the replay's length is in
	# frames (real time), so a random roll alone may miss every replay of a seed (the M8 skip counter then stays at 0).
	if _fog and not (app.stack().top() is Confirm) and app.requests().flow.state() == SeasonFlow.State.REPLAY:
		_send_chord(vp, KEY_SPACE)
		if await _m8_wait_until(func() -> bool: return app.requests().flow.state() != SeasonFlow.State.REPLAY, M8_WAIT_LIMIT):
			_bump("m8_skips")
		return
	if _fog and not (app.stack().top() is Confirm) and rng.randi_range(0, 3) == 0:
		await _fog_step(rng, vp, app)
		await _wait_frames(2)
	else:
		await super._m8_step(rng, vp, app)


## One fog step: a random dark hex on screen is hovered (a pointer move) or clicked (the hex panel opens on it).
func _fog_step(rng: Rng, vp: SubViewport, app: App) -> void:
	var game := Session.game
	if game == null or not game.has_countries() or app.map_scene() == null or app.is_starting():
		return
	var hex := _fog_pick_dark(rng, vp, app, game)
	if hex == MapInput.NO_HEX:
		return
	var pos := _m6_screen_pos(app, hex)
	if rng.randi_range(0, 2) == 0:
		var motion := InputEventMouseMotion.new()
		motion.position = pos
		motion.global_position = pos
		vp.push_input(motion)
	else:
		_send_click(vp, pos, MOUSE_BUTTON_LEFT)


## A random undiscovered hex whose centre is on the viewport; MapInput.NO_HEX after FOG_PICK_TRIES tries.
func _fog_pick_dark(rng: Rng, vp: SubViewport, app: App, game: Game) -> Vector2i:
	var n := game.map.hex_count()
	if n == 0:
		return MapInput.NO_HEX
	var screen := Rect2(Vector2.ZERO, Vector2(vp.size))
	for _t: int in FOG_PICK_TRIES:
		var hex := game.map.hex_of(rng.randi_range(0, n - 1))
		if Knowledge.discovered(game, game.player, hex):
			continue
		if screen.has_point(_m6_screen_pos(app, hex)):
			return hex
	return MapInput.NO_HEX


## The fog invariants of one frame: a sample of undiscovered hexes, the open hover card and hex panel, the armies out of sight.
func _fog_assert(app: App, game: Game, tag: String) -> void:
	var viewer := game.player
	var n := game.map.hex_count()
	if n == 0:
		return
	var tokens := _fog_tokens(app)
	var sampled := 0
	var idx := _fog_cursor % n
	var scanned := 0
	var wrong := PackedStringArray()
	var dark: Array[Vector2i] = []
	while sampled < FOG_SAMPLE and scanned < n:
		var hex := game.map.hex_of(idx)
		if not Knowledge.discovered(game, viewer, hex):
			sampled += 1
			dark.append(hex)
			_fog_check_hex(game, viewer, hex, tokens, wrong)
		idx = (idx + 1) % n
		scanned += 1
	_fog_cursor = idx
	assert_eq(" | ".join(wrong), "", "%s: the undiscovered hexes tell nothing" % tag)
	_fog_check_panels(app, game, viewer, tag)
	_fog_check_armies(game, viewer, tokens, tag)
	var parchment := PackedStringArray()
	_fog_check_textures(app, game, viewer, dark, parchment)
	_fog_check_names(app, game, viewer, parchment)
	assert_eq(" | ".join(parchment), "", "%s: the parchment tells nothing under the fog and is exact beside it" % tag)


## The textures the parchment's shaders read, when they were written from this state and viewer: unknown and no good on
## the `dark` hexes; between seasons, the owner (and in Goods mode the district's good and stage) on a sample of
## discovered hexes. What is wrong is added to `wrong`.
func _fog_check_textures(app: App, game: Game, viewer: StringName, dark: Array[Vector2i], wrong: PackedStringArray) -> void:
	var map := app.map_scene()
	if map == null:
		return
	var node := map.parchment()
	var key: Array = [game.version, MapModes.discovered_key(game, viewer)]
	if node.owner_image() == null or node._facts_key != key:
		return  # not read yet (the world paused since the change)
	_bump("fog_parchment")
	var owners := node.owner_image().get_data()
	var goods := node.goods_image().get_data()
	if owners.size() != game.map.hex_count():
		wrong.append("%d owner texels" % owners.size())
		return
	for hex: Vector2i in dark:
		var i := game.map.index_of(hex)
		if owners[i] != ParchmentView.UNKNOWN or goods[2 * i] != 0 or goods[2 * i + 1] != 0:
			wrong.append("the texels of the undiscovered %s hold owner %d, good %d" % [hex, owners[i], goods[2 * i]])
	if Session.in_season():
		return  # land may have changed hands since the textures were told
	var with_goods: bool = node.mode() == MapModes.Mode.GOODS and node._goods_key == key
	var view := StateView.of(game.state)
	var n := game.map.hex_count()
	var sampled := 0
	var idx := _fog_lit_cursor % n
	for _scanned: int in n:
		if sampled >= FOG_SAMPLE:
			break
		var hex := game.map.hex_of(idx)
		if Knowledge.discovered(game, viewer, hex):
			sampled += 1
			var owner := Territory.owner_id(game, hex) if game.map.land[idx] == 1 else 0
			if owners[idx] != owner:
				wrong.append("the owner texel of %s is %d, the owner %d" % [hex, owners[idx], owner])
			var good := Economy.good_of(game, view, hex) if with_goods else -1
			if with_goods and int(goods[2 * idx]) != good + 1:
				wrong.append("the goods texel of %s is %d, the district makes %d" % [hex, goods[2 * idx], good])
		idx = (idx + 1) % n
	_fog_lit_cursor = idx


## What the parchment's names have laid out, when they show and read this viewer's discovered set: every entry stands on
## a discovered hex, and so do the middle and the corners of its box (a dot with no name: its hex only).
func _fog_check_names(app: App, game: Game, viewer: StringName, wrong: PackedStringArray) -> void:
	var map := app.map_scene()
	if map == null:
		return
	var names := map.parchment_names()
	if not names.visible or names._stale or names._viewer != viewer \
			or names._fog_key != MapModes.discovered_key(game, viewer) or names.placed().is_empty():
		return
	_bump(FOG_NAMES_COUNTER)
	var into := names.draw_base()  # screen px to map px
	for item: Dictionary in names.placed():
		if not Knowledge.discovered(game, viewer, item["hex"]):
			wrong.append("the %s '%s' stands on the undiscovered %s" % [item["kind"], item["text"], item["hex"]])
		if item.has("dot") and str(item["text"]) == "":
			continue
		var rect: Rect2 = item["rect"]
		var centre := rect.get_center()
		var half := rect.size * 0.499
		var angle := 0.0
		if item["kind"] == ParchmentLabels.KIND_COUNTRY:
			centre = item["centre"]
			half = (item["extent"] as Vector2) * 0.499
			angle = deg_to_rad(float(item["angle"]))
		for corner: Vector2 in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var hex := MapModes.hex_at_px(into * (centre + (half * corner).rotated(angle)))
			if game.map.has(hex) and not Knowledge.discovered(game, viewer, hex):
				wrong.append("the box of the %s '%s' reaches the undiscovered %s" % [item["kind"], item["text"], hex])
				break


## The map's army tokens (null when the map has no army layer yet).
func _fog_tokens(app: App) -> ArmyTokens:
	var map := app.map_scene()
	# Under a full screen (the Study) the map is hidden and stands still: it brings its tokens up to date when the screen
	# closes, so there is nothing a player could see to check until then.
	if map == null or app.stack().hides_world():
		return null
	var layer := map.get_node_or_null("MapArmies") as MapArmies
	return layer.tokens() if layer != null else null


## One undiscovered hex: its card is "Unexplored" and nothing else, no people are shown, no other country's token stands on it.
## What it tells is added to `wrong`; the caller checks the list once (GUT keeps the text of every passed check).
func _fog_check_hex(game: Game, viewer: StringName, hex: Vector2i, tokens: ArmyTokens, wrong: PackedStringArray) -> void:
	_bump("fog_hexes")
	var card := HexCard.of(game, hex)
	if str(card.get("title", "")) != "Unexplored":
		wrong.append("the card of %s says '%s', not only Unexplored" % [str(hex), str(card.get("title", ""))])
	if str(card.get("owner", "")) != "":
		wrong.append("the card of %s names the owner '%s'" % [str(hex), str(card.get("owner", ""))])
	if bool(PeopleView.at(game, viewer, hex).get("shown", false)):
		wrong.append("%s shows people" % str(hex))
	if tokens == null:
		return
	for c: Country in game.countries:
		if c.tag != viewer and tokens.token_at(hex, c.tag) != null:
			wrong.append("an army token of %s stands on %s" % [str(c.tag), str(hex)])


## The hover card and the hex panel, when either shows an undiscovered hex: their visible text names no owner of it.
func _fog_check_panels(app: App, game: Game, viewer: StringName, tag: String) -> void:
	var hud := app.hud()
	var hover := hud.map_hover()
	if hover.is_card_visible() and hover.card() != null:
		var hovered := hover.hovered_hex()
		if hovered != MapInput.NO_HEX and not Knowledge.discovered(game, viewer, hovered):
			_fog_check_texts(hover.card(), game, hovered, "the hover card", tag)
	var panel := hud.tile_window()
	if panel.is_visible_in_tree() and panel.shown_hex() != MapInput.NO_HEX:
		var shown := panel.shown_hex()
		if not Knowledge.discovered(game, viewer, shown):
			_fog_check_texts(panel, game, shown, "the hex panel", tag)


## The visible text under `node` names no owner of the undiscovered hex `hex` (its tag and its long name).
func _fog_check_texts(node: Node, game: Game, hex: Vector2i, what: String, tag: String) -> void:
	_bump("fog_dark")
	var names := PackedStringArray()
	var owner_tag := Territory.owner_tag(game, hex)
	if owner_tag != &"" and owner_tag != game.player:
		names.append(String(owner_tag))
		var cdef := Countries.def_of(game, owner_tag)
		if cdef != null and str(cdef.long_name) != "":
			names.append(str(cdef.long_name))
	var texts := PackedStringArray()
	_fog_texts(node, texts)
	for text: String in texts:
		for owner_name: String in names:
			assert_false(text.contains(owner_name), "%s: %s shows the owner of an undiscovered hex: '%s'" % [tag, what, text])


## The text of every visible Label, RichTextLabel and Button under `node`, in tree order.
static func _fog_texts(node: Node, out: PackedStringArray) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree():
		return
	if node is Label or node is RichTextLabel or node is Button:
		var text := str(node.get("text"))
		if text != "":
			out.append(text)
	for child: Node in node.get_children():
		_fog_texts(child, out)


## Every foreign army out of sight is in no view; every foreign army the listing gives is in sight.
func _fog_check_armies(game: Game, viewer: StringName, tokens: ArmyTokens, tag: String) -> void:
	for army: Army in game.armies:
		if army.tag == viewer or Knowledge.sees(game, viewer, army.hex):
			continue
		_bump("fog_armies_hidden")
		assert_false(ArmyView.visible(game, viewer, army), "%s: an army out of sight is in no view" % tag)
		if tokens != null:
			var leftover := tokens.token_at(army.hex, army.tag)
			assert_null(leftover, "%s: an army out of sight has no token (token visible %s, walkers %d, view %s, version %d)" % [tag, str(leftover.visible) if leftover != null else "-", tokens.walker_count(), str(ArmyView.visible(game, viewer, army)), game.version])
	for seen: Dictionary in Knowledge.armies_seen(game, viewer):
		var army := seen["army"] as Army
		if army.tag != viewer:
			assert_true(Knowledge.sees(game, viewer, army.hex), "%s: an army the listing gives is in sight" % tag)
