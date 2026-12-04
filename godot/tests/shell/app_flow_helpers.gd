## Helpers shared by the M4 App tests (tests/shell/test_app_flow.gd and test_app_flow_m4.gd): rows of the tile window, toasts,
## the chips' texts and the keys of a SubViewport, and the console's setup raise. Pure statics: the tests own the nodes and the
## waiting.
class_name AppFlowHelpers
extends RefCounted


## The tile window's button named `prefix`: "Cancel the work" is the job line's, any other prefix names a Buildings row ("Build
## woodland") and gives its hammer. Null when there is none.
static func row_button(app: App, prefix: String) -> Button:
	var window := app.hud().tile_window()
	for button: Button in window.action_buttons():
		if button.text.begins_with(prefix):
			return button
	var row := row_of(app, prefix)
	return row.hammer() if row != null else null


## The Buildings row whose name starts with `prefix` ("" is the first row), or null.
static func row_of(app: App, prefix: String) -> BuildingRow:
	for row: BuildingRow in app.hud().tile_window().building_rows():
		if row.name_text().begins_with(prefix):
			return row
	return null


## The pointer enters the row of `button` (its hammer or the row itself) on `hex`: the row's hover card shows, and the works
## card of its option opens as the old panel's hover did (WorksFlow.show_card, no focus taken).
static func hover_card(app: App, hex: Vector2i, button: Control) -> void:
	var row := _row_above(button)
	if row == null:
		button.mouse_entered.emit()
		return
	row.mouse_entered.emit()
	var option: Dictionary = row.data().get("option", {})
	if not option.is_empty():
		app.requests().works.show_card(hex, {"action": option["action"], "family": option["family"]}, false)


## The pointer leaves the row of `button`.
static func hover_out(button: Control) -> void:
	var row := _row_above(button)
	(row if row != null else button).mouse_exited.emit()


static func _row_above(node: Node) -> BuildingRow:
	var at := node
	while at != null and not (at is BuildingRow):
		at = at.get_parent()
	return at as BuildingRow


static func toasts(app: App) -> Array[String]:
	return app.hud().toast_host().messages()


static func has_toast(app: App, part: String) -> bool:
	return toasts(app).any(func(m: String) -> bool: return m.contains(part))


## A console raise as a test's setup ("raise c r kind [n]", also with "as TAG"): ArmyFixture.raise_now with the console as its
## door and Session.dev_muster as its muster, so the companies are queued by the console and stand now; a settlement the
## raiser holds with no barracks gets one first through Session.dev_barracks (all logged). The console's answer of the raise.
## A test about the console's raise calls DevCommands.run itself.
static func console_raise(ctx: ShellContext, line: String) -> String:
	var said: Array[String] = [""]
	var door := func(_action: String, _args: Dictionary) -> Dictionary:
		var first := Session.game.next_muster_id
		said[0] = DevCommands.run(line, ctx)
		var ids: Array[int] = []
		for id: int in range(first, Session.game.next_muster_id):
			ids.append(id)
		return {"ok": said[0].begins_with("Done"), "reason": said[0], "musters": ids}
	var args: Dictionary = DevCommands.parse(line, Session.game)["args"]
	var hex: Variant = args.get("hex")
	if hex is Vector2i and Recruiting.holds(Session.game, StringName(str(args.get("tag", Session.player_tag()))), hex as Vector2i):
		ArmyFixture.barracks(Session.game, hex as Vector2i, Session)
	ArmyFixture.raise_now(Session.game, args, door, Session.dev_muster)
	return said[0]


## A live battle (one the player's march opened) fought to its end by Auto: for a test that is about what follows it.
static func fight_out() -> void:
	var battle := BattleLive.live(Session.game) if Session.game != null else null
	if battle != null:
		Session.act("battle_auto", {"hex": battle.hex})


## A war begun a season ago in the running game, and Savoyard armies of six companies beside Vercelli and Chivasso, each
## with a Milanese army of three one walk away: [[army, hex of its enemy], ...], fewer when no enemy fits.
static func two_fronts() -> Array:
	var g := Session.game
	g.turn += 2
	WarFixture.at_war(g, &"SAV", &"MLO")
	var out: Array = []
	for home: Vector2i in [Vector2i(6, 9), Vector2i(5, 10)]:
		var army := ArmyFixture.army(g, &"SAV", home, 0, 6, 0)
		army.points = Allowance.full(g, army)
		army.name = "Army of front %d" % out.size()
		for d: int in 6:
			var n := g.map.neighbour(home, d)
			if g.map.index_of(n) < 0 or not g.map.is_land(n) or not Armies.at(g, n).is_empty():
				continue
			var enemy := ArmyFixture.army(g, &"MLO", n, 0, 3, 0)
			g.version += 1
			Sight.refresh(g)
			var leg := MovePreview.leg_of(g, &"SAV", army.id, n)
			if bool(g.check("march", {"army": army.id, "goal": n, "tag": &"SAV"})["ok"]) \
					and int(leg.get("points_after", -1)) >= 0 and not (leg["hexes"] as Array).is_empty() and leg["end"] == n:
				out.append([army.id, n])
				break
			Armies.remove(g, enemy)
	g.version += 1
	Sight.refresh(g)
	return out


## The Ducats chip's value as the bar shows it ("610").
static func ducats_shown(app: App) -> String:
	return app.hud().chips().ducats_chip().value_label().text


## The lines of a hover card ({title, lines}) as "text tone amount" strings.
static func card_lines(card: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for line: Variant in card["lines"]:
		out.append(" ".join(PackedStringArray((line as Array).map(func(part: Variant) -> String: return str(part)))))
	return out


## The text of every Label and Button under `node`.
static func labels_under(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		elif child is Button:
			out.append((child as Button).text)
		out.append_array(labels_under(child))
	return out


## The platform's undo chord (Ctrl or Cmd with Z), pressed and released.
static func undo_key(vp: SubViewport) -> void:
	for pressed: bool in [true, false]:
		var ev := Bindings.events_for(&"game_undo_work")[0].duplicate() as InputEventKey
		ev.pressed = pressed
		vp.push_input(ev)


## #523: a season has been played and nothing is open: the game turn passed `from_turn`, the flow is idle and no screen is up.
static func season_settled(app: App, from_turn: int) -> bool:
	return Session.game.turn > from_turn and app.requests().flow.state() == SeasonFlow.State.IDLE and app.stack().count() == 0
