## The one table of player actions (docs/architecture/m1-build-spec.md section 8, m2-build-spec.md section 5.4):
## name -> [check, do]. Each is a static function of (game, args) returning {ok, reason}; `do` checks again and then
## acts. The UI and the AI change the game only through Game.act, which looks the pair up here.
##   build {hex, family, tag}   upgrade {hex, tag}   clear {hex, tag}   cancel_work {hex, tag}   choose_country {tag}
##   build_barracks {hex, tag}   (Works, recruitment-queue.md 4.2)
##   raise {hex, kind, count, tag} queues companies, withdraw {muster, tag} takes one back (Recruiting, recruitment-queue.md 5.5)
##   set_tax {level, tag}   split_army, merge_armies, disband (Military)
##   march {army, goal}   halt {army}   continue_march {army}   (Movement)
##   declare_war {target, tag}   (Wars, M7 B5)
##   make_peace {target, terms, tag}   (Wars, M7 B11)
##   storm {army, goal, tag}   (Movement, M7 B12)   set_standing {army, standing, tag}   (Military, M7 B12)
##   battle_day {hex, stance, tag} fights one round of the live battle, battle_auto {hex, tag} the rest (BattleLive, BB4);
##   while a battle is live they are the only actions Game allows.
## build, upgrade, clear and build_barracks begin a work (Works); the works phase puts the piece or the barracks.
class_name Actions
extends RefCounted

const NAMES: Array[String] = ["build", "upgrade", "clear", "cancel_work", "choose_country", "set_tax", "raise",
	"split_army", "merge_armies", "disband", "march", "halt", "continue_march", "declare_war", "make_peace", "storm",
	"set_standing", "build_barracks", "withdraw", "battle_day", "battle_auto"]

static var _test_pairs: Dictionary[String, Array] = {}


## [check, do] of an action as Callables, or an empty array for a name that is not an action.
static func pair_of(action: String) -> Array[Callable]:
	match action:
		"build":
			return [Works.build_check, Works.build]
		"upgrade":
			return [Works.upgrade_check, Works.upgrade]
		"clear":
			return [Works.clear_check, Works.clear]
		"cancel_work":
			return [Works.cancel_work_check, Works.cancel_work]
		"build_barracks":
			return [Works.barracks_check, Works.build_barracks]
		"choose_country":
			return [Countries.choose_check, Countries.choose]
		"set_tax":
			return [EconomySeason.set_tax_check, EconomySeason.set_tax]
		"raise":
			return [Recruiting.raise_check, Recruiting.raise]
		"withdraw":
			return [Recruiting.withdraw_check, Recruiting.withdraw]
		"split_army":
			return [Military.split_check, Military.split_army]
		"merge_armies":
			return [Military.merge_check, Military.merge_armies]
		"disband":
			return [Military.disband_check, Military.disband]
		"march":
			return [Movement.march_check, Movement.march]
		"halt":
			return [Movement.halt_check, Movement.halt]
		"continue_march":
			return [Movement.continue_check, Movement.continue_march]
		"declare_war":
			return [Wars.declare_war_check, Wars.declare_war]
		"make_peace":
			return [Wars.make_peace_check, Wars.make_peace]
		"storm":
			return [Movement.storm_check, Movement.storm]
		"set_standing":
			return [Military.standing_check, Military.set_standing]
		"battle_day":
			return [BattleLive.day_check, BattleLive.battle_day]
		"battle_auto":
			return [BattleLive.auto_check, BattleLive.battle_auto]
	if _test_pairs.has(action):
		var raw: Array = _test_pairs[action]
		var typed: Array[Callable] = [raw[0] as Callable, raw[1] as Callable]
		return typed
	return []


## Registers a temporary stub action for OWNS / refusal tests.
static func register_test_action(action: String, check_fn: Callable, do_fn: Callable) -> void:
	_test_pairs[action] = [check_fn, do_fn]


## Clears all temporary stub actions registered by tests.
static func clear_test_actions() -> void:
	_test_pairs.clear()
