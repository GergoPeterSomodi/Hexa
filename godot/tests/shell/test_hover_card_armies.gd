## The map's hex card on a hex with many own armies stays on the screen: three or more are one summed line, and two with long
## names wrap onto more lines (HoverCard.MAX_AMOUNT_WIDTH). The App at 1280 x 720 and UI scale 125 %, the smallest logical
## screen, Genoa's 1480 game; the pointer at the screen's far corner, on open land of Genoa (a town's card is taller than
## this screen with no army on it, so a town is not used). Every case names its planted fault (P).
extends GutTest

const APP_SCENE := preload("res://shell/app/app.tscn")
const TAG := &"GEN"
const FRAME_LIMIT := 600
const LONG_NAME := "Eleventh Army of Hospice Little Saint Bernard"
const OTHER_LONG_NAME := "Twelfth Army of Castelnuovo di Garfagnana"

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
	Session.save_dir = "user://test_hover_card_armies_saves"
	RunLock.path = "user://test_hover_card_armies_running.lock"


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


## The game up. Returns a land hex of Genoa with no settlement and no army.
func _start() -> Vector2i:
	var size := Display.logical_size(Vector2i(1280, 720), 1.25)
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
	s.set_value("display/ui_scale", "125")
	_app.set_settings_override(s)
	_harness.viewport.add_child(_app)
	for _i: int in FRAME_LIMIT:
		if _app.map_scene() != null and _app.stack().count() == 0 and not _app.is_starting():
			break
		await get_tree().process_frame
	_app.map_scene().finish_loading()
	await _frames(3)
	var g := Session.game
	for i: int in Territory.districts(g, Countries.by_tag(g, TAG).id):
		var hex := g.map.hex_of(i)
		if g.map.is_land(hex) and g.state.main_use[i] != Economy.SETTLEMENTS and Armies.at(g, hex).is_empty():
			return hex
	fail_test("Genoa has no open land")
	return MapInput.NO_HEX


func _army(hex: Vector2i, name: String) -> Army:
	var a := Armies.create(Session.game, TAG, hex, name)
	Armies.add_units(Session.game, a, 0, 1, Session.game.turn - 1, hex)
	Session.game.version += 1
	return a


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


func test_two_long_armies_wrap_and_stay_on_the_screen() -> void:
	var hex := await _start()
	var first := _army(hex, LONG_NAME)
	var second := _army(hex, OTHER_LONG_NAME)
	var card := await _hover(hex)
	var value := _value(card, "Armies")
	assert_not_null(value, "the Armies row")
	assert_true(value.text.contains(first.name) and value.text.contains(second.name), "both are named: %s" % value.text)
	assert_gt(value.get_line_count(), 1, "P: a value that never wraps")
	assert_eq(value.get_visible_line_count(), value.get_line_count(), "every line shows")
	assert_lte(value.size.x, HoverCard.MAX_AMOUNT_WIDTH + 1.0)
	_assert_on_screen(card, "two long armies")


func test_twelve_armies_are_one_short_line() -> void:
	var hex := await _start()
	var men := 0
	for i: int in 12:
		men += _army(hex, "%s %d" % [LONG_NAME, i + 1]).men()
	var card := await _hover(hex)
	var value := _value(card, "Armies")
	assert_not_null(value, "the Armies row")
	assert_eq(value.text, "12 armies: %s" % Words.men(men), "P: every army listed")
	assert_eq(value.get_line_count(), 1)
	_assert_on_screen(card, "twelve armies")


## The card shrinks again after a wrapped one.
func test_the_card_after_a_wrapped_one_has_its_own_size() -> void:
	var hex := await _start()
	_army(hex, LONG_NAME)
	_army(hex, OTHER_LONG_NAME)
	var card := await _hover(hex)
	var tall := card.size.y
	for a: Army in Armies.of_country(Session.game, TAG):
		if a.hex == hex:
			Armies.remove(Session.game, a)
	_army(hex, "Army of Genoa")
	card = await _hover(hex)
	assert_eq(_value(card, "Armies").get_line_count(), 1, "a short value keeps one line")
	assert_lt(card.size.y, tall, "P: a card that only grows")
	_assert_on_screen(card, "one short army")
