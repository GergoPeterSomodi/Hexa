## Several armies selected at once, and the two things to do with them (the owner's Merge and Split in half). A child of MapArmies:
## MapArmies keeps the main army (the first selected, the one its panel, route and order cursor follow); this node keeps the others
## of the group (`extras`). Shift+click or Ctrl+click on one of your tokens adds its army or takes it off, a Shift+drag box takes
## every army of yours whose token it holds, and the Army panel's ticks do the same through toggle(). Only your own armies are
## ever in the group; one that dies, merges away or leaves your sight leaves it at once (keep_valid). The group is a selection and
## nothing more: it is not saved, and a plain selection (a click, Tab, a report line) ends it.
## Merge and Split in half go through ArmyRegroup with Session.act as the door, so each step is logged, counted as an unsaved
## action and replays. While a group is selected the march, halt, continue and storm orders refuse with one hint instead of
## guessing which army is meant (refuses_orders).
class_name ArmyGroup
extends Node

const HINT := "Several armies are selected: merge them or select one."
const MERGE_ONE := "Select two or more armies to merge them (Shift+click adds one)."
const SPLIT_GROUP := "Several armies are selected: select one army to split it."
const SELECT_FIRST := "Select an army first."
const BOX_LAYER := 5

var _armies: MapArmies = null
var _scene: MapScene = null
var _extra := PackedInt32Array()
var _box: ArmyBox = null


## Wires the group to the map's input (the click, the box and the two keys) and makes the canvas layer of the box.
func setup(armies: Node, scene: MapScene) -> void:
	_armies = armies as MapArmies
	_scene = scene
	name = &"ArmyGroup"
	var layer := CanvasLayer.new()
	layer.layer = BOX_LAYER
	add_child(layer)
	_box = ArmyBox.new()
	layer.add_child(_box)
	var input := scene.map_input()
	input.unit_toggled.connect(_on_unit_toggled)
	input.box_changed.connect(_on_box_changed)
	input.box_requested.connect(_on_box_requested)
	input.army_merge_requested.connect(merge)
	input.army_split_requested.connect(split)


## The selection box on screen (ArmyBox), for the tests.
func box() -> ArmyBox:
	return _box


## The selected armies, the main one first; empty with nothing selected.
func ids() -> PackedInt32Array:
	var out := PackedInt32Array()
	var main := _armies.selected_army()
	if main >= 0:
		out.append(main)
		out.append_array(_extra)
	return out


## True with two or more armies selected.
func is_group() -> bool:
	return not _extra.is_empty()


## True when the army is selected, as the main one or in the group.
func has(army_id: int) -> bool:
	return army_id >= 0 and (army_id == _armies.selected_army() or _extra.has(army_id))


## Takes one army of yours into the selection, or out of it (Shift+click, Ctrl+click, a tick). With nothing selected it is a plain
## selection. Taking the main army out hands the main place to the next one; taking out the last one clears the selection.
## False for an army that is not yours.
func toggle(army_id: int) -> bool:
	if not _owns(army_id):
		return false
	var main := _armies.selected_army()
	if main < 0:
		return _armies.select_army(army_id)
	if army_id == main:
		if _extra.is_empty():
			_armies.clear_army()
			return true
		return set_ids(_extra)
	var at := _extra.find(army_id)
	if at >= 0:
		_extra.remove_at(at)
	else:
		_extra.append(army_id)
	_changed()
	return true


## Selects exactly these armies of yours (the first is the main one); the ones that are not yours are left out. False, with the
## selection as it was, when none of them is yours.
func set_ids(wanted: PackedInt32Array) -> bool:
	var clean := PackedInt32Array()
	for id: int in wanted:
		if _owns(id) and not clean.has(id):
			clean.append(id)
	if clean.is_empty():
		return false
	_armies.select_army(clean[0])  # a plain selection: the group is empty now
	clean.remove_at(0)
	_extra = clean
	if not _extra.is_empty():
		_changed()
	return true


## MapArmies selected or let go of an army by itself: the group ends (the main army's signals already say so).
func forget() -> void:
	if _extra.is_empty():
		return
	_extra = PackedInt32Array()
	Events.army_group_changed.emit(ids())


## Drops the armies that are gone or no longer yours from the selection (MapArmies calls it on every sync and frame). When the main
## army is gone the next one takes its place. False when nothing is selected after it.
func keep_valid() -> bool:
	var main := _armies.selected_army()
	if main < 0:
		return false
	var keep := PackedInt32Array()
	for id: int in _extra:
		if _owns(id):
			keep.append(id)
	if not _owns(main):
		if keep.is_empty():
			_armies.clear_army()
			return false
		var heir := keep[0]
		keep.remove_at(0)
		_extra = PackedInt32Array()
		_armies.select_army(heir)
		_extra = keep
		if not keep.is_empty():
			_changed()
		return true
	if keep.size() != _extra.size():
		_extra = keep
		_changed()
	return true


## The order a march, a halt, Continue or a storm would give: with a group selected it is refused once, with the hint (and the
## caller stops). False with one army or none selected.
func refuses_orders() -> bool:
	if not is_group():
		return false
	_scene.refused.emit(HINT)
	return true


## The plan of merging the selected armies (ArmyRegroup.merge_plan): {ok, reason, text, ...}; a single army gets the "select two"
## reason.
func merge_plan() -> Dictionary:
	var plan := ArmyRegroup.merge_plan(Session.game, Session.player_tag(), ids())
	if not bool(plan["ok"]) and not is_group():
		plan["reason"] = MERGE_ONE
	return plan


## Merges the selected armies into the first one: they join it (the army that has the most companies is not chosen for the
## player: the first selected is the main one). The merged army is selected alone and a toast says so; a refusal is a toast and
## changes nothing. False when nothing was merged.
func merge() -> bool:
	if _blocked():
		return false
	var wanted := ids()
	var plan := merge_plan()
	if not bool(plan["ok"]):
		_scene.refused.emit(_capital(str(plan["reason"])))
		return false
	var verdict := ArmyRegroup.merge_all(Session.game, Session.player_tag(), wanted, Session.act)
	_armies.sync()
	var into := int(verdict["army"])
	if into >= 0:
		set_ids(PackedInt32Array([into]))  # whatever joined, the merged army stands alone
	if not bool(verdict["ok"]):
		_scene.refused.emit(_capital(str(verdict["reason"])))
		return false
	_armies.said.emit("Merged %d armies into the %s: %s." % [wanted.size(), _name_of(into), str(plan["text"])],
			MapArmies.TOAST_TONE)
	return true


## The reason the selected army cannot be split in half now ("" when it can): no army, several armies, or ArmyHalves.split_reason.
func split_reason() -> String:
	var main := _armies.selected_army()
	if main < 0:
		return SELECT_FIRST
	if is_group():
		return SPLIT_GROUP
	var why := ArmyHalves.split_reason(Session.game, main, Session.player_tag())
	return _capital(why) if why != "" else ""


## Splits the selected army in half by unit kind (ArmyRegroup.split_in_half); the army stays selected and a toast says what the
## new army is. A refusal is a toast. False when nothing was split.
func split() -> bool:
	if _blocked():
		return false
	var why := split_reason()
	if why != "":
		_scene.refused.emit(why)
		return false
	var main := _armies.selected_army()
	var before := _name_of(main)
	var verdict := ArmyRegroup.split_in_half(Session.game, Session.player_tag(), main, Session.act)
	_armies.sync()
	if not bool(verdict["ok"]):
		_scene.refused.emit(_capital(str(verdict["reason"])))
		return false
	_armies.select_army(main)
	var born := Armies.by_id(Session.game, int(verdict["army"]))
	var count := born.units.size() if born != null else 0
	_armies.said.emit("Split the %s in half: the new %s has %s." % [before, _name_of(int(verdict["army"])),
			Words.plural(count, "company", "companies")], MapArmies.TOAST_TONE)
	return true


## What the halves of army `army_id` would be, for the Split in half button's tooltip: "2 pikemen, 1 knights each" when both
## halves hold the same kinds, else "New army: ... Stays: ...". "" for an army that cannot be split.
static func halves_text(game: Game, army_id: int) -> String:
	var army := Armies.by_id(game, army_id) if game != null and game.armies != null else null
	var going := ArmyHalves.half_of(game, army_id)
	if army == null or going.is_empty():
		return ""
	var take := {}
	var stay := {}
	for u: Unit in army.units:
		var side := take if going.has(u.id) else stay
		side[u.kind] = int(side.get(u.kind, 0)) + 1
	var new_words := _kinds_text(game, take)
	var old_words := _kinds_text(game, stay)
	if new_words == old_words:
		return "%s each" % new_words
	return "New army: %s. Stays: %s." % [new_words, old_words]


## "2 pikemen, 1 knights": the counts of `by_kind` (kind -> companies) in the kinds' order.
static func _kinds_text(game: Game, by_kind: Dictionary) -> String:
	var kinds: Array = by_kind.keys()
	kinds.sort()
	var parts: Array[String] = []
	for kind: int in kinds:
		var ud := Military.unit_def(game, kind)
		parts.append("%d %s" % [int(by_kind[kind]), ud.name.to_lower() if ud != null else "companies"])
	return ", ".join(parts)


## The first of `stacked` not selected yet; the last one when all are in (so the click lets it go).
func _next_to_add(stacked: PackedInt32Array) -> int:
	for id: int in stacked:
		if not has(id):
			return id
	return stacked[stacked.size() - 1]


func _on_unit_toggled(screen: Vector2) -> void:
	var token := _armies.tokens().own_token_at(screen)
	if token == null or token.armies.is_empty():
		return
	# A stack is one token: each click takes its first army that is not selected yet; once all are in, a click lets the last go.
	toggle(_next_to_add(token.armies))


func _on_box_changed(rect: Rect2) -> void:
	_box.set_colours(_armies.highlight().colour("MAP_SELECT"), _armies.highlight().colour("MAP_HEX_EDGE"))
	_box.set_box(rect)


## The box was let go: the armies of yours whose tokens stand in it are selected (by id, the lowest first). A box with none in it
## changes nothing.
func _on_box_requested(rect: Rect2) -> void:
	_box.set_box(Rect2())
	set_ids(armies_in(rect))


## The armies of yours whose tokens have their click point (25 px above the foot, where a click lands) inside `rect` (viewport
## pixels), lowest id first. Tokens that are hidden or foreign are never counted.
func armies_in(rect: Rect2) -> PackedInt32Array:
	var found: Array[int] = []
	var viewer := Session.player_tag()
	for node: ArmyToken in _armies.tokens().tokens():
		if not node.visible or node.tag != viewer:
			continue
		if rect.has_point(node.get_global_transform_with_canvas() * Vector2(0.0, -25.0)):
			for id: int in node.armies:
				if not found.has(id):
					found.append(id)
	found.sort()
	return PackedInt32Array(found)


## The selection changed: the rings, the marks of the main army and everyone who listens are told.
func _changed() -> void:
	_armies.tokens().set_selected(_armies.selected_army(), _extra)
	_armies.refresh_marks()
	Events.army_group_changed.emit(ids())


## True while the movement replay runs (its line is said): no merge or split then, as no order.
func _blocked() -> bool:
	if _armies.orders_blocked.is_valid() and bool(_armies.orders_blocked.call()):
		_armies.said.emit(MapArmies.REPLAY_BLOCKED, MapArmies.TOAST_TONE)
		return true
	return false


func _owns(army_id: int) -> bool:
	var game := Session.game
	if game == null:
		return false
	var army := Armies.by_id(game, army_id)  # cheap: this runs for every selected army each frame
	return army != null and army.tag == Session.player_tag()


func _name_of(army_id: int) -> String:
	return str(ArmyView.panel(Session.game, Session.player_tag(), army_id).get("name", "army"))


static func _capital(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)
