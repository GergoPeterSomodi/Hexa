## The season close and the refill (core/game/season.gd, core/systems/people.gd, core/systems/military.gd): an army out of
## supply on its own land refills from the hex's people in the ready_units phase. The season's close (the stats phase)
## copies the people into people_end, so a refill that comes after it would leave people and people_end apart at the
## close. The refill must be in the closed season: at the close, people equal people_end and the stats people equal the
## live people, with the refill's men booked as the season's raised flow.
extends GutTest

var _g: Game
var _hex: Vector2i
var _tag: StringName = ArmyFixture.TAG


func before_each() -> void:
	_g = ArmyFixture.game()
	_hex = ArmyFixture.find_town(_g)
	ArmyFixture.town(_g, _hex, 5, 20000)
	ArmyFixture.barracks(_g, _hex)
	ArmyFixture.rich(_g)


func _people(hex: Vector2i) -> int:
	return _g.state.people[_g.map.index_of(hex)]


func _people_end(hex: Vector2i) -> int:
	return _g.state.people_end[_g.map.index_of(hex)]


## Runs the phases of one season in their order, as Season.run does, without the end checks.
func _run_season() -> void:
	Season.begin(_g)
	for phase: StringName in Season.PHASES:
		assert_true(Season.run_phase(_g, phase), "phase %s goes on" % phase)
	Season.finish(_g)


func test_an_army_refilled_before_the_close_leaves_people_equal_to_people_end() -> void:
	var a := ArmyFixture.army(_g, _tag, _hex, 0, 1)
	a.units[0].men = 300
	a.supply = 0
	_run_season()
	assert_eq(a.units[0].men, 350, "the refill took its men this season")
	assert_eq(_people(_hex), _people_end(_hex), "people equal people_end at the close, on the refilled hex")
	assert_eq(_g.stats.value(_tag, _g.turn - 1, "people"), _live_people_of(_tag),
		"the stats people are the live people at the close")


## The live people of every hex the tag holds (what the stats people row counts).
func _live_people_of(tag: StringName) -> int:
	var owner := ArmyFixture.id_of(_g, tag)
	var sum := 0
	for i: int in _g.map.hex_count():
		if int(_g.state.owner[i]) == owner:
			sum += int(_g.state.people[i])
	return sum
