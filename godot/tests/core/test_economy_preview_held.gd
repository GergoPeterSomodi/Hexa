## The economy preview on occupied land (GitHub issue 515): the preview of the country that holds foreign land and the
## preview of the owner whose land is held equal the played seasons, people included. The occupations here are set by hand and
## stay while the seasons are played (an occupation that ends, a siege and a battle are not foreseen: m7-build-spec 4.3).
extends GutTest

@warning_ignore_start("integer_division")

const OWNER := &"MLO"
const HOLDER := &"AUS"


func _flow(c: Country, why: StringName, sign_of: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k: int in c.stock.size():
		out.append(Stores.flow(c, k, why, true) * sign_of)
	return out


## The 1480 scenario at war, with `count` of the owner's hexes (the first ones, any piece) held by the holder; `people` sets the
## people of every second one. `armed` puts a holder's army on each held hex.
func _game(count: int, people: int, armed: bool) -> Game:
	var g := EconomyFixture.game(&"GEN", false, true, EconomyFixture.SEED, false)
	WarFixture.at_war(g, OWNER, HOLDER)
	var held := 0
	for i: int in Territory.districts(g, Countries.by_tag(g, OWNER).id):
		if held >= count:
			break
		var hex := g.map.hex_of(i)
		if held % 2 == 0 and people >= 0:
			g.state.people[i] = people
		WarFixture.set_occupier(g, hex, HOLDER)
		if armed:
			WarFixture.army_at(g, HOLDER, hex, 1)
		held += 1
	g.war_cache.clear()
	g.districts.clear()
	g.districts.reset_open()
	g.version += 1
	return g


## Plays `count` seasons and checks the previews (made first) of `tags`: people, towns, food, goods, stock and net.
func _check(g: Game, tags: Array, count: int, label: String) -> void:
	var previews := {}
	for tag: StringName in tags:
		previews[tag] = EconomyPreview.with(g, tag, {}, count)["seasons"]
	for k: int in count:
		assert_true(bool(Season.run(g)["ok"]))
		for tag: StringName in tags:
			var c := Countries.by_tag(g, tag)
			var p: Dictionary = (previews[tag] as Array)[k]
			var where := "%s %s season %d" % [label, String(tag), k + 1]
			var counts := EconomySeason.counts_of(g, StateView.of(g.state), c.id)
			assert_eq(int(p["people"]), int(counts["town"]) + int(counts["rest"]), where + " people")
			assert_eq(int(p["towns"]), int(counts["town"]), where + " towns")
			assert_eq(int(p["fed"]), c.food_fed, where + " fed")
			assert_eq(p["made"], _flow(c, &"made", 1), where + " made")
			assert_eq(p["stock"], c.stock, where + " stock")
			var closed: Array[Dictionary] = []
			closed.assign(c.ledger_closed["lines"] as Array)
			assert_eq(int(p["net"]), Treasury.left_over(closed), where + " net")


## The people of the country that holds land (counted in full, stepped by it) equal play: the held hexes' growth is in the
## baseline's running sums once, not taken off again where a level change re-counts the hexes round it.
func test_the_country_that_holds_foreign_land_equals_play() -> void:
	var g := _game(14, 50, false)
	assert_gt(EconomyPreview.held_hexes(g, Countries.by_tag(g, HOLDER)).size(), 10, "the holder holds the land")
	_check(g, [HOLDER, OWNER], 5, "held")


## The owner's preview steps its occupied hexes (the occupier's people phase moves them, at the occupier's tax and food): the
## people of such a hex are the preview's, season by season, and the goods round it follow.
func test_the_owner_of_occupied_land_foresees_the_people_of_it() -> void:
	var g := _game(3, 400, false)
	var owner := Countries.by_tag(g, OWNER)
	var records := EconomyPreview.baseline(g, OWNER, 5, owner.tax)
	var hexes := EconomyPreviewAway.of(g, owner)
	assert_gt(hexes.size(), 0, "land of the owner is held")
	var moved := 0
	for k: int in 5:
		assert_true(bool(Season.run(g)["ok"]))
		var view: StateView = records[k]["view_next"]
		for i: int in hexes:
			assert_eq(view.people_at(i), g.state.people[i], "hex %d season %d" % [i, k + 1])
			moved += absi(g.state.people[i] - 400)
	assert_gt(moved, 0, "the people of the held hexes moved")


## The owner's whole preview too: nothing of the occupied hexes is in its people, goods or money wrongly.
func test_the_owner_of_occupied_land_equals_play() -> void:
	_check(_game(14, 50, false), [OWNER], 5, "owner")


## Armies stand on the held hexes (they are in the holder's supply): the preview of the holder keeps them fed after a level
## change makes it work out the field itself (held land is land it controls), and they forage the held land's people as play
## does.
func test_armies_on_held_land_stay_in_supply_when_the_view_changes() -> void:
	var g := _game(8, 50, true)
	_check(g, [HOLDER], 3, "armed")


## A town that rises to a fortress level inside the window (a legal fortress table gives one at level 3; today's data has
## none before 4): preview and play stay equal (the garrison of the new fortress does not regrow in play either).
func test_a_town_that_grows_into_a_fortress_level_equals_play() -> void:
	var d := PeopleFixture.always_fed(EconomyFixture.committed())
	d.family(Economy.SETTLEMENTS).fortress = PackedInt32Array([0, 0, 0, 1, 2, 3])
	var g := PeopleFixture.genoa(d)
	PeopleFixture.play(g, 27)
	var tags: Array = []
	for c: Country in g.countries:
		tags.append(c.tag)
	var previews := {}
	for tag: StringName in tags:
		previews[tag] = EconomyPreview.with(g, tag, {}, 8)["seasons"]
	var levels := 0
	for k: int in 8:
		PeopleFixture.season(g)
		for tag: StringName in tags:
			var c := Countries.by_tag(g, tag)
			var p: Dictionary = (previews[tag] as Array)[k]
			var total := 0
			for i: int in Territory.districts(g, c.id):
				total += g.state.people[i]
			assert_eq(int(p["people"]), total, "%s season %d people" % [String(tag), k + 1])
			assert_eq(p["stock"], c.stock, "%s season %d stock" % [String(tag), k + 1])
			levels += (p["levels"] as Array).size()
	assert_gt(levels, 0, "towns changed level in the window")
