## The land a country owns and another holds (issue 515): an occupied hex's people are stepped by the country that controls it
## (the people phase walks the controller's hexes, at the controller's tax and food), and they still count as the owner's
## hands in the staffing of the owner's goods districts round it. The owner's baseline therefore steps them too (at the
## occupier's tax and food), counting them in none of the owner's people sums or flows. Pure core/views/ code.
##
## Not foreseen: an occupation that starts or ends, and a hex changed by a what-if piece on occupied land. Two countries that hold
## each other's land: the later of the two reads the other's food as it is now, not stepped.
class_name EconomyPreviewAway
extends RefCounted


## The hexes `c` owns that another country holds and the people phase will walk (not besieged; a village full of its room does
## not move), hex index -> the occupier's id.
static func of(game: Game, c: Country) -> Dictionary:
	var out: Dictionary = {}
	var besieged := EconomySeason.besieged_set(game)
	var state := game.state
	for i: int in Territory.districts(game, c.id):
		var by := int(state.occupier[i])
		if by == 0 or by == c.id or besieged.has(i):
			continue
		var room := game.districts.ints_of(game, i)[i * DistrictCache.FIELDS + Economy.F_ROOM]
		if state.main_use[i] == Economy.SETTLEMENTS or state.people[i] != room:
			out[i] = by
	return out


## The people phase of baseline season `k` on those hexes (`view`: the pieces the season's step runs on, `p`: the people so far,
## hex index -> people where not the game's). Returns the hexes that moved, hex index -> people after.
static func step(game: Game, holder: Dictionary, view: StateView, p: Dictionary, k: int, season: int) -> Dictionary:
	var away: Dictionary = holder["away"]
	var moved: Dictionary = {}
	var keys: Array = away.keys()
	keys.sort()
	var fed_by: Dictionary = {}
	for key: Variant in keys:
		var i := int(key)
		var by := Countries.by_id(game, int(away[i]))
		if by == null or not by.alive:
			away.erase(i)
			continue
		if not fed_by.has(by.id):
			fed_by[by.id] = _fed_of(game, by, k)
		var settlement := view.main_use_at(i) == Economy.SETTLEMENTS
		var room := People.room_i(game, view, i)
		var rates := People.rates_of(game.defs, Economy.slot_for(mini(int(game.map.climate[i]), 2), season), by.tax)
		var people := int(p.get(i, game.state.people[i]))
		var after := people + People.rule_of(game.defs, people, room, settlement, rates, int(fed_by[by.id])).x
		if after != people:
			moved[i] = after
		if not settlement and after == room:
			away.erase(i)
	return moved


## The food an occupier's people phase of baseline season `k` has: its own baseline's, else (its baseline is being made, a
## country holding the other's land too) the food it has now.
static func _fed_of(game: Game, by: Country, k: int) -> int:
	var records := EconomyPreview.baseline(game, by.tag, k + 1, by.tax)
	if records.size() > k and (records[k] as Dictionary).has("fed"):
		return int((records[k] as Dictionary)["fed"])
	return by.food_fed
