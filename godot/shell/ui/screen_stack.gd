## Manages the active stack of Screen nodes, focus history, Esc back-navigation,
## and the single modal shade ColorRect placed directly beneath the topmost MODAL screen
## (docs/architecture/ui-and-controls-spec.md section 3.2; ui-style-and-feedback-spec.md section 4.11).
## A saved focus comes back as it was: one a mouse click left unseen stays unseen (a shown one would take Space and Enter
## from the map, task RQ11). Where the saved control was rebuilt while the screen was up and its focus was a keyboard's, the
## window that held it is asked for the focus (`take_back_focus(key)`, the tile window).
## Only the top screen takes the focus (_sync_reach): a screen beneath it, under a modal and under an overlay alike, can
## be given none and no key walks into it, so Space and Enter never press its buttons. The mouse still does, and the focus
## comes back as above when the screen is on top again.
class_name ScreenStack
extends Control

signal changed

## The method of a window that can focus a control anew by its focus key after a screen closes.
const TAKE_BACK := &"take_back_focus"

var ctx: ShellContext = null

var _screens: Array[Screen] = []
var _focus_owners: Array[Control] = []
## For each saved owner (the same place in _focus_owners): [whether its focus showed, the window to ask when it is gone
## (or null), its focus key].
var _focus_notes: Array[Array] = []
var _finished_callables: Dictionary[int, Callable] = {}
var _shade: ColorRect = null


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_shade()


## Stores the ShellContext passed to each pushed screen and registers this stack on context.stack.
func setup(context: ShellContext) -> void:
	ctx = context
	if ctx != null:
		ctx.stack = self


## Pushes a Screen onto the top of the stack, sets it up, syncs the modal shade, calls on_enter(),
## runs Motion.enter() for non-OPAQUE screens, grabs default_focus, and emits changed.
func push(screen: Screen) -> void:
	if screen == null or _screens.has(screen):
		return
	var prev_focus := _current_focus_owner()
	_screens.append(screen)
	_focus_owners.append(prev_focus)
	_focus_notes.append(_note_of(prev_focus))
	_mount_screen(screen)


## Pops the topmost Screen, calls on_exit(), restores saved focus, and returns it.
## Caller owns the returned Screen and is responsible for freeing or reusing it.
func pop() -> Screen:
	if _screens.is_empty():
		return null
	var top_screen := _screens[_screens.size() - 1]
	_detach_at(_screens.size() - 1, true)
	return top_screen


## Removes a specific Screen from the stack, calling on_exit() and restoring focus if it was top.
## Caller owns the removed Screen and is responsible for freeing or reusing it.
func remove(screen: Screen) -> void:
	if screen == null:
		return
	var idx := _screens.find(screen)
	if idx == -1:
		return
	var was_top := idx == _screens.size() - 1
	_detach_at(idx, was_top)


## Replaces the topmost Screen with `screen` (or pushes if empty), freeing the replaced screen
## and emitting `changed` once. Preserves the focus owner saved beneath the replaced screen.
func replace(screen: Screen) -> void:
	if screen == null:
		return
	if _screens.is_empty():
		push(screen)
		return
	if _screens.has(screen):
		return
	var top_idx := _screens.size() - 1
	var old_screen := _screens[top_idx]
	var inherited_focus: Control = _live(_focus_owners[top_idx])
	var inherited_note: Array = _focus_notes[top_idx]
	_disconnect_finished(old_screen)
	_screens.remove_at(top_idx)
	_focus_owners.remove_at(top_idx)
	_focus_notes.remove_at(top_idx)
	if is_instance_valid(old_screen):
		old_screen.on_exit()
		if old_screen.get_parent() == self:
			remove_child(old_screen)
		_free_reach(old_screen)
		old_screen.queue_free()

	_screens.append(screen)
	_focus_owners.append(inherited_focus)
	_focus_notes.append(inherited_note)
	_mount_screen(screen)


## Pops and frees every Screen on the stack, hides the shade, restores bottom focus, and emits changed.
func clear() -> void:
	if _screens.is_empty():
		_sync_shade()
		return
	var base_focus: Variant = _focus_owners[0]
	var base_note: Array = _focus_notes[0]
	for i: int in range(_screens.size() - 1, -1, -1):
		var s := _screens[i]
		_disconnect_finished(s)
		if is_instance_valid(s):
			s.on_exit()
			if s.get_parent() == self:
				remove_child(s)
			_free_reach(s)
			s.queue_free()
	_screens.clear()
	_focus_owners.clear()
	_focus_notes.clear()
	_sync_shade()
	_restore_focus(base_focus, base_note)
	changed.emit()


## Returns the topmost Screen, or null when empty.
func top() -> Screen:
	if _screens.is_empty():
		return null
	return _screens[_screens.size() - 1]


## Returns the number of screens currently on the stack.
func count() -> int:
	return _screens.size()


## Returns true if any screen on the stack has `screen_id == id`.
func has_screen(id: StringName) -> bool:
	for s: Screen in _screens:
		if is_instance_valid(s) and s.screen_id == id:
			return true
	return false


## Returns true when any MODAL or OPAQUE screen is on the stack (pauses the world tree).
func wants_pause() -> bool:
	for s: Screen in _screens:
		if is_instance_valid(s) and (s.kind == Screen.Kind.MODAL or s.kind == Screen.Kind.OPAQUE):
			return true
	return false


## Returns true when any OPAQUE screen is on the stack (hides the world and HUD).
func hides_world() -> bool:
	for s: Screen in _screens:
		if is_instance_valid(s) and s.kind == Screen.Kind.OPAQUE:
			return true
	return false


## Routes Esc to the topmost Screen. Returns false when empty; otherwise asks top().back(),
## popping and freeing top() if back() returns false.
func back() -> bool:
	var current := top()
	if current == null:
		return false
	if current.back():
		return true
	var popped := pop()
	if popped != null:
		popped.queue_free()
	return true


func _ensure_shade() -> ColorRect:
	if _shade == null:
		_shade = ColorRect.new()
		_shade.name = &"ModalShade"
		_shade.color = Tokens.SHADE
		_shade.mouse_filter = Control.MOUSE_FILTER_STOP
		_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_shade.visible = false
		add_child(_shade)
	return _shade


func _mount_screen(screen: Screen) -> void:
	_connect_finished(screen)
	screen.setup(ctx)
	add_child(screen)
	_sync_reach()
	_sync_shade()
	screen.on_enter()
	if not is_instance_valid(screen) or not _screens.has(screen):
		return
	if screen.kind != Screen.Kind.OPAQUE:
		var target := screen.motion_target()
		if target != null:
			Motion.enter(target, _reduce_motion())
	_grab_default_focus(screen)
	changed.emit()


func _sync_shade() -> void:
	var shade := _ensure_shade()
	var top_modal: Screen = null
	for i: int in range(_screens.size() - 1, -1, -1):
		var candidate := _screens[i]
		if is_instance_valid(candidate) and candidate.kind == Screen.Kind.MODAL:
			top_modal = candidate
			break
	if top_modal == null:
		shade.visible = false
		if shade.get_index() != 0:
			move_child(shade, 0)
		return
	shade.visible = true
	var modal_idx := top_modal.get_index()
	var shade_idx := shade.get_index()
	if shade_idx < modal_idx:
		if shade_idx != modal_idx - 1:
			move_child(shade, modal_idx - 1)
	elif shade_idx > modal_idx:
		move_child(shade, modal_idx)


func _detach_at(idx: int, restore_focus: bool) -> void:
	var screen := _screens[idx]
	var saved_raw: Variant = _focus_owners[idx]
	var saved_focus: Control = _live(saved_raw)
	var saved_freed := typeof(saved_raw) == TYPE_OBJECT and not is_instance_valid(saved_raw)
	_disconnect_finished(screen)
	if not restore_focus and idx + 1 < _focus_owners.size():
		var next_focus := _focus_owners[idx + 1]
		if (
			next_focus == null
			or not is_instance_valid(next_focus)
			or next_focus == screen
			or (is_instance_valid(screen) and screen.is_ancestor_of(next_focus))
		):
			if not saved_freed:  # a freed focus owner is not handed on (a typed Array refuses it)
				_focus_owners[idx + 1] = saved_focus
			_focus_notes[idx + 1] = _focus_notes[idx]
	var note: Array = _focus_notes[idx]
	_screens.remove_at(idx)
	_focus_owners.remove_at(idx)
	_focus_notes.remove_at(idx)
	if is_instance_valid(screen):
		screen.on_exit()
		if screen.get_parent() == self:
			remove_child(screen)
		_free_reach(screen)
	_sync_reach()
	_sync_shade()
	if restore_focus:
		_restore_focus(saved_focus, note)
	var left := _screens.size()
	changed.emit()
	# The HUD an opaque screen hid shows again only now (the App answers `changed`): its control takes the focus after all.
	if restore_focus and _screens.size() == left and is_inside_tree() and get_viewport().gui_get_focus_owner() == null:
		_restore_focus(saved_raw, note)


## The top screen can take the focus; no screen beneath it can (a control of it that holds the focus lets it go).
func _sync_reach() -> void:
	for i: int in _screens.size():
		var screen := _screens[i]
		if is_instance_valid(screen):
			screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if i == _screens.size() - 1 \
				else Control.FOCUS_BEHAVIOR_DISABLED


## A screen that left the stack is as it came (the study is kept and pushed again).
func _free_reach(screen: Screen) -> void:
	screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED


func _connect_finished(screen: Screen) -> void:
	var key := screen.get_instance_id()
	if _finished_callables.has(key):
		return
	var cb := _on_screen_finished.bind(screen)
	_finished_callables[key] = cb
	if not screen.finished.is_connected(cb):
		screen.finished.connect(cb)


func _disconnect_finished(screen: Screen) -> void:
	if not is_instance_valid(screen):
		return
	var key := screen.get_instance_id()
	if not _finished_callables.has(key):
		return
	var cb: Callable = _finished_callables[key]
	_finished_callables.erase(key)
	if screen.finished.is_connected(cb):
		screen.finished.disconnect(cb)


func _on_screen_finished(_result: StringName, screen: Screen) -> void:
	if not is_instance_valid(screen):
		return
	remove(screen)
	screen.queue_free()


## A stored focus owner as a typed entry: null when the Control was freed since it was saved (a typed Array refuses a freed
## instance; the monkey's stack of screens reached it after a card was freed on the way out).
func _live(saved: Variant) -> Control:
	return saved as Control if is_instance_valid(saved) else null


func _current_focus_owner() -> Control:
	var vp := get_viewport()
	if vp == null:
		return null
	var owner := vp.gui_get_focus_owner()
	if owner == null or not is_instance_valid(owner):
		return null
	return owner


## Nothing for a screen that pushed another over itself as it entered: that one has the focus.
func _grab_default_focus(screen: Screen) -> void:
	if screen.default_focus.is_empty() or screen != top():
		return
	var target := screen.get_node_or_null(screen.default_focus) as Control
	if target != null and _takes_focus(target):
		target.grab_focus()


static func _takes_focus(control: Control) -> bool:
	return control.is_inside_tree() and control.is_visible_in_tree() \
		and control.get_focus_mode_with_override() != Control.FOCUS_NONE


## The note kept beside a saved focus owner: whether its focus shows now (a keyboard's), the nearest ancestor that can take
## the focus back (TAKE_BACK, or null) and the control's focus key.
func _note_of(control: Control) -> Array:
	if control == null:
		return [false, null, ""]
	var home: Node = control.get_parent()
	while home != null and not home.has_method(TAKE_BACK):
		home = home.get_parent()
	return [control.has_focus(true), home, str(control.get_meta(TileFocus.KEY, ""))]


## Gives the focus back to the saved control, shown only if it showed (`note`, _note_of). Where the control is gone and its
## focus was a shown one, its window is asked for it. `target` is a Variant on purpose: the control saved when a screen
## opened may have been freed since (a list row rebuilt while a Confirm was up), and a typed Control parameter errors before
## the validity check can run.
func _restore_focus(target: Variant, note: Array) -> void:
	var ctrl := target as Control if is_instance_valid(target) else null
	if ctrl != null and _takes_focus(ctrl):
		ctrl.grab_focus(not bool(note[0]))
		return
	if bool(note[0]) and is_instance_valid(note[1]) and (note[1] as Node).is_inside_tree():
		(note[1] as Node).call(TAKE_BACK, str(note[2]))


func _reduce_motion() -> bool:
	if ctx != null and ctx.settings != null:
		return bool(ctx.settings.get_value("accessibility/reduce_motion"))
	return false
