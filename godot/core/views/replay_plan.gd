## The movement replay's timeline (docs/architecture/m6-build-spec.md 6.4 and 5.6; task L15): the walks of one season (the
## `unit_moved` records: tag, army, path, seen, ticks) laid on one clock, so the armies walk together tick by tick. Pure: it
## reads the records it is given and the time it is advanced by, never the game. A step the viewer did not see takes no
## time (it is instant); a shown step takes the speed's seconds, shortened so the whole replay stays within MAX_SECONDS and
## never below MIN_STEP a step. A focus (set_focus, D37): a seen step with neither hex in view is instant too.
## Battle marks (M7 5.6, B20): record_battle gives a battle at a hex and the movement tick it began at; its mark shows from
## that tick (marks()). A retreat walk (a walk that starts on a battle hex after the battle's tick) is laid after the last
## movement tick, so the beaten army walks off once the armies have stopped.
## The chain (R50, moves-build-spec.md): the walks of at-once orders (`now`) all count ticks from 1, so chain() lays them one
## after another, then the phase's walks after the last; a chained walk is `fixed` and setup() leaves its ticks as they are.
## The End-turn leg (moves-build-spec.md R22a, issue 474): its walks and the retreats of its battles have ticks past
## MovementPhase.NEXT_LEG_TICK; chain() marks them `late` and setup() lays them after the phase's walks and the retreats of the
## battles phase (each wave's retreats after its own last movement tick), keeping their own spacing.
## A season stopped at a battle (battle-board-build-spec.md R44, ReplayStop) is replayed in parts. A `done` walk was shown in
## an earlier part: it keeps its place (the chain, the battle ticks, the retreats) but takes no time and has no pose. A
## `closing` walk is the waited battle's attacker walking onto its hex: it is laid after everything else, is timed whatever
## the focus says, and the plan holds ARRIVE_HOLD seconds after it. presented() says which walks a running plan uses up.
class_name ReplayPlan
extends RefCounted

## Seconds a shown step takes at each speed (`game/movement`). `instant` is not a plan: MoveReplay refuses it.
const STEP_SECONDS := {&"normal": 0.32, &"slow": 0.8}
## The walking pace (the setting game/walk_pace, issue 521) in percent of the speed's seconds a step: 100 is the speed as it is,
## 40 turns normal (0.32 s) into slow's 0.8 s, 21 is about 1.5 s, PACE_MIN the slowest. Set before setup.
const PACE_MIN := 20
const PACE_MAX := 200
## The longest a replay runs, in seconds, however many ticks it has (longer at a pace under 100: the cap grows with it).
const MAX_SECONDS := 9.6
## The shortest a shown step gets, in seconds.
const MIN_STEP := 0.064
## The seconds the plan holds after a closing walk has arrived: the camera's glide ends and the arrival is seen.
const ARRIVE_HOLD := 0.5
## No late wave (setup's bound for "every tick").
const NO_LATE := 1 << 30

## One walk per record: {army, tag, path, seen, ticks, fixed, late, done, closing, key, timed, starts, ends}; starts and ends
## are PackedFloat64Array, one a step.
var _walks: Array[Dictionary] = []
## One battle per record_battle: {hex, tick, shown, start} (start: the clock second its tick begins, set by setup).
var _battles: Array[Dictionary] = []
var _duration := 0.0
var _time := 0.0
## The hexes in view at the replay's start (set_focus); an empty rect times every seen step (M6).
var _focus := Rect2i()
## The walking pace in percent (see PACE_MIN); set before setup.
var pace := 100


## A battle at `hex` that began at movement `tick` (the step that ends on the hex). `shown` is what the viewer may see of it.
## Call before setup: setup lays the retreats from these hexes after the movement.
func record_battle(hex: Vector2i, tick: int, shown: bool = true) -> void:
	if tick < 1:
		return
	_battles.append({"hex": hex, "tick": tick, "shown": shown, "start": 0.0})


## The hexes in view (D37): a seen step is timed only when one of its hexes lies in `focus`, else it is instant. An empty
## rect (the default) times every seen step. Call before setup.
func set_focus(focus: Rect2i) -> void:
	_focus = focus


## The records with the at-once walks laid one after another (R50): pure, in a new list. A record with `now` set is an at-once
## walk; its ticks count from 1, so each walk's ticks move after the last tick of the walks before it, in arrival order. A
## retreat of the same fight (its ticks start after 1: the battle's tick and one) keeps its walk's offset, so it comes right
## after its battle. The records without `now` (the phase's) then move after the last tick of all of those, keeping their own
## spacing and order. Each at-once record gets `fixed` true. With no `now` record the ticks are unchanged.
static func chain(records: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var offset := 0
	var end := 0
	for r: Dictionary in records:
		if not bool(r.get("now", false)):
			continue
		var ticks := r.get("ticks", PackedInt32Array()) as PackedInt32Array
		if ticks.is_empty():
			continue
		if ticks[0] <= 1:
			offset = end
		var moved := r.duplicate()
		moved["ticks"] = _shifted(ticks, offset)
		moved["fixed"] = true
		end = maxi(end, _last_tick(moved["ticks"] as PackedInt32Array))
		out.append(moved)
	for r: Dictionary in records:
		if bool(r.get("now", false)):
			continue
		var moved := r.duplicate()
		if r.get("ticks") is PackedInt32Array:
			var raw := r["ticks"] as PackedInt32Array
			if not raw.is_empty() and raw[0] > MovementPhase.NEXT_LEG_TICK:
				moved["late"] = true
			if end > 0:
				moved["ticks"] = _shifted(raw, end)
		out.append(moved)
	return out


## Lays the records on the clock at `speed` (an unknown speed takes "normal"). A record whose path has under two hexes, or
## whose seen and ticks do not fit its path, is left out. A retreat walk is moved after the last movement tick of its wave; the
## `late` wave (the End-turn leg) is moved after everything of the first wave, its retreats included. The `closing` walks are
## moved after all of those.
func setup(records: Array[Dictionary], speed: StringName) -> void:
	_walks = []
	_duration = 0.0
	_time = 0.0
	var kept: Array[Dictionary] = []
	for r: Dictionary in records:
		var path: Array[Vector2i] = []
		path.assign(r["path"] as Array)
		var seen := r["seen"] as PackedByteArray
		var ticks := r["ticks"] as PackedInt32Array
		if path.size() < 2 or seen.size() != path.size() or ticks.size() != path.size() - 1:
			continue
		var done := bool(r.get("done", false))
		var closing := bool(r.get("closing", false)) and not done
		kept.append({"army": int(r["army"]), "tag": StringName(r["tag"]), "path": path, "seen": seen, "ticks": ticks,
			"fixed": bool(r.get("fixed", false)), "late": bool(r.get("late", false)), "done": done, "closing": closing,
			"key": int(r.get("key", -1)), "timed": _timed_flags(path, seen, done, closing),
			"starts": PackedFloat64Array(), "ends": PackedFloat64Array()})
	var fixed_end := 0
	var late_from := NO_LATE
	for w: Dictionary in kept:
		if bool(w["fixed"]):
			fixed_end = maxi(fixed_end, _last_tick(w["ticks"] as PackedInt32Array))
		if bool(w["late"]):
			late_from = mini(late_from, (w["ticks"] as PackedInt32Array)[0])
	var move_last := _lay_wave(kept, false, fixed_end, 0, late_from)
	if late_from != NO_LATE:
		# The End-turn leg: its walks and battles move to the tick after the first wave's end, keeping their spacing.
		var shift := move_last + 1 - late_from
		for w: Dictionary in kept:
			if bool(w["late"]):
				w["ticks"] = _shifted(w["ticks"] as PackedInt32Array, shift)
		for b: Dictionary in _battles:
			if int(b["tick"]) >= late_from:
				b["tick"] = int(b["tick"]) + shift
		move_last = _lay_wave(kept, true, fixed_end, move_last + 1, NO_LATE)
	_lay_closing(kept)
	_walks.assign(kept)
	var last_tick := move_last
	for w: Dictionary in _walks:
		last_tick = maxi(last_tick, _last_tick(w["ticks"] as PackedInt32Array))
	var shown_tick := _shown_ticks(last_tick)
	var shown_count := 0
	for t: int in range(1, last_tick + 1):
		shown_count += shown_tick[t]
	var base := step_seconds(speed, pace)
	var step := base
	if shown_count > 0:
		step = minf(base, maxf(MIN_STEP, MAX_SECONDS * maxf(1.0, 100.0 / float(clampi(pace, PACE_MIN, PACE_MAX))) / float(shown_count)))
	var tick_start := PackedFloat64Array()
	tick_start.resize(last_tick + 2)
	tick_start.fill(0.0)
	for t: int in range(1, last_tick + 1):
		tick_start[t + 1] = tick_start[t] + (step if shown_tick[t] == 1 else 0.0)
	for w: Dictionary in _walks:
		_lay_steps(w, tick_start, step)
	for b: Dictionary in _battles:
		b["start"] = tick_start[clampi(int(b["tick"]), 0, last_tick + 1)]  # a battle past the last tick starts at the end
	_duration = maxf(0.0, tick_start[last_tick + 1]) if last_tick > 0 else 0.0
	if _walks.any(func(w: Dictionary) -> bool: return bool(w["closing"]) and (w["timed"] as PackedByteArray).has(1)):
		_duration += ARRIVE_HOLD


## The seconds a shown step takes at `speed` (an unknown one takes normal) and `pace` percent (clamped to PACE_MIN..PACE_MAX).
static func step_seconds(speed: StringName, pace_percent: int = 100) -> float:
	return float(STEP_SECONDS.get(speed, STEP_SECONDS[&"normal"])) * 100.0 / float(clampi(pace_percent, PACE_MIN, PACE_MAX))


## The seconds the whole replay takes (0 for nothing to show).
func duration() -> float:
	return _duration


## Moves the clock on by `delta` seconds; it stops at the duration.
func advance(delta: float) -> void:
	_time = minf(_time + maxf(delta, 0.0), _duration)


func time() -> float:
	return _time


## True once the clock has reached the end (also for an empty plan).
func finished() -> bool:
	return _time >= _duration


## Ends the replay at once: the clock is at the duration, every walk is at its last hex.
func skip() -> void:
	_time = _duration


## Where each walk is now, one Dictionary a walk not yet finished, in record order: {army, tag, from, to, t, shown}. A walk
## that waits (before its first step, or between two steps) is at `from` with `to` the same hex and t 0. `shown` is false
## for a step the viewer did not see. A finished walk is left out: its army is then drawn where the core put it. A done walk
## has no pose, and an army with several walks has the pose of its first unfinished one. Every pose carries
## `ahead` (issue 520): the hexes of the walk after the step in progress, the route line the viewer still sees ahead of the army.
## A closing walk's pose also carries `last` before its first step begins and `lead` from then on (the camera follows it).
func poses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var posed := {}
	for w: Dictionary in _walks:
		if bool(w["done"]) or posed.has(w["army"]):
			continue
		var pose := _pose(w)
		if pose.is_empty():
			continue
		posed[w["army"]] = true
		if bool(w["closing"]):
			pose["lead" if _time >= (w["starts"] as PackedFloat64Array)[0] else "last"] = true
		out.append(pose)
	return out


## The keys of the walks this plan uses up, once it runs: those it animates, the earlier walks of an army it animates, and
## those with no step the viewer sees. A seen walk that was instant only because it is out of the focus is left for a later
## replay. Done walks are not listed.
func presented() -> PackedInt32Array:
	var out := PackedInt32Array()
	var animated := {}
	for i: int in range(_walks.size() - 1, -1, -1):
		var w := _walks[i]
		if bool(w["done"]):
			continue
		if (w["timed"] as PackedByteArray).has(1):
			animated[w["army"]] = true
		if animated.has(w["army"]) or (w["seen"] as PackedByteArray).find(1, 1) < 0:
			out.append(int(w["key"]))
	return out


## The battle marks that have begun by now, in record order: {hex, shown}. `shown` is false for a battle the viewer may not
## see (the shell does not show it).
func marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in _battles:
		if float(b["start"]) <= _time:
			out.append({"hex": b["hex"], "shown": b["shown"]})
	return out


static func _last_tick(ticks: PackedInt32Array) -> int:
	return ticks[ticks.size() - 1] if ticks.size() > 0 else 0


static func _shifted(ticks: PackedInt32Array, by: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for tick: int in ticks:
		out.append(tick + by)
	return out


## One wave of walks (the `late` ones, or the others): its retreats are laid after its last movement tick (and its battles'
## ticks, those from `lo` to before `hi`). Returns the wave's last tick, its retreats included.
func _lay_wave(kept: Array[Dictionary], late: bool, fixed_end: int, lo: int, hi: int) -> int:
	var retreat := PackedByteArray()
	var move_last := 0
	for w: Dictionary in kept:
		var back := bool(w["late"]) == late and _is_retreat(w, fixed_end, lo, hi)
		retreat.append(1 if back else 0)
		if not back and bool(w["late"]) == late:
			move_last = maxi(move_last, _last_tick(w["ticks"] as PackedInt32Array))
	for b: Dictionary in _battles:
		if int(b["tick"]) >= lo and int(b["tick"]) < hi:
			move_last = maxi(move_last, int(b["tick"]))
	var end := move_last
	for i: int in kept.size():
		if retreat[i] == 1:
			kept[i]["ticks"] = _after(kept[i]["ticks"] as PackedInt32Array, move_last)
			end = maxi(end, _last_tick(kept[i]["ticks"] as PackedInt32Array))
	return end


## The closing walks move to the tick after every other walk's last, keeping their spacing, and the marks of the battles
## they walk into move with them.
func _lay_closing(kept: Array[Dictionary]) -> void:
	var first := NO_LATE
	var other := 0
	var ends := {}
	for w: Dictionary in kept:
		var ticks := w["ticks"] as PackedInt32Array
		if bool(w["closing"]):
			first = mini(first, ticks[0])
			ends[(w["path"] as Array[Vector2i]).back()] = true
		else:
			other = maxi(other, _last_tick(ticks))
	var shift := other + 1 - first
	if first == NO_LATE or shift <= 0:
		return
	for w: Dictionary in kept:
		if bool(w["closing"]):
			w["ticks"] = _shifted(w["ticks"] as PackedInt32Array, shift)
	for b: Dictionary in _battles:
		if ends.has(b["hex"]) and int(b["tick"]) >= first:
			b["tick"] = int(b["tick"]) + shift


## A walk that starts on a battle hex after that battle's tick is a retreat (no army walks out of a battle in the movement).
## A chained (fixed) walk is never laid again, and a battle of the chained walks (tick up to `fixed_end`) has its retreats there:
## a phase walk from its hex is a retreat only when it starts later than the phase's first tick (`fixed_end` + 1, where every
## march starts). That is the retreat of an attack at once that a season left for its battles phase (BB18).
## Only the battles with a tick from `lo` to before `hi` (the walk's wave) count.
func _is_retreat(w: Dictionary, fixed_end: int = 0, lo: int = 0, hi: int = NO_LATE) -> bool:
	if bool(w["fixed"]):
		return false
	var path := w["path"] as Array[Vector2i]
	var ticks := w["ticks"] as PackedInt32Array
	for b: Dictionary in _battles:
		var t := int(b["tick"])
		if t >= lo and t < hi and (t > fixed_end or ticks[0] > fixed_end + 1) and b["hex"] == path[0] and t < ticks[0]:
			return true
	return false


## The same walk's ticks moved to start one tick after `after`, keeping their spacing.
static func _after(ticks: PackedInt32Array, after: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for tick: int in ticks:
		out.append(after + tick - ticks[0] + 1)
	return out


## Which ticks carry a shown step of some walk (index = tick number, 0 unused).
func _shown_ticks(last_tick: int) -> PackedByteArray:
	var shown := PackedByteArray()
	shown.resize(last_tick + 2)
	shown.fill(0)
	for w: Dictionary in _walks:
		var ticks := w["ticks"] as PackedInt32Array
		var timed := w["timed"] as PackedByteArray
		for i: int in ticks.size():
			if timed[i] == 1:
				shown[ticks[i]] = 1
	return shown


## Each step's start and end on the clock: a timed step takes `step` seconds from its tick's start, any other none.
static func _lay_steps(w: Dictionary, tick_start: PackedFloat64Array, step: float) -> void:
	var ticks := w["ticks"] as PackedInt32Array
	var timed := w["timed"] as PackedByteArray
	var starts := PackedFloat64Array()
	var ends := PackedFloat64Array()
	for i: int in ticks.size():
		var start := tick_start[ticks[i]]
		starts.append(start)
		ends.append(start + (step if timed[i] == 1 else 0.0))
	w["starts"] = starts
	w["ends"] = ends


## A step is shown only when the viewer sees its END hex (strict fog: a walker is never drawn onto a hex the viewer cannot
## see, and the camera never follows to one). A walk that leaves the viewer's sight shows nothing of that step.
static func _shown_step(seen: PackedByteArray, i: int) -> bool:
	return seen[i + 1] == 1


## The timed flag of each step of one walk: 1 for a step the viewer sees at its end and, with a focus, that has one of its
## two hexes in it (D37; a closing walk needs no focus); 0 for the rest, which are instant, and for every step of a done
## walk.
func _timed_flags(path: Array[Vector2i], seen: PackedByteArray, done: bool, closing: bool) -> PackedByteArray:
	var out := PackedByteArray()
	for i: int in path.size() - 1:
		var in_view := closing or not _focus.has_area() or _focus.has_point(path[i]) or _focus.has_point(path[i + 1])
		out.append(1 if not done and _shown_step(seen, i) and in_view else 0)
	return out


func _pose(w: Dictionary) -> Dictionary:
	var path := w["path"] as Array[Vector2i]
	var seen := w["seen"] as PackedByteArray
	var starts := w["starts"] as PackedFloat64Array
	var ends := w["ends"] as PackedFloat64Array
	for i: int in starts.size():
		if _time >= ends[i]:
			continue
		var army := int(w["army"])
		var tag := StringName(w["tag"])
		if _time < starts[i]:
			return {"army": army, "tag": tag, "from": path[i], "to": path[i], "t": 0.0, "shown": seen[i] == 1,
				"ahead": path.slice(i + 1)}
		var span := ends[i] - starts[i]
		return {"army": army, "tag": tag, "from": path[i], "to": path[i + 1],
			"t": clampf((_time - starts[i]) / span, 0.0, 1.0), "shown": _shown_step(seen, i), "ahead": path.slice(i + 2)}
	return {}
