## What the player is told about the queue and the barracks (docs/design/recruitment-queue.md sections 4.4, 6 and 8; task
## RQ10): the log's lines (the cost at queuing only), the season report, the two reminders, the statistics, the notices,
## and the fog: another country's queue and its barracks work out of sight tell the viewer nothing (twin games).
extends GutTest

const GEN := &"GEN"
const MLO := &"MLO"
const SAV := &"SAV"
const PIKE := 0


## The calm 1480 game as Genoa, every country with money and goods to spare (the logged doors).
func _game() -> Game:
	var g := EconomyFixture.game(GEN)
	for c: Country in g.countries:
		g.dev_money(c.tag, 100000)
		for gid: int in g.defs.goods.size():
			g.dev_goods(c.tag, gid, 500)
	g.events.clear()
	return g


## A town of another country that Genoa has discovered, does not see, and where a barracks may be begun; the first one
## whose country Genoa knows. {hex, tag}; {} for none.
func _unseen_town(g: Game) -> Dictionary:
	for i: int in g.map.hex_count():
		var hex := g.map.hex_of(i)
		var tag := Territory.owner_tag(g, hex)
		if tag == &"" or tag == GEN or not Knowledge.knows(g, GEN, tag):
			continue
		if Knowledge.discovered(g, GEN, hex) and not Knowledge.sees(g, GEN, hex) \
				and bool(g.check("build_barracks", {"hex": hex, "tag": tag})["ok"]):
			return {"hex": hex, "tag": tag}
	return {}


## Everything Genoa is told, as one text: the log of every filter, the History page's lines, the season report's sections
## (Standing aside: a known country's income is public) and the reminders.
func _told(g: Game) -> String:
	var out := PackedStringArray()
	g.view_cache.clear()
	for f: Dictionary in LogLines.FILTERS:
		out.append(str(LogLines.entries(g, GEN, f["id"] as StringName)))
	for row: Dictionary in StudyHistory.chronicle(g, GEN, &"all", 0)["rows"]:
		row.erase("id")  # its place in the chronicle: not shown
		out.append(str(row))
	if g.turn > 1:
		var report := SeasonSummary.of(g, GEN, g.turn - 1)
		for section: Dictionary in report["sections"]:
			if section["id"] != &"standing":
				out.append(str(section))
		out.append(str(report["toast"]))
	out.append(str(Reminders.unfinished(g, GEN)))
	return "\n".join(out)


# ----- the fog -----------------------------------------------------------------------------------------------------------


## Twin: two games that differ only in a barracks another country builds on land Genoa has discovered and does not see.
func test_a_foreign_barracks_work_out_of_sight_is_not_told() -> void:
	var a := _game()
	var b := _game()
	var spot := _unseen_town(a)
	assert_false(spot.is_empty(), "precondition: a discovered foreign town out of sight")
	if spot.is_empty():
		return
	var hex: Vector2i = spot["hex"]
	assert_true(bool(a.act("build_barracks", {"hex": hex, "tag": spot["tag"]})["ok"]))
	assert_eq(_told(a), _told(b), "the work begun")
	var ribbons: Array = a.chronicle.entries.filter(func(e: Dictionary) -> bool:
		return str(e.get("kind", "")).begins_with("work_") and not LogLines.line_of(a, e, GEN).is_empty())
	assert_eq(ribbons, [], "no line, so no ribbon over the hex")
	for _n: int in a.defs.barracks.seasons * 3:  # a snow winter halts it
		if Recruiting.has_barracks(a, hex):
			break
		Season.run(a)
		Season.run(b)
		assert_eq(_told(a), _told(b), "season %d" % (a.turn - 1))
	assert_true(Recruiting.has_barracks(a, hex), "precondition: it was finished")


## The other side: the same work in sight is told, and so is the viewer's own.
func test_a_barracks_work_in_sight_is_told() -> void:
	var g := _game()
	var spot := _unseen_town(g)
	assert_false(spot.is_empty())
	var hex: Vector2i = spot["hex"]
	ArmyFixture.army(g, GEN, hex, PIKE, 1)
	Sight.refresh(g)
	assert_true(Knowledge.sees(g, GEN, hex), "precondition: now in sight")
	assert_true(bool(g.act("build_barracks", {"hex": hex, "tag": spot["tag"]})["ok"]))
	var line := LogLines.line_of(g, g.chronicle.entries.back() as Dictionary, GEN)
	assert_string_contains(str(line.get("text", "")), "began work on a barracks")


# ----- the queue's own lines -----------------------------------------------------------------------------------------------


## The calm 1480 game as `player`, Milan and Savoy with money and goods to spare.
func _as(player: StringName) -> Game:
	var g := EconomyFixture.game(player)
	for tag: StringName in [MLO, SAV]:
		g.dev_money(tag, 100000)
		for gid: int in g.defs.goods.size():
			g.dev_goods(tag, gid, 500)
	g.events.clear()
	return g


## A town of Milan, walled or open (open: one a walk-in may take), not its capital, the most people; with a barracks.
func _town(g: Game, walled: bool = false) -> Vector2i:
	var best := Army.NO_HEX
	var most := -1
	var standing := Occupation.standing(g)
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		var hex := g.map.hex_of(i)
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT or int(g.state.level[i]) < 3 \
				or hex == Countries.by_tag(g, MLO).capital or (Occupation.fortress_level(g, hex) > 0) != walled \
				or (not walled and Occupation.area_state(g, hex, standing) == &"held"):
			continue
		if int(g.state.people[i]) > most:
			most = int(g.state.people[i])
			best = hex
	assert_ne(best, Army.NO_HEX, "precondition: such a town")
	ArmyFixture.barracks(g, best)
	return best


func _queue(g: Game, hex: Vector2i, count: int = 1) -> Array[int]:
	var v := g.act("raise", {"hex": hex, "kind": PIKE, "count": count, "tag": MLO})
	assert_true(bool(v["ok"]), str(v))
	var ids: Array[int] = []
	ids.assign(v.get("musters", []) as Array)
	return ids


func _last(g: Game, kind: String) -> Dictionary:
	for i: int in range(g.chronicle.entries.size() - 1, -1, -1):
		if str(g.chronicle.entries[i].get("kind", "")) == kind:
			return g.chronicle.entries[i]
	return {}


func _section(g: Game, viewer: StringName, turn: int, id: StringName) -> Dictionary:
	g.view_cache.clear()
	for section: Dictionary in SeasonSummary.of(g, viewer, turn).get("sections", []):
		if section["id"] == id:
			return section
	return {}


func _texts(g: Game, viewer: StringName, turn: int, id: StringName) -> Array:
	return (_section(g, viewer, turn, id).get("lines", []) as Array).map(func(l: Dictionary) -> String: return str(l["text"]))


func _line_starting(g: Game, viewer: StringName, turn: int, id: StringName, start: String) -> Dictionary:
	for line: Dictionary in _section(g, viewer, turn, id).get("lines", []):
		if str(line["text"]).begins_with(start):
			return line
	return {}


func test_the_log_tells_the_cost_at_queuing_and_at_withdrawing_only() -> void:
	var g := _as(MLO)
	var town := _town(g)
	var at := Words.at(g, town)
	var ids := _queue(g, town, 2)
	var queued := LogLines.line_of(g, _last(g, "muster_queued"), MLO)
	assert_eq(queued.get("text"), "You queued 2 companies of pikemen %s: −50 ducats, −2 iron, 1,000 men." % at)
	assert_eq([queued.get("keyword"), queued.get("tone"), queued.get("floating"), queued.get("notify"), queued.get("hex")],
		["Queued", "plain", "Queued", false, town])
	assert_eq(queued.get("filters"), [&"all", &"mine", &"money", &"war"] as Array[StringName])
	assert_true(bool(g.act("withdraw", {"muster": ids[1], "tag": MLO})["ok"]))
	var back := LogLines.line_of(g, _last(g, "muster_withdrawn"), MLO)
	assert_eq(back.get("text"), "You withdrew 1 company of pikemen %s: +25 ducats, +1 iron, 500 men go home." % at)
	assert_eq([back.get("keyword"), back.get("notify")], ["Withdrawn", false])
	assert_eq(back.get("filters"), [&"all", &"mine", &"money", &"war"] as Array[StringName])
	Season.run(g)
	var ready := LogLines.line_of(g, _last(g, "army_raised"), MLO)
	assert_eq(ready.get("text"), "1 company of pikemen ready %s." % at, "no cost when it is ready")
	assert_eq([ready.get("keyword"), ready.get("tone"), ready.get("notify")], ["Ready", "good", false])
	assert_eq(ready.get("filters"), [&"all", &"mine", &"war"] as Array[StringName], "not a money line")
	var old := _last(g, "army_raised").duplicate()
	old["ducats"] = 50  # an entry of the old shape, a raise that paid: no line reads it
	var told := LogLines.line_of(g, old, MLO)
	assert_eq([told.get("text"), told.get("filters")], [ready.get("text"), ready.get("filters")])
	g.view_cache.clear()
	var money: Array = []
	for season: Dictionary in LogLines.entries(g, MLO, &"money"):
		money.append_array((season["lines"] as Array).map(func(l: Dictionary) -> String: return str(l["keyword"])))
	assert_true(money.has("Queued") and money.has("Withdrawn"), str(money))
	assert_false(money.has("Ready"), str(money))


func test_the_queues_events_are_their_owners_alone() -> void:
	var g := _as(MLO)
	var town := _town(g)
	var ids := _queue(g, town, 2)
	assert_true(bool(g.act("withdraw", {"muster": ids[1], "tag": MLO})["ok"]))
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var told: Array = []
	for kind: String in LogLinesQueue.KINDS:
		var entry := _last(g, kind)
		var forged := entry.duplicate()
		forged.erase("witnesses")  # the line's own rule, without the witness list
		told.append([not entry.is_empty(), Knowledge.witnessed(g, entry, MLO), Knowledge.witnessed(g, entry, SAV),
			Knowledge.witnessed(g, entry, GEN), LogLines.line_of(g, forged, SAV), LogLines.filters_of(g, forged, SAV),
			LogLines.line_of(g, entry, &"")])
	var mine := [true, true, false, false, {}, [] as Array[StringName], {}]
	assert_eq(told, [mine, mine, mine])


func test_a_lost_queue_is_told_with_what_it_cost_and_notifies() -> void:
	var g := _as(MLO)
	var town := _town(g)
	_queue(g, town, 3)
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var line := LogLines.line_of(g, _last(g, "muster_lost"), MLO)
	var name := Improve.place_name(g, town)
	assert_eq(line.get("text"), "%s's queue was lost: 3 companies, 75 ducats, 3 iron; 1,500 men went home." % name)
	assert_eq([line.get("keyword"), line.get("tone"), line.get("notify"), line.get("floating"), line.get("hex")],
		["Queue lost", "bad", true, "Queue lost", town])
	assert_eq(line.get("filters"), [&"all", &"mine", &"war"] as Array[StringName])
	var entry := _last(g, "muster_lost").duplicate()
	entry["lost"] = 200
	assert_string_ends_with(str(LogLines.line_of(g, entry, MLO).get("text")), "; 1,300 men went home, 200 were lost.")
	entry["lost"] = 1500
	assert_string_ends_with(str(LogLines.line_of(g, entry, MLO).get("text")), "; 1,500 men were lost.")
	entry["hex"] = Vector2i(0, 3)
	assert_eq(Improve.place_name(g, Vector2i(0, 3)), "", "precondition: no place there")
	assert_string_starts_with(str(LogLines.line_of(g, entry, MLO).get("text")), "The queue at (0, 3) was lost: ")
	Season.run(g)
	var report := _line_starting(g, MLO, g.turn - 1, &"armies", "%s's queue was lost" % name)
	assert_eq([report.get("hex"), report.get("action"), report.get("tone")], [town, [&"look_at", town], "bad"])
	assert_false(bool(SeasonSummary.of(g, MLO, g.turn - 1)["quiet"]))


# ----- the season report ----------------------------------------------------------------------------------------------------


func test_the_report_orders_the_queue_and_tells_each_ready_company_with_its_link() -> void:
	var g := _as(MLO)
	var town := _town(g)
	var at := Words.at(g, town)
	var ids := _queue(g, town)
	_queue(g, town, 2)
	assert_true(bool(g.act("withdraw", {"muster": ids[0], "tag": MLO})["ok"]))
	Season.run(g)
	var turn := g.turn - 1
	var orders := _texts(g, MLO, turn, &"orders").filter(func(t: String) -> bool: return not t.begins_with("Took the rule"))
	assert_eq(orders, ["Queued 3 companies of pikemen %s (▼ −75)." % at, "Withdrew 1 company of pikemen %s (▲ +25)." % at])
	var armies := _texts(g, MLO, turn, &"armies")
	var ready := "1 company of pikemen ready %s." % at
	assert_eq(armies.count(ready), 1, str(armies))
	assert_eq(armies.filter(func(t: String) -> bool: return t.contains("a company ready")), [])
	var standing := Armies.at(g, town)
	assert_eq(standing.size(), 1)
	var line := _line_starting(g, MLO, turn, &"armies", ready)
	assert_eq([line.get("hex"), line.get("action")], [town, [&"select_army", standing[0].id]])
	var treasury := _texts(g, MLO, turn, &"treasury")
	var place := Words.place(g, town)
	assert_true(treasury.has("Queued: 3 companies at %s" % place), str(treasury))
	assert_true(treasury.has("Withdrawn: 1 company at %s" % place), str(treasury))
	var goods := " ".join(PackedStringArray((_section(g, MLO, turn, &"goods").get("lines", []) as Array).map(
		func(l: Dictionary) -> String: return str(l["detail"]))))
	assert_true(goods.contains("for raising 3") and goods.contains("given back 1"), goods)
	assert_false(goods.contains("back from works"), goods)
	assert_true(bool(g.act("disband", {"army": standing[0].id, "unit": -1, "tag": MLO})["ok"]))
	assert_eq(_line_starting(g, MLO, turn, &"armies", ready).get("action"), [&"look_at", town], "the army gone")
	Season.run(g)  # the second company: no order of the season before
	assert_eq(_texts(g, MLO, g.turn - 1, &"orders").filter(func(t: String) -> bool: return t.begins_with("Queued")), [])
	assert_eq(_texts(g, MLO, g.turn - 1, &"armies").count(ready), 1)


## The section shows six lines: a loss must stand before the ready lines, or a busy season hides it.
func test_the_report_tells_losses_before_ready_companies() -> void:
	var g := _as(MLO)
	var town := _town(g)
	_queue(g, town)
	Season.run(g)
	var turn := g.turn - 1
	var army := Armies.at(g, town)[0]
	army.lost_last = 200
	var texts := _texts(g, MLO, turn, &"armies")
	var lost := -1
	var ready := -1
	for i: int in texts.size():
		if str(texts[i]).contains("men ▼"):
			lost = i
		if str(texts[i]).contains(" ready "):
			ready = i
	assert_true(lost >= 0 and ready > lost, str(texts))


func test_the_statistics_count_men_when_ready_and_money_when_queued() -> void:
	var g := _as(MLO)
	var town := _town(g)
	var first := g.turn
	_queue(g, town, 2)
	Season.run(g)
	Season.run(g)
	var stats := g.stats
	assert_eq([stats.value(MLO, first, "army_raised"), stats.value(MLO, first + 1, "army_raised")], [500, 500])
	assert_eq([stats.value(MLO, first, "spending"), stats.value(MLO, first + 1, "spending")], [50, 0])
	assert_eq([stats.value(MLO, first, "army_men"), stats.value(MLO, first + 1, "army_men")], [500, 1000],
		"the queued men are not under arms")
	var ids := _queue(g, town, 1)
	var turn := g.turn
	assert_true(bool(g.act("withdraw", {"muster": ids[0], "tag": MLO})["ok"]))
	Season.run(g)
	assert_eq([stats.value(MLO, turn, "spending"), stats.value(MLO, turn, "army_raised")], [0, 0], "paid and given back")
	g.view_cache.clear()
	var rows: Dictionary = {}
	var missing: Array = []
	for s: Dictionary in StudyEconomy.history(g, MLO, 12)["seasons"]:
		missing.append(bool(s["works_missing"]))
		rows[int(s["turn"])] = (s["works"] as Array).map(func(w: Dictionary) -> Array: return [w["text"], w["amount"]])
	var place := Words.place(g, town)
	assert_eq(rows.get(first), [["Queued: 2 companies of pikemen, %s" % place, -50]])
	assert_eq(rows.get(turn), [["Queued: 1 company of pikemen, %s" % place, -25],
		["Withdrawn: 1 company of pikemen, %s" % place, 25]])
	assert_false(missing.has(true), str(missing))


func test_the_report_tells_a_moved_capital() -> void:
	var g := _as(MLO)
	var seat := Countries.by_tag(g, MLO).capital
	assert_eq(g.dev_transfer([seat] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var moved := LogLines.line_of(g, _last(g, "capital_moved"), MLO)
	assert_false(moved.is_empty(), "precondition: the capital moved")
	Season.run(g)
	var turn := g.turn - 1
	var line := _line_starting(g, MLO, turn, &"war", "Your capital moved to ")
	assert_eq([line.get("text"), line.get("hex")], [moved.get("text"), Countries.by_tag(g, MLO).capital])
	var others := _texts(g, SAV, turn, &"war") + _texts(g, SAV, turn, &"befell")
	assert_eq(others.filter(func(t: String) -> bool: return t.contains("capital moved")), [])


# ----- a barracks that changes hands -----------------------------------------------------------------------------------------


func test_a_ceded_barracks_is_named_to_the_two_countries_alone() -> void:
	var g := _as(MLO)
	var town := _town(g)
	assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 1)
	var entry := _last(g, "owners_changed")
	var lost := str(LogLines.line_of(g, entry, MLO).get("text", ""))
	assert_string_ends_with(lost, ": %s, with its barracks." % Words.place(g, town))
	assert_string_ends_with(str(LogLines.line_of(g, entry, SAV).get("text", "")), ", with its barracks.")
	var told: Array = g.countries.filter(func(c: Country) -> bool: return c.tag != MLO and c.tag != SAV \
			and str(LogLines.line_of(g, entry, c.tag).get("text", "")).contains("barracks"))
	assert_eq(told, [], "no third country is told of it")
	assert_false(str(LogLines.line_of(g, entry, &"").get("text", "")).contains("barracks"))
	Season.run(g)
	var report := _texts(g, MLO, g.turn - 1, &"war")
	assert_true(report.has(lost), "the report names it: %s" % str(report))


func test_a_ceded_barracks_among_several_districts_is_named() -> void:
	var g := _as(MLO)
	var town := _town(g)
	var other := Army.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, MLO).id):
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT:
			other = g.map.hex_of(i)
			break
	assert_eq(g.dev_transfer([other, town] as Array[Vector2i], Countries.by_tag(g, SAV).id), 2)
	var lost := str(LogLines.line_of(g, _last(g, "owners_changed"), MLO).get("text", ""))
	assert_string_ends_with(lost, "; with the barracks at %s." % Words.place(g, town))


## The developer can move land of two countries at once: neither loser is told of the other's barracks.
func test_a_barracks_of_another_loser_is_not_named() -> void:
	var g := _as(MLO)
	var town := _town(g)
	var theirs := Army.NO_HEX
	for i: int in Territory.districts(g, Countries.by_tag(g, SAV).id):
		if int(g.state.main_use[i]) != ImproveRules.SETTLEMENT:
			theirs = g.map.hex_of(i)
			break
	assert_eq(g.dev_transfer([theirs, town] as Array[Vector2i], Countries.by_tag(g, GEN).id), 2)
	var entry := _last(g, "owners_changed")
	var other := str(LogLines.line_of(g, entry, SAV).get("text", ""))
	assert_string_starts_with(other, "Lost ")
	assert_false(other.contains("barracks"), other)
	assert_string_contains(str(LogLines.line_of(g, entry, GEN).get("text", "")), "with the barracks at ")


func test_a_captured_barracks_is_named_with_its_district() -> void:
	var g := _as(MLO)
	var town := _town(g)
	assert_true(bool(g.act("declare_war", {"target": SAV, "tag": MLO})["ok"]))
	ArmyFixture.army(g, SAV, town, PIKE, g.defs.stack_limit)
	Season.run_phase(g, &"sieges")
	var entry := _last(g, "district_captured")
	assert_eq([entry.get("hex"), entry.get("barracks")], [town, true])
	var long := Words.country_the(g, SAV)
	assert_eq(LogLines.line_of(g, entry, MLO).get("text"), "Lost: %s to %s, with its barracks." % [Words.place(g, town), long])
	assert_string_ends_with(str(LogLines.line_of(g, entry, SAV).get("text", "")), ", with its barracks.")
	var told: Array = g.countries.filter(func(c: Country) -> bool: return c.tag != MLO and c.tag != SAV \
			and str(LogLines.line_of(g, entry, c.tag).get("text", "")).contains("barracks"))
	assert_eq(told, [], "no third country is told of it")
	var back := entry.duplicate()  # the retaking, the freeing and a fortress's fall, from the entry alone
	back["tag"] = "MLO"
	back["others"] = PackedStringArray(["SAV"])
	back["by"] = "retaken"
	assert_eq(LogLines.line_of(g, back, MLO).get("text"), "Retaken: %s, with its barracks." % Words.place(g, town))
	back["by"] = "freed"
	assert_string_ends_with(str(LogLines.line_of(g, back, MLO).get("text", "")), ", with its barracks.")
	var fell := entry.duplicate()
	fell["by"] = "siege"
	fell["seasons"] = 3
	fell["opened"] = [town]
	assert_string_ends_with(str(LogLines.line_of(g, fell, MLO).get("text", "")),
		" has fallen after 3 seasons, with its barracks: its land lies open (1 district).")
	back.erase("barracks")
	assert_false(str(LogLines.line_of(g, back, MLO).get("text", "")).contains("barracks"))


# ----- the reminders -------------------------------------------------------------------------------------------------------


func _reminders(g: Game, kind: StringName, tag: StringName = MLO) -> Array:
	g.version += 1
	return Reminders.unfinished(g, tag).filter(func(l: Dictionary) -> bool: return l["kind"] == kind)


func _reminder_texts(g: Game, kind: StringName) -> Array:
	return _reminders(g, kind).map(func(l: Dictionary) -> String: return l["text"])


func test_a_queue_that_waits_is_a_reminder_for_each_reason() -> void:
	var g := _as(MLO)
	var town := _town(g, true)
	_queue(g, town, 2)
	assert_eq(_reminders(g, &"queue_waits"), [], "it trains: nothing to say")
	var full := ArmyFixture.army(g, MLO, town, PIKE, g.defs.stack_limit)
	var lines := _reminders(g, &"queue_waits")
	assert_eq(lines.size(), 1, "one line a queue")
	if lines.size() == 1:
		assert_eq(lines[0]["text"], "The queue %s waits: no room (12 of 12)." % Words.at(g, town))
		assert_eq([lines[0]["severity"], lines[0]["hex"], lines[0]["action"], lines[0]["action_label"]],
			[1, town, [&"look_at", town], "Go to %s" % Improve.place_name(g, town)])
	g.armies.erase(full)
	assert_true(bool(g.act("declare_war", {"target": SAV, "tag": MLO})["ok"]))
	ArmyFixture.army(g, SAV, town, PIKE, 3)
	assert_eq(_reminder_texts(g, &"queue_waits"), ["The queue %s waits: an enemy army is here." % Words.at(g, town)])
	Season.run_phase(g, &"sieges")
	assert_not_null(Sieges.at(g, town), "precondition: a siege")
	assert_eq(_reminder_texts(g, &"queue_waits"), ["The queue %s waits: under siege." % Words.at(g, town)])
	assert_eq(_reminders(g, &"queue_waits", SAV), [], "another country's queue is not its news")


func test_no_place_to_raise_at_is_a_reminder() -> void:
	var g := _as(MLO)
	var seat := Countries.by_tag(g, MLO).capital
	assert_eq(_reminders(g, &"no_raising"), [], "the capital raises")
	var town := _town(g)
	assert_true(bool(g.act("declare_war", {"target": SAV, "tag": MLO})["ok"]))
	var enemy := ArmyFixture.army(g, SAV, seat, PIKE, 1)
	assert_eq(_reminders(g, &"no_raising"), [], "the barracks is free")
	ArmyFixture.army(g, SAV, town, PIKE, 1)
	var lines := _reminders(g, &"no_raising")
	assert_eq(lines.size(), 1)
	if lines.size() == 1:
		assert_eq(lines[0]["text"], "You have no capital or barracks you can use: no company can be raised.")
		assert_eq([lines[0]["severity"], lines[0]["action"]], [1, [&"look_at", seat]])
	g.armies.erase(enemy)
	assert_eq(_reminders(g, &"no_raising"), [], "the capital is free again")


# ----- the fog: another country's queue ------------------------------------------------------------------------------------


## Twin: two games that differ only in what another country queues, withdraws and loses. The viewer is the one that takes
## the settlement, so it sees the hex.
func test_a_foreign_queue_is_told_to_nobody_else() -> void:
	var a := _as(GEN)
	var b := _as(GEN)
	var town := _town(a)
	assert_eq(_town(b), town)
	var ids := _queue(a, town, 3)
	assert_eq(_told(a), _told(b), "queued")
	assert_true(bool(a.act("withdraw", {"muster": ids[2], "tag": MLO})["ok"]))
	assert_eq(_told(a), _told(b), "withdrawn")
	for g: Game in [a, b]:
		assert_eq(g.dev_transfer([town] as Array[Vector2i], Countries.by_tag(g, GEN).id), 1)
	assert_false(_last(a, "muster_lost").is_empty(), "precondition: a queue was lost to the viewer")
	assert_eq(_told(a), _told(b), "lost to the viewer")
	Season.run(a)
	Season.run(b)
	assert_eq(_told(a), _told(b), "the report")


# ----- the settlements' names ------------------------------------------------------------------------------------------------


func test_every_settlement_of_1480_has_a_name() -> void:
	var g := EconomyFixture.game(&"FRA")
	var unnamed: Array = []
	var noted := 0
	for place: Dictionary in g.map.places:
		if int(place.get("level", 0)) < 1:
			continue
		if str(place["name"]) == "":
			noted += 1
		if Improve.place_name(g, place["hex"]) == "":
			unnamed.append(place["hex"])
	assert_eq(unnamed, [])
	assert_eq(noted, 13, "the map's unnamed villages")
	var besancon := Vector2i(1, 0)
	assert_eq([Words.place(g, besancon), Military.hex_text(g, besancon), CapitalView.town_name(g, besancon)],
		["Besançon (1, 0)", "Besançon (1, 0)", "Besançon"])
	assert_eq(Improve.place_name(g, Vector2i(1, 17)), "Fréjus")
	assert_eq(Improve.place_name(g, Vector2i(0, 16)), "Brignoles")
	assert_eq(Military.army_name(g, &"FRA", besancon), "Army of Besançon")
	assert_eq(str(HexCard.of(g, besancon)["title"]), "Besançon")
	assert_eq(str(TileView.of(g, &"FRA", besancon)["header"]["title"]), "Besançon")
	var found := PlaceSearch.find(g, "Besan")
	assert_eq(found.map(func(h: Dictionary) -> Vector2i: return h["hex"]), [besancon])
	var plates := MapLabels.names_from(g)
	assert_eq([plates.size(), plates.get(besancon)], [13, "Besançon"])


func test_a_note_is_a_name_only_for_an_unnamed_town() -> void:
	var g := EconomyFixture.game(GEN)
	var sc := g.scenario.duplicate(true) as ScenarioDef
	for s: Dictionary in sc.seeds:
		if s["hex"] == Vector2i(1, 0):
			s["note"] = "a;b"
		elif s["hex"] == Vector2i(8, 13):
			s["note"] = "Superba"
	g.scenario = sc
	assert_eq(Improve.place_name(g, Vector2i(8, 13)), "Genoa", "the map's own name wins")
	assert_eq(Improve.place_name(g, Vector2i(1, 0)), "", "a note that cannot be saved as a name is none")
	assert_eq(Improve.place_name(Game.new_game(g.map, 1, g.defs), Vector2i(1, 0)), "", "no scenario, no note")
