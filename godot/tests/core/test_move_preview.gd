## MovePreview (docs/architecture/m6-build-spec.md sections 4.4, 4.7, 4.13, 5.6 and 6.7, L11): the reach of an army and the
## words of a march to a hex for each kind of line: a refusal of a foreign land with its way out, a go or a note for a land hex
## next door, and an army whose company was raised this season (RQ9: nothing freezes it). North Italy, Genoa (GEN) the player.
extends GutTest

var _g: Game


func before_each() -> void:
	_g = ArmyFixture.game()


func _gen_hex() -> Vector2i:
	return ArmyFixture.find_town(_g)


func _neighbour_of_gen(hex: Vector2i) -> Vector2i:
	var mine := ArmyFixture.id_of(_g, ArmyFixture.TAG)
	for d: int in 6:
		var beside := ImproveRules.neighbour(hex, d)
		if _g.map.is_land(beside) and Territory.owner_id(_g, beside) == mine:
			return beside
	return ArmyFixture.NO_HEX


## A land hex of another country (not Genoa's, not unowned), or NO_HEX.
func _foreign_land() -> Vector2i:
	var mine := ArmyFixture.id_of(_g, ArmyFixture.TAG)
	for i: int in _g.map.hex_count():
		var owner := int(_g.state.owner[i])
		if _g.map.land[i] == 1 and owner > 0 and owner != mine:
			return _g.map.hex_of(i)
	return ArmyFixture.NO_HEX


func test_reach_of_a_walking_army_holds_its_own_hex_and_grows_next_season() -> void:
	var hex := _gen_hex()
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1)
	var r := MovePreview.reach(_g, ArmyFixture.TAG, a.id)
	var own := _g.map.index_of(hex)
	assert_true((r.season as PackedInt32Array).has(own), "the army stands on its own hex at the season's end")
	assert_true((r.next as PackedInt32Array).size() >= (r.season as PackedInt32Array).size(),
		"the next season's reach holds the season's")


func test_reach_of_an_army_with_a_company_raised_this_season_is_that_of_any_army() -> void:
	var hex := _gen_hex()
	var older := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1)
	var fresh := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1, _g.turn)
	var want := MovePreview.reach(_g, ArmyFixture.TAG, older.id)
	var got := MovePreview.reach(_g, ArmyFixture.TAG, fresh.id)
	assert_gt((got.season as PackedInt32Array).size(), 1, "P: no reach in the season a company was raised")
	assert_eq([got.season, got.next], [want.season, want.next])


func test_reach_of_an_army_with_no_movement_left_is_empty_until_the_next_season() -> void:
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, _gen_hex(), 0, 1)
	assert_gt((MovePreview.reach(_g, ArmyFixture.TAG, a.id).season as PackedInt32Array).size(), 1, "it has a reach to start with")
	var full := (MovePreview.reach(_g, ArmyFixture.TAG, a.id).season as PackedInt32Array).size()
	Armies.set_points(_g, a, 1)
	_g.version += 1
	var some := (MovePreview.reach(_g, ArmyFixture.TAG, a.id).season as PackedInt32Array).size()
	assert_true(some == 0 or some < full, "with one point left the reach is the one point's (or empty when no step costs one)")
	Armies.set_points(_g, a, 0)
	_g.version += 1
	var r := MovePreview.reach(_g, ArmyFixture.TAG, a.id)
	assert_true((r.season as PackedInt32Array).is_empty(), "#522: no green area with no movement left")
	assert_true((r.next as PackedInt32Array).is_empty(), "#522: and no next-season hatch either")
	Allowance.refill(_g)
	_g.version += 1
	assert_gt((MovePreview.reach(_g, ArmyFixture.TAG, a.id).season as PackedInt32Array).size(), 1, "the next season gives it back")


func test_reach_of_a_foreign_army_is_empty_for_the_player() -> void:
	var foreign := ArmyFixture.army(_g, ArmyFixture.other_tag(_g), _foreign_land(), 0, 1)
	var r := MovePreview.reach(_g, ArmyFixture.TAG, foreign.id)
	assert_true((r.season as PackedInt32Array).is_empty(), "P: another country's army has no reach for the player")
	assert_true((r.next as PackedInt32Array).is_empty())
	assert_true((MovePreview.reach(_g, &"", foreign.id).next as PackedInt32Array).is_empty(), "no viewer, no reach")


func test_an_undiscovered_hex_is_not_refused_for_its_owner() -> void:
	FogFixture.thin(_g, ArmyFixture.TAG, 1)
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, _gen_hex(), 0, 1)
	var goal := _undiscovered_land()
	assert_ne(goal, ArmyFixture.NO_HEX, "the thin map has a foreign land hex Genoa has not discovered")
	var p := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	var words := str(p.verdict.reason) + str(p.lines)
	assert_false(words.contains("not your land") or words.contains("holds it"), "P: the preview tells it is held: %s" % words)
	_g.state.owner[_g.map.index_of(goal)] = 0
	_g.view_cache.clear()
	_g.version += 1
	assert_eq(str(MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)), str(p), "held or free, the same preview")


func test_refusal_of_a_known_explored_owner_names_it_once() -> void:
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, _gen_hex(), 0, 1)
	var goal := _known_explored_land()
	assert_ne(goal, ArmyFixture.NO_HEX, "a foreign hex of a known country Genoa has explored")
	var owner := Territory.owner_tag(_g, goal)
	var p := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	var named := "%s holds it" % Words.country_the(_g, owner)
	assert_true(str(p.lines[0][0]).begins_with("not your land: " + named), "the owner is named by the word helper: %s" % str(p.lines[0][0]))
	assert_false(str(p.lines[0][0]).contains("the the"), "the article is not doubled")


## A land hex of another country that the player has not discovered (on the thin map), or NO_HEX.
func _undiscovered_land() -> Vector2i:
	for i: int in _g.map.hex_count():
		var owner := int(_g.state.owner[i])
		var hex := _g.map.hex_of(i)
		if _g.map.land[i] == 1 and owner > 0 and owner != ArmyFixture.id_of(_g, ArmyFixture.TAG) and not Knowledge.discovered(_g, ArmyFixture.TAG, hex):
			return hex
	return ArmyFixture.NO_HEX


## A land hex of a known foreign country that the player has explored, or NO_HEX.
func _known_explored_land() -> Vector2i:
	var mine := ArmyFixture.id_of(_g, ArmyFixture.TAG)
	for i: int in _g.map.hex_count():
		var owner := int(_g.state.owner[i])
		if _g.map.land[i] != 1 or owner <= 0 or owner == mine:
			continue
		var hex := _g.map.hex_of(i)
		if Knowledge.knows(_g, ArmyFixture.TAG, Countries.by_id(_g, owner).tag) and Sight.explored(_g, ArmyFixture.TAG, hex):
			return hex
	return ArmyFixture.NO_HEX


func test_refusal_of_a_foreign_land_gives_the_way_out() -> void:
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, _gen_hex(), 0, 1)
	var goal := _foreign_land()
	assert_ne(goal, ArmyFixture.NO_HEX)
	var p := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	assert_false(bool(p.verdict.ok))
	assert_eq(p.kind, &"refusal")
	assert_true(str(p.lines[0][0]).begins_with("not your land"), "the reason is the first line")
	assert_eq(p.lines[0][1], &"bad")
	assert_eq(p.way_out, "Go round their land.")
	assert_true((p.hexes as Array).is_empty(), "no route for a refusal")


func test_a_march_to_a_neighbour_arrives_with_stops_and_a_kind() -> void:
	var hex := _gen_hex()
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1)
	var goal := _neighbour_of_gen(hex)
	var p := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	assert_true(bool(p.verdict.ok), "the march is allowed: %s" % str(p.verdict.reason))
	assert_true(p.kind == &"go" or p.kind == &"note", "a march is go or note")
	assert_eq((p.hexes as Array).back(), goal, "the goal is the last hex of the route")
	assert_true(int(p.arrives_turn) >= _g.turn)
	assert_true(int(p.seasons) >= 1)
	assert_eq((p.stops as Array).size(), int(p.seasons), "one stop per season walked")
	assert_true(str(p.arrives_text).begins_with("There in "))
	assert_eq(p.way_out, "")


func test_a_company_raised_this_season_gets_no_musters_line_and_no_note_of_it() -> void:
	var hex := _gen_hex()
	var older := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1)
	var fresh := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1, _g.turn)
	var goal := _neighbour_of_gen(hex)
	var want := MovePreview.to(_g, ArmyFixture.TAG, older.id, goal)
	var p := MovePreview.to(_g, ArmyFixture.TAG, fresh.id, goal)
	assert_true(bool(p.verdict.ok))
	assert_eq([p.kind, p.lines, p.stops], [want.kind, want.lines, want.stops], "P: a musters line, or a note for it")


func test_supply_end_of_a_goal_in_supply_is_good() -> void:
	var hex := _gen_hex()
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1)
	var goal := _neighbour_of_gen(hex)
	var p := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	var end := p.supply_end as Dictionary
	assert_eq(bool(end.in_supply), Supply.in_supply(_g, ArmyFixture.TAG, goal, Calendar.is_winter(int(p.arrives_turn))))
	if bool(end.in_supply):
		assert_eq(int(end.loss), 0)
	else:
		assert_true(str((p.lines as Array).back()[0]).begins_with("Out of supply"))


func test_preview_is_cached_and_equal_on_a_second_ask() -> void:
	var hex := _gen_hex()
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, hex, 0, 1)
	var goal := _neighbour_of_gen(hex)
	var first := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	var second := MovePreview.to(_g, ArmyFixture.TAG, a.id, goal)
	assert_eq(first.hexes, second.hexes)
	assert_eq(first.kind, second.kind)


## M7 (6.4): a march onto an enemy's army is an attack; its hover card's first line names the attack and its odds, and the
## odds card (OddsView) rides along. Planted: a march onto own land has no war words.
func test_an_attack_march_gives_the_war_line_and_the_odds() -> void:
	var enemy := WarFixture.neighbour_of(_g, ArmyFixture.TAG)
	WarFixture.at_war(_g, enemy, ArmyFixture.TAG)
	var eid := ArmyFixture.id_of(_g, enemy)
	var mine := ArmyFixture.id_of(_g, ArmyFixture.TAG)
	var ours := ArmyFixture.NO_HEX
	var theirs := ArmyFixture.NO_HEX
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if not _g.map.is_land(hex) or Territory.owner_id(_g, hex) != mine:
			continue
		for d: int in 6:
			var beside := ImproveRules.neighbour(hex, d)
			if _g.map.is_land(beside) and Territory.owner_id(_g, beside) == eid:
				ours = hex
				theirs = beside
				break
		if theirs != ArmyFixture.NO_HEX:
			break
	assert_ne(theirs, ArmyFixture.NO_HEX, "Genoa borders the enemy")
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, ours, 0, 2)
	ArmyFixture.army(_g, enemy, theirs, 0, 1)
	var v := MovePreview.to(_g, ArmyFixture.TAG, a.id, theirs)
	assert_true(bool(v.verdict.ok), "the march to the enemy's hex is allowed: %s" % str(v.verdict.reason))
	assert_eq(v.war.kind, &"attack")
	assert_eq(v.odds.kind, &"attack")
	assert_true(str((v.lines as Array)[0][0]).begins_with("Attacks the "), str((v.lines as Array)[0][0]))
	var own := MovePreview.to(_g, ArmyFixture.TAG, a.id, ArmyFixture.find_town(_g))
	assert_false(str((own.get("war", {}) as Dictionary).get("kind", "")) == "attack", "P: own land is no attack")
	assert_true((own.get("odds", {}) as Dictionary).is_empty(), "P: a march onto own land has no odds card")


## True when a string anywhere in a value (dictionaries and lists, recursively) contains needle.
func _text_holds(value: Variant, needle: String) -> bool:
	if value is String:
		return (value as String).contains(needle)
	if value is Dictionary:
		for k: Variant in value:
			if _text_holds(k, needle) or _text_holds((value as Dictionary)[k], needle):
				return true
	elif value is Array:
		for item: Variant in value:
			if _text_holds(item, needle):
				return true
	return false


## M7 (4.15) fog: an order to an unseen goal names nothing. A shaken army's march onto an unseen hex where an enemy army stands
## is answered as onto the same hex empty (R57, issue #468: the hidden army is not read, so it is not "too shaken to attack"); an
## unseen sea goal's refusal is the generic no-way words. A seen refusal keeps its exact reason.
func test_planted_refusal_on_an_unseen_goal_names_nothing() -> void:
	var enemy := WarFixture.neighbour_of(_g, ArmyFixture.TAG)
	WarFixture.at_war(_g, enemy, ArmyFixture.TAG)
	var hex := ArmyFixture.NO_HEX
	for i: int in _g.map.hex_count():
		var h := _g.map.hex_of(i)
		if _g.map.is_land(h) and int(_g.state.owner[i]) == ArmyFixture.id_of(_g, enemy) 				and not Knowledge.sees(_g, ArmyFixture.TAG, h) and Armies.at(_g, h).is_empty():
			hex = h
			break
	assert_ne(hex, ArmyFixture.NO_HEX, "an unseen enemy land hex exists")
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, _gen_hex(), 0, 2)
	for u: Unit in a.units:
		Armies.set_morale(_g, a, u.id, 300)
	var empty_hex := str(MovePreview.to(_g, ArmyFixture.TAG, a.id, hex))
	ArmyFixture.army(_g, enemy, hex, 0, 3)
	_g.version += 1
	var v := MovePreview.to(_g, ArmyFixture.TAG, a.id, hex)
	assert_eq(str(v), empty_hex, "P: the preview is the same as onto the empty hex")
	assert_false(_text_holds(v, String(enemy)), "P: no enemy tag in the card")
	assert_false(_text_holds(v, "shaken"), "P: the enemy's presence is not named")
	var sea := ArmyFixture.NO_HEX
	for i: int in _g.map.hex_count():
		var h := _g.map.hex_of(i)
		if not _g.map.is_land(h) and not Knowledge.sees(_g, ArmyFixture.TAG, h):
			sea = h
			break
	assert_ne(sea, ArmyFixture.NO_HEX, "an unseen sea hex exists")
	var empty := MovePreview.to(_g, ArmyFixture.TAG, a.id, sea)
	assert_eq(empty.kind, &"refusal")
	assert_eq(str(empty.verdict.reason), "no way there by land", "P: an unseen sea goal's refusal names nothing")


func test_a_seen_refusal_keeps_its_reason() -> void:
	var enemy := WarFixture.neighbour_of(_g, ArmyFixture.TAG)
	WarFixture.at_war(_g, enemy, ArmyFixture.TAG)
	var eid := ArmyFixture.id_of(_g, enemy)
	var mine := ArmyFixture.id_of(_g, ArmyFixture.TAG)
	var ours := ArmyFixture.NO_HEX
	var theirs := ArmyFixture.NO_HEX
	for i: int in _g.map.hex_count():
		var hex := _g.map.hex_of(i)
		if not _g.map.is_land(hex) or Territory.owner_id(_g, hex) != mine:
			continue
		for d: int in 6:
			var beside := ImproveRules.neighbour(hex, d)
			if _g.map.is_land(beside) and Territory.owner_id(_g, beside) == eid:
				ours = hex
				theirs = beside
				break
		if theirs != ArmyFixture.NO_HEX:
			break
	var a := ArmyFixture.army(_g, ArmyFixture.TAG, ours, 0, 2)
	ArmyFixture.army(_g, enemy, theirs, 0, 1)
	for u: Unit in a.units:
		Armies.set_morale(_g, a, u.id, 300)
	var v := MovePreview.to(_g, ArmyFixture.TAG, a.id, theirs)
	assert_eq(v.kind, &"refusal")
	assert_true(str(v.verdict.reason).begins_with("too shaken to attack"), str(v.verdict.reason))


# --- the leg and the risks of this season's walk (moves-build-spec.md R45 to R47, R57; MV5) --------------------------------
# North Italy, Savoy (SAV) the player at war with Milan (MLO): MovesFixture.duel(). Its home hex (5, 6) lies on Milan's border; the
# long march to (0, 3) crosses Savoy's own land west (6 hexes of 12 points, then the rest standing). Written against the walk
# engine as it is before the at-once walks (MV4): its first-step-only rule for a wade or a costly step is the engine's.

const FAR_GOAL := Vector2i(0, 3)
const NEXT_DOOR := Vector2i(5, 7)
const MILAN_BORDER := Vector2i(6, 6)


func _home(g: Game) -> Army:
	return MovesFixture.named(g, MovesFixture.NAME_HOME)


func _leg(g: Game, army: Army, goal: Vector2i) -> Dictionary:
	return MovePreview.to(g, MovesFixture.SAVOY, army.id, goal)


func _lines_text(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for line: Array in p.lines:
		out.append(str(line[0]))
	return out


func _has_line(p: Dictionary, begins: String) -> bool:
	return _lines_text(p).any(func(t: String) -> bool: return t.begins_with(begins))


func _kinds(p: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for r: Dictionary in p.risks:
		out.append(StringName(r.kind))
	return out


func test_a_long_march_walks_its_points_and_leaves_the_rest_standing() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	var p := _leg(g, a, FAR_GOAL)
	assert_true(bool(p.verdict.ok), str(p.verdict.reason))
	var leg: Dictionary = p.leg
	assert_eq(leg.why, &"points", "the points end the walk before the goal")
	assert_eq(leg.hexes, (p.hexes as Array).slice(0, (leg.hexes as Array).size()), "the leg is the head of the route")
	assert_eq((leg.hexes as Array).size(), 2, "the two hexes the points reach (the stone of the pass costs more than two points)")
	assert_eq(leg.end, (leg.hexes as Array).back())
	assert_eq(int(leg.points_before), 12)
	assert_eq(int(leg.full), 12)
	assert_eq(int(leg.cost), 4, "two hexes of two points")
	assert_eq(int(leg.points_after), int(leg.points_before) - int(leg.cost))
	assert_true(_has_line(p, "Walks 2 hexes now: 4 of 12 move points, 8 left."), str(_lines_text(p)))
	assert_true(_has_line(p, "Stops at "), "the stop of a route longer than the season")
	assert_true(_lines_text(p).any(func(t: String) -> bool: return t.contains("walks on at End turn, there in ")))


func test_the_points_left_shorten_the_leg() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	ArmyFixture.spent(g, a, 5)
	g.version += 1
	var leg: Dictionary = _leg(g, a, FAR_GOAL).leg
	assert_eq(int(leg.points_before), 5, "R45: the leg is made with the points left")
	assert_true(int(leg.cost) <= 5)
	assert_eq(int(leg.points_after), 5 - int(leg.cost))
	assert_eq(leg.why, &"points")
	assert_lt((leg.hexes as Array).size(), 6, "P: a leg that walks with the full points")


func test_a_march_next_door_arrives() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	var p := _leg(g, a, NEXT_DOOR)
	var leg: Dictionary = p.leg
	assert_eq(leg.why, &"arrives")
	assert_eq(leg.hexes, [NEXT_DOOR])
	assert_eq(leg.end, NEXT_DOOR)
	assert_true(_has_line(p, "Walks 1 hex now: "), str(_lines_text(p)))
	assert_false(_has_line(p, "Stops at "), "an arrival leaves nothing standing")


func test_an_army_with_no_points_walks_nothing_and_says_when_it_sets_out() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	ArmyFixture.spent(g, a, 0)
	g.version += 1
	var p := _leg(g, a, FAR_GOAL)
	assert_eq(p.leg.why, &"no_points")
	assert_true((p.leg.hexes as Array).is_empty())
	assert_eq(p.leg.end, a.hex)
	assert_true(_has_line(p, "No move points left this season: it sets out at End turn."))
	assert_false(_has_line(p, "Walks "))


func test_an_army_with_a_company_raised_this_season_walks_its_leg() -> void:
	var g := MovesFixture.duel()
	var a := ArmyFixture.army(g, MovesFixture.SAVOY, _home(g).hex, 0, 1, g.turn)
	var p := _leg(g, a, NEXT_DOOR)
	assert_eq(p.leg.why, MovePreview.WHY_ARRIVES, "P: a leg that walks nothing in the raising season")
	assert_eq(p.leg.hexes, [NEXT_DOOR])
	assert_false(_has_line(p, "Musters first"))


func test_a_seen_zone_of_control_ends_the_leg_and_the_season() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	ArmyFixture.army(g, MovesFixture.MILAN, Vector2i(6, 8), 0, 1)
	Sight.refresh(g)
	assert_true(Knowledge.sees(g, MovesFixture.SAVOY, Vector2i(6, 8)), "the Milanese army is in sight")
	var p := _leg(g, a, FAR_GOAL)
	assert_true(bool(p.verdict.ok), str(p.verdict.reason))
	assert_eq(p.leg.why, &"zoc", "P: a leg that ignores the zone of control")
	assert_eq(p.leg.hexes, [NEXT_DOOR], "it stops on the step beside the enemy")
	assert_eq(int(p.leg.points_after), 0, "R25: the season is over")
	assert_true(_has_line(p, "Walks 1 hex now: "))
	assert_true(_lines_text(p).any(func(t: String) -> bool: return t.contains("its season is over")))


func test_a_march_onto_a_seen_army_at_war_is_a_battle_with_its_risk() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	ArmyFixture.army(g, MovesFixture.MILAN, MILAN_BORDER, 0, 1)
	Sight.refresh(g)
	var p := _leg(g, a, MILAN_BORDER)
	assert_true(bool(p.verdict.ok), str(p.verdict.reason))
	assert_eq(p.leg.why, &"battle")
	assert_eq(p.leg.hexes, [MILAN_BORDER])
	assert_eq(int(p.leg.points_after), 0, "D11: a battle ends the season")
	assert_true(_kinds(p).has(&"battle"), "R46")
	assert_true(_kinds(p).has(&"enemy_land"), "Milan's land is entered")
	assert_true(str(p.lines[0][0]).begins_with("Attacks "), "the war line stays first")
	assert_true(str(p.lines[1][0]).begins_with("Walks 1 hex now: "), "the leg lines follow it: %s" % str(_lines_text(p)))
	assert_true(_has_line(p, "This opens a battle at "))


func test_an_army_of_a_country_at_peace_in_sight_blocks_the_leg() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	var route: Array = _leg(g, a, FAR_GOAL).hexes
	ArmyFixture.army(g, &"GEN", route[1], 0, 1)
	Sight.refresh(g)
	g.version += 1
	var p := _leg(g, a, FAR_GOAL)
	assert_true(bool(p.verdict.ok), str(p.verdict.reason))
	assert_eq(p.leg.why, &"blocked")
	assert_eq(p.leg.hexes, route.slice(0, 1), "it stops before the hex held")
	assert_true(_has_line(p, "Stops at "))


func test_risks_enemy_land_and_out_of_supply_follow_the_leg_end() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	var own := _leg(g, a, FAR_GOAL)
	assert_false(_kinds(own).has(&"enemy_land"), "a walk through its own land enters no enemy land")
	assert_false(_kinds(own).has(&"battle"))
	var near := MovesFixture.named(g, MovesFixture.NAME_NEAR)
	var p := _leg(g, a, near.hex)
	assert_true(bool(p.verdict.ok), str(p.verdict.reason))
	assert_true(_kinds(p).has(&"enemy_land"), "the leg enters Milan's land: %s" % str(p.risks))
	var end := Supply.in_supply(g, MovesFixture.SAVOY, p.leg.end, Calendar.is_winter(g.turn))
	assert_eq(_kinds(p).has(&"out_of_supply"), not end, "out of supply exactly when the leg's end is")
	for r: Dictionary in p.risks:
		assert_true(_has_line(p, str(r.text)), "each risk is a line of the card")


func test_an_army_the_viewer_does_not_see_makes_no_risk_and_no_stop() -> void:
	# P: a risk or a leg end that moves with an unseen army. The Milanese army on the goal (7, 4) is out of Savoy's sight.
	# Knights (kind 2, 16 points) start beside the Milanese land (6, 7) and walk the two hexes to it in one season.
	var g := MovesFixture.duel()
	var a := ArmyFixture.army(g, MovesFixture.SAVOY, Vector2i(6, 7), 2, 1)
	var near := MovesFixture.named(g, MovesFixture.NAME_NEAR)
	assert_false(Knowledge.sees(g, MovesFixture.SAVOY, near.hex), "the fixture's army is out of sight")
	var p := _leg(g, a, near.hex)
	assert_eq((p.leg.hexes as Array).back(), near.hex, "the leg walks onto the hex as if it were empty")
	assert_eq(p.leg.why, &"arrives")
	assert_false(_kinds(p).has(&"battle"), "P: a battle risk from an unseen army")
	var steps := StepCosts.of(g.map, g.defs)
	var probe := MovePreview._probe(a, a.hex, near.hex, Movement.plan(g, a, near.hex).hexes as PackedInt32Array)
	var engine := MarchLeg.leg(g, steps, probe, Movement.winter_now(g), a.points)
	assert_lt(engine.walked.size(), (p.leg.hexes as Array).size(), "the engine's own leg stops beside the unseen army: the preview must not")


## R57, the twin: a game that differs only in an army the viewer cannot see gives the same preview for every order of the viewer's army.
func test_twin_games_that_differ_in_an_unseen_army_give_equal_previews() -> void:
	var one := MovesFixture.duel()
	var two := MovesFixture.duel()
	var a1 := _home(one)
	var a2 := _home(two)
	var route: Array = _leg(one, a1, MovesFixture.named(one, MovesFixture.NAME_NEAR).hex).hexes
	var extra := ArmyFixture.NO_HEX
	for k: int in route.size() - 1:
		for d: int in 6:
			var n := ImproveRules.neighbour(route[k], d)
			if two.map.index_of(n) >= 0 and two.map.is_land(n) and not route.has(n) and not Knowledge.sees(two, MovesFixture.SAVOY, n) \
					and Armies.at(two, n).is_empty() and extra == ArmyFixture.NO_HEX:
				extra = n
	assert_ne(extra, ArmyFixture.NO_HEX, "an unseen land hex beside the route")
	ArmyFixture.army(two, MovesFixture.MILAN, extra, 0, 1)
	Sight.refresh(two)
	assert_false(Knowledge.sees(two, MovesFixture.SAVOY, extra), "the added army stays unseen")
	for goal: Vector2i in [route.back(), FAR_GOAL, NEXT_DOOR]:
		var p1 := _leg(one, a1, goal)
		var p2 := _leg(two, a2, goal)
		assert_eq(p2.verdict, p1.verdict, "the verdict, goal %s" % str(goal))
		assert_eq(p2.leg, p1.leg, "the leg, goal %s" % str(goal))
		assert_eq(p2.risks, p1.risks, "the risks, goal %s" % str(goal))
		assert_eq(p2.lines, p1.lines, "the lines, goal %s" % str(goal))


func test_the_leg_is_cached_with_the_preview_and_a_refusal_has_none() -> void:
	var g := MovesFixture.duel()
	var a := _home(g)
	var p := _leg(g, a, FAR_GOAL)
	assert_eq(MovePreview.leg_of(g, MovesFixture.SAVOY, a.id, FAR_GOAL), p.leg)
	assert_true(is_same(MovePreview.leg_of(g, MovesFixture.SAVOY, a.id, FAR_GOAL), p.leg), "the same dictionary: no second walk")
	var refused := MovePreview.leg_of(g, MovesFixture.SAVOY, a.id, Vector2i(-5, -5))
	assert_eq(refused.why, &"")
	assert_true((refused.hexes as Array).is_empty())
	assert_true(((_leg(g, a, Vector2i(-5, -5)).risks) as Array).is_empty())


# --- the deep-fog leg and its line (moves-build-spec.md R36, R45, R47; MV7) -------------------------------------------------------
# MovesFixture.thin() with the duel's Milanese armies taken off: (8, 7) and (9, 7) are explored, (10, 6) and (11, 6) are not.

const FOG_INNER := Vector2i(8, 7)
const FOG_FRONT := Vector2i(9, 7)
const FOG_STEP := Vector2i(10, 6)
const FOG_GOAL := Vector2i(11, 6)


func _thin() -> Game:
	var g := MovesFixture.thin()
	for a: Army in g.armies.duplicate():
		if a.tag == MovesFixture.MILAN:
			Armies.remove(g, a)
	# (10, 7), which Savoy knows, is a neutral's land: the way east runs over the unmapped (10, 6) (a route prefers known land).
	g.state.owner[g.map.index_of(Vector2i(10, 7))] = Countries.by_tag(g, &"VEN").id
	Sight.refresh(g)
	return g


func test_a_fog_step_ends_the_leg_with_the_unmapped_land_line_and_equals_the_walk() -> void:
	var g := _thin()
	var a := ArmyFixture.army(g, MovesFixture.SAVOY, FOG_FRONT, 0, 1, 0)
	var p := _leg(g, a, FOG_GOAL)
	assert_true(bool(p.verdict.ok), "an undiscovered goal is accepted: %s" % str(p.verdict.reason))
	assert_eq(p.leg.why, MovePreview.WHY_FOG)
	assert_eq(p.leg.hexes, [FOG_STEP] as Array[Vector2i])
	assert_eq(int(p.leg.points_after), 0, "P: a fog step at its normal cost")
	assert_eq(int(p.leg.cost), 12)
	assert_true(_has_line(p, "Unmapped land at (10, 6): the army spends its season finding the way."), str(_lines_text(p)))
	var res := g.act("march", {"army": a.id, "goal": FOG_GOAL, "tag": MovesFixture.SAVOY})
	assert_eq(a.hex, p.leg.end, "the leg is the walk")
	assert_eq(a.points, int(p.leg.points_after))


func test_an_army_that_has_walked_stops_before_the_fog_step_in_the_preview() -> void:
	var g := _thin()
	var a := ArmyFixture.army(g, MovesFixture.SAVOY, FOG_INNER, 0, 1, 0)
	var p := _leg(g, a, FOG_GOAL)
	assert_eq(p.leg.why, MovePreview.WHY_FOG)
	assert_eq(p.leg.hexes, [FOG_FRONT] as Array[Vector2i], "it walks to the edge of the land it knows")
	assert_gt(int(p.leg.points_after), 0, "the points are kept")
	assert_true(_lines_text(p).has("Unmapped land at (10, 6): the army spends its season finding the way."),
		"P: an unexplored hex named by more than its coordinates: %s" % str(_lines_text(p)))
	assert_true(bool(g.act("march", {"army": a.id, "goal": FOG_GOAL, "tag": MovesFixture.SAVOY}).ok))
	assert_eq(a.hex, p.leg.end, "the leg is the walk")
	assert_eq(a.points, int(p.leg.points_after))


func test_north_italy_gives_no_fog_leg() -> void:
	var g := MovesFixture.duel()
	for b: Army in g.armies.duplicate():
		if b.tag == MovesFixture.MILAN:
			Armies.remove(g, b)
	var a := ArmyFixture.army(g, MovesFixture.SAVOY, FOG_FRONT, 0, 1, 0)
	var p := _leg(g, a, FOG_GOAL)
	assert_ne(p.leg.why, MovePreview.WHY_FOG, "P: a fog step on north Italy")
	assert_false(_has_line(p, "Unmapped land"))


# --- fair warning (moves-build-spec.md R73; MV20) -------------------------------------------------------------------------
# The duel declared by Savoy this season (MovesFixture.declared_now). A Savoyard army on (4, 7) walks east: (5, 7), (6, 7) are
# Savoy's, (7, 8) and (7, 9) Milan's, (6, 9) beyond them Savoy's again.

const WARNED_START := Vector2i(5, 9)
const WARNED_LAST := Vector2i(6, 9)
const WARNED_ENEMY := Vector2i(7, 9)
const WARNED_BEYOND := Vector2i(6, 7)
const WARNED_WORDS := "You declared war on the Duchy of Milan this season. Your armies may not enter its land until next season."
const WARNED_HINT := "Hint: march to your own or unclaimed land, or wait for the next season."


func _walker(g: Game) -> Army:
	var a := ArmyFixture.army(g, MovesFixture.SAVOY, WARNED_START, 0, 1)
	Sight.refresh(g)
	return a


## P: the refusal in the bad tone, without the hint, or swapped for the fog's no-way words; refused the next season too.
func test_a_march_into_the_declared_land_is_refused_in_the_warning_tone_with_the_hint() -> void:
	var g := MovesFixture.declared_now()
	var a := _walker(g)
	var p := _leg(g, a, WARNED_ENEMY)
	assert_false(bool(p.verdict.ok))
	assert_eq(str(p.verdict.reason), WARNED_WORDS + "
" + WARNED_HINT, "the toast reads both lines")
	assert_eq(p.kind, &"refusal")
	assert_eq(p.lines, [[WARNED_WORDS, &"warn"]], "P: the warning tone")
	assert_eq(p.way_out, WARNED_HINT, "P: the hint under it")
	assert_true((p.leg.hexes as Array).is_empty())
	g.turn += 1
	g.version += 1
	assert_true(bool(_leg(g, a, WARNED_ENEMY).verdict.ok), "P: open the next season")


## An explored goal out of sight keeps the words (they name only the declared enemy). P: the fog's no-way words instead.
func test_the_warned_refusal_of_an_explored_unseen_goal_keeps_its_words() -> void:
	var g := MovesFixture.declared_now()
	var a := _walker(g)
	var goal := Army.NO_HEX
	for i: int in g.map.hex_count():
		var h := g.map.hex_of(i)
		if g.map.is_land(h) and Territory.owner_tag(g, h) == MovesFixture.MILAN and Sight.explored(g, MovesFixture.SAVOY, h) 				and not Sight.sees(g, MovesFixture.SAVOY, h):
			goal = h
			break
	assert_ne(goal, Army.NO_HEX, "an explored Milanese hex out of sight")
	assert_eq(_leg(g, a, goal).lines[0][0], WARNED_WORDS, "P")


## P: a leg that walks in; points spent at the border; an arrival this season on the card; a walk that differs from the leg.
func test_a_march_across_the_declared_land_stops_at_the_border() -> void:
	var g := MovesFixture.declared_now()
	var a := _walker(g)
	var before := a.points
	var p := _leg(g, a, WARNED_BEYOND)
	assert_true(bool(p.verdict.ok), str(p.verdict.reason))
	var leg: Dictionary = p.leg
	assert_eq(leg.why, &"warned")
	assert_eq(leg.hexes, [WARNED_LAST] as Array[Vector2i], "P: the leg ends before the border")
	assert_eq(leg.end, WARNED_LAST)
	assert_eq(leg.border, MovesFixture.MILAN)
	assert_eq(int(leg.points_after), before - int(leg.cost), "P: the points left are kept")
	assert_gt(int(leg.points_after), 0)
	var line := "Stops at the border of the Duchy of Milan: you declared war this season."
	assert_true((p.lines as Array).has([line, &"warn"]), str(p.lines))
	assert_eq(p.way_out, WARNED_HINT)
	assert_false(_kinds(p).has(&"enemy_land"), "this season enters no enemy land")
	assert_eq(int(p.arrives_turn), g.turn + 1, "P: there next season, not this one")
	assert_eq(int(p.seasons), 2)
	assert_eq([(p.stops as Array)[0].hex, (p.stops as Array)[0].turn], [WARNED_LAST, g.turn], "this season's stop is the border")
	assert_eq((p.stops as Array).back().hex, WARNED_BEYOND)
	var done := g.act("march", {"army": a.id, "goal": WARNED_BEYOND, "tag": MovesFixture.SAVOY})
	assert_eq([done.walk.to, done.walk.points, done.walk.stopped], [leg.end, leg.points_after, &"warned"], "the walk is the leg")
	var kept := MovePreview.stored(g, MovesFixture.SAVOY, a.id)
	assert_eq((kept.stops as Array)[0].hex, WARNED_LAST, "the stored route waits at the border this season")
	assert_eq(int(kept.arrives_turn), g.turn + 1)
	g.turn += 1
	g.version += 1
	var later := MovePreview.to(g, MovesFixture.SAVOY, a.id, WARNED_BEYOND)
	assert_eq(later.leg.why, &"arrives", "P: warned in the next season")
	assert_eq(later.way_out, "")
