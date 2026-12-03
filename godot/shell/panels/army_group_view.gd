## The Army panel's part for several armies (the owner's multiple selection, ArmyGroup): the rows with a tick box each, the
## summary line and the words of the Merge button. Pure reading of the game plus one builder of check boxes; the panel adds
## the buttons and does what they say. Only the player's own armies are ever listed.
class_name ArmyGroupView
extends RefCounted

const CHECK_PX := 22


## "3 armies selected, 18 companies, 5,400 men" for the armies `ids` (those that are still there).
static func summary(game: Game, ids: PackedInt32Array) -> String:
	var armies := 0
	var companies := 0
	var men := 0
	for id: int in ids:
		var army := Armies.by_id(game, id)
		if army != null:
			armies += 1
			companies += army.units.size()
			men += army.men()
	return "%s selected, %s, %s" % [Words.plural(armies, "army", "armies"), Words.plural(companies, "company", "companies"),
			Words.men(men)]


## The rows of the tick list: {id, text, selected}. They are the armies of `ids` first (in that order, the main one first), then
## the other armies of the player on the main army's hex, so that a hex's armies can be ticked into the group from any of them.
static func rows(game: Game, tag: StringName, ids: PackedInt32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var main := Armies.by_id(game, ids[0]) if not ids.is_empty() else null
	for id: int in ids:
		var army := Armies.by_id(game, id)
		if army != null and army.tag == tag and not seen.has(id):
			seen[id] = true
			out.append(_row(game, tag, army, main, true))
	if main != null:
		for other: Army in Armies.at(game, main.hex):
			if other.tag == tag and not seen.has(other.id):
				seen[other.id] = true
				out.append(_row(game, tag, other, main, false))
	return out


static func _row(game: Game, tag: StringName, army: Army, main: Army, selected: bool) -> Dictionary:
	var text := "%s: %s, %s" % [army.name, Words.plural(army.units.size(), "company", "companies"), Words.men(army.men())]
	if main != null and army.hex != main.hex:
		text += " at %s" % Words.place(game, army.hex, tag)
	return {"id": army.id, "text": text, "selected": selected}


## Adds one check box a row to `parent`; `on_toggle` is called (army id, ticked) when one is changed by the player. A box keeps
## its place in the keyboard's focus through a rebuild by its mark, "army:<id>".
static func add_rows(parent: Control, list: Array[Dictionary], on_toggle: Callable) -> void:
	for row: Dictionary in list:
		var id := int(row["id"])
		var box := CheckBox.new()
		box.text = str(row["text"])
		box.button_pressed = bool(row["selected"])
		box.focus_mode = Control.FOCUS_ALL
		box.clip_text = false
		box.custom_minimum_size.y = float(CHECK_PX)
		box.tooltip_text = "Tick to select this army with the others, untick to leave it out."
		box.accessibility_name = "Select %s" % str(row["text"])
		TileFocus.mark(box, "army:%d" % id)
		box.toggled.connect(func(on: bool) -> void: on_toggle.call(id, on))
		parent.add_child(box)
