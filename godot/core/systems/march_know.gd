## The map a country may plan a march on (fog-build-spec.md R1, D15; moves-build-spec.md R38; issue 487). A route, the seasons it
## takes, a march's check, the reach and the preview read the true map only on the hexes the country has discovered (explored or in
## sight). Every undiscovered hex reads as open land (no sea, no ridge, no road, no border, no fortress) that a step takes a whole
## season to cross, as the fog step does (R36): priced as a wade (GameDefs.wade_plan_cost), so a route prefers land the country
## knows. So two maps that differ only in undiscovered hexes give the same answers. The walk meets the true map: every step it takes is
## beside an army, so in sight, and a route found wrong there is planned again (R18) or halts. A country that has discovered the
## whole map (north Italy) gets the true tables. Pure reads, kept in the view cache's pinned slot `march_known`; no luck.
class_name MarchKnow
extends RefCounted

const OWNS: Array[String] = []
const SLOT := &"march_known"
const SEEN_SLOT := &"march_known_seen"


## What a country plans on: whole (it knows the whole map: the caller's mask and the true steps), steps and the open mask
## (undiscovered hexes open). A fogged mask has no components: labelling a large map again at every discovery would hold up each
## preview and order, so its searches go without them (PathSearch.route, `explain` false).
class Seen extends RefCounted:
	var whole := true
	var steps: StepCosts = null
	var mask := PackedByteArray()


## The step costs as a country knows them: the true cost between two discovered hexes, else the planner's price of a whole
## season's step.
class Steps extends StepCosts:
	var _true: StepCosts = null
	var _bits := PackedByteArray()
	var _open := 1

	func _init(true_steps: StepCosts, bits: PackedByteArray) -> void:
		super(true_steps.map, true_steps.defs, false)
		_true = true_steps
		_bits = bits
		_open = defs.wade_plan_cost

	func cost(i: int, direction: int, winter: bool) -> int:
		var j := StepCosts.neighbour_index(map.cols, map.rows, i, direction)
		if j < 0:
			return BLOCKED
		if SightCache.bit_is(_bits, i) and SightCache.bit_is(_bits, j):
			return _true.cost(i, direction, winter)
		return _open


## The discovered bits of `tag` (SightCache's order), or an empty array when it knows the whole map: every hex discovered, or no
## explored set at all (FogStep.mapped: the viewer "", a game without countries, a game never set up).
static func known(game: Game, tag: StringName) -> PackedByteArray:
	if FogStep.mapped(game, tag).is_empty():
		return PackedByteArray()
	var c := Countries.by_tag(game, tag)
	var table: Dictionary = game.view_cache.pinned(SLOT, game.map.get_instance_id(), func() -> Dictionary: return {}) as Dictionary
	var stamp: Array = [game.sight.explored_revision(c.id), game.sight.revision()]
	var held: Array = table.get(tag, [])
	if held.size() == 2 and held[0] == stamp:
		return held[1] as PackedByteArray
	var bits: PackedByteArray = game.sight.discovered_of(game, c.id)
	var whole := true
	for i: int in game.map.hex_count():
		if not SightCache.bit_is(bits, i):
			whole = false
			break
	var out := PackedByteArray() if whole else bits
	table[tag] = [stamp, out]
	return out


## True when hex index `i` is discovered by the `known` bits.
static func knows(bits: PackedByteArray, i: int) -> bool:
	return bits.is_empty() or SightCache.bit_is(bits, i)


## The step costs `tag` plans with.
static func steps(game: Game, tag: StringName) -> StepCosts:
	var bits := known(game, tag)
	var true_steps := StepCosts.of(game.map, game.defs)
	return true_steps if bits.is_empty() else Steps.new(true_steps, bits)


## What `tag` plans a route on, from its true open mask `open` (Movement.open_mask).
static func of(game: Game, tag: StringName, open: PackedByteArray) -> Seen:
	var bits := known(game, tag)
	if bits.is_empty():
		var whole := Seen.new()
		whole.steps = StepCosts.of(game.map, game.defs)
		whole.mask = open
		return whole
	var c := Countries.by_tag(game, tag)
	var table: Dictionary = game.view_cache.pinned(SEEN_SLOT, game.map.get_instance_id(), func() -> Dictionary: return {}) as Dictionary
	var stamp: Array = [hash(bits), hash(open)]  # what it knows and what is open: a sight refresh alone makes nothing again
	var held: Array = table.get(c.tag, [])
	if held.size() == 2 and held[0] == stamp:
		return held[1] as Seen
	var out := Seen.new()
	out.whole = false
	out.steps = Steps.new(StepCosts.of(game.map, game.defs), bits)
	out.mask = _unknown_open(open, bits)
	table[c.tag] = [stamp, out]
	return out


## `open` with every hex whose bit is unset made open. A byte of the bits at a time: most of a large fogged map is unknown.
static func _unknown_open(open: PackedByteArray, bits: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(open.size())
	out.fill(1)
	for b: int in bits.size():
		var byte := bits[b]
		if byte == 0:
			continue
		for k: int in 8:
			var i := (b << 3) + k
			if (byte >> k) & 1 == 1 and i < out.size():
				out[i] = open[i]
	return out


## `open` closed on every hex `tag` has not discovered: where a reach may stand and pass (it never fills or crosses the unknown).
static func discovered_only(game: Game, tag: StringName, open: PackedByteArray) -> PackedByteArray:
	var bits := known(game, tag)
	if bits.is_empty():
		return open
	var out := open.duplicate()
	for i: int in out.size():
		if not SightCache.bit_is(bits, i):
			out[i] = 0
	return out
