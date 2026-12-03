## Issue 509: the cards and texts that name a place or a castle read for the player what it has discovered. Twin games that differ
## only in the names of the places on hexes Savoy has not discovered (and in a castle there) give the same reminder, army panel,
## army list and work line; "go to country" never centres on an unexplored region. Built on test_fog_reach.gd's thin Savoy.
extends GutTest

const SAV := MovesFixture.SAVOY


func _scene() -> Game:
	var g := MovesFixture.duel()
	g.map = g.map.duplicate(true) as MapData
	FogFixture.thin(g, SAV, 2)
	_settle(g)
	return g


func _settle(g: Game) -> void:
	g.view_cache.clear()
	g.war_cache.clear()
	g.sight.clear()
	Sight.refresh(g)
	g.version += 1


func _unknown(g: Game, hex: Vector2i) -> bool:
	return not Knowledge.discovered(g, SAV, hex)


## [the hex of a named place Savoy has not discovered, a discovered land hex 1 to 2 hexes from it] pairs, nearest first.
func _edges(g: Game) -> Array:
	var out: Array = []
	for place: Dictionary in g.map.places:
		var at: Variant = place.get("hex")
		if not (at is Vector2i) or not _unknown(g, at as Vector2i) or str(place.get("name", "")) == "":
			continue
		for d: int in 6:
			var ring := ImproveRules.neighbour(at as Vector2i, d)
			for e: int in 6:
				var beside := ImproveRules.neighbour(ring, e)
				if beside != at and g.map.has(beside) and g.map.is_land(beside) and not _unknown(g, beside) 						and Armies.at(g, beside).is_empty() and not out.has([at, beside]):
					out.append([at, beside])
	return out


func _rename(g: Game, at: Vector2i) -> void:
	for place: Dictionary in g.map.places:
		if place.get("hex") == at:
			place["name"] = "Elsewhere"
	_settle(g)


func _held(g: Game, hex: Vector2i) -> Army:
	var army := ArmyFixture.army(g, SAV, hex, 0, 1)
	for a: Army in Armies.of_country(g, SAV):
		if a != army:
			g.act("halt", {"army": a.id, "tag": SAV})
	return army


func test_the_texts_name_no_unexplored_place() -> void:
	var pair: Array = []
	var a: Game = null
	var b: Game = null
	var army_a: Army = null
	var army_b: Army = null
	for candidate: Array in _edges(_scene()).slice(0, 12):
		a = _scene()
		army_a = _held(a, candidate[1])
		_settle(a)
		if _unknown(a, candidate[0]):  # the army's sight must not uncover the place
			pair = candidate
			break
	assert_eq(pair.size(), 2, "the case: a named place Savoy has not discovered near a discovered land hex")
	if pair.size() != 2:
		return
	b = _scene()
	army_b = _held(b, pair[1])
	_rename(b, pair[0])
	_settle(a)
	assert_true(Words.place(a, pair[1]).begins_with("near "), "P: the true map names the place beside the hex")
	var found: Array[String] = []
	var work := Work.new()
	work.tag = SAV
	work.hex = pair[1]
	work.family = 0
	work.level_to = 1
	var reads := {
		"idle reminder": func(g: Game, x: Army) -> String: return str(Reminders.army_idle(g, SAV).get("text", "")),
		"army panel": func(g: Game, x: Army) -> String: return str(ArmyView.panel(g, SAV, x.id).get("place", "")),
		"army list": func(g: Game, x: Army) -> String: return str(StudyMilitary.of(g, SAV, 4)),
		"work line": func(g: Game, x: Army) -> String: return WorksView.line(g, work),
		"barracks line": func(g: Game, x: Army) -> String: return str(Words.settlement(g, pair[1], 2, SAV)),
	}
	for key: String in reads:
		var f: Callable = reads[key]
		var one: String = f.call(a, army_a)
		var two: String = f.call(b, army_b)
		if one != two:
			found.append("%s:\n  %s\n  %s" % [key, one, two])
		assert_false(one.contains("near") and one.contains(Improve.place_name(a, pair[0])), "%s names the unexplored place" % key)
	assert_eq(found, [] as Array[String])


func test_go_to_country_never_centres_on_unexplored_land() -> void:
	var g := _scene()
	var seen := 0
	for c: Country in g.countries:
		if c.tag == SAV:
			continue
		# No capital known: the focus falls back to the largest region, which is all unexplored land of this country.
		c.capital = Country.NO_HEX
		for i: int in g.map.hex_count():
			if g.map.land[i] == 1 and _unknown(g, g.map.hex_of(i)) and g.state.owner[i] == 0:
				g.state.owner[i] = c.id
	_settle(g)
	for c: Country in g.countries:
		if c.tag == SAV:
			continue
		if CapitalView.known(g, SAV, c.tag) != Country.NO_HEX:
			continue  # it still has the capital the player believes in (the scenario's, undiscovered): no region is read
		var focus := CountryCard.focus_hex(g, c)
		seen += 1
		assert_true(focus == Country.NO_HEX or not _unknown(g, focus), "%s: %s" % [c.tag, str(focus)])
	assert_gt(seen, 0, "the case: a country with no known capital and a region of unexplored land")
