## The queue's news on screen (docs/design/recruitment-queue.md sections 6 and 8; task RQ10) in the map scene and the
## cards: a lost queue puts up one notice card and a queued company none, the task flag takes the queue's reminders, and the
## name plates name the villages the map leaves unnamed. Genoa (ArmyFixture.TAG) is the player.
extends GutTest

const GEN := &"GEN"
const SAV := &"SAV"
const BESANCON := Vector2i(1, 0)

var _g: Game = null
var _hex := Vector2i(-1, -1)


func before_each() -> void:
	_g = ArmyFixture.game()
	ArmyFixture.rich(_g)
	_hex = ArmyFixture.find_town(_g)
	ArmyFixture.town(_g, _hex)
	ArmyFixture.barracks(_g, _hex)
	Session.start_game(_g)


func after_each() -> void:
	Session.end_game()
	await get_tree().process_frame


func test_a_lost_queue_puts_up_a_card_and_queuing_none() -> void:
	var cards := (load("res://shell/hud/notifications.tscn") as PackedScene).instantiate() as Notifications
	cards.theme = KitTheme.load_for(1.0)
	add_child_autofree(cards)
	assert_true(bool(Session.act("raise", {"hex": _hex, "kind": 0, "count": 2})["ok"]))
	assert_eq(cards.card_count(), 0, "queuing is no notice")
	assert_eq(Session.dev_transfer([_hex] as Array[Vector2i], SAV), 1)
	var lost: Array = cards.cards().filter(func(c: Dictionary) -> bool: return str(c["text"]).contains(" was lost: "))
	assert_eq(lost.size(), 1, str(cards.cards()))
	if lost.size() == 1:
		assert_eq([lost[0]["hex"], lost[0]["tone"]], [_hex, &"bad"])


func test_the_task_flag_takes_a_waiting_queue_at_once() -> void:
	var flag := (load("res://shell/hud/task_flag.tscn") as PackedScene).instantiate() as TaskFlag
	flag.theme = KitTheme.load_for(1.0)
	add_child_autofree(flag)
	ArmyFixture.army(_g, GEN, _hex, 0, _g.defs.stack_limit)
	var waits := func() -> Array:
		return flag.lines().filter(func(l: Dictionary) -> bool: return l["kind"] == &"queue_waits")
	flag.refresh()
	assert_eq((waits.call() as Array).size(), 0)
	assert_true(bool(Session.act("raise", {"hex": _hex, "kind": 0, "count": 1})["ok"]))
	assert_eq((waits.call() as Array).size(), 1, "no room on the hex: told as soon as it is queued")


func test_the_name_plates_name_the_unnamed_villages() -> void:
	var scene := (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	scene.preload_next_season = false
	add_child_autofree(scene)
	scene.finish_loading()
	var names: Dictionary = scene.labels().get("_names")
	assert_eq([names.size(), names.get(BESANCON)], [13, "Besançon"], "the scene hands the plates the names")
	var at := Transform2D(Vector2(1.0, 0.0), Vector2(0.0, 1.0), Vector2(640.0, 360.0) - MapTiles.cell_centre(BESANCON))
	var screen := Rect2(0.0, 0.0, 1280.0, 720.0)
	var plates := func(given: Dictionary) -> Array:
		return MapLabels.layout(_g.map, at, screen, ThemeDB.fallback_font, [], null, {}, Callable(), given).filter(
			func(p: Dictionary) -> bool: return p["hex"] == BESANCON).map(func(p: Dictionary) -> String: return p["name"])
	assert_eq(plates.call(names), ["Besançon"])
	assert_eq(plates.call({}), [], "the map's data alone names no plate there")
