@warning_ignore_start("integer_division")
## The front of any width in the fight (docs/architecture/battle-board-build-spec.md 1.5, W1 to W5; plan BB19): the width
## table of W2 row by row, the input's `width`, the lanes filling from the centre out, the break at half the open lanes, the
## flanks and the fire on 5 and 7 lanes. Planted faults (P): beside each row of the table a case that differs only in what
## decides the row and gives another width; each number of the data moved; one broken lane too few; a bad width let in.
## That a changed rule moves a battle on 3 lanes is proved in test_combat_split.gd.
extends GutTest

const OPEN := "open"
const ROUGH := "rough"
const NARROW := "narrow"
## W2, a row: the attacker's companies, the defender's, the ground, an assault, the width with width_max 7, and the same
## five of a near case, which changes what decides the row.
const ROWS: Array = [
	# 3 lanes while P is 6 or less; P is the mean rounded up (7 against 6 is already 7).
	[6, 6, OPEN, false, 3, [7, 6, OPEN, false, 5]],
	[7, 6, OPEN, false, 5, [6, 6, OPEN, false, 3]],
	[8, 8, OPEN, false, 5, [6, 6, OPEN, false, 3]],
	# 7 lanes from P 11.
	[10, 10, OPEN, false, 5, [11, 10, OPEN, false, 7]],
	[11, 10, OPEN, false, 7, [10, 10, OPEN, false, 5]],
	[11, 11, OPEN, false, 7, [10, 10, OPEN, false, 5]],
	[12, 12, OPEN, false, 7, [12, 6, OPEN, false, 5]],
	# Never wider than the largest odd number at or under the smaller side's companies, whichever side it is.
	[10, 4, OPEN, false, 3, [10, 5, OPEN, false, 5]],
	[4, 10, OPEN, false, 3, [5, 10, OPEN, false, 5]],
	[10, 6, OPEN, false, 5, [10, 4, OPEN, false, 3]],
	[20, 6, OPEN, false, 5, [20, 7, OPEN, false, 7]],
	[12, 8, OPEN, false, 5, [12, 9, OPEN, false, 7]],
	# Never under 3, whatever the smaller side holds (a garrison alone is no company).
	[1, 1, OPEN, false, 3, [11, 11, OPEN, false, 7]],
	[20, 1, OPEN, false, 3, [20, 7, OPEN, false, 7]],
	[12, 0, OPEN, true, 3, [12, 12, OPEN, false, 7]],
	# The ground: open 7, rough 5, narrow 3.
	[8, 8, ROUGH, false, 5, [8, 8, NARROW, false, 3]],
	[11, 11, ROUGH, false, 5, [11, 11, OPEN, false, 7]],
	[8, 8, NARROW, false, 3, [8, 8, ROUGH, false, 5]],
	[11, 11, NARROW, false, 3, [11, 11, ROUGH, false, 5]],
	# An assault: 3, on any ground.
	[8, 8, OPEN, true, 3, [8, 8, OPEN, false, 5]],
	[12, 12, ROUGH, true, 3, [12, 12, ROUGH, false, 5]],
]


func _war(width_max: int = 7) -> WarDef:
	var war := CombatFixture.war()
	war.width_max = width_max
	return war


func _ground(war: WarDef, kind: String) -> Dictionary:
	# Narrow ground is rough too, as mountains are: the narrow cap wins.
	return Combat.make_ground(war, 0, kind != OPEN, kind == NARROW, 0, "open")


func _width(war: WarDef, row: Array) -> int:
	return CombatInput.front_width(war, row[0], row[1], _ground(war, row[2]), row[3])


## A state of a front of `width` lanes with `per_side` companies of pikemen a side, nothing deployed.
func _state(width: int, per_side: int, narrow: bool = false, rng: Rng = null) -> CombatState:
	var war := _war()
	var fighters: Array = []
	for side: int in 2:
		for i: int in per_side:
			fighters.append(CombatFixture.pikemen(101 + side * 100 + i, side))
	var input := CombatFixture.input_of(war, fighters, 0, narrow, narrow)
	if width != 3:
		input["width"] = width
	return Combat.begin(war, input, rng if rng != null else CombatFixture.FlatRng.new())


## Stands the keys (CombatState.EMPTY for none) in a side's lanes and notes those lanes as held.
func _stand(st: CombatState, side: int, keys: Array) -> void:
	assert_eq(keys.size(), st.width, "precondition: one entry a lane")
	for lane: int in st.width:
		(st.lanes[side] as Array)[lane] = keys[lane]
		if int(keys[lane]) != CombatState.EMPTY:
			(st.held[side] as Array)[lane] = 1


# --- W2 --------------------------------------------------------------------------------------------------------------


func test_the_width_table_row_by_row() -> void:
	var war := _war()
	for row: Array in ROWS:
		assert_eq(_width(war, row), int(row[4]), "%s" % [row.slice(0, 4)])
		var near: Array = row[5]
		assert_eq(_width(war, near), int(near[4]), "near %s" % [row.slice(0, 4)])
		assert_ne(int(near[4]), int(row[4]), "P: the near case of %s tells it apart" % [row.slice(0, 4)])


func test_the_widest_front_of_the_data_holds_every_row() -> void:
	for width_max: int in [3, 5, 7]:
		var war := _war(width_max)
		for row: Array in ROWS:
			assert_eq(_width(war, row), mini(int(row[4]), width_max), "max %d, %s" % [width_max, row.slice(0, 4)])


func test_the_committed_war_fights_every_battle_on_three_lanes() -> void:
	var war := CombatFixture.war()
	assert_eq([war.width_max, war.width_steps], [3, PackedInt32Array([7, 11])])
	assert_eq(war.width_caps, {&"open": 7, &"rough": 5, &"narrow": 3, &"assault": 3} as Dictionary[StringName, int])
	for row: Array in ROWS:
		assert_eq(_width(war, row), 3, "%s" % [row.slice(0, 4)])


## P: each number of the data moves the row it decides.
func test_each_number_of_the_data_is_read() -> void:
	var cases: Array = [
		["the step to 5", [7, 6, OPEN, false], 3, func(w: WarDef) -> void: w.width_steps = PackedInt32Array([8, 11])],
		["the step to 7", [11, 10, OPEN, false], 5, func(w: WarDef) -> void: w.width_steps = PackedInt32Array([7, 12])],
		["the open cap", [11, 11, OPEN, false], 5, func(w: WarDef) -> void: w.width_caps[&"open"] = 5],
		["the rough cap", [8, 8, ROUGH, false], 3, func(w: WarDef) -> void: w.width_caps[&"rough"] = 3],
		["the assault cap", [8, 8, OPEN, true], 5, func(w: WarDef) -> void: w.width_caps[&"assault"] = 5],
	]
	for c: Array in cases:
		var war := _war()
		(c[3] as Callable).call(war)
		assert_eq(_width(war, c[1]), int(c[2]), str(c[0]))


func test_the_data_is_checked() -> void:
	assert_eq(_war().validate(), [] as Array[String])
	var cases: Array = [
		["width_max is 4", func(w: WarDef) -> void: w.width_max = 4],
		["width_max is 9", func(w: WarDef) -> void: w.width_max = 9],
		["width_max is 1", func(w: WarDef) -> void: w.width_max = 1],
		["width_steps has 1 entries", func(w: WarDef) -> void: w.width_steps = PackedInt32Array([7])],
		["width_steps[1] is 7, not above 7", func(w: WarDef) -> void: w.width_steps = PackedInt32Array([7, 7])],
		["width_steps[0] is 0", func(w: WarDef) -> void: w.width_steps = PackedInt32Array([0, 11])],
		["width_caps has no key 'rough'", func(w: WarDef) -> void: w.width_caps.erase(&"rough")],
		["width_caps has 5 keys", func(w: WarDef) -> void: w.width_caps[&"marsh"] = 3],
		["width_caps open is 6", func(w: WarDef) -> void: w.width_caps[&"open"] = 6],
		["width_caps narrow is 5", func(w: WarDef) -> void: w.width_caps[&"narrow"] = 5],
	]
	for c: Array in cases:
		var war := _war()
		(c[1] as Callable).call(war)
		var found := war.validate().filter(func(e: String) -> bool: return e.contains(str(c[0])))
		assert_false(found.is_empty(), "P: %s (%s)" % [c[0], war.validate()])
	var source := _war()
	var copy := EconomyFixture.war_copy(source)
	copy.width_caps[&"open"] = 3
	assert_eq(source.width_caps[&"open"], 7, "a copy's caps are its own")


# --- the input --------------------------------------------------------------------------------------------------------


func test_a_width_of_the_input_is_checked() -> void:
	var war := _war()
	var input := CombatFixture.input_of(war, [CombatFixture.pikemen(1, 0), CombatFixture.pikemen(2, 1)])
	assert_eq(BattleRecord.width_in(input), 3, "no width is 3")
	for width: int in [3, 5, 7]:
		input["width"] = width
		assert_eq(CombatInput.validate(war, input), [] as Array[String])
		var st := Combat.begin(war, input, Rng.new())
		assert_eq([st.width, st.centre()], [width, width / 2])
		assert_eq([(st.lanes[0] as Array).size(), (st.lanes[1] as Array).size(), (st.held[0] as Array).size()],
				[width, width, width])
	for bad: Variant in [1, 4, 6, 9, -3, 0, "5", 5.0, null, [5]]:
		input["width"] = bad
		assert_eq(CombatInput.validate(war, input), ["input: width must be 3, 5 or 7"] as Array[String], "P: %s" % [bad])
	var narrow := CombatFixture.input_of(war, input["fighters"] as Array, 0, true, true)
	narrow["width"] = 3
	assert_eq(CombatInput.validate(war, narrow), [] as Array[String])
	narrow["width"] = 5
	assert_eq(CombatInput.validate(war, narrow), ["input: narrow ground fights on 3 lanes"] as Array[String])


# --- W1: the centre and the fill ---------------------------------------------------------------------------------------


func test_the_lanes_fill_from_the_centre_out() -> void:
	assert_eq(CombatState.order_of(3), PackedInt32Array([1, 0, 2]))
	assert_eq(CombatState.order_of(5), PackedInt32Array([2, 1, 3, 0, 4]))
	assert_eq(CombatState.order_of(7), PackedInt32Array([3, 2, 4, 1, 5, 0, 6]))
	for case: Array in [[5, 2, [101, 102]], [7, 4, [101, 102, 103, 104]]]:
		var st := _state(case[0], case[1])
		st.day = 1
		CombatDay.begin(st)
		CombatDay.deploy(st)
		var order := st.order()
		for i: int in st.width:
			var want: int = int((case[2] as Array)[i]) if i < int(case[1]) else CombatState.EMPTY
			assert_eq(int((st.lanes[0] as Array)[order[i]]), want, "width %d, the %d. lane filled" % [st.width, i + 1])


## Foot takes the centre; horse takes every other lane before more foot does.
func test_horse_fills_the_lanes_beside_the_centre() -> void:
	var war := _war()
	var fighters: Array = [CombatFixture.knights(1, 0), CombatFixture.pikemen(2, 0), CombatFixture.pikemen(3, 0),
		CombatFixture.knights(4, 0), CombatFixture.pikemen(5, 0), CombatFixture.pikemen(11, 1)]
	var input := CombatFixture.input_of(war, fighters)
	input["width"] = 5
	var st := Combat.begin(war, input, Rng.new())
	st.day = 1
	CombatDay.begin(st)
	CombatDay.deploy(st)
	var line: Array = st.lanes[0]
	assert_eq([line[2], line[1], line[3]], [2, 1, 4], "pikes in the centre, then the knights")
	assert_eq([line[0], line[4]], [3, 5], "then the rest of the foot")


func test_the_garrison_holds_the_centre_lane() -> void:
	var war := _war()
	var input := CombatFixture.assault_input(war, [CombatFixture.pikemen(1, 0), CombatFixture.pikemen(2, 1)], 400, 1)
	input["width"] = 5
	var out := Combat.fight(war, input, Rng.new())
	var first: PackedInt32Array = out["frames"][0]["lanes"][1]
	assert_eq([first.size(), first[2], first.count(CombatState.GARRISON)], [5, CombatState.GARRISON, 1])


# --- W3: the break by lanes ------------------------------------------------------------------------------------------


## Half the open lanes, rounded up, empty with no reserve: one fewer holds.
func test_the_line_breaks_at_half_its_open_lanes() -> void:
	for row: Array in [[3, false, 2], [5, false, 3], [7, false, 4], [3, true, 1]]:
		var width: int = row[0]
		var narrow: bool = row[1]
		var need: int = row[2]
		for empty: int in [need - 1, need]:
			var st := _state(width, width, narrow)
			for side: int in 2:
				var keys: Array = []
				for lane: int in width:
					keys.append(101 + side * 100 + lane if st.lane_open(lane) else CombatState.EMPTY)
				_stand(st, side, keys)
				for lane: int in width:
					if not st.lane_open(lane):
						st.routed[101 + side * 100 + lane] = true
			# The attacker's flanks empty from the left, never the centre; their companies are gone from the reserve too.
			var left := empty
			for lane: int in width:
				if left > 0 and lane != st.centre() and st.lane_open(lane):
					st.routed[int((st.lanes[0] as Array)[lane])] = true
					(st.lanes[0] as Array)[lane] = CombatState.EMPTY
					left -= 1
			assert_eq(left, 0, "precondition: enough flank lanes")
			CombatDay.breaker(st)
			var said := "width %d, narrow %s, %d empty" % [width, narrow, empty]
			if empty == need:
				assert_eq([st.broke, st.cause], [0, "lanes"], said)
			else:
				assert_eq([st.broke, st.cause], [-1, ""], "P: " + said)


func test_an_empty_centre_breaks_a_wide_line_and_a_reserve_holds_it() -> void:
	var st := _state(7, 8)
	for side: int in 2:
		_stand(st, side, range(101 + side * 100, 108 + side * 100))
	(st.lanes[0] as Array)[3] = CombatState.EMPTY
	CombatDay.breaker(st)
	assert_eq(st.broke, -1, "the eighth company waits in reserve")
	st.routed[104] = true
	st.routed[108] = true
	CombatDay.breaker(st)
	assert_eq([st.broke, st.cause], [0, "centre"])


# --- W4: the flanks ---------------------------------------------------------------------------------------------------


func test_a_flank_runner_strikes_the_centre_else_the_nearest_the_lower_on_a_tie() -> void:
	var none := CombatState.EMPTY
	for row: Array in [
		[[201, none, none, 204, none, none, 207], 5, 3],
		[[201, 202, none, none, none, 206, none], 6, 5],
		[[201, 202, none, none, none, 206, none], 2, 1],
		[[201, none, none, none, 205, none, none], 2, 0],
		[[none, 202, none, none, none, 206, none], 4, 5],
		[[none, none, none, none, none, none, 207], 0, 6],
		[[none, none, none, none, none, none, none], 1, -1],
	]:
		var st := _state(7, 7)
		_stand(st, 1, row[0])
		assert_eq(CombatHit.nearest_filled(st, 1, row[1]), int(row[2]), "%s" % [row])


func test_every_lane_but_the_centre_flanks() -> void:
	for width: int in [3, 5, 7]:
		var st := _state(width, width)
		_stand(st, 0, range(101, 101 + width))
		var alone: Array = []
		for lane: int in width:
			alone.append(201 + lane if lane == st.centre() else CombatState.EMPTY)
		_stand(st, 1, alone)
		st.rolls = PackedInt32Array([3, 3])
		st.tracing = true
		CombatHit.flanks(st)
		var runners: Array = st.hits_traced.map(func(h: Dictionary) -> int: return h["striker"])
		var want: Array = range(101, 101 + width)
		want.erase(101 + st.centre())
		assert_eq(runners, want, "width %d: in lane order" % width)
		for hit: Dictionary in st.hits_traced:
			assert_eq(int(hit["target"]), 201 + st.centre())


func test_each_broken_flank_drains_the_centre_each_day() -> void:
	var st := _state(7, 7)
	for side: int in 2:
		_stand(st, side, range(101 + side * 100, 108 + side * 100))
	for lane: int in [0, 1, 5]:
		var key: int = (st.lanes[0] as Array)[lane]
		st.routed[key] = true
		(st.lanes[0] as Array)[lane] = CombatState.EMPTY
	st.day = 2
	for dawn: int in [1, 2]:
		CombatDay.begin(st)
		CombatDay.deploy(st)
		assert_eq(int(st.fighter(104)["morale"]), 1000 - dawn * 3 * st.war.flank_morale, "dawn %d" % dawn)
	assert_eq(int(st.fighter(204)["morale"]), 1000)


# --- W5: the fire -------------------------------------------------------------------------------------------------------


## The targets of the day's fire, in striker order, when the defender stands as `line` and the attacker's lanes are full
## with `crossbows` crossbowmen (keys from 1) and one bombard (key 90) in reserve.
func _fire_targets(width: int, line: Array, crossbows: int) -> Array:
	var war := _war()
	var fighters: Array = []
	for i: int in crossbows:
		fighters.append(CombatFixture.crossbowmen(1 + i, 0))
	fighters.append(CombatFixture.bombards(90, 0))
	for lane: int in width:
		fighters.append(CombatFixture.pikemen(101 + lane, 0))
		fighters.append(CombatFixture.pikemen(201 + lane, 1))
	var input := CombatFixture.input_of(war, fighters)
	input["width"] = width
	var st := Combat.begin(war, input, CombatFixture.FlatRng.new())
	_stand(st, 0, range(101, 101 + width))
	_stand(st, 1, line)
	st.rolls = PackedInt32Array([3, 3])
	st.tracing = true
	CombatHit.fire(st)
	return st.hits_traced.map(func(h: Dictionary) -> int: return h["target"])


func test_shot_aims_out_from_the_centre_and_guns_at_it() -> void:
	# Lanes 2, 1, 3, 0, 4, 2, 1 for seven crossbowmen of five lanes, then the bombard at the centre.
	assert_eq(_fire_targets(5, range(201, 206), 7), [203, 202, 204, 201, 205, 203, 202, 203])
	assert_eq(_fire_targets(7, range(201, 208), 8), [204, 203, 205, 202, 206, 201, 207, 204, 204])


func test_a_shot_at_an_empty_lane_takes_the_first_filled_from_the_centre_out() -> void:
	var none := CombatState.EMPTY
	# Lane 1 empty: the shot at it goes to the centre. The bombard hits the centre.
	assert_eq(_fire_targets(5, [201, none, 203, 204, 205], 2), [203, 203, 203])
	# The centre and lane 1 empty: the next from the centre out is lane 3.
	assert_eq(_fire_targets(5, [201, none, none, 204, 205], 4), [204, 204, 204, 201, 204])
	assert_eq(_fire_targets(7, [201, none, none, none, none, none, 207], 3), [201, 201, 201, 201])
