## Every hex hover card fits the window (#517): a town, the capital with its rows, and open land are measured at interface
## scales 100 % and 125 % at 1280 x 720, the smallest logical screen; the card stays inside the map area under the HUD.
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const TAG := &"GEN"
const FRAME_LIMIT := 600

var _harness: UIHarness = null
var _app: App = null
var _screen := Vector2.ZERO
var _old_save_dir := ""
var _old_lock_path := ""
var _old_ai := true
var _prev_game: Game = null


func before_each() -> void:
	Bindings.reset_defaults()
	_prev_game = Session.game
	_old_save_dir = Session.save_dir
	_old_lock_path = RunLock.path
	_old_ai = Session.ai_enabled
	Session.ai_enabled = false
	Session.save_dir = "user://test_hover_card_fit_saves"
	RunLock.path = "user://test_hover_card_fit_running.lock"


func after_each() -> void:
	Session.end_game()
	if _harness != null:
		_harness.dispose()
		_harness = null
	for slot: String in SaveFile.SLOTS + SaveFile.AUTO_SLOTS:
		SaveFile.remove(slot, Session.save_dir)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Session.save_dir))
	RunLock.clear()
	Session.save_dir = _old_save_dir
	RunLock.path = _old_lock_path
	Session.ai_enabled = _old_ai
	Session.game = _prev_game
	Bindings.reset_defaults()
	RenderingServer.set_default_clear_color(MapScene.SEA_COLOUR)


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


## The game up at the interface scale `ui` (1.0 or 1.25) on a 1280 x 720 window.
func _start(ui: float) -> void:
	var size := Display.logical_size(Vector2i(1280, 720), ui)
	_screen = Vector2(size)
	_harness = UIHarness.new(size)
	_harness.mount(self)
	_app = APP_SCENE.instantiate() as App
	_app.settings_path = ""
	_app.allow_tree_quit = false
	_app.pause_tree_when_modal = false
	_app.cli_args_override = PackedStringArray(["--new-game", "--country=GEN", "--seed=1480"])
	var s := Settings.new("macOS", true)
	s.set_value("state/help_seen", true)
	s.set_value("graphics/preload_next_season", false)
	s.set_value("game/autosave", "off")
	s.set_value("display/ui_scale", str(int(ui * 100.0)))
	_app.set_settings_override(s)
	_harness.viewport.add_child(_app)
	for _i: int in FRAME_LIMIT:
		if _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting():
			break
		await get_tree().process_frame
	_app.map_scene().finish_loading()
	await _frames(3)


## The hex card of `hex` as the map's hover shows it, the pointer in the lower right corner, once it has settled.
func _hover(hex: Vector2i) -> HoverCard:
	var hover := _app.hud().map_hover()
	hover.hover_cards_enabled = true
	hover.hover_delay_sec = 0.0
	hover.on_hover_changed(MapInput.NO_HEX)
	hover.on_hover_changed(hex, _screen - Vector2(4.0, 4.0))
	await _frames(6)
	return hover.card()


## The value label of the card's row `title`, or null.
func _value(card: HoverCard, title: String) -> Label:
	for row: Node in card.rows_container().get_children():
		var text := row.get_node_or_null(^"Text") as Label
		if text != null and text.text == title and not row.is_queued_for_deletion():
			return row.get_node_or_null(^"Amount") as Label
	return null


func _assert_on_screen(card: HoverCard, what: String) -> void:
	assert_true(card.visible, "%s: the card shows" % what)
	var rect := card.get_global_rect()
	assert_true(Rect2(Vector2.ZERO, _screen).encloses(rect), "%s: the card %s is on the screen %s" % [what, rect, _screen])
	assert_almost_eq(card.size.y, card.get_combined_minimum_size().y, 1.0, "%s: no empty height" % what)


## Every settlement hex of Genoa, the capital first.
func _towns() -> Array[Vector2i]:
	var g := Session.game
	var cdef := Countries.by_tag(g, TAG)
	var out: Array[Vector2i] = [cdef.capital]
	for i: int in Territory.districts(g, cdef.id):
		var hex := g.map.hex_of(i)
		if g.state.main_use[i] == Economy.SETTLEMENTS and not out.has(hex):
			out.append(hex)
	return out


func _check_fit(ui: float) -> void:
	await _start(ui)
	var g := Session.game
	var area := _app.hud().map_hover().size
	assert_gt(area.y, 0.0, "the hover area has a size")
	var hexes := _towns()
	hexes.append(g.map.hex_of(Territory.districts(g, Countries.by_tag(g, TAG).id)[0]))
	for hex: Vector2i in hexes:
		var card := await _hover(hex)
		assert_true(card.visible, "the card of %s shows" % hex)
		var h := card.get_combined_minimum_size().y
		assert_lte(h, area.y, "P: the card of %s (%s) is %d px high, the map area %d px at %d %%" % [
			hex, card.accessibility_name, int(h), int(area.y), int(ui * 100.0)])
		assert_true(Rect2(Vector2.ZERO, area).encloses(Rect2(card.position, card.size)), "%s: inside the area %s, is %s" % [
			hex, area, Rect2(card.position, card.size)])


func test_every_hex_card_fits_at_100_percent() -> void:
	await _check_fit(1.0)


func test_every_hex_card_fits_at_125_percent() -> void:
	await _check_fit(1.25)



## The capital with an army of yours on it, the tallest everyday card.
func test_the_capital_with_an_army_fits_at_125_percent() -> void:
	await _start(1.25)
	var capital := Countries.by_tag(Session.game, TAG).capital
	var a := Armies.create(Session.game, TAG, capital, "Army of Genoa")
	Armies.add_units(Session.game, a, 0, 2, Session.game.turn - 1, capital)
	Session.game.version += 1
	var area := _app.hud().map_hover().size
	var card := await _hover(capital)
	assert_lte(card.get_combined_minimum_size().y, area.y, "P: %d px high in %d" % [int(card.get_combined_minimum_size().y), int(area.y)])
