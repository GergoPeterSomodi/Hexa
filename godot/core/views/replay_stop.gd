## What the movement replay needs of a season stopped at a battle (docs/architecture/battle-board-build-spec.md R44): whose
## walk it ends on, and whose walks it holds back for a later stop. Pure core/views/ code: it reads, draws no luck and
## writes nothing.
class_name ReplayStop
extends RefCounted


## {hex (the waited battle's), attackers (the ids of the armies attacking it), held: {army id: hex} (every army of the
## player's other battles still waiting, with its battle's hex)}. {} while no battle is waited for.
static func of(game: Game) -> Dictionary:
	var waited := SeasonBattles.waiting(game) if game != null else null
	if waited == null:
		return {}
	var attackers := PackedInt32Array()
	for a: Army in Battles.armies_of(game, waited):
		if a.tag == waited.attacker:
			attackers.append(a.id)
	var held := {}
	for b: Battle in game.battles:
		if b != waited and SeasonBattles.concerns(game, b):
			for a: Army in Battles.armies_of(game, b):
				held[a.id] = b.hex
	return {"hex": waited.hex, "attackers": attackers, "held": held}
