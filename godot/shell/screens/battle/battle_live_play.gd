## The live battle in the battle window (battle board build plan 0, BB9 and BB9b): which battle is being fought there,
## its model, the actions the footer sends through Session (battle_day, with or without the withdrawal, and battle_auto),
## what the rules say to a withdrawal now, and the question Esc and the close button put. It shows nothing itself and holds
## no rule: the window asks it and draws what it answers.
class_name BattleLivePlay
extends RefCounted

const WITHDRAW := "withdraw"
const ASK_TITLE := "Fight the rest automatically?"
const ASK_STAY := "The battle must be decided before you go back to the map."
const ASK_MENU := "The menu, to load or to quit, opens with %s."

## True while the window shows a live battle: one not decided yet.
var on := false
## The hex of the battle opened last.
var hex := Army.NO_HEX

## The game that battle belongs to: another game's battle on the same hex is not it.
var _game: Game = null
var _ask: Confirm = null


## The live battle's model now (BattleWindowView.of_live); {} with none the viewer may read.
static func model() -> Dictionary:
	var game := Session.game
	return BattleWindowView.of_live(game, Session.player_tag()) if game != null else {}


## Takes the live battle on: its model, or {} (nothing changed) with none.
func open() -> Dictionary:
	var view := model()
	if view.is_empty():
		return view
	on = true
	hex = view["hex"] as Vector2i
	_game = Session.game
	return view


## The model of the battle taken on, {} when it is no longer the live one (ended elsewhere, or its game is gone).
func read() -> Dictionary:
	var view := model() if Session.game == _game else {}
	return view if view.is_empty() or view["hex"] == hex else {}


## Fights one round, with the withdrawal or without, and with the plan the player chose ("" for the last plan stands):
## the rules' {ok, reason, day, ended, record}.
func fight(withdraw: bool, plan: String = "") -> Dictionary:
	var args := {"hex": hex}
	if withdraw:
		args["stance"] = WITHDRAW
	if plan != "":
		args["plan"] = plan
	return Session.act("battle_day", args)


## Fights every round left: the rules' verdict, as `fight`'s.
func fight_rest() -> Dictionary:
	return Session.act("battle_auto", {"hex": hex})


## What the rules say to a withdrawal now, the reason as a sentence.
func withdraw_verdict() -> Dictionary:
	var verdict := Session.check("battle_day", {"hex": hex, "stance": WITHDRAW})
	var reason := str(verdict.get("reason", ""))
	return {"ok": bool(verdict.get("ok", false)), "reason": sentence(reason)}


## A rule's reason as a sentence, "" for none.
static func sentence(reason: String) -> String:
	return BattleView.sentence(reason) + "." if reason != "" else ""


## The question while it is up, else null.
func question() -> Confirm:
	return _ask if _ask != null and is_instance_valid(_ask) and not _ask.is_queued_for_deletion() else null


## Takes the question away unanswered: its battle ended without it.
func drop_question(ctx: ShellContext) -> void:
	var up := question()
	_ask = null
	if up != null and ctx != null and ctx.stack != null and ctx.stack.has_method(&"remove"):
		ctx.stack.call(&"remove", up)
		up.queue_free()


## Puts "Fight the rest automatically?" on the stack; `yes` is called for Yes. No, and Esc, go back to the window.
## Nothing while it is up already, or with no stack.
func ask(ctx: ShellContext, yes: Callable) -> void:
	if question() != null or ctx == null or ctx.stack == null or not ctx.stack.has_method(&"push"):
		return
	var keys := "+".join(Bindings.key_caps_for(&"app_menu"))
	_ask = Confirm.make({"title": ASK_TITLE, "lines": [ASK_STAY, ASK_MENU % keys], "confirm_label": "Yes",
		"cancel_label": "No", "on_result": func(accepted: bool) -> void:
			if accepted:
				yes.call()})
	if _ask != null:
		# The pause menu (M) and the question about quitting (the window's close) may come over it.
		_ask.menu_over = true
		ctx.stack.call(&"push", _ask)
