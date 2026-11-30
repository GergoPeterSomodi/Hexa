## The garrisons in the economy preview (docs/architecture/m7-build-spec.md 4.3, issue 507): one country's fortresses season by
## season on a what-if view, by the rules play uses (Occupation.levy_plan for the sieges phase's regrowth,
## Occupation.over_full for the men a fallen fortress sends home). Pure: it reads the game and the view and writes nothing; the
## garrisons are the caller's overlays (hex index -> men, where not the game's own). Sieges, occupiers and armies are read as
## they are now, and what a besieger forages or a siege starves is not foreseen. No luck.
class_name GarrisonPreviewStep
extends RefCounted


## The hexes of country `c` whose garrison can change, as a set (hex index -> true): its fortresses and any of its land that
## holds men in a garrison. The caller adds the hexes whose piece changes.
static func hexes_of(game: Game, c: Country) -> Dictionary:
	var out: Dictionary = {}
	for i: int in game.war_cache.fortresses(game):
		if int(game.state.owner[i]) == c.id:
			out[i] = true
	var garrison := game.state.garrison
	for i: int in Territory.districts(game, c.id):
		if i < garrison.size() and garrison[i] > 0:
			out[i] = true
	return out


## The sieges phase's regrowth (Occupation.regrow_all) on the country's hexes of `hexes`, in hex index order, with the pieces
## and people of `view`: each garrison above its full sends the excess home, each other takes its levy. Writes the new numbers
## into `garrison`; returns the people moved, hex index -> a signed change.
static func season(game: Game, c: Country, view: StateView, hexes: Dictionary, garrison: Dictionary) -> Dictionary:
	var moved: Dictionary = {}
	var order: Array = hexes.keys()
	order.sort()
	for key: Variant in order:
		var i := int(key)
		if int(game.state.owner[i]) != c.id:
			continue
		var have := _men(game, garrison, i)
		var over := Occupation.over_full(game, view, i, have)
		if over > 0:
			moved[i] = int(moved.get(i, 0)) + over
			garrison[i] = have - over
			continue
		for take: Vector2i in Occupation.levy_plan(game, view, i, have, moved):
			moved[take.x] = int(moved.get(take.x, 0)) - take.y
			have += take.y
			garrison[i] = have
	return moved


## The works phase's trim (#499) on the pieces `landing` laid on `view` (hex index -> pair): the men each sends from its hex's
## garrison back to its people, on the country's own hexes: hex index -> men. Writes the new numbers into `garrison`.
static func home(game: Game, c: Country, view: StateView, landing: Dictionary, garrison: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in landing:
		var i := int(key)
		if int(game.state.owner[i]) != c.id:
			continue
		var have := _men(game, garrison, i)
		var over := Occupation.over_full(game, view, i, have)
		if over > 0:
			out[i] = over
			garrison[i] = have - over
	return out


## The sieges phase of a run beside the baseline's record `rec` (EconomyPreview.with): when the run's people or garrisons can
## make its levy differ, it is worked out on the run's own people. Rewrites run.delta (the people that differ from the
## baseline's) from before the phase (against rec.p_pre) to after it (against rec.p_start), and keeps the run's garrisons in
## run.garrison. The pieces are the baseline's: a works card's "if it stood" piece raises no garrison and sends none home
## (m7-build-spec.md 4.3).
static func run_season(game: Game, c: Country, rec: Dictionary, run: Dictionary) -> void:
	var delta: Dictionary = run["delta"]
	var forts: Dictionary = rec["forts"]
	if run["garrison"] == null and not _reaches(game, forts, delta):
		return  # the baseline's levy, on hexes where the run's people are the baseline's
	var garrison: Dictionary = ((rec["garrison_pre"] if run["garrison"] == null else run["garrison"]) as Dictionary).duplicate()
	var view := (rec["view_pre"] as StateView).with_people(delta)
	var moved := season(game, c, view, forts, garrison)
	var base: Dictionary = rec["levy"]
	var start: Dictionary = rec["p_start"]
	var touched := delta.duplicate()
	touched.merge(moved)
	touched.merge(base)
	for key: Variant in touched:
		var i := int(key)
		var after := view.people_at(i) + int(moved.get(i, 0))
		if after != int(start.get(i, game.state.people[i])):
			delta[i] = after
		else:
			delta.erase(i)
	run["garrison"] = garrison


## The works phase of a run: the men its garrisons send home (the baseline's, rec.home, while they are the baseline's). Sets
## run.garrison back to null when the run's garrisons end the season as the baseline's do.
static func run_home(game: Game, c: Country, rec: Dictionary, run: Dictionary) -> Dictionary:
	if run["garrison"] == null:
		return rec["home"]
	var garrison: Dictionary = run["garrison"]
	var out := home(game, c, rec["view_p"], rec["landing"], garrison)
	if garrison == rec["garrison_next"]:
		run["garrison"] = null
	return out


## Whether a run's people can touch a levy: other people on a fortress's hex or ring.
static func _reaches(game: Game, forts: Dictionary, delta: Dictionary) -> bool:
	for key: Variant in delta:
		if forts.has(key):
			return true
		for j: int in Economy.ring_of(game.map, int(key)):
			if forts.has(j):
				return true
	return false


static func _men(game: Game, garrison: Dictionary, i: int) -> int:
	return int(garrison.get(i, game.state.garrison[i] if i < game.state.garrison.size() else 0))
