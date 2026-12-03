## The army tokens of the map (docs/architecture/m6-build-spec.md 6.3; L16): one token a (hex, country) that ArmyView lists for the
## viewer (a foreign army out of sight has none), the badge text, the stand on the hex, the ring of the selection, the size
## below zoom 0.6 and the Kit pieces (plate, figure, state icon).
extends GutTest

var _game: Game = null
var _scene: MapScene = null


func before_each() -> void:
	_game = ArmyFixture.game()
	Session.start_game(_game)
	_scene = (load("res://shell/map/map_scene.tscn") as PackedScene).instantiate() as MapScene
	_scene.preload_next_season = false
	add_child_autofree(_scene)
	_scene.finish_loading()


func after_each() -> void:
	Session.end_game()


func _armies() -> MapArmies:
	return _scene.get_node("MapArmies") as MapArmies


## An army of the player's on `hex`, made through the fixture; the game's version moves so the view reads it (as an action does).
func _army(hex: Vector2i, count: int, raised_turn: int = -1) -> Army:
	var a := ArmyFixture.army(_game, ArmyFixture.TAG, hex, 0, count, raised_turn)
	_game.version += 1
	return a


## Does ArmyView.tokens for `viewer` list a token of `tag` on `hex`?
func _listed(viewer: StringName, tag: StringName, hex: Vector2i) -> bool:
	for token: Dictionary in ArmyView.tokens(_game, viewer):
		if (token["hex"] as Vector2i) == hex and StringName(token["tag"]) == tag:
			return true
	return false


## A land hex of the other country (the first one), NO_HEX when none.
func _other_land_hex() -> Vector2i:
	var owner := Countries.by_tag(_game, ArmyFixture.other_tag(_game)).id
	for i: int in _game.map.hex_count():
		var hex := _game.map.hex_of(i)
		if _game.map.is_land(hex) and int(_game.state.owner[i]) == owner:
			return hex
	return ArmyFixture.NO_HEX


func test_an_own_army_has_a_token_on_its_hex_with_its_men() -> void:
	var hex := ArmyFixture.find_town(_game)
	assert_ne(hex, ArmyFixture.NO_HEX)
	var army := _army(hex, 2)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_not_null(token, "the army has a token")
	assert_eq(token.badge_text(), ArmyView.token_text(army.men()), "the badge reads the men as ArmyView gives them")
	assert_eq(token.badge_text(), "1.0k", "two companies of 500 men")
	assert_eq(token.position, _scene.view().centre_of(hex), "the token's foot stands on the hex's centre")
	assert_eq(_armies().tokens().token_count(), ArmyView.tokens(_game, ArmyFixture.TAG).size(), "one node a token")


func test_tokens_are_made_for_visible_armies_only() -> void:
	var hex := _other_land_hex()
	assert_ne(hex, ArmyFixture.NO_HEX)
	var other := ArmyFixture.other_tag(_game)
	ArmyFixture.army(_game, other, hex, 0, 300)
	_game.version += 1
	_armies().sync()
	var listed := _listed(ArmyFixture.TAG, other, hex)
	assert_eq(_armies().tokens().token_at(hex, other) != null, listed, "a token exists exactly when ArmyView lists one")
	assert_eq(_armies().tokens().token_count(), ArmyView.tokens(_game, ArmyFixture.TAG).size(), "the same count as the view")


func test_a_token_goes_when_its_army_is_gone() -> void:
	var hex := ArmyFixture.find_town(_game)
	var army := _army(hex, 100)
	_armies().sync()
	assert_not_null(_armies().tokens().token_at(hex, ArmyFixture.TAG))
	Armies.remove(_game, army)
	_game.version += 1
	_armies().sync()
	assert_null(_armies().tokens().token_at(hex, ArmyFixture.TAG), "a disbanded army has no token")


func test_the_ring_follows_the_selection() -> void:
	var hex := ArmyFixture.find_town(_game)
	var army := _army(hex, 100)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_false(token.ringed(), "no ring before a selection")
	assert_true(_armies().select_army(army.id))
	assert_true(token.ringed(), "the selected army's token rings")
	_armies().clear_army()
	assert_false(token.ringed(), "the ring goes with the selection")


func test_below_zoom_06_a_token_keeps_its_size() -> void:
	var hex := ArmyFixture.find_town(_game)
	_army(hex, 100)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	_armies().tokens().set_zoom(0.3)
	assert_eq(token.scale, Vector2(2.0, 2.0), "scale is 0.6 / zoom below 0.6")
	_armies().tokens().set_zoom(0.6)
	assert_eq(token.scale, Vector2.ONE, "the art's size from 0.6 up")
	_armies().tokens().set_zoom(1.5)
	assert_eq(token.scale, Vector2.ONE)


func test_the_kit_pieces_are_drawn_and_the_state_icon_shows_a_march() -> void:
	var hex := ArmyFixture.find_town(_game)
	var army := _army(hex, 100)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_not_null(token.figure_texture(), "the kind's figure is a Kit icon")
	assert_false(token.state_shown(), "a holding army has no state icon")
	assert_true(MovesFixture.standing(_game, army, ImproveRules.neighbour(hex, 0)))
	_armies().sync()
	assert_true(_armies().tokens().token_at(hex, ArmyFixture.TAG).state_shown(), "a marching army shows its state icon")


## RQ9 (recruitment-queue.md 5.3): a company raised this season puts no mark on its army's token.
func test_a_company_raised_this_season_puts_no_mark_on_the_token() -> void:
	var hex := ArmyFixture.find_town(_game)
	_army(hex, 50, _game.turn)
	_armies().sync()
	assert_false(_armies().tokens().token_at(hex, ArmyFixture.TAG).state_shown(), "P: a muster mark")
	for theme: String in [KitTheme.THEME_PATH, KitTheme.HIGH_CONTRAST_PATH]:
		assert_false((load(theme) as Theme).has_icon(&"muster", &"Kit"), "the icon went with the mark: " + theme)


func test_the_tokens_follow_the_colour_blind_palette_when_the_scene_changes_it() -> void:
	var hex := ArmyFixture.find_town(_game)
	_army(hex, 2)
	_armies().sync()
	var id := Countries.by_tag(_game, ArmyFixture.TAG).id
	_scene.set_colour_blind(true)
	await get_tree().process_frame
	assert_eq(_armies().tokens().token_at(hex, ArmyFixture.TAG).plate_colour(), MapModes.palette(_game, true)[id],
		"the plate takes the colour-blind colour")
	_scene.set_colour_blind(false)
	await get_tree().process_frame
	assert_eq(_armies().tokens().token_at(hex, ArmyFixture.TAG).plate_colour(), MapModes.palette(_game, false)[id],
		"and the standard one back")


func test_the_token_is_readable_at_zoom_one() -> void:
	var hex := ArmyFixture.find_town(_game)
	_army(hex, 100)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	_armies().tokens().set_zoom(1.0)
	assert_eq(token.form(), ArmyToken.FORM_SIMPLE, "the simple figure at normal zoom")
	assert_eq(token.plate_size(), ArmyToken.BASE_RADII * 2.0, "the disc is 50 by 16 px on the map at zoom 1")
	assert_gte(token.plate_size().x, 34.0, "at least 34 px wide")
	assert_lt(token.plate_size().x, 104.0 * 0.5, "and half a hex (104 px) at most")
	assert_eq(token.badge_font_size(), ArmyToken.FONT_SIZE, "the strength is 14 px")
	assert_gte(token.badge_font_size(), 13, "the strength reads at 13 px or more")
	assert_gt(ArmyToken.HALO_RADII.x, ArmyToken.BASE_RADII.x, "the selection halo stands off the disc, so it frames it")
	assert_lt(ArmyToken.BASE_CENTRE.y + ArmyToken.BASE_RADII.y + ArmyToken.BASE_LIP, 0.0, "the disc stands above the hex centre, clear of the town icon")


## UR2: the three forms follow the zoom, switch only across a limit, and every form keeps the strength badge.
func test_the_form_follows_the_zoom() -> void:
	var hex := ArmyFixture.find_town(_game)
	var army := _army(hex, 100)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	for case: Array in [[2.0, &"full"], [ArmyToken.FULL_FROM, &"full"], [1.0, &"simple"], [0.6, &"simple"],
			[ArmyToken.FAR_BELOW, &"simple"], [0.39, &"far"], [0.2, &"far"]]:
		_armies().tokens().set_zoom(float(case[0]))
		assert_eq(token.form(), case[1], "form at zoom %s" % case[0])
		assert_eq(token.badge_text(), ArmyView.token_text(army.men()), "the men show in every form")
		assert_not_null(token.figure_texture(), "a figure or sign texture in every form")
	_armies().tokens().set_zoom(2.0)
	var full := token.figure_texture()
	_armies().tokens().set_zoom(1.0)
	assert_ne(token.figure_texture(), full, "the simple figure is another cell than the full one")


## The four kinds are told apart by their drawing, not colour: each kind has its own figure and its own sign.
func test_the_four_kinds_have_four_figures_and_signs() -> void:
	var seen: Array[Texture2D] = []
	for kind: String in ["infantry", "missile", "cavalry", "artillery"]:
		for name: String in ["fig_%s_full", "fig_%s_simple", "sign_%s"]:
			var tex := ArmyToken.kit_icon(StringName(name % kind))
			assert_not_null(tex, name % kind)
			assert_false(seen.has(tex), "no two pieces share a texture: " + name % kind)
			seen.append(tex)


## Option D: a mixed army shows the figure of its largest kind and the others as small discs; a foreign one only its main.
func test_a_mixed_army_shows_its_other_kinds_as_small_discs() -> void:
	var hex := ArmyFixture.find_town(_game)
	var army := _army(hex, 3)
	var kinds := army.units.map(func(u: Unit) -> int: return u.kind)
	assert_gte(_game.defs.units.size(), 2, "the scenario has more than one kind")
	var other_kind := 1 if int(kinds[0]) != 1 else 0
	army.units[0].kind = other_kind
	_game.version += 1
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_eq(token.extra_kinds().size(), 1, "one other kind is a small disc")
	assert_eq(token.hit_rects().size(), 2, "and the disc is part of the click area")
	_armies().tokens().set_zoom(0.3)
	assert_eq(token.hit_rects().size(), 1, "the far token has no small discs")
	var other := ArmyFixture.other_tag(_game)
	var foreign := ArmyFixture.army(_game, other, hex, 0, 2)
	foreign.units[0].kind = other_kind
	_game.version += 1
	_armies().sync()
	var theirs := _armies().tokens().token_at(hex, other)
	assert_not_null(theirs, "the foreign army in sight has a token")
	assert_eq(theirs.extra_kinds(), [], "P: a foreign army shows its other kinds")
	assert_eq(theirs.stack_text(), "", "nor its army count")
	assert_false(theirs.is_own())


## A stack of armies is a "x N" mark and the click area holds it; the badge fits a big army (12 companies).
func test_a_stack_shows_its_count_and_a_big_army_fits_the_badge() -> void:
	var hex := ArmyFixture.find_town(_game)
	_army(hex, 1)
	_army(hex, 1)
	_army(hex, 1)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_eq(token.stack_text(), "×3", "three armies on the hex")
	var on_mark := token.get_global_transform_with_canvas() * ArmyToken.STACK_FRAME.get_center()
	assert_true(token.hit_screen(on_mark), "the stack mark is part of the click area")
	assert_false(token.hit_screen(token.get_global_transform_with_canvas() * Vector2(80.0, -25.0)), "and nothing beyond it")
	assert_lte(token.badge_text_width(), ArmyToken.STACK_FRAME.position.x + ArmyToken.BADGE_SIZE.x * 0.5 + 10.0, "the number clears the mark")
	for men: int in [999, 6000, 12000]:
		token._text.text = ArmyView.token_text(men)
		assert_lte(token.badge_text_width(), ArmyToken.BADGE_SIZE.x - 8.0, "%s fits the badge" % ArmyView.token_text(men))
	assert_lte(ArmyToken.STACK_FRAME.size.x, 30.0, "the mark stays small")


## The stack is tidy: the small discs of the other kinds stand in a column clear of the figure's cell and of each other, and the
## stack mark sits on the badge's end instead of floating beside it.
func test_the_small_discs_and_the_stack_mark_keep_clear_of_the_figure_and_each_other() -> void:
	var half := ArmyToken.FIGURE_SIZE.x * 0.5
	var r := ArmyToken.ROUNDEL_R + ArmyToken.ROUNDEL_INK * 0.5
	for i: int in ArmyToken.ROUNDEL_SLOTS.size():
		assert_lt(ArmyToken.ROUNDEL_SLOTS[i].x + r, -half, "disc %d is left of the figure's cell" % i)
		if i > 0:
			assert_gt(ArmyToken.ROUNDEL_SLOTS[i - 1].distance_to(ArmyToken.ROUNDEL_SLOTS[i]), r * 2.0, "disc %d touches the one under it" % i)
	var badge := Rect2(ArmyToken.BADGE_OFFSET - ArmyToken.BADGE_SIZE * 0.5, ArmyToken.BADGE_SIZE)
	var wide := Rect2(badge.position - Vector2(ArmyToken.STACK_WIDEN * 0.5, 0.0), badge.size + Vector2(ArmyToken.STACK_WIDEN, 0.0))
	assert_true(wide.encloses(ArmyToken.STACK_FRAME), "the stack mark sits inside the widened badge")
	assert_gt(ArmyToken.STACK_FRAME.position.x, 0.0, "and the number keeps the left part")


## A stack that loses an army (one walked off, or was split in the panel) is redrawn at once: no mark and no tier is left.
func test_a_stack_that_splits_leaves_no_mark_behind() -> void:
	var hex := ArmyFixture.find_town(_game)
	var first := _army(hex, 1)
	_army(hex, 1)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_eq(token.stack_text(), "×2")
	Armies.remove(_game, first)
	_game.version += 1
	_armies().sync()
	token = _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_eq(token.stack_text(), "", "one army is left: no stack mark")
	assert_eq(token.hit_rects().size(), 1, "and the click area is the body alone")

func test_the_badge_reads_the_men_in_light_ink_on_the_dark_badge() -> void:
	var hex := ArmyFixture.find_town(_game)
	_army(hex, 2)
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	var viewed := ""
	for v: Dictionary in ArmyView.tokens(_game, ArmyFixture.TAG):
		if (v["hex"] as Vector2i) == hex:
			viewed = str(v["text"])
	assert_ne(viewed, "", "ArmyView lists the token's text")
	assert_eq(token.badge_text(), viewed, "the badge reads ArmyView's token text")
	assert_eq(token.badge_text(), "1.0k", "two companies of 500 men")
	assert_gt(token.badge_label_size().x, 0.0, "the label has a width")
	assert_gt(token.badge_label_size().y, 0.0, "and a height")
	assert_eq(token.badge_label_size(), ArmyToken.BADGE_SIZE, "sized to the badge")
	var ratio := Tokens.contrast_ratio(token.badge_text_colour(), token.badge_fill())
	assert_gte(ratio, 4.5, "the number reads on the badge (contrast %.1f)" % ratio)
	assert_ne(token.badge_text_colour(), Tokens.INK, "not the dark ink of the badge's own outline")
	_armies().tokens().set_zoom(0.39)
	assert_eq(token.badge_text(), viewed, "zoomed out the number is still there")
	assert_gte(Tokens.contrast_ratio(token.badge_text_colour(), token.badge_fill()), 4.5)



## A foreign army in sight has a shown token (ArmyView gives it no army ids, and a token with none of its armies walking is drawn).
func test_a_seen_foreign_army_has_a_shown_token() -> void:
	var hex := ArmyFixture.find_town(_game)
	var other := ArmyFixture.other_tag(_game)
	ArmyFixture.army(_game, other, hex, 0, 300)
	_game.version += 1
	assert_true(Knowledge.sees(_game, ArmyFixture.TAG, hex), "the town is in the player's sight")
	_armies().sync()
	var token := _armies().tokens().token_at(hex, other)
	assert_not_null(token, "the foreign army in sight has a token")
	assert_true(token.visible, "and it is shown")


## The points mark (moves-build-spec.md R51): full, half and empty read differently, and a foreign token has none.
## Planted faults: a wrong mark for a state; a mark on a foreign token.
func test_the_points_mark_reads_full_half_and_empty() -> void:
	var hex := ArmyFixture.find_town(_game)
	var army := _army(hex, 2)
	var full := int(ArmyView.panel(_game, ArmyFixture.TAG, army.id)["points"]["full"])
	assert_gt(full, 1, "the army has a full allowance above 1")
	var half := int(full * 0.5)
	for case: Array in [[full, &"full", 1.0], [half, &"half", float(half) / float(full)], [0, &"empty", 0.0]]:
		army.points = case[0]
		_game.version += 1
		_armies().sync()
		var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
		assert_true(token.points_shown(), "the own token has a mark")
		assert_eq(token.points_state(), case[1], "the mark for %d of %d" % [case[0], full])
		assert_almost_eq(token.points_share(), float(case[2]), 0.001, "the bar's share")
		assert_eq(token.points_tip(), "%d of %d move points left this season" % [case[0], full], "the hover text")
	assert_eq(_armies().tokens().points_tip_at(Vector2(-99999.0, -99999.0)), "", "no tip away from a mark")


func test_a_foreign_token_has_no_points_mark() -> void:
	var hex := ArmyFixture.find_town(_game)
	var other := ArmyFixture.other_tag(_game)
	ArmyFixture.army(_game, other, hex, 0, 300)
	_game.version += 1
	_armies().sync()
	var token := _armies().tokens().token_at(hex, other)
	assert_not_null(token)
	assert_false(token.points_shown(), "P: points on a foreign token")
	assert_eq(token.points_state(), &"")
	assert_eq(token.points_tip(), "")


## A replay walker takes its own and its foreign look from the army it stands for: a foreign walker has the iron rim (not own),
## and shows its own men, not those of the whole hex. Planted fault: a foreign walker with an army id counts as own.
func test_a_walker_is_own_only_for_an_own_army_and_counts_its_own_men() -> void:
	var hex := ArmyFixture.find_town(_game)
	var mine := _army(hex, 2)
	var other := ArmyFixture.other_tag(_game)
	var theirs := ArmyFixture.army(_game, other, hex, 0, 3)
	_game.version += 1
	_armies().sync()
	var to := ImproveRules.neighbour(hex, 0)
	var poses: Array[Dictionary] = []
	for a: Army in [mine, theirs]:
		poses.append({"army": a.id, "tag": a.tag, "from": hex, "to": to, "t": 0.5, "shown": true})
	_armies().tokens().show_poses(poses)
	var own_walker := _armies().tokens().walker(mine.id)
	var foreign_walker := _armies().tokens().walker(theirs.id)
	assert_true(own_walker.is_own(), "an own army's walker is own")
	assert_false(foreign_walker.is_own(), "P: a foreign walker takes the own look")
	assert_eq(own_walker.badge_text(), ArmyView.token_text(mine.men()), "the walker counts its army only")
	assert_eq(foreign_walker.badge_text(), ArmyView.token_text(theirs.men()), "a foreign walker too")


## A token left standing after part of its stack walked away counts the armies that stay: men, other kinds, figure, stack.
func test_the_token_left_standing_counts_only_the_armies_that_stay() -> void:
	var hex := ArmyFixture.find_town(_game)
	var infantry := _army(hex, 2)
	var horse := ArmyFixture.army(_game, ArmyFixture.TAG, hex, 2, 1)
	_game.version += 1
	_armies().sync()
	var token := _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_eq(token.stack_count(), 2, "two armies stand on the hex")
	assert_eq(token.extra_kinds().size(), 1, "a mixed stack shows the other kind")
	var poses: Array[Dictionary] = [{"army": horse.id, "tag": ArmyFixture.TAG, "from": hex,
			"to": ImproveRules.neighbour(hex, 0), "t": 0.5, "shown": true}]
	_armies().tokens().show_poses(poses)
	token = _armies().tokens().token_at(hex, ArmyFixture.TAG)
	assert_true(token.visible, "the infantry still stands")
	assert_eq(token.badge_text(), ArmyView.token_text(infantry.men()), "P: the stale men of the whole stack")
	assert_eq(token.extra_kinds(), [], "P: the walker's kind still shown as a small disc")
	assert_eq(token.stack_count(), 1, "one army stays")
	assert_eq(_armies().tokens().walker(horse.id).badge_text(), ArmyView.token_text(horse.men()))
	_armies().tokens().show_poses([])
	assert_eq(token.stack_count(), 2, "the whole stack again when nobody walks")
	assert_eq(token.badge_text(), ArmyView.token_text(infantry.men() + horse.men()))
