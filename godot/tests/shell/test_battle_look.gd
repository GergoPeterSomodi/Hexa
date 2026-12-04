## The battle window's new look (battle-upgrade-plan section 6, step 1): the three wings of the field, the reserve column on
## the left, the battle log on the right, the Exposed tag and the figures on the tiles, and the layout at 1280 x 720 at two UI
## scales on 3, 5 and 7 lanes. Planted faults (P): a wing that drops a lane; a column or the log over a company; a tile outside
## the window; a log of more than three lines a round; a tag behind a lane that still holds a company; a figure missing.
extends GutTest

const GEN := &"GEN"
const SAV := &"SAV"
## The screens the window is laid out on: 1280 x 720 at UI scale 1, and at 1.25 (the logical area of 1280 x 720 then).
const SCREENS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1024, 576)]

var _g: Game = null
var _hex := Vector2i.ZERO
var _harness: UIHarness = null
var _window: BattleWindow = null


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	Session.start_game(_g)


func after_each() -> void:
	Session.end_game()
	await get_tree().process_frame


## A window on a screen of `view_size` (logical pixels, the UI scale applied).
func _open_screen(view_size: Vector2i = Vector2i(1280, 720)) -> void:
	_harness = UIHarness.new(view_size)
	_harness.settings.set_value("accessibility/reduce_motion", false)
	_harness.mount(self)
	_harness.stack.theme = KitTheme.load_for(1.0, &"auto", false)
	_window = ScreenIds.make(&"battle_window") as BattleWindow
	_harness.stack.push(_window)
	await _frames()


func _frames(n: int = 3) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _shown(record: BattleRecord) -> void:
	assert_true(_window.show_record(record.id), "precondition: the window shows the battle")
	await _frames()


## A battle of `width` lanes with the companies of `per_side` on each side, fought and kept.
func _wide(width: int, per_side: Array[String], days: int = 8) -> BattleRecord:
	return BattleSample.wide(_g, width, per_side, per_side, days, _hex, GEN, SAV)


func _in_pane(control: Control) -> Rect2:
	var to_pane := _window.pane().get_global_transform().affine_inverse() * control.get_global_transform()
	return to_pane * Rect2(Vector2.ZERO, control.size)


## The faults of the layout: a spot outside the window, two company tiles over each other, a column or the log over a company.
func _faults() -> Array[String]:
	var out: Array[String] = []
	var frame := Rect2(Vector2.ZERO, _window.pane().size).grow(0.5)
	var board := _window.board()
	var company: Array[Rect2] = []
	for side: int in 2:
		for tile: BattleCompanyTile in board.company_tiles(side):
			if tile.row == BattleCompanyTile.FRONT or tile.row == BattleCompanyTile.BACK:
				company.append(_in_pane(tile))
	var blocks: Array[Rect2] = []
	for side: int in 2:
		blocks.append(_in_pane(board.column_of(side)))
	blocks.append(_in_pane(board.log_column()))
	for block: Rect2 in blocks:
		if not frame.encloses(block):
			out.append("outside the window: %s" % block)
		for tile: Rect2 in company:
			if block.intersects(tile):
				out.append("over a company: %s and %s" % [block, tile])
	for node: Node in _window.find_children("*", "Control", true, false):
		var spot := node as BattleSpot
		if spot != null and spot.is_visible_in_tree() and not frame.encloses(_in_pane(spot)):
			out.append("outside the window: %s" % spot.accessibility_name)
	return out


## The field fits 1280 x 720 at both UI scales on 3, 5 and 7 lanes through a whole battle, and the window is never over the
## screen.
func test_the_field_fits_1280_by_720_at_both_ui_scales_on_three_five_and_seven_lanes() -> void:
	for screen: Vector2i in SCREENS:
		for setup: Array in [[3, BattleSample.EIGHT], [5, BattleSample.EIGHT], [7, BattleSample.TWELVE]]:
			await _open_screen(screen)
			var per_side: Array[String] = []
			per_side.assign(setup[1])
			await _shown(_wide(int(setup[0]), per_side))
			for round_no: int in 8:
				await _frames(2)
				assert_eq(_faults(), [] as Array[String], "%s, %d lanes, round %d" % [screen, setup[0], _window.shown_day()])
				var pane := Rect2(_window.pane().position, _window.pane().size * _window.pane().scale)
				assert_true(Rect2(Vector2.ZERO, Vector2(screen)).encloses(pane), "%s: the window %s" % [screen, pane])
				_window.fight_round()
			_harness.dispose()


## Three wings split every front: the lanes of a wing are its own, and the wing labels name them.
func test_three_wings_split_the_lanes_of_three_five_and_seven() -> void:
	await _open_screen()
	for setup: Array in [[3, BattleSample.EIGHT], [5, BattleSample.EIGHT], [7, BattleSample.TWELVE]]:
		var per_side: Array[String] = []
		per_side.assign(setup[1])
		await _shown(_wide(int(setup[0]), per_side))
		var board := _window.board()
		var counts := BattleLook.wing_lanes(int(setup[0]))
		var lanes := 0
		for wing: int in 3:
			var label := board.wing_label(0, wing)
			assert_true(label.visible, "P: wing %d has no label" % wing)
			assert_eq(str(label.card["title"]), ["Left wing", "Centre", "Right wing"][wing])
			var span := board.wing_span(wing)
			var inside := 0
			for lane: int in int(setup[0]):
				var middle := board.lane_x(lane) + board.tile_width() * 0.5
				if middle > span.position.x and middle < span.end.x:
					inside += 1
			assert_eq(inside, counts[wing], "P: %d lanes in wing %d of %d" % [inside, wing, setup[0]])
			lanes += inside
		assert_eq(lanes, int(setup[0]), "P: every lane is in a wing")
		assert_true(board.wing_span(0).end.x < board.wing_span(1).position.x, "the wings do not overlap")
		assert_true(board.wing_span(1).end.x < board.wing_span(2).position.x, "the wings do not overlap")
	assert_eq(BattleLook.wing_lanes(3), [1, 1, 1] as Array[int])
	assert_eq(BattleLook.wing_lanes(5), [1, 3, 1] as Array[int])
	assert_eq(BattleLook.wing_lanes(7), [2, 3, 2] as Array[int])


## The reserve column stands left of the lanes, holds its chips inside itself, and counts those who ran.
func test_the_reserve_column_stands_left_of_the_lanes_and_counts_the_ran() -> void:
	await _open_screen()
	var many: Array[String] = []
	for i: int in 30:
		many.append("pikemen")
	await _shown(_wide(3, many, 8))
	var board := _window.board()
	var column := board.column_of(0)
	var box := _in_pane(column)
	assert_true(box.end.x <= _in_pane(board.tile_at(&"front", 0, 0)).position.x, "P: the column over the lanes")
	assert_eq(column.position, BattleLook.column_rect(board.place_of(0)).position, "the column of the attacker's army")
	assert_eq(board.column_of(1).position, BattleLook.column_rect(board.place_of(1)).position, "the defender's column")
	assert_true(BattleLook.column_rect(0).position.y < BattleLook.column_rect(1).position.y, "the head's column is above")
	for day: int in 4:
		_window.fight_round()
	_window.auto()
	await _frames()
	assert_eq(column.ran_text(), "Ran 2")
	var inside := Rect2(Vector2.ZERO, column.size)
	for chip: BattleCompanyTile in column.chips():
		assert_true(inside.encloses(Rect2(chip.position, chip.size)), "P: chip at %s" % chip.position)
	assert_eq(_faults(), [] as Array[String])


## The battle log shows the newest rounds, three lines a round at most, with the round's numbers on each block's card.
func test_the_battle_log_shows_the_newest_rounds_in_three_lines_or_fewer() -> void:
	await _open_screen()
	await _shown(BattleSample.fought(_g, BattleSample.long_input(_g), _hex, GEN, SAV, BattleSample.LONG_SEED))
	var log := _window.board().log_column()
	assert_true(log.blocks().is_empty(), "the line-up has no round")
	_window.fight_round()
	_window.fight_round()
	await _frames()
	var blocks := log.blocks()
	assert_eq(blocks.size(), 2, "two rounds fought")
	assert_true(str(blocks[0].card["title"]).begins_with("Round 2"), "the newest first")
	for block: BattleSpot in blocks:
		var lines := block.card["lines"] as Array
		assert_true(lines.size() >= 1 and lines.size() <= BattleLook.LOG_LINES, "P: %d lines" % lines.size())
	assert_eq(_faults(), [] as Array[String])


## A back company behind a broken lane shows the red Exposed tag; the rest of the back row shows none.
func test_a_back_company_behind_a_broken_lane_shows_the_exposed_tag() -> void:
	await _open_screen()
	var tile := BattleCompanyTile.new()
	add_child_autofree(tile)
	tile.size = Vector2(128.0, BattleLook.BACK_H)
	var entry := {"state": BattleTiles.COMPANY, "row": BattleTiles.BACK, "lane": 0, "group": false,
		"kind": 0, "name": "Pikemen", "family": &"foot", "figure": &"fig_infantry", "men": 300, "full": 500,
		"morale": 800, "morale_before": 800, "lost": 0, "moved_up": false, "ran_now": false, "struck": false,
		"exposed": true, "hover": []}
	tile.show_tile(entry, BattleCompanyTile.BACK, Color.GRAY)
	assert_true(tile.words().has("Exposed"), "P: no tag on an exposed company")
	entry["exposed"] = false
	tile.show_tile(entry, BattleCompanyTile.BACK, Color.GRAY)
	assert_false(tile.words().has("Exposed"), "P: a tag on a company that is not exposed")


## Every reserve chip is drawn, or the "+N" note counts it: 6, 10 and 24 waiting on 3 lanes (12, 16 and 30 pikemen a side), and
## a reserve with two or six who ran under it.
func test_every_reserve_chip_is_drawn_or_counted_by_the_plus_note() -> void:
	await _open_screen()
	var cases: Array[Array] = [[6, 0], [10, 0], [24, 0], [10, 2], [24, 6]]
	for case: Array in cases:
		var column := BattleReserveColumn.new()
		add_child_autofree(column)
		column.size = Vector2(BattleLook.COL_W, BattleLook.COLUMN_H[0])
		var reserve: Array = []
		for i: int in case[0]:
			reserve.append(_company_entry(BattleTiles.RESERVE))
		var ran: Array = []
		for i: int in case[1]:
			ran.append(_company_entry(BattleTiles.RAN))
		column.show_rows(reserve, ran, Color.GRAY, false, 100)
		var hint := column.hint_text()
		var hidden := 0 if hint == "" else int(hint.substr(1))
		var total: int = case[0] + case[1]
		assert_eq(column.chips().size() + hidden, total, "P: %d waiting and %d ran: the chips and the +N do not add up" % case)
		assert_eq(column.waiting_text(), "Waiting %d" % case[0], "P: the count of those waiting")
		if case == [24, 0]:
			assert_true(hint != "", "P: 24 waiting fit without a +N, so the test proves nothing")
		var inside := Rect2(Vector2.ZERO, column.size)
		for chip: BattleCompanyTile in column.chips():
			assert_true(inside.encloses(Rect2(chip.position, chip.size)), "P: a chip out of the column at %s" % chip.position)


## On an exposed back tile, even a narrow one (96 px), the Exposed tag, the loss tag, the half mark and the figure stand
## apart: none covers another, and all lie in the tile.
func test_the_exposed_tag_keeps_clear_of_the_figure_and_the_loss_and_mark() -> void:
	await _open_screen()
	for width: float in [96.0, 128.0]:
		var tile := BattleCompanyTile.new()
		add_child_autofree(tile)
		tile.size = Vector2(width, BattleLook.BACK_H)
		var entry := _company_entry(BattleTiles.BACK)
		entry["exposed"] = true
		entry["lost"] = 12
		entry["moved_up"] = true
		tile.show_tile(entry, BattleCompanyTile.BACK, Color.GRAY)
		assert_true(tile._exposed.visible and tile._delta.visible and tile._mark.visible, "P: a tag, loss or mark is missing")
		var px := tile._figure_px()
		var parts := {"tag": Rect2(tile._exposed.position, tile._exposed.size),
			"loss": Rect2(tile._delta.position, tile._delta.size), "mark": Rect2(tile._mark.position, tile._mark.size),
			"figure": Rect2(BattleLook.FIGURE_PAD, Vector2(px, px))}
		var bounds := Rect2(Vector2.ZERO, tile.size)
		for part: String in parts:
			assert_true(bounds.encloses(parts[part]), "P: %s outside a %d px tile" % [part, int(width)])
		var names := parts.keys()
		for i: int in names.size():
			for j: int in range(i + 1, names.size()):
				var a := str(names[i])
				var b := str(names[j])
				assert_false((parts[a] as Rect2).intersects(parts[b]), "P: %s over %s on a %d px tile" % [a, b, int(width)])


func _company_entry(row: StringName) -> Dictionary:
	return {"state": BattleTiles.COMPANY, "row": row, "lane": -1, "group": false, "kind": 0, "name": "Pikemen",
		"family": &"foot", "figure": &"fig_infantry", "men": 300, "full": 500, "morale": 800, "morale_before": 800,
		"lost": 0, "moved_up": false, "ran_now": false, "struck": false, "hover": []}


## Every figure of the Kit that a company can have is drawn: the company tile finds its texture.
func test_every_company_figure_has_its_kit_picture() -> void:
	await _open_screen()
	for figure: StringName in UnitDef.FIGURE_NAMES:
		assert_not_null(ArmyToken.kit_icon(StringName("%s_simple" % figure), _window), "P: no picture for %s" % figure)
		assert_not_null(ArmyToken.kit_icon(StringName("%s_simple_tint" % figure), _window), "P: no tint for %s" % figure)
