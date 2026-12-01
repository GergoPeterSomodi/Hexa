## The walk at once (docs/architecture/moves-build-spec.md R1, R5, R17 to R30, D1, D4, D5, D10 to D13). An accepted march, Continue
## or storm calls walk() after its order is set, inside the same Game.act: the army walks one MarchLeg of its stored route with the
## move points it has left, under the movement phase's rules (MarchLeg: the leg, the steps with the contact and the other-country
## cut, the room cut, the end through Armies with unit_moved `now`, march_halted and the explored steps), then the sight is
## refreshed. A step onto an enemy army (or a storm's fortress) opens the battle, which is fought at once (Battles.fight_now): every
## army of both sides that fought ends its season (R27). The player's own walk, where the shell hosts battles (BattleLive.hosts,
## battle-board-build-plan.md BB4), leaves it open instead, to be fought round by round: the army stands on the battle hex with no
## move points left, nothing is drawn, and the walk says `live`. In a hosted season (SeasonBattles) the computer's walk
## into a battle with the player leaves it for the battles phase, and the walk says `waits`. An order that cannot walk now
## (no points left, a winter wait at the first step) is kept as a standing march, which the movement phase walks (R20, R22).
## Luck: only the fight's, through game.luck.world in act order (D23). Integer maths. Armies are written only through Armies.
class_name WalkNow
extends RefCounted

const OWNS: Array[String] = []
## The reasons a walk stops (`stopped`): "" arrived; points: the season's points are spent, the rest of the route stands; room:
## the hex ahead is full of the country's companies, the rest stands; no_points: nothing walked, the order stands;
## winter: it waits at a closed pass; zoc: it stands beside an enemy and its season is over; battle: a battle was fought (`battle`
## the record id, or `live` true and -1 for one opened to be fought round by round, or `waits` true and -1 for one left for
## the battles phase) or, with `battle` -1 and neither, a battle of others is fought on the hex ahead; fog: a deep-fog step took the season's
## points, or the next step is one and the army has walked (R36: the rest stands); the halt words of Movement (no_way, blocked,
## shaken, enemy, sighted: an enemy army it did not see when the walk began came into sight, the points kept, R32): the march
## halted; warned: the next hex is land of a country declared war on this season (FairWarning, R73): the points kept, the march
## stands. The seen set of the walk is MarchLeg.leg's (Sight.sees at the act's start), so Continue after a sighted halt walks
## with a new one that holds the army seen (R35). A march through stops (MV19, R65) walks its whole route as one: the stops it
## passes are popped by MarchLeg, and `via` gives the stops left after the act (MoveWords names them).
const ARRIVED := &""
const POINTS := &"points"
const ROOM := &"room"
const NO_POINTS := &"no_points"
const ZOC := &"zoc"
const FOUGHT := &"battle"
const FOG := FogStep.WHY
const SIGHTED := Movement.WHY_SIGHTED


## Walks the army's order now. {steps (taken), from, to (where the army stands after the act; its last hex when it is gone),
## stopped (see above), text (the halt's or the stop's words), points (left), full, standing (a march or storm order is left),
## battle (the record id of a battle fought, -1), via (the stops left, hex indices, R65)}, and live (true) only when the walk
## opened a live battle, waits (true) only when it left one for the battles phase.
static func walk(game: Game, army: Army) -> Dictionary:
	var out := {"steps": 0, "from": army.hex, "to": army.hex, "stopped": ARRIVED, "text": "", "points": army.points,
		"full": Allowance.full(game, army), "standing": _standing(army), "battle": -1,
		"via": army.via.duplicate()}
	if army.points <= 0:
		out["stopped"] = NO_POINTS
		return out
	if army.order == Army.ORDER_STORM and army.hex == army.goal:
		return _storm_here(game, army, out)
	var w := MarchLeg.leg(game, StepCosts.of(game.map, game.defs), army, Movement.winter_now(game), army.points)
	w.now = true
	var occ := MarchLeg.occupancy(game)
	var k := 0
	while k < w.walked.size():
		MarchLeg.step(game, w, k, occ)
		k += 1
	MarchLeg.room_one(game, w)
	MarchLeg.apply(game, [w], {})
	var battle := Battles.of_army(game, army.id) if w.engaged else null
	if battle != null:
		_open_or_fight(game, army, battle, out)
	else:
		Sight.refresh(game)
	out["steps"] = w.walked.size()
	out["stopped"] = _why(w)
	out["text"] = _text(game, w)
	return _ended(game, army, out, game.map.hex_of(w.end))


## A storm standing on its fortress with points left: the assault opens and is fought now (R29).
static func _storm_here(game: Game, army: Army, out: Dictionary) -> Dictionary:
	if not Battles.engage(game, army, army.hex, 0, -1):
		out["stopped"] = Movement.WHY_ENEMY
		out["text"] = "the way there is shut"
		return out
	_open_or_fight(game, army, Battles.at(game, army.hex), out)
	out["stopped"] = FOUGHT
	return _ended(game, army, out, army.hex)


## The battle a walk of `army` opened: left open to be fought round by round where BattleLive hosts it (out.live); in a
## hosted season, a battle with the player left for the battles phase (out.waits: the computer's attack, BB18); either way
## the army's season is over from the opening, a storm's too, and the sight refreshed as after a plain walk. Else fought at
## once (out.battle).
static func _open_or_fight(game: Game, army: Army, battle: Battle, out: Dictionary) -> void:
	if BattleLive.hosts(game, army.tag) and BattleLive.open(game, battle):
		out["live"] = true
	elif SeasonBattles.defers(game, battle):
		SeasonBattles.defer(game, battle)
		out["waits"] = true
	else:
		out["battle"] = Battles.fight_now(game, battle)
		return
	Armies.set_points(game, army, 0)
	Sight.refresh(game)


## The walk's stop word (see the header).
static func _why(w: MarchLeg) -> StringName:
	if w.engaged:
		return FOUGHT
	if Movement.HALT_WHYS.has(w.status) or w.status == Movement.WHY_WINTER or w.status == FairWarning.WHY:
		return w.status
	if w.zoc_ended():
		return ZOC
	if w.arrived():
		return ARRIVED
	if w.status == FogStep.WHY:
		return FOG
	if w.walked.size() < w.leg_size:
		return ROOM
	return POINTS


## The words of the stop: the halt's text, the pass of a winter wait, the zone of control's words.
static func _text(game: Game, w: MarchLeg) -> String:
	if w.zoc_ended() and not w.engaged:
		return Movement.zoc_text(game, w.tag, game.map.hex_of(w.end))
	return w.text if not w.engaged else ""


## Fills where the army stands, its points and whether its order stands after the act (a beaten or a lost army included).
static func _ended(game: Game, army: Army, out: Dictionary, last: Vector2i) -> Dictionary:
	var alive := Armies.by_id(game, army.id)
	out["to"] = alive.hex if alive != null else last
	out["points"] = alive.points if alive != null else 0
	out["standing"] = _standing(alive) if alive != null else false
	out["via"] = alive.via.duplicate() if alive != null else PackedInt32Array()
	return out


static func _standing(army: Army) -> bool:
	return army.order == Army.ORDER_MARCH or army.order == Army.ORDER_STORM
