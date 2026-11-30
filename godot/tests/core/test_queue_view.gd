## QueueView and the queue part of TileArmy (docs/design/recruitment-queue.md section 8, task RQ11): the stepper's states and
## words, the shared refusal, the queue's rows, the footer's row, the toasts, the company card's new lines, and the fog (a
## queue is its owner's information). North Italy, Genoa the viewer, a town with a barracks. Planted faults: a plus enabled
## where raise_check refuses; a minus that takes the oldest of its kind; a foreign settlement that shows a queue.
extends GutTest

const TAG := &"GEN"
const SAV := &"SAV"
const PIKE_PLUS := "Queue 1 company of pikemen: 25 ducats, 1 iron, 500 men. Ready %s."
const PIKE_MINUS := "Withdraw 1 company of pikemen: +25 ducats, +1 iron, 500 men go home."

var _g: Game
var _hex := Vector2i(-1, -1)


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	ArmyFixture.town(_g, _hex)
	ArmyFixture.barracks(_g, _hex)
	ArmyFixture.rich(_g)


func _kind(key: String) -> int:
	for ud: UnitDef in _g.defs.units:
		if String(ud.key) == key:
			return ud.id
	return -1


func _queue(kinds: Array) -> void:
	for key: String in kinds:
		assert_true(bool(_g.act("raise", {"hex": _hex, "kind": _kind(key), "count": 1, "tag": TAG}).get("ok", false)), key)


func _raise() -> Dictionary:
	return TileArmy.of(_g, TAG, _hex)["raise"]


func _row(key: String) -> Dictionary:
	for row: Dictionary in _raise()["rows"]:
		if int(row["kind"]) == _kind(key):
			return row
	return {}


## [state text, bad] of each queue row.
func _states() -> Array:
	return (_raise()["queue"] as Array).map(func(r: Dictionary) -> Array: return [r["state"], r["bad"]])


func _date(ahead: int) -> String:
	return Calendar.date_text(_g.turn + ahead, _g.start_year)


func _besiege() -> void:
	var enemy := WarFixture.neighbour_of(_g, TAG)
	WarFixture.at_war(_g, enemy, TAG)
	var s := Siege.new()
	s.hex = _hex
	s.besieger = enemy
	s.progress = 1
	s.seasons = 1
	s.name = "Siege of Test, 1480"
	s.started_turn = _g.turn
	_g.sieges.append(s)
	_g.version += 1


# --- the stepper --------------------------------------------------------------------------------------------------------


func test_a_ready_plus_says_the_cost_the_men_and_the_season_of_its_turn() -> void:
	assert_eq(_row("pikemen")["plus"], {"enabled": true, "tooltip": PIKE_PLUS % _date(1)})
	_queue(["pikemen", "crossbowmen"])
	assert_eq(_row("pikemen")["plus"], {"enabled": true, "tooltip": PIKE_PLUS % _date(3)}, "behind two queued")


func test_none_queued_greys_the_minus_at_count_0() -> void:
	var row := _row("pikemen")
	assert_eq([row["queued"], row["minus"]], [0, {"enabled": false, "tooltip": "None queued", "muster": -1}])


func test_the_minus_takes_the_newest_of_its_kind_and_says_what_comes_back() -> void:
	_queue(["pikemen", "crossbowmen", "pikemen"])
	var row := _row("pikemen")
	assert_eq([row["queued"], row["minus"]], [2, {"enabled": true, "tooltip": PIKE_MINUS, "muster": _g.musters[2].id}])


## Section 8: money, goods and men refuse the one plus, with the rule's reason on the row and on the plus.
func test_a_refused_plus_gives_the_rules_reason_and_is_not_shared() -> void:
	Countries.by_tag(_g, TAG).treasury = 0
	var row := _row("pikemen")
	var reason := str(Recruiting.raise_check(_g, {"hex": _hex, "kind": 0, "count": 1, "tag": TAG})["reason"])
	assert_eq([row["state"], row["reason"], row["reason_shared"], row["plus"]],
		[TileArmy.STATE_SHORT, reason, false, {"enabled": false, "tooltip": reason}])
	assert_eq(_raise()["shared"], "")


func test_a_level_too_low_locks_the_kind_with_the_rules_words() -> void:
	ArmyFixture.town(_g, _hex, 2)
	var row := _row("bombards")
	assert_eq([row["state"], row["plus"]],
		[TileArmy.STATE_LOCKED, {"enabled": false, "tooltip": "Bombards are raised in a town or larger"}])


## A full queue is said once, also where one kind is locked by the settlement's size (its rows then differ).
func test_a_full_queue_is_said_once_and_a_locked_kind_keeps_its_own_words() -> void:
	ArmyFixture.town(_g, _hex, 2)
	_queue(["pikemen", "pikemen", "pikemen", "pikemen", "pikemen"])
	var words := "Queue full: 5 of 5. Withdraw one to change it."
	var data := _raise()
	assert_eq([data["shared"], data["no_barracks"]], [words, false])
	assert_eq([_row("pikemen")["reason_shared"], _row("pikemen")["plus"]], [true, {"enabled": false, "tooltip": words}])
	assert_eq([_row("bombards")["reason_shared"], _row("bombards")["plus"]["tooltip"]],
		[false, "Bombards are raised in a town or larger"])


func test_a_siege_stops_every_plus_and_leaves_the_minus() -> void:
	_queue(["pikemen"])
	_besiege()
	var data := _raise()
	assert_eq(data["shared"], "Under siege: nothing can be queued")
	var plus_on: Array = (data["rows"] as Array).filter(func(r: Dictionary) -> bool: return r["plus"]["enabled"])
	assert_eq([plus_on.size(), _row("pikemen")["minus"]["enabled"]], [0, true])
	assert_eq(_states(), [["waiting: under siege", true]])


func test_an_enemy_army_stops_every_plus_and_the_queue_says_it_waits() -> void:
	_queue(["pikemen", "pikemen"])
	var enemy := WarFixture.neighbour_of(_g, TAG)
	WarFixture.at_war(_g, enemy, TAG)
	ArmyFixture.army(_g, enemy, _hex, 0, 1)
	_g.version += 1
	assert_eq(_raise()["shared"], "An enemy army is here: nothing can be queued")
	var want := ["waiting: an enemy army is here", true]
	assert_eq(_states(), [want, want])


func test_no_barracks_says_it_and_shows_no_queue() -> void:
	_g.state.barracks[_g.map.index_of(_hex)] = 0
	_g.version += 1
	var data := _raise()
	assert_eq([data["shared"], data["no_barracks"], data["queue"]],
		["No barracks here: build one in the Town tab", true, []])
	assert_false(str(data["head"]).contains("queue"), str(data["head"]))


## Section 4.4: the capital raises without a barracks, with the same head and queue.
func test_the_capital_queues_without_a_barracks() -> void:
	var capital := Countries.by_tag(_g, TAG).capital
	ArmyFixture.town(_g, capital, 3)
	assert_false(Recruiting.has_barracks(_g, capital), "precondition: no barracks")
	var data: Dictionary = TileArmy.of(_g, TAG, capital)["raise"]
	assert_eq([data["shared"], data["no_barracks"]], ["", false])
	assert_true(str(data["head"]).ends_with(" · queue 0 of 5"), str(data["head"]))


# --- the queue's rows and the footer ------------------------------------------------------------------------------------


func test_the_rows_are_in_training_order_with_their_season() -> void:
	_queue(["pikemen", "crossbowmen", "pikemen"])
	assert_eq(_states(), [["in training: ready %s" % _date(1), false], ["queued: ready %s" % _date(2), false],
		["queued: ready %s" % _date(3), false]])
	var names: Array = (_raise()["queue"] as Array).map(func(r: Dictionary) -> Array: return [r["no"], r["name"], r["id"]])
	assert_eq(names, [[1, "Pikemen", _g.musters[0].id], [2, "Crossbowmen", _g.musters[1].id],
		[3, "Pikemen", _g.musters[2].id]])
	assert_eq((_raise()["queue"] as Array)[0]["tooltip"], PIKE_MINUS)


func test_no_room_holds_the_first_and_the_rows_behind_wait_their_turn() -> void:
	_queue(["pikemen", "pikemen"])
	ArmyFixture.army(_g, TAG, _hex, 0, _g.defs.stack_limit)
	_g.version += 1
	assert_eq(_states(), [["waiting: no room (12 of 12)", true], ["waiting its turn", true]])
	assert_eq(QueueView.training(_g, TAG, _hex)["text"], "waiting: no room (12 of 12)")


func test_the_footer_is_the_company_in_training_only() -> void:
	assert_eq(QueueView.training(_g, TAG, _hex), {}, "nothing queued, no row")
	_queue(["crossbowmen", "pikemen"])
	var row := QueueView.training(_g, TAG, _hex)
	assert_eq([row["name"], row["text"], row["bad"]], ["Crossbowmen", "ready %s" % _date(1), false])
	_besiege()
	row = QueueView.training(_g, TAG, _hex)
	assert_eq([row["text"], row["bad"]], ["waiting: under siege", true])


# --- the toasts and the card --------------------------------------------------------------------------------------------


func test_the_toasts_say_what_was_paid_and_what_came_back() -> void:
	var place := Military.hex_text(_g, _hex)
	assert_eq(QueueView.queued_toast(_g, 0, _hex, _g.turn + 1),
		"Queued 1 company of pikemen at %s: −25 ducats, −1 iron. Ready %s." % [place, _date(1)])
	_queue(["pikemen"])
	assert_eq(QueueView.withdrawn_toast(_g, _g.musters[0]),
		"Withdrawn: 1 company of pikemen at %s: +25 ducats, +1 iron, 500 men go home." % place)


func test_the_company_card_says_when_it_is_ready_and_when_upkeep_starts() -> void:
	_queue(["pikemen"])
	var after: Array = CompanyCard.of(_g, TAG, _hex, 0)["sections"][2]["lines"]
	var lines: Array = after.map(func(l: Array) -> String: return "%s: %s" % [l[0], l[2]])
	assert_has(lines, "Ready: %s" % _date(2))
	assert_has(lines, "Upkeep starts: when ready")
	_queue(["pikemen", "pikemen", "pikemen", "pikemen"])
	after = CompanyCard.of(_g, TAG, _hex, 0)["sections"][2]["lines"]
	lines = after.map(func(l: Array) -> String: return str(l[0]))
	assert_does_not_have(lines, "Ready", "nothing more can be queued: no season to promise")


# --- the fog ------------------------------------------------------------------------------------------------------------


## Section 6: another country reads no queue, count, footer row or stepper of yours, and no check of its own tells of it.
func test_another_country_is_shown_nothing_of_a_queue() -> void:
	_queue(["pikemen", "crossbowmen"])
	assert_eq(QueueView.rows(_g, SAV, _hex), [] as Array[Dictionary])
	assert_eq(QueueView.training(_g, SAV, _hex), {})
	assert_eq(QueueView.queued_of(_g, SAV, _hex, 0), 0)
	assert_null(QueueView.newest(_g, SAV, _hex, 0))
	assert_eq(TileArmy.of(_g, SAV, _hex)["raise"], {})
	var refused := _g.check("withdraw", {"muster": _g.musters[0].id, "tag": SAV})
	assert_eq(refused["reason"], "no queued company %d" % _g.musters[0].id, "as if there were none")


## A queue on land its country no longer owns is shown to nobody (it is lost with the land; this holds before that write).
func test_a_viewer_who_does_not_own_the_settlement_is_shown_no_queue_of_its_own_either() -> void:
	_queue(["pikemen"])
	_g.musters[0].tag = SAV  # a planted entry: another's company on Genoa's settlement
	_g.version += 1
	assert_eq([QueueView.rows(_g, SAV, _hex).size(), QueueView.training(_g, SAV, _hex)], [0, {}])
	assert_eq([QueueView.rows(_g, TAG, _hex).size(), QueueView.queued_of(_g, TAG, _hex, 0)], [0, 0],
		"and the owner reads only its own entries")
