## What the Army panel is built on: the shown army and the group of armies selected with it, the builders of its sections and
## buttons, and the multiple-selection part (the owner's Merge and Split in half): the panel of several selected armies (the
## summary, a tick box an army, Merge, Clear selection), the "Armies here" ticks and the Split in half button of one army, their
## verdicts and what their presses do. Split off ArmyPanel to keep it under its size limit. The group changes nothing but through
## the map's ArmyGroup (Session.act with every step logged) or, with no map, ArmyRegroup directly.
class_name ArmyPanelBase
extends PanelFrame

const NO_ARMY := -1
## The keys the buttons show in their hover: the action each button of the panel asks (Continue also shows its key cap).
const ACTION_KEYS := {"continue_march": &"game_continue_march", "merge_group": &"army_merge", "split_half": &"army_split_half"}
const CLEAR_TIP := "Let the armies go; no army stays selected."

var _army: int = NO_ARMY
## The armies of a group selection, the main one (the shown army) first; empty unless two or more are selected (ArmyGroup).
var _group := PackedInt32Array()
var _notice: String = ""
var _actions_box: VBoxContainer = null
var _notice_label: Label = null


## Shows the army `army_id` (the panel's own).
func show_army(_army_id: int) -> void:
	pass


## Rebuilds the panel from the game (the panel's own).
func refresh() -> void:
	pass


## Sets each action button's verdict (the panel's own).
func _refresh_verdicts() -> void:
	pass


func _on_action_pressed(_action: String) -> void:
	pass


func _add_section(parent: VBoxContainer, text: String) -> void:
	parent.add_child(PanelKit.label(text, &"SectionHead"))


func _wrapped(text: String) -> Label:
	var lbl := PanelKit.label(text, &"Hint")
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


func _capital_first(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


func _action_button(text: String, action: String, kind: KitButton.Kind, icon: StringName) -> KitButton:
	var btn := KitButton.new()
	btn.kind = kind
	btn.text = text
	btn.icon_name = icon
	btn.focus_mode = Control.FOCUS_ALL
	btn.set_meta(&"action", action)
	TileFocus.mark(btn, action)
	btn.pressed.connect(_on_action_pressed.bind(action))
	if ACTION_KEYS.has(action):
		btn.hotkey_action = ACTION_KEYS[action]
		btn.show_key_cap = action == "continue_march"
	return btn


# --- several armies -------------------------------------------------------------------------------------------------

## The panel of the group `_group` (two or more armies, the main one first).
func _fill_group(game: Game) -> void:
	var tag := Session.player_tag()
	var plan := ArmyRegroup.merge_plan(game, tag, _group)
	cartouche_title = "%d armies" % _group.size()
	var box := body()
	box.add_child(_wrapped(ArmyGroupView.summary(game, _group)))
	_add_section(box, "Armies")
	ArmyGroupView.add_rows(box, ArmyGroupView.rows(game, tag, _group), _on_tick)
	_add_section(box, "Actions")
	_actions_box = VBoxContainer.new()
	box.add_child(_actions_box)
	var row := HFlowContainer.new()
	var companies := int(plan["companies"])
	var merge := _action_button("Merge" if companies == 0 else "Merge %d companies" % companies, "merge_group",
			KitButton.Kind.PRIMARY, &"merge")
	merge.tooltip_text = str(plan["text"])
	row.add_child(merge)
	var clear := _action_button("Clear selection", "clear_group", KitButton.Kind.SECONDARY, &"")
	clear.tooltip_text = CLEAR_TIP
	row.add_child(clear)
	_actions_box.add_child(row)
	_notice_label = PanelKit.reason(_notice)
	_notice_label.visible = _notice != ""
	box.add_child(_notice_label)
	_refresh_verdicts()


## The "Armies here" ticks of an army that shares its hex with others of the player's (with a map to select on).
func _add_here(game: Game, box: VBoxContainer) -> void:
	var here: Array[Dictionary] = ArmyGroupView.rows(game, Session.player_tag(), PackedInt32Array([_army]))
	if here.size() < 2 or MapArmies.in_tree(self) == null:
		return
	_add_section(box, "Armies here")
	box.add_child(_wrapped("Tick armies to select several, then merge them."))
	ArmyGroupView.add_rows(box, here, _on_tick)


## The Split in half button, in the order block above the companies (it was at the foot of the list), for an army of two companies or more; its hover says what the halves will be.
func _add_split_half(row: HFlowContainer) -> void:
	var army := Armies.by_id(Session.game, _army)
	if army == null or army.units.size() < 2:
		return
	var half := _action_button("Split in half", "split_half", KitButton.Kind.SECONDARY, &"split")
	half.tooltip_text = ArmyGroup.halves_text(Session.game, _army)
	row.add_child(half)


## The verdict of Split in half, Merge (the group) or Clear selection.
func _group_verdict(action: String) -> Dictionary:
	match action:
		"split_half":
			var why := ArmyHalves.split_reason(Session.game, _army, Session.player_tag())
			return {"ok": why == "", "reason": why}
		"merge_group":
			return ArmyRegroup.merge_plan(Session.game, Session.player_tag(), _group)
	return {"ok": true, "reason": ""}


## A press of Merge, Split in half or Clear selection.
func _group_pressed(action: String) -> void:
	var armies := MapArmies.in_tree(self)
	if action == "clear_group":
		if armies != null:
			armies.clear_army()
		else:
			_group = PackedInt32Array()
			_notice = ""
			visible = false
		return
	var focus := TileFocus.take(self)
	if armies != null:  # the map's own Merge and Split: its toast, its selection
		if action == "merge_group":
			armies.group().merge()
		else:
			armies.group().split()
		TileFocus.keep(self, focus)
		return
	var tag := Session.player_tag()
	var verdict := ArmyRegroup.merge_all(Session.game, tag, _group, Session.act) if action == "merge_group" \
			else ArmyRegroup.split_in_half(Session.game, tag, _army, Session.act)
	_notice = "" if bool(verdict["ok"]) else _capital_first(str(verdict["reason"]))
	if action == "merge_group" and bool(verdict["ok"]):
		show_army(int(verdict["army"]))
	refresh()
	TileFocus.keep(self, focus)


## A tick of the list: the army joins the map's selection or leaves it (the group's signal then rebuilds the panel).
func _on_tick(army_id: int, on: bool) -> void:
	var armies := MapArmies.in_tree(self)
	if armies != null and armies.group().has(army_id) != on:
		armies.group().toggle(army_id)


## The group of armies selected on the map changed (Events.army_group_changed): two or more show the group, one is a plain army.
func _on_group_changed(ids: PackedInt32Array) -> void:
	var group := ids if ids.size() >= 2 and ids[0] == _army else PackedInt32Array()
	if group == _group:
		return
	_group = group
	_notice = ""
	if visible:
		refresh()
