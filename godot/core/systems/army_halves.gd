## Splitting an army in half (the owner's Split button). Pure and read-only: no luck, no change to the game, no engine calls.
##
## The rule, in plain words:
##   - An army with fewer than two companies cannot be split.
##   - The new army gets floor(n / 2) of the n companies; the original keeps the rest, so an odd army keeps the extra one.
##   - The kinds stay about even: for each kind of company the new army gets half of that kind, rounded down. The places still
##     open (one for every two kinds that have a company left over) go to the kinds with an odd number of companies, the kind
##     with the most companies first, ties by the kind's number in the game's definitions. So both halves hold about the
##     same kinds.
##   - Inside one kind the men are shared out fairly: the companies sorted by men, strongest first (ties by company id), are
##     taken two at a time; the stronger of the first pair stays, the stronger of the second goes, and so on, so neither
##     half gets all the weak or all the strong companies. A company left over after the pairs is the weakest of its kind.
##   - Same army, same answer: the ids are returned sorted, and nothing is random.
## split_reason gives the refusal in the words of Military's checks ("" when the split is allowed).
@warning_ignore_start("integer_division")
class_name ArmyHalves
extends RefCounted

const OWNS: Array[String] = []


## The ids of the companies to split off `army_id` so that it is split in half (see the header); empty for an army that is
## not there or has fewer than two companies.
static func half_of(game: Game, army_id: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var army := Armies.by_id(game, army_id) if game != null and game.armies != null else null
	if army == null or army.units.size() < 2:
		return out
	var by_kind := {}
	for u: Unit in army.units:
		if not by_kind.has(u.kind):
			by_kind[u.kind] = []
		(by_kind[u.kind] as Array).append(u)
	var kinds: Array = by_kind.keys()
	kinds.sort()
	var open := army.units.size() / 2
	var odd: Array[int] = []
	for kind: int in kinds:
		var group := _strongest_first(by_kind[kind] as Array)
		open -= group.size() / 2
		if group.size() % 2 == 1:
			odd.append(kind)
		_give_pairs(group, out)
	odd.sort_custom(func(a: int, b: int) -> bool:
		var ca := (by_kind[a] as Array).size()
		var cb := (by_kind[b] as Array).size()
		return ca > cb or (ca == cb and a < b))
	for kind: int in odd:
		if open <= 0:
			break
		var group := _strongest_first(by_kind[kind] as Array)
		out.append((group.back() as Unit).id)  # the weakest company of the kind
		open -= 1
	var sorted := Array(out)
	sorted.sort()
	return PackedInt32Array(sorted)


## "" when `tag` may split `army_id` in half, else the refusal words.
static func split_reason(game: Game, army_id: int, tag: StringName) -> String:
	if game == null or not game.has_countries():
		return "no game"
	var army := Armies.by_id(game, army_id)
	if army == null:
		return "no army %d" % army_id
	if army.tag != tag:
		return "not your army"
	if army.units.size() < 2:
		return "a split needs two companies"
	var verdict := Military.split_check(game, {"army": army_id, "units": half_of(game, army_id), "tag": tag})
	return "" if bool(verdict["ok"]) else str(verdict["reason"])


## The companies of a kind, the strongest first (ties by id).
static func _strongest_first(group: Array) -> Array:
	var copy := group.duplicate()
	copy.sort_custom(func(a: Unit, b: Unit) -> bool: return a.men > b.men or (a.men == b.men and a.id < b.id))
	return copy


## The second of every pair goes when the pair is an even one, the first when it is odd (the strong ones take turns).
static func _give_pairs(group: Array, out: PackedInt32Array) -> void:
	for j: int in group.size() / 2:
		var first := group[2 * j] as Unit
		var second := group[2 * j + 1] as Unit
		out.append(first.id if j % 2 == 1 else second.id)
