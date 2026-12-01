## The Army tab of the tile window (tile-window spec R14, R21, R22, R26, R27; TW12). Copied and adapted from test_raise_list.gd
## (the old Raise tab of the hex panel): one row a kind, the plus enabled iff the raise check passes, the reason on a refused
## row, the cap words, the head line, the plus through Session.act with its toast. New: the one button of the armies here
## (no card an army, decision 35; it selects own armies only), a foreign army in sight read-only, Show all, the hover card,
## the dimmed reasons, the tab's place in the registry.
## Planted faults to catch: a plus enabled where raise_check refuses, a click that does not reach Session.act, a live button
## for foreign armies only, a raise offered on foreign land.
extends GutTest

const TAB := preload("res://shell/panels/tile_tabs/army_tab.gd")
const TAG := ArmyFixture.TAG

var _g: Game
var _hex := Vector2i(-1, -1)


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	ArmyFixture.town(_g, _hex)
	ArmyFixture.barracks(_g, _hex)
	ArmyFixture.rich(_g)
	Session.start_game(_g)


func after_each() -> void:
	Session.end_game()
	await get_tree().process_frame


## A tab for `hex`, built the way the window builds it: in the tree, filled once.
func _tab(hex: Vector2i) -> ArmyTab:
	var tab := ArmyTab.new()
	tab.theme = KitTheme.load_for(1.0)
	add_child_autofree(tab)
	tab.fill(_g, TAG, hex, TileView.of(_g, TAG, hex))
	return tab


func _foreign_land() -> Vector2i:
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		var owner := Territory.owner_tag(_g, hex)
		if _g.map.is_land(hex) and owner != &"" and owner != TAG:
			return hex
	return ArmyFixture.NO_HEX


## A foreign hex of land the player sees now (Sight.refresh first, as the vision phase does).
func _seen_foreign_hex() -> Vector2i:
	Sight.refresh(_g)
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		var owner := Territory.owner_tag(_g, hex)
		if _g.map.is_land(hex) and owner != &"" and owner != TAG and Knowledge.sees(_g, TAG, hex):
			return hex
	return ArmyFixture.NO_HEX


## Every label text under a node, depth first.
func _texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if node is Label:
		out.append((node as Label).text)
	for child: Node in node.get_children():
		out.append_array(_texts(child))
	return out


func _has_text(node: Node, prefix: String) -> bool:
	for text: String in _texts(node):
		if text.begins_with(prefix):
			return true
	return false


func test_each_click_in_the_window_shows_the_longer_queue_a_frame_later() -> void:
	var window := (load("res://shell/panels/tile_window.tscn") as PackedScene).instantiate() as TileWindow
	window.theme = KitTheme.load_for(1.0)
	add_child_autofree(window)
	Session.drain()  # the setup's events, which would refresh the window on their own
	window.show_hex(_hex)
	assert_true(window.show_tab(&"army"))
	var seen := PackedStringArray()
	for click: int in 3:
		await get_tree().process_frame
		await get_tree().process_frame
		(window.tab_node() as ArmyTab).raise_company(0)
		await get_tree().process_frame
		await get_tree().process_frame
		var head := ""
		for text: String in _texts(window.tab_node()):
			if text.contains("queue "):
				head = text.substr(text.find("queue "))
		seen.append(head)
	assert_eq(seen, PackedStringArray(["queue 1 of 5", "queue 2 of 5", "queue 3 of 5"]))


func test_registry_constants_and_place() -> void:
	assert_eq(TAB.ID, &"army")
	assert_eq(TAB.ORDER, 30)
	assert_eq(TAB.LABEL, "Army")


func test_applies_on_land_but_not_sea_unexplored_or_sandbox() -> void:
	assert_true(TAB.applies({"case": &"own"}), "own land")
	assert_true(TAB.applies({"case": &"foreign"}), "foreign land")
	assert_true(TAB.applies({"case": &"unowned"}), "unowned land")
	assert_false(TAB.applies({"case": &"sea"}), "sea")
	assert_false(TAB.applies({"case": &"unexplored"}), "unexplored")
	assert_false(TAB.applies({"case": &"sandbox"}), "the sandbox")


func test_dimmed_gives_the_model_reason_and_live_on_a_settlement() -> void:
	assert_eq(TAB.dimmed(TileView.of(_g, TAG, _hex)), "", "an own town is live")
	var foreign := _foreign_land()
	if foreign == ArmyFixture.NO_HEX:
		pending("no foreign land on this map")
		return
	var reason := TAB.dimmed(TileView.of(_g, TAG, foreign))
	assert_true(reason == "No armies here" or reason == "Out of sight: no armies are shown", "foreign: %s" % reason)


func test_one_row_per_kind_and_the_plus_follows_the_check() -> void:
	var tab := _tab(_hex)
	var rows: Array[CompanyRow] = tab.company_rows()
	assert_eq(rows.size(), _g.defs.units.size(), "one row a kind")
	for row: CompanyRow in rows:
		var verdict := Recruiting.raise_check(_g, {"hex": _hex, "kind": row.kind, "count": 1, "tag": TAG})
		assert_eq(row.plus_button().disabled, not bool(verdict["ok"]), "the plus of kind %d follows raise_check" % row.kind)


func test_disabled_rows_show_their_reason() -> void:
	Countries.by_tag(_g, TAG).treasury = 0
	var tab := _tab(_hex)
	var rows: Array[CompanyRow] = tab.company_rows()
	assert_gt(rows.size(), 0)
	for row: CompanyRow in rows:
		assert_true(row.plus_button().disabled, "no ducats: every plus is off")
		assert_true(row.plus_button().tooltip_text.contains("not enough ducats"), row.plus_button().tooltip_text)
	var reasons := 0
	for text: String in _texts(tab):
		if text.contains("not enough ducats"):
			reasons += 1
	assert_eq(reasons, rows.size(), "each refused row shows its reason")


## RQ6 (recruitment-queue.md 5.5): the queue's limit of 5 replaces the season's cap.
func test_full_queue_words_show_on_every_row_once_the_settlement_has_queued_its_limit() -> void:
	assert_true(Session.act("raise", {"hex": _hex, "kind": 0, "count": 5}).get("ok", false), "five companies queued")
	var tab := _tab(_hex)
	for row: CompanyRow in tab.company_rows():
		assert_true(row.plus_button().disabled)
		assert_eq(row.plus_button().tooltip_text, "Queue full: 5 of 5. Withdraw one to change it.")


func test_head_line_reads_men_to_levy_and_companies() -> void:
	var tab := _tab(_hex)
	assert_true(_has_text(tab, "Men to levy "), "the head line")
	assert_true(_has_text(tab, "Raise a company here"), "the raise heading")


## The test's town without its barracks (a test's state, outside the action log), at `level`.
func _no_barracks(level: int = 3) -> void:
	ArmyFixture.town(_g, _hex, level)
	_g.state.barracks[_g.map.index_of(_hex)] = 0
	_g.version += 1


## How many labels under a node read exactly `words`.
func _count_text(node: Node, words: String) -> int:
	return Array(_texts(node)).count(words)


## RQ8, RQ11 (recruitment-queue.md section 8): with no barracks the head counts no queue, one stop line says why, every
## plus is off with the same words as tooltip, and a call anyway changes nothing and says the rule's words.
func test_with_no_barracks_the_rows_are_off_and_one_stop_line_says_why() -> void:
	_no_barracks()
	var tab := _tab(_hex)
	var rows: Array[CompanyRow] = tab.company_rows()
	var want := "no barracks at %s: companies are raised at your capital or where a barracks stands" % Military.hex_text(_g, _hex)
	var said := "No barracks here: build one in the Town tab"
	var off := rows.filter(func(r: CompanyRow) -> bool: return r.plus_button().disabled and r.plus_button().tooltip_text == said)
	assert_eq([rows.size(), off.size()], [4, 4])
	assert_eq([tab.barracks_button().text, _count_text(tab, said)], [said, 0], "the line is the button")
	assert_eq(_count_text(tab, want), 0, "said once, in the tab's words")
	var head := str(TileArmy.of(_g, TAG, _hex)["raise"]["head"])
	assert_eq(head, "Men to levy %s" % Words.number(Military.men_at_hand(_g, TAG, _hex)), "no queue to count")
	var toasts: Array = []
	tab.toast_requested.connect(func(text: String, tone: StringName) -> void: toasts.append([text, tone]))
	tab.raise_company(0)
	assert_eq([_g.musters.size(), toasts], [0, [[want, &"warn"]]])


func test_a_village_with_no_barracks_is_told_it_needs_a_town() -> void:
	_no_barracks(2)
	var tab := _tab(_hex)
	assert_eq(tab.barracks_button().text, "No barracks here: a barracks is built in a town or larger")


func test_a_barracks_being_built_is_said_so() -> void:
	_no_barracks()
	assert_true(bool(Session.act("build_barracks", {"hex": _hex}).get("ok", false)))
	var tab := _tab(_hex)
	assert_eq(tab.barracks_button().text, "No barracks here: one is being built")
	assert_true(tab.company_rows().all(func(r: CompanyRow) -> bool: return r.plus_button().disabled))


## Section 8, "Elsewhere": the dimmed tab on your other land.
func test_your_land_with_no_settlement_dims_the_tab_with_the_barracks_words() -> void:
	var wild := ArmyFixture.NO_HEX
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if _g.map.is_land(hex) and Territory.owner_tag(_g, hex) == TAG \
				and int(_g.state.main_use[i]) != Economy.SETTLEMENTS and Armies.at(_g, hex).is_empty():
			wild = hex
			break
	assert_ne(wild, ArmyFixture.NO_HEX, "precondition")
	assert_eq(TAB.dimmed(TileView.of(_g, TAG, wild)), "Companies are raised at your capital or a barracks")


func test_arms_banner_is_absent_until_the_model_has_arms() -> void:
	var tab := _tab(_hex)
	assert_false(_has_text(tab, "Arms in stores"), "no arms data, no banner")


func test_clicking_the_plus_goes_through_session_act_and_moves_the_treasury() -> void:
	var tab := _tab(_hex)
	var row: CompanyRow = tab.company_rows()[0]
	assert_false(row.plus_button().disabled, "the first kind is affordable here")
	var cost := int(Military.cost_of(_g, row.kind, 1)["ducats"])
	var before := Countries.by_tag(_g, TAG).treasury
	var acts := Session.unsaved_actions
	var toasts: Array = []
	tab.toast_requested.connect(func(text: String, tone: StringName) -> void: toasts.append([text, tone]))
	watch_signals(Events)
	row.plus_button().pressed.emit()
	assert_eq(Session.unsaved_actions, acts + 1, "the click is one Session.act")
	assert_eq(Countries.by_tag(_g, TAG).treasury, before - cost, "the ducats are paid")
	assert_eq(Recruiting.queue_at(_g, TAG, _hex).size(), 1, "one company queued here (RQ6)")
	assert_signal_not_emitted(Events, "army_raised", "a queued company is in no army yet")
	assert_eq(toasts.size(), 1)
	assert_true(str(toasts[0][0]).begins_with("Queued 1 company of "), str(toasts[0][0]))
	assert_true(str(toasts[0][0]).ends_with("Ready %s." % Calendar.date_text(_g.turn + 1, _g.start_year)), "ready next season")
	assert_eq(toasts[0][1], &"plain")


func test_a_refused_raise_changes_nothing_and_says_why() -> void:
	var tab := _tab(_hex)
	Countries.by_tag(_g, TAG).treasury = 0
	var toasts: Array = []
	tab.toast_requested.connect(func(text: String, tone: StringName) -> void: toasts.append([text, tone]))
	tab.raise_company(0)
	assert_eq(Recruiting.queue_at(_g, TAG, _hex).size(), 0, "a refused raise changes nothing")
	assert_eq(toasts.size(), 1)
	assert_eq(toasts[0][1], &"warn", "the refusal is a warn toast")


func test_show_all_asks_the_app_for_the_raise_screen() -> void:
	var tab := _tab(_hex)
	var asks: Array = []
	tab.app_requested.connect(func(what: StringName, args: Dictionary) -> void: asks.append([what, args]))
	assert_not_null(tab.show_all_button())
	tab.show_all_button().pressed.emit()
	assert_eq(asks.size(), 1)
	assert_eq(asks[0][0], &"raise_screen")
	assert_eq(asks[0][1], {"hex": _hex})


func test_hover_on_a_row_gives_the_company_card_and_leaving_clears_it() -> void:
	var tab := _tab(_hex)
	var row: CompanyRow = tab.company_rows()[0]
	var cards: Array = []
	var cleared := [0]
	tab.row_hovered.connect(func(card: Dictionary, _anchor: Rect2) -> void: cards.append(card))
	tab.row_unhovered.connect(func() -> void: cleared[0] += 1)
	row.hovered.emit(row.kind)
	assert_eq(cards.size(), 1, "one card")
	assert_eq(cards[0], CompanyCard.of(_g, TAG, _hex, row.kind), "the card is CompanyCard.of")
	row.unhovered.emit()
	assert_eq(cleared[0], 1, "leaving clears the card")


## Every button under a node that shows, as its words.
func _button_texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	if node is Button and (node as Button).visible:
		out.append((node as Button).text)
	for child: Node in node.get_children():
		out.append_array(_button_texts(child))
	return out


func test_an_own_army_has_the_one_button_that_selects_it_and_no_card() -> void:
	var army := ArmyFixture.army(_g, TAG, _hex, 0, 1)
	var tab := _tab(_hex)
	var button := tab.armies_short_button()
	assert_eq([button.is_visible_in_tree(), button.disabled, button.text], [true, false, "Select army"])
	assert_eq(Array(_button_texts(tab)).count("Select"), 0, "no card's Select button")
	assert_false(_has_text(tab, "Armies here"), "no head of cards")
	assert_false(_has_text(tab, "Army of test"), "no card names the army")
	var asks: Array = []
	tab.app_requested.connect(func(what: StringName, args: Dictionary) -> void: asks.append([what, args]))
	button.pressed.emit()
	assert_eq(asks.size(), 1)
	assert_eq(asks[0][0], &"select_army")
	assert_eq(int(asks[0][1]["army"]), army.id)


func test_with_no_army_here_there_is_no_button_and_no_words_of_armies() -> void:
	var tab := _tab(_hex)
	assert_null(tab.armies_short_button())
	assert_false(_has_text(tab, "Armies here"), "no head")
	assert_false(_has_text(tab, "No armies here"), "no line in its place")


## Where there is no raise block (here land of yours with no settlement), the button stands alone.
func test_your_army_off_a_settlement_has_the_button() -> void:
	var wild := ArmyFixture.NO_HEX
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if _g.map.is_land(hex) and Territory.owner_tag(_g, hex) == TAG \
				and int(_g.state.main_use[i]) != Economy.SETTLEMENTS and Armies.at(_g, hex).is_empty():
			wild = hex
			break
	assert_ne(wild, ArmyFixture.NO_HEX, "precondition")
	var first := ArmyFixture.army(_g, TAG, wild, 0, 1)
	ArmyFixture.army(_g, TAG, wild, 1, 1)
	assert_eq(TAB.dimmed(TileView.of(_g, TAG, wild)), "", "live with an army")
	var tab := _tab(wild)
	assert_null(tab.show_all_button(), "precondition: no raise block")
	var button := tab.armies_short_button()
	assert_eq([button.is_visible_in_tree(), button.disabled, button.text], [true, false, "Select army (2)"])
	var asks: Array = []
	tab.app_requested.connect(func(what: StringName, args: Dictionary) -> void: asks.append([what, int(args["army"])]))
	button.pressed.emit()
	assert_eq(asks, [[&"select_army", first.id]])


func test_a_foreign_army_in_sight_is_read_only_and_named_by_its_country() -> void:
	var seen := _seen_foreign_hex()
	if seen == ArmyFixture.NO_HEX:
		pending("no foreign land in the player's sight on this map")
		return
	var foreign := ArmyFixture.other_tag(_g)
	ArmyFixture.army(_g, foreign, seen, 0, 2)
	Sight.refresh(_g)
	var view := TileView.of(_g, TAG, seen)
	assert_true(TAB.applies(view), "live on a foreign tile with an army in sight")
	assert_eq(TAB.dimmed(view), "", "not dimmed")
	var tab := _tab(seen)
	var row: Dictionary = TileArmy.of(_g, TAG, seen)["armies"][0]
	var button := tab.armies_short_button()
	assert_eq([button.is_visible_in_tree(), button.disabled, button.text], [true, true, "Armies here (1)"],
		"greyed with only foreign armies")
	var want := "An army of %s: %s" % [str(row["country"]), str(row["men_text"])]
	assert_true(button.tooltip_text.split("\n").has(want), "named by the country, the men exact: %s" % button.tooltip_text)
	assert_eq(tab.company_rows().size(), 0, "no raise rows on foreign land")
	assert_null(tab.show_all_button(), "no Show all on foreign land")


func test_tall_form_shows_one_line_a_part_and_the_count() -> void:
	var rows: Array = TileArmy.of(_g, TAG, _hex)["raise"]["rows"]
	var tall := CompanyRow.make(rows[0], CompanyRow.TALL)
	add_child_autofree(tall)
	var part: Dictionary = rows[0]["parts"][0]
	assert_true(_texts(tall).has("%d %s" % [int(part["amount"]), str(part["name"])]), "the ducats line")
	var n := int(rows[0]["can_raise"])
	assert_eq(tall.count_text(), "can raise %d" % n if n > 0 else "-", "the count")
	assert_eq(tall.plus_button().disabled, str(rows[0]["state"]) != "ready", "the plus follows the state")


## The button's tooltip gives an own army's points_text and none for a foreign army (R51).
func test_the_buttons_tooltip_has_an_own_armys_points_and_no_foreign_ones() -> void:
	var army := ArmyFixture.army(_g, TAG, _hex, 0, 1)
	army.points = 3
	_g.version += 1
	var want := str(TileArmy.of(_g, TAG, _hex)["armies"][0]["points_text"])
	assert_true(want.begins_with("3 of "), want)
	var lines := _tab(_hex).armies_short_button().tooltip_text.split("\n")
	assert_true(Array(lines).any(func(l: String) -> bool: return l.begins_with("Army of test: ") and l.ends_with(want)),
		"the army's line ends with the points text: %s" % str(lines))
	var seen := _seen_foreign_hex()
	if seen == ArmyFixture.NO_HEX:
		return
	ArmyFixture.army(_g, ArmyFixture.other_tag(_g), seen, 0, 2)
	Sight.refresh(_g)
	var tab := _tab(seen)
	assert_false(tab.armies_short_button().tooltip_text.contains("left this season"), "P: points of a foreign army")
	for text: String in _texts(tab):
		assert_false(text.contains("left this season"), "P: points on a foreign tile")


## UR4 (option D's cards): a company row shows the kind's own figure at the cell's size (32 px, one texel a pixel) with no mark
## laid over it, and a queue row shows its 24 px figure on a small tile; both draw the theme's figure of the kind.
func test_company_and_queue_rows_show_the_figure_of_the_kind_without_a_mark() -> void:
	assert_true(Session.act("raise", {"hex": _hex, "kind": 0, "count": 2}).get("ok", false), "two companies queued")
	var tab := _tab(_hex)
	await get_tree().process_frame
	var theme := KitTheme.load_for(1.0)
	var rows := tab.company_rows()
	assert_gt(rows.size(), 0)
	for row: CompanyRow in rows:
		assert_eq(row.find_children("FigureMark", "", true, false).size(), 0, "no pike or crossbow mark over a figure")
		var figure := row.find_children("*", "TextureRect", true, false)[0] as TextureRect
		assert_eq(figure.custom_minimum_size, Vector2(32, 32), "the figure at its own cell size")
		assert_not_null(figure.texture, "the kind's figure is drawn")
	var first := rows[0]
	assert_eq((first.find_children("*", "TextureRect", true, false)[0] as TextureRect).texture, theme.get_icon(&"fig_infantry", &"Kit"))
	var queued := tab.queue_rows()
	assert_eq(queued.size(), 2)
	var small := queued[0].find_children("*", "TextureRect", true, false)[0] as TextureRect
	assert_eq(small.custom_minimum_size, Vector2(24, 24), "the queue row's figure")
	assert_true(small.get_parent() is PanelContainer, "on its small tile")
	assert_not_null(small.texture)
