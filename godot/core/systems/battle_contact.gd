## What an army meets on a hex it would step onto (docs/architecture/m7-build-spec.md 4.6, 4.7): the enemy armies, their
## countries, another country's army, a fortress to storm. Read by Battles' engage and its check. Reads only; no luck, no
## engine calls.
class_name BattleContact
extends RefCounted

const OWNS: Array[String] = []


## The enemy armies standing on hex (at war with tag), in id order.
static func enemies_at(game: Game, tag: StringName, hex: Vector2i) -> Array[Army]:
	var out: Array[Army] = []
	for a: Army in Armies.at(game, hex):
		if a.tag != tag and Wars.at_war(game, tag, a.tag):
			out.append(a)
	return out


## The distinct countries of the enemy armies on hex, in the order they appear.
static func enemy_tags_at(game: Game, tag: StringName, hex: Vector2i) -> Array[StringName]:
	var out: Array[StringName] = []
	for a: Army in enemies_at(game, tag, hex):
		if not out.has(a.tag):
			out.append(a.tag)
	return out


## The first army on hex of a country that is neither tag nor at war with it, or null.
static func foreign_at(game: Game, tag: StringName, hex: Vector2i) -> Army:
	for a: Army in Armies.at(game, hex):
		if a.tag != tag and not Wars.at_war(game, tag, a.tag):
			return a
	return null


## A hostile garrisoned fortress: held by a country at war with tag, with a garrison and a fortress level.
static func storm_target(game: Game, tag: StringName, hex: Vector2i) -> bool:
	if Occupation.fortress_level(game, hex) <= 0 or Occupation.garrison_of(game, hex) <= 0:
		return false
	var holder := Occupation.controller_tag(game, hex)
	return holder != tag and holder != &"" and Wars.at_war(game, tag, holder)
