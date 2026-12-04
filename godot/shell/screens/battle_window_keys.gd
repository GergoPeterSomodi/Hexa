## Where the battle window's keys and focus belong (battle board build plan 0, BB24 and BB25): the window's keys are its own
## while a battle is shown, the window is in front of the others, and no text field has the cursor; the default focus is
## the footer's button the window's state asks for. Static: it holds nothing and decides nothing about the battle.
class_name BattleWindowKeys
extends RefCounted


## True while the window is in front: visible, and not under another screen on the stack (none is over it).
static func in_front(win: Screen) -> bool:
	if not win.is_visible_in_tree():
		return false
	var stack_ctx := win.ctx
	if stack_ctx != null and stack_ctx.stack != null and stack_ctx.stack.has_method(&"top"):
		return stack_ctx.stack.call(&"top") == win
	return true


## The window's keys are its own while a battle is shown (`showing`) and it is in front, and no text field (the developer
## console's) has the cursor.
static func owns_keys(win: Screen, showing: bool) -> bool:
	if not showing or not in_front(win):
		return false
	var focused := win.get_viewport().gui_get_focus_owner()
	return not (focused is LineEdit or focused is TextEdit)


## Sets the window's default focus on `target` (no-op outside the tree).
static func set_default(win: Screen, target: Control) -> void:
	if not win.is_inside_tree():
		return
	win.default_focus = win.get_path_to(target)


## Takes the focus to the window's default focus, when that is visible and the window is in front.
static func take_default(win: Screen) -> void:
	if not win.is_inside_tree():
		return
	var target := win.get_node_or_null(win.default_focus) as Control
	if target != null and target.is_visible_in_tree() and in_front(win):
		target.grab_focus()
