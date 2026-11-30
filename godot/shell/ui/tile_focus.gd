## Keeps the keyboard focus on its control while a window draws itself anew (task RQ11: a press of the stepper rebuilds the
## tile window and the Raise companies window, and the next press must not need the mouse; issue 503: the army and country
## panels and the battle dock the same). A control carries a focus key; `take` reads the focused one's before the rebuild,
## `give` focuses the control with that key (or the first of its fall backs) afterwards. Only a focus the player sees is
## kept (a keyboard's): a mouse click leaves none behind, so no hover card stays up once the pointer has left.
class_name TileFocus
extends RefCounted

const KEY := &"focus_key"
const FALLBACKS := &"focus_next"
## A window's close button: the keyboard's last resort.
const CLOSE := "close"


## Marks `control` with its key, and the keys to try when no control has it after a rebuild (in order).
static func mark(control: Control, key: String, fallbacks: Array = []) -> void:
	control.set_meta(KEY, key)
	if not fallbacks.is_empty():
		control.set_meta(FALLBACKS, fallbacks)


## The keys to look for after a rebuild of `root`: the focused control's own ("" for one with no key) and its fall backs;
## [] when no control under `root` has a focus that shows.
static func take(root: Node) -> Array:
	if root == null or not root.is_inside_tree():
		return []
	var owner := root.get_viewport().gui_get_focus_owner()
	if owner == null or not root.is_ancestor_of(owner) or not owner.has_focus(true):
		return []
	var keys: Array = [str(owner.get_meta(KEY, ""))]
	keys.append_array(owner.get_meta(FALLBACKS, []) as Array)
	return keys


## Focuses the first shown control under `root` that carries one of `keys` (an empty key finds nothing), unless something
## else has the focus by now. True when a control was focused.
static func give(root: Node, keys: Array) -> bool:
	if keys.is_empty() or root == null or not root.is_inside_tree() or root.get_viewport().gui_get_focus_owner() != null:
		return false
	for key: Variant in keys:
		var control := find(root, str(key)) if str(key) != "" else null
		if control != null:
			control.grab_focus()
			return true
	return false


## After a rebuild of `root`: gives the focus back to the first of `keys` (take's) still shown, else to the close button.
## Nothing with no keys, and a window that has gone takes none: its focus goes with it and Enter is the map's again.
static func keep(root: Node, keys: Array) -> void:
	if not keys.is_empty():
		give(root, keys + [CLOSE])


## A keyboard's focus for the tile window, given to the first of `keys` still shown, else to the button of the open tab
## `tab`, else to the close button: it is never silently lost, which would give the next Enter back to the map (it ends
## the season). Nothing with no keys.
static func give_back(root: Node, keys: Array, tab: StringName) -> void:
	if not keys.is_empty():
		give(root, keys + ["tab:%s" % tab, CLOSE])


## Where the keyboard opened a tab from a control that went with the old one: focuses the hammer of the barracks' tile among
## the new tab's `rows`, else `fallback` (the tab's button); nothing when something has the focus.
static func on_barracks(root: Control, rows: Array[BuildingRow], fallback: Button) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree() or root.get_viewport().gui_get_focus_owner() != null:
		return
	for row: BuildingRow in rows:
		var option: Dictionary = row.data().get("option", {}) if is_instance_valid(row) else {}
		if option.get("action", &"") == Works.BARRACKS and row.hammer() != null and row.hammer().is_visible_in_tree():
			row.hammer().grab_focus()
			return
	if is_instance_valid(fallback) and fallback.is_visible_in_tree():
		fallback.grab_focus()


## The shown control under `root` that carries `key`, or null.
static func find(root: Node, key: String) -> Control:
	for child: Node in root.get_children():
		var control := child as Control
		if control != null and str(control.get_meta(KEY, "")) == key and control.is_visible_in_tree():
			return control
		var inner := find(child, key)
		if inner != null:
			return inner
	return null
