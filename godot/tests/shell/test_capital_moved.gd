## A capital that moves (docs/design/recruitment-queue.md 4.4; task RQ8b) in the map scene: the capital_moved event reaches the
## bus, the pennant and the capital plate of the names follow the move at once, and another country's capital that moves to
## land the player has not discovered shows nowhere. Genoa (ArmyFixture.TAG) is the player, thinned to its land sight.
extends GutTest

const GENOA := Vector2i(8, 13)
const SAVONA := Vector2i(6, 13)

var _g: Game = null
var _scene: MapScene = null
var _moves: Array = []


func before_each() -> void:
	_g = WarFixture.game()
	FogFixture.thin(_g, ArmyFixture.TAG, 0)
	Session.start_game(_g)
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()
	_scene.capital_marks().set_mode(MapModes.Mode.OWNER)
	_moves.clear()
	Events.capital_moved.connect(_on_moved)


func after_each() -> void:
	if Events.capital_moved.is_connected(_on_moved):
		Events.capital_moved.disconnect(_on_moved)
	Session.end_game()


func _on_moved(tag: StringName, from: Vector2i, to: Vector2i) -> void:
	_moves.append([tag, from, to])


func _pennant_at(tag: StringName) -> Variant:
	var node := _scene.capital_marks().get_node_or_null("Pennant_%s" % String(tag)) as Node2D
	return node.position if node != null else null


func test_the_players_capital_moves_and_its_pennant_and_plate_follow() -> void:
	assert_eq(ArmyFixture.TAG, &"GEN", "precondition: Genoa plays")
	WarFixture.at_war(_g, &"SAV", &"GEN")
	assert_eq(_pennant_at(&"GEN"), MapTiles.cell_centre(GENOA) + Vector2(0.0, CapitalMarks.OFFSET_Y))
	Occupation.capture(_g, GENOA, &"SAV", &"storm", {})
	Session.drain()
	assert_eq(_moves, [[&"GEN", GENOA, SAVONA]], "the bus tells of the move")
	assert_eq(_pennant_at(&"GEN"), MapTiles.cell_centre(SAVONA) + Vector2(0.0, CapitalMarks.OFFSET_Y), "the pennant follows")
	assert_true(_scene.labels().capitals().has(SAVONA), "the capital plate is Savona's now")
	assert_false(_scene.labels().capitals().has(GENOA))


## Savoy's Turin discovered by the player (and nothing around it): Milan takes Turin, Savoy's capital moves to Geneva, which
## the player has not discovered, so the pennant goes from Turin and shows nowhere; no word of it reaches the player.
func test_another_capital_moved_to_undiscovered_land_shows_no_pennant() -> void:
	var turin := Vector2i(5, 9)
	var geneva := Vector2i(1, 4)
	Sight.see_path(_g, ArmyFixture.TAG, [turin] as Array[Vector2i], 0)
	await wait_process_frames(2)
	assert_true(Knowledge.discovered(_g, ArmyFixture.TAG, turin), "precondition: Turin discovered")
	assert_false(Knowledge.discovered(_g, ArmyFixture.TAG, geneva), "precondition: Geneva not")
	assert_eq(_pennant_at(&"SAV"), MapTiles.cell_centre(turin) + Vector2(0.0, CapitalMarks.OFFSET_Y))
	WarFixture.at_war(_g, &"MLO", &"SAV")
	(_scene.get("_parchment") as Object).set("_names_stale", false)
	Occupation.capture(_g, turin, &"MLO", &"walk", {})
	Session.drain()
	assert_eq(Countries.by_tag(_g, &"SAV").capital, geneva, "precondition: it moved to Geneva")
	assert_eq(_moves, [[&"SAV", turin, geneva]], "the shell hears the event and lays the marks out again")
	assert_null(_pennant_at(&"SAV"), "no pennant on undiscovered Geneva, none left on Turin")
	assert_true(_scene.labels().capitals().has(geneva) and not _scene.labels().capitals().has(turin),
		"the names' capital set follows the move (each plate shows only on discovered land)")
	# The handler alone (a capture also touches the hex, which refreshes the parchment too): the move by itself makes the
	# parchment read its towns again, as a white peace's move with no other change needs.
	(_scene.get("_parchment") as Object).set("_names_stale", false)
	Events.capital_moved.emit(&"SAV", turin, geneva)
	assert_true(bool((_scene.get("_parchment") as Object).get("_names_stale")), "the parchment reads its towns again")
	var entry: Dictionary = _g.chronicle.entries.filter(func(c: Dictionary) -> bool: return str(c["kind"]) == "capital_moved")[0]
	assert_eq(LogLines.line_of(_g, entry, ArmyFixture.TAG), {}, "no line for the player")
