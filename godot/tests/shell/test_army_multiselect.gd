## Several armies selected at once, Merge and Split in half (the owner's multiple selection; ArmyGroup, ArmyPanelBase, MapInput's
## Shift+click and Shift+drag box, the keys army_merge and army_split_half). On the map: Shift+click and Ctrl+click add an army of
## yours or take it off, a Shift+drag box takes the armies of yours inside it (and does not pan), foreign armies never join, the
## rings follow, an army that leaves the game leaves the selection at once. In the panel: the ticks, the summary, Merge and Clear
## selection, Split in half and its words. Orders refuse with one hint while a group is selected. The merge and the split go through
## Session.act: logged, counted, and replayed to the same game.
extends GutTest

const SPLIT_TIP := "1 pikemen, 1 knights each"

var _game: Game = null
var _scene: MapScene = null
var _said: Array[String] = []
var _refused: Array[String] = []
var _pike := 0
var _xbow := 0
var _knight := 0


func before_each() -> void:
	Bindings.reset_defaults()
	_game = ArmyFixture.game()
	Session.start_game(_game)
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()
	_said.clear()
	_refused.clear()
	_armies().said.connect(func(text: String, _tone: StringName) -> void: _said.append(text))
	_scene.refused.connect(func(reason: String) -> void: _refused.append(reason))
	for i: int in _game.defs.units.size():
		match String(_game.defs.units[i].key):
			"pikemen":
				_pike = i
			"crossbowmen":
				_xbow = i
			"knights":
				_knight = i


func after_each() -> void:
	Session.end_game()
	Bindings.reset_defaults()
	await get_tree().process_frame


func _armies() -> MapArmies:
	return _scene.get_node("MapArmies") as MapArmies


func _group() -> ArmyGroup:
	return _armies().group()


## An army of the player's on `hex` with `mix` ({kind: companies}).
func _army(hex: Vector2i, mix: Dictionary) -> Army:
	var a := Armies.create(_game, ArmyFixture.TAG, hex, "Army of test")
	for kind: int in mix:
		Armies.add_units(_game, a, kind, int(mix[kind]), _game.turn - 1, hex)
	Armies.set_points(_game, a, Allowance.full(_game, a))
	_game.version += 1
	_armies().sync()
	return a


## Land hexes of the player's own ground beside `hex`, the first `n`.
func _lands_beside(hex: Vector2i, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: int in 6:
		var beside := ImproveRules.neighbour(hex, d)
		if _game.map.has(beside) and _game.map.is_land(beside) and out.size() < n:
			out.append(beside)
	return out


func _token_screen(hex: Vector2i, tag: StringName = ArmyFixture.TAG) -> Vector2:
	return _armies().tokens().token_at(hex, tag).get_global_transform_with_canvas() * Vector2(0.0, -25.0)


func _mouse(pressed: bool, at: Vector2, shift: bool = false, ctrl: bool = false) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = at
	ev.global_position = at
	ev.pressed = pressed
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	_scene.map_input()._unhandled_input(ev)
	_scene.camera_rig()._unhandled_input(ev)


func _click(at: Vector2, shift: bool = false, ctrl: bool = false) -> void:
	_mouse(true, at, shift, ctrl)
	_mouse(false, at, shift, ctrl)


func _move(to: Vector2, shift: bool = true) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = to
	ev.global_position = to
	ev.relative = Vector2(20.0, 20.0)
	ev.shift_pressed = shift
	_scene.map_input()._unhandled_input(ev)
	_scene.camera_rig()._unhandled_input(ev)


## A Shift+drag from `from` to `to` (a left press, two moves, a release).
func _box(from: Vector2, to: Vector2, shift: bool = true) -> void:
	_mouse(true, from, shift)
	_move(from.lerp(to, 0.5), shift)
	_move(to, shift)
	_mouse(false, to, shift)


func _press(action: StringName) -> void:
	var base := Bindings.events_for(action)[0] as InputEventKey
	for pressed: bool in [true, false]:
		var ev := base.duplicate() as InputEventKey
		ev.pressed = pressed
		_scene.map_input()._unhandled_input(ev)


## Two armies on two hexes and the hexes: [a, b, hex_a, hex_b].
func _two_apart() -> Array:
	var town := ArmyFixture.find_town(_game)
	var beside := _lands_beside(town, 2)
	var a := _army(town, {_pike: 2})
	var b := _army(beside[0], {_pike: 2})
	return [a, b, town, beside[0]]


# --- the map ----------------------------------------------------------------------------------------------------------

func test_shift_click_adds_an_army_and_a_second_shift_click_takes_it_off() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	_click(_token_screen(two[2] as Vector2i))
	assert_eq(_armies().selected_army(), a.id, "a plain click selects one army")
	_click(_token_screen(two[3] as Vector2i), true)
	assert_eq(_group().ids(), PackedInt32Array([a.id, b.id]), "Shift+click adds the other army, the first is the main one")
	assert_eq(_armies().selected_army(), a.id)
	assert_true(_armies().tokens().token_at(two[2] as Vector2i, ArmyFixture.TAG).ringed(), "its token rings")
	assert_true(_armies().tokens().token_at(two[3] as Vector2i, ArmyFixture.TAG).ringed(), "and the other one's too")
	assert_eq(_scene.selected, MapScene.NO_HEX, "the hex under the token is not selected")
	_click(_token_screen(two[3] as Vector2i), true)
	assert_eq(_group().ids(), PackedInt32Array([a.id]), "a second Shift+click takes it off")
	assert_false(_armies().tokens().token_at(two[3] as Vector2i, ArmyFixture.TAG).ringed(), "and its ring goes")
	_click(_token_screen(two[3] as Vector2i), false, true)
	assert_eq(_group().ids().size(), 2, "Ctrl+click adds like Shift+click")
	_click(_token_screen(two[3] as Vector2i), false, true)
	assert_eq(_group().ids().size(), 1, "and takes off again")


func test_shift_click_with_nothing_selected_selects_one_and_the_main_can_be_taken_off() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	_click(_token_screen(two[2] as Vector2i), true)
	assert_eq(_armies().selected_army(), a.id, "Shift+click with nothing selected is a plain selection")
	_click(_token_screen(two[3] as Vector2i), true)
	_click(_token_screen(two[2] as Vector2i), true)
	assert_eq(_armies().selected_army(), b.id, "taking the main one off hands the place to the next")
	assert_false(_group().is_group())
	_click(_token_screen(two[3] as Vector2i), true)
	assert_eq(_armies().selected_army(), -1, "taking off the last one clears the selection")


func test_a_plain_click_ends_the_group_and_so_does_tab_and_escape_ways() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	assert_true(_group().set_ids(PackedInt32Array([a.id, b.id])))
	_click(_token_screen(two[3] as Vector2i))
	assert_eq(_group().ids(), PackedInt32Array([b.id]), "a plain click selects just that army")
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	_armies().next_army()
	assert_false(_group().is_group(), "Tab goes on with one army")
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	_armies().clear_army()
	assert_eq(_group().ids().size(), 0, "clearing (Escape) lets every army go")
	assert_false(_armies().tokens().token_at(two[2] as Vector2i, ArmyFixture.TAG).ringed())
	assert_false(_armies().tokens().token_at(two[3] as Vector2i, ArmyFixture.TAG).ringed())


func test_a_stack_gives_its_next_army_to_each_shift_click() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 1})
	var b := _army(town, {_knight: 1})
	_click(_token_screen(town))
	_click(_token_screen(town), true)
	assert_eq(_group().ids(), PackedInt32Array([a.id, b.id]), "the stack's second army joins")
	_click(_token_screen(town), true)
	assert_eq(_group().ids(), PackedInt32Array([a.id]), "with all in, a click lets the last one go")


func test_shift_drag_selects_the_armies_inside_the_box_and_does_not_pan() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	_scene.camera_rig().look_at(_scene.view().centre_of(two[2] as Vector2i), 2.0, true)
	var far := _lands_beside(two[3] as Vector2i, 6)
	var third := Vector2i(-1, -1)
	for hex: Vector2i in far:
		if hex != (two[2] as Vector2i) and _game.map.is_land(hex):
			third = hex
			break
	var other := _army(third, {_pike: 1})
	var pa := _token_screen(two[2] as Vector2i)
	var pb := _token_screen(two[3] as Vector2i)
	var pc := _token_screen(third)
	var around := Rect2(pa, Vector2.ZERO).expand(pb).grow(6.0)
	assert_false(around.has_point(pc), "the third token is outside the box")
	var camera_at := _scene.camera().position
	_mouse(true, around.position, true)
	_move(around.end, true)
	assert_eq(_group().box().box(), Rect2(around.position, around.size), "the box is drawn while it is dragged")
	_mouse(false, around.end, true)
	assert_eq(_group().ids(), PackedInt32Array([a.id, b.id]), "the armies inside are selected")
	assert_false(_group().has(other.id), "the one outside is not")
	assert_eq(_group().box().box(), Rect2(), "the box is gone when it is let go")
	assert_eq(_scene.camera().position, camera_at, "a Shift+drag does not pan the camera")
	_click(_token_screen(two[2] as Vector2i))
	assert_eq(_group().ids().size(), 1)
	_box(around.position, around.end, false)
	assert_ne(_scene.camera().position, camera_at, "a drag without Shift is still the pan")
	assert_eq(_group().ids().size(), 1, "and selects nothing")


func test_a_box_takes_only_your_armies_and_an_empty_box_changes_nothing() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var enemy_hex := _lands_beside(two[3] as Vector2i, 6).filter(func(h: Vector2i) -> bool: return h != (two[2] as Vector2i))
	var foreign := ArmyFixture.army(_game, ArmyFixture.other_tag(_game), enemy_hex[0] as Vector2i, 0, 2)
	_game.version += 1
	_armies().sync()
	var rect := Rect2(Vector2(-4000.0, -4000.0), Vector2(8000.0, 8000.0))
	var found := _group().armies_in(rect)
	assert_true(found.has(a.id), "the whole screen holds your army")
	assert_false(found.has(foreign.id), "and never a foreign one, seen or not")
	_group().set_ids(PackedInt32Array([a.id]))
	_box(Vector2(5.0, 5.0), Vector2(40.0, 40.0))
	assert_eq(_group().ids(), PackedInt32Array([a.id]), "a box with no army of yours in it leaves the selection")
	assert_false(_group().toggle(foreign.id), "a foreign army cannot be added")


func test_the_box_takes_the_high_contrast_colours() -> void:
	var settings := Settings.new("macOS", true)
	settings.set_value("accessibility/high_contrast", true)
	_armies().read_settings(settings)
	_group().box().set_colours(Color.WHITE, Color.BLACK)
	_scene.map_input().box_changed.emit(Rect2(10.0, 10.0, 40.0, 40.0))
	assert_eq(_armies().highlight().colour("MAP_SELECT"), Tokens.HIGH_CONTRAST["MAP_SELECT"], "the set in use is high contrast")
	assert_true(_group().box().visible)
	_scene.map_input().box_changed.emit(Rect2())
	assert_false(_group().box().visible, "an empty box hides it")


func test_the_walkers_of_a_group_ring_too() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	var poses: Array[Dictionary] = []
	for army: Army in [a, b]:
		poses.append({"army": army.id, "tag": ArmyFixture.TAG, "from": army.hex, "to": army.hex, "t": 0.5, "shown": true})
	_armies().tokens().show_poses(poses)
	assert_true(_armies().tokens().walker(a.id).ringed(), "the main army's walker rings")
	assert_true(_armies().tokens().walker(b.id).ringed(), "and the other's")
	_armies().tokens().show_poses([] as Array[Dictionary])


# --- an army leaves ---------------------------------------------------------------------------------------------------

func test_an_army_that_is_gone_leaves_the_selection_at_once() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	var c := _army(ArmyFixture.find_town(_game), {_knight: 1})
	_group().set_ids(PackedInt32Array([a.id, b.id, c.id]))
	assert_true(bool(Session.act("disband", {"army": b.id})["ok"]))
	await get_tree().process_frame
	assert_eq(_group().ids(), PackedInt32Array([a.id, c.id]), "the army that was disbanded is out, the rest stay")
	assert_true(bool(Session.act("disband", {"army": a.id})["ok"]))
	await get_tree().process_frame
	assert_eq(_armies().selected_army(), c.id, "the main one gone, the next takes its place")
	assert_false(_group().is_group())
	assert_true(bool(Session.act("disband", {"army": c.id})["ok"]))
	await get_tree().process_frame
	assert_eq(_armies().selected_army(), -1, "the last one gone, nothing is selected")
	assert_eq(_group().ids().size(), 0)


func test_the_group_survives_a_sync_and_a_season_end() -> void:
	var two := _two_apart()
	_group().set_ids(PackedInt32Array([(two[0] as Army).id, (two[1] as Army).id]))
	Events.season_ended.emit(_game.turn)
	await get_tree().process_frame
	_armies().sync()
	assert_eq(_group().ids().size(), 2, "armies that are still there stay selected")


# --- orders -----------------------------------------------------------------------------------------------------------

func test_orders_refuse_with_one_hint_while_several_armies_are_selected() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	var goal := _lands_beside(two[2] as Vector2i, 1)[0]
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	var log := _game.action_log.size()
	assert_true(_armies().command(goal), "a right click is taken, it is no deselect")
	assert_false(_armies().extend_path(goal))
	assert_false(_armies().continue_army(a.id))
	assert_false(_armies().storm(a.id, goal))
	assert_eq(_refused.size(), 4)
	for line: String in _refused:
		assert_eq(line, ArmyGroup.HINT, "one clear hint")
	assert_eq(_game.action_log.size(), log, "nothing was ordered")
	assert_eq(a.hex, two[2] as Vector2i)
	assert_eq(_armies().reach_count(MapArmies.REACH_LAYER), 0, "no reach is drawn for a group")
	_group().toggle(b.id)
	_refused.clear()
	assert_true(_armies().command(goal), "one army is selected again: the order is the army's")
	assert_ne(_refused, [ArmyGroup.HINT] as Array[String])


# --- merge and split --------------------------------------------------------------------------------------------------

func test_merge_joins_the_armies_into_the_first_and_selects_it_alone() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 2, _knight: 1})
	var b := _army(town, {_xbow: 2})
	var c := _army(town, {_pike: 1})
	_group().set_ids(PackedInt32Array([a.id, b.id, c.id]))
	var plan := _group().merge_plan()
	assert_true(bool(plan["ok"]))
	assert_eq(int(plan["companies"]), 6)
	var before := Session.unsaved_actions
	var log := _game.action_log.size()
	assert_true(_group().merge())
	assert_eq(Session.unsaved_actions - before, 2, "two joins, each an unsaved action")
	assert_eq(_game.action_log.size() - log, 2, "each one logged")
	assert_eq(Armies.by_id(_game, a.id).units.size(), 6, "all the companies are in the first army")
	assert_null(Armies.by_id(_game, b.id))
	assert_null(Armies.by_id(_game, c.id))
	assert_eq(_group().ids(), PackedInt32Array([a.id]), "the merged army is selected alone")
	assert_eq(_said.size(), 1)
	assert_true(_said[0].begins_with("Merged 3 armies into the Army of test: 6 companies"), _said[0])


func test_merge_refuses_armies_on_different_hexes_and_one_army() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	assert_false(bool(_group().merge_plan()["ok"]))
	assert_eq(str(_group().merge_plan()["reason"]), "the armies stand on different hexes")
	var log := _game.action_log.size()
	assert_false(_group().merge())
	assert_eq(_refused, ["The armies stand on different hexes"] as Array[String], "the reason is said")
	assert_eq(_game.action_log.size(), log, "nothing changed")
	assert_eq(_group().ids().size(), 2, "and the selection is as it was")
	_group().set_ids(PackedInt32Array([a.id]))
	assert_eq(str(_group().merge_plan()["reason"]), ArmyGroup.MERGE_ONE, "one army: merge asks for more")


func test_split_in_half_splits_by_kind_and_keeps_the_army_selected() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 2, _knight: 2})
	_armies().select_army(a.id)
	assert_eq(ArmyGroup.halves_text(_game, a.id), SPLIT_TIP, "the tooltip's words")
	var before := Session.unsaved_actions
	assert_true(_group().split())
	assert_eq(Session.unsaved_actions - before, 1, "one unsaved action")
	assert_eq(Armies.by_id(_game, a.id).units.size(), 2)
	assert_eq(_armies().selected_army(), a.id, "the original stays selected")
	var born := 0
	for other: Army in _game.armies:
		if other.id != a.id and other.hex == town and other.units.size() == 2:
			born = other.id
	assert_gt(born, 0, "the new army stands beside it")
	var kinds := {}
	for u: Unit in Armies.by_id(_game, born).units:
		kinds[u.kind] = int(kinds.get(u.kind, 0)) + 1
	assert_eq(kinds, {_pike: 1, _knight: 1}, "the composition stays about the same")
	assert_true(_said[0].begins_with("Split the Army of test in half: the new Second Army of test has 2 companies"), _said[0])


func test_split_refuses_one_company_and_a_group() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 1})
	var b := _army(town, {_pike: 2})
	assert_eq(_group().split_reason(), ArmyGroup.SELECT_FIRST, "nothing selected")
	_armies().select_army(a.id)
	assert_ne(_group().split_reason(), "", "one company cannot be split")
	assert_false(_group().split())
	assert_eq(ArmyGroup.halves_text(_game, a.id), "", "and has no halves")
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	assert_eq(_group().split_reason(), ArmyGroup.SPLIT_GROUP)
	assert_false(_group().split())
	assert_eq(_refused.size(), 2)


func test_the_keys_merge_and_split_and_the_clash_rules_hold() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 2, _knight: 2})
	var b := _army(town, {_pike: 1})
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	_press(&"army_split_half")
	assert_eq(_refused, [ArmyGroup.SPLIT_GROUP] as Array[String], "the split key with a group says why")
	_press(&"army_merge")
	assert_eq(Armies.by_id(_game, a.id).units.size(), 5, "the merge key joins them")
	assert_null(Armies.by_id(_game, b.id))
	_press(&"army_split_half")
	assert_eq(Armies.by_id(_game, a.id).units.size(), 3, "the split key halves the army (5 companies: the odd one stays)")
	var res := Bindings.apply_overrides({"army_merge": "G"})
	assert_false(bool(res["ok"]), "a key that another action has is refused")
	assert_eq((res["conflicts"] as Dictionary).get(&"army_merge"), &"view_grid")
	assert_eq(Bindings.key_caps_for(&"army_merge"), ["Shift+M"] as Array[String], "the default is on show for the hover")


func test_keys_do_nothing_while_the_map_is_off() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 2})
	var b := _army(town, {_pike: 1})
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	_scene.map_input().enabled = false
	_press(&"army_merge")
	assert_not_null(Armies.by_id(_game, b.id), "a screen in front takes the keyboard: no merge")
	_scene.map_input().enabled = true


func test_the_replay_of_a_merge_and_a_split_through_the_session_is_the_same_game() -> void:
	var turin := Vector2i(5, 9)
	var g := EconomyFixture.game(&"SAV", false, true, EconomyFixture.SEED, false, false)
	var c := Countries.by_tag(g, &"SAV")
	g.dev_money(&"SAV", 3000 - c.treasury)
	var iron := g.defs.good_id(&"iron")
	g.dev_goods(&"SAV", iron, 40 - c.stock[iron])
	g.dev_people(turin, 20000)
	var first := ArmyFixture.raise_now(g, {"hex": turin, "kind": 0, "count": 5, "tag": &"SAV"})
	assert_true(bool(first.get("ok", false)), str(first.get("reason", "")))
	Session.start_game(g)
	var army := int(first["army"])
	var split := ArmyRegroup.split_in_half(Session.game, &"SAV", army, Session.act)
	assert_true(bool(split["ok"]), str(split["reason"]))
	var again_split := ArmyRegroup.split_in_half(Session.game, &"SAV", army, Session.act)
	assert_true(bool(again_split["ok"]), str(again_split["reason"]))
	var before := Session.unsaved_actions
	var joined := ArmyRegroup.merge_all(Session.game, &"SAV",
			PackedInt32Array([army, int(split["army"]), int(again_split["army"])]), Session.act)
	assert_eq(Session.unsaved_actions - before, 2, "each join counts as an unsaved action")
	var again := Replay.run(g.map, g.defs, g.scenario.id, g.seed_value, g.action_log)
	assert_eq(again.digest(), g.digest(), "the logged steps play the same game again")
	assert_eq(Armies.by_id(again, army).units.size(), 5)


# --- the panel --------------------------------------------------------------------------------------------------------

func _panel(scale: float = 1.0) -> ArmyPanel:
	var panel := (load("res://shell/panels/army_panel.tscn") as PackedScene).instantiate() as ArmyPanel
	panel.theme = KitTheme.load_for(scale)
	add_child_autofree(panel)
	return panel


func test_the_panel_lists_the_armies_here_with_ticks_and_ticks_make_the_group() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 2})
	var b := _army(town, {_knight: 2})
	var panel := _panel()
	_armies().select_army(a.id)
	panel.show_army(a.id)
	assert_eq(panel.action_button("split_half").tooltip_text.begins_with("1 pikemen"), true, "Split in half's hover (a pikemen and a pikemen)")
	var rows := ArmyGroupView.rows(_game, ArmyFixture.TAG, PackedInt32Array([a.id]))
	assert_eq(rows.size(), 2, "both armies on the hex are listed")
	assert_true(bool(rows[0]["selected"]) and not bool(rows[1]["selected"]))
	var ticks := panel.body().find_children("*", "CheckBox", true, false).filter(func(n: Node) -> bool:
		return (n as CheckBox).accessibility_name.begins_with("Select Army"))
	assert_eq(ticks.size(), 2, "a tick each")
	(ticks[1] as CheckBox).button_pressed = true
	assert_eq(_group().ids(), PackedInt32Array([a.id, b.id]), "a tick adds the army, as Shift+click does")
	assert_true(panel.shown_army() == a.id)
	assert_eq(panel.cartouche_title, "2 armies")
	assert_not_null(panel.action_button("merge_group"), "the group has its Merge button")
	assert_null(panel.action_button("halt"), "and none of the single army's orders")
	var merge := panel.action_button("merge_group")
	assert_eq(merge.text, "Merge 4 companies", "the label says what comes out")
	assert_true(merge.tooltip_text.begins_with("4 companies, "), merge.tooltip_text)
	assert_false(merge.disabled)
	var again := panel.body().find_children("*", "CheckBox", true, false).filter(func(n: Node) -> bool:
		return (n as CheckBox).accessibility_name.begins_with("Select Army"))
	(again[1] as CheckBox).button_pressed = false
	assert_eq(_group().ids(), PackedInt32Array([a.id]), "unticking takes it out again")
	assert_null(panel.action_button("merge_group"), "one army: the plain panel is back")


func test_the_panel_merges_with_a_button_and_clears_the_selection() -> void:
	var town := ArmyFixture.find_town(_game)
	var a := _army(town, {_pike: 2})
	var b := _army(town, {_knight: 2})
	var panel := _panel(1.25)
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	panel.show_army(a.id)
	Events.army_group_changed.emit(_group().ids())
	assert_true(ArmyGroupView.summary(_game, _group().ids()).begins_with("2 armies selected, 4 companies"))
	panel.action_button("clear_group").pressed.emit()
	assert_eq(_armies().selected_army(), -1, "Clear selection lets the armies go")
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	panel.show_army(a.id)
	Events.army_group_changed.emit(_group().ids())
	panel.action_button("merge_group").pressed.emit()
	assert_null(Armies.by_id(_game, b.id), "the Merge button merges")
	assert_eq(Armies.by_id(_game, a.id).units.size(), 4)
	assert_eq(_group().ids(), PackedInt32Array([a.id]))


func test_split_in_half_sits_above_the_company_list() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var panel := _panel()
	_armies().select_army(a.id)
	panel.show_army(a.id)
	var half := panel.action_button("split_half")
	assert_not_null(half)
	var all := panel.find_children("*", "", true, false)
	var boxes := panel.find_children("*", "CheckBox", true, false)
	assert_false(boxes.is_empty(), "the company list has check boxes")
	assert_true(all.find(half) < all.find(boxes[0]), "Split in half comes before the first company")
	assert_true(all.find(half) < all.find(panel.action_button("split_army")), "and before the Actions block")


func test_the_panel_refuses_a_merge_across_hexes_and_a_split_of_one_company() -> void:
	var two := _two_apart()
	var a := two[0] as Army
	var b := two[1] as Army
	var panel := _panel()
	_group().set_ids(PackedInt32Array([a.id, b.id]))
	panel.show_army(a.id)
	Events.army_group_changed.emit(_group().ids())
	var merge := panel.action_button("merge_group")
	assert_true(merge.disabled, "armies on two hexes cannot merge")
	assert_eq(merge.tooltip_text, "the armies stand on different hexes", "the reason is the hover")
	assert_true(panel.reason_texts().has("The armies stand on different hexes"), "and a line under the buttons")
	var solo := _army(ArmyFixture.find_town(_game), {_pike: 1})
	_armies().select_army(solo.id)
	panel.show_army(solo.id)
	assert_null(panel.action_button("split_half"), "one company has no Split in half button")
	assert_not_null(panel.action_button("split_army"), "and keeps the tick-the-companies Split off")
