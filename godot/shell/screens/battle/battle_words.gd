## What the battle window's tiles, signs and numbers say when pointed at: hover cards ({title, subtitle, lines:
## [[text, tone]]}, a TileHoverCard's) made from BattleWindowView's model alone. Static; reads no game.
@warning_ignore_start("integer_division")
class_name BattleWords
extends RefCounted

const GOOD := &"good"
const BAD := &"bad"
const WARN := &"warn"
const PLAIN := &"plain"
## The percent sign after a number, joined by a space that does not break.
const SHARE_SIGN := "\u00a0%"


## A card: a title, a subtitle and lines of words, each a string or [text, tone].
static func card(title: String, lines: Array = [], subtitle: String = "") -> Dictionary:
	var out: Array = []
	for line: Variant in lines:
		out.append(line if line is Array else [str(line), PLAIN])
	return {"title": title, "subtitle": subtitle, "lines": out}


## A side's name as it starts a line.
static func name_of(side: Dictionary) -> String:
	return BattleView.sentence(str(side.get("name", "")))


## "You · defender", "Attacker".
static func role_of(side: Dictionary) -> String:
	var role := str(side.get("role", ""))
	return "You · %s" % role if bool(side.get("is_viewer", false)) else role.capitalize()


## A tile's or a slot's card, from the view's hover lines: the first is the title, a muted one the subtitle. A company's
## card ends with what its two bars are.
static func of_tile(tile: Dictionary) -> Dictionary:
	var title := ""
	var subtitle := ""
	var lines: Array = []
	for raw: Variant in tile.get("hover", []) as Array:
		var line := raw as Dictionary
		var tone := StringName(str(line.get("tone", PLAIN)))
		if tone == &"title" and title == "":
			title = BattleView.sentence(str(line["text"]))
		elif tone == &"muted" and subtitle == "":
			subtitle = str(line["text"])
		else:
			lines.append([str(line["text"]), tone])
	if str(tile.get("state", "")) == String(BattleTiles.COMPANY):
		var bars := "Upper bar: men. Lower bar: morale."
		if int(tile.get("full", 0)) <= 0:
			bars = "The bar shows their morale."
		elif StringName(str(tile.get("row", ""))) == BattleTiles.RAN:
			bars = ""
		if bars != "":
			lines.append([bars, PLAIN])
	return card(title, lines, subtitle)


static func of_side(side: Dictionary) -> Dictionary:
	var lines: Array = ["%s of %s still stand" % [Words.number(int(side["men"])), Words.men(int(side["start"]))]]
	var companies := int(side.get("companies", -1))
	if companies >= 0:
		var ran := int(side.get("ran_count", 0))
		lines.append("%s, %d ran" % [Words.plural(companies, "company", "companies"), ran])
	if str(side.get("stance_text", "")) != "":
		lines.append(str(side["stance_text"]))
	if bool(side.get("pulled_out", false)):
		lines.append(["Left the field: the last round was fought" if bool(side.get("left_at_cap", false)) 				else "Pulled out this round", WARN])
	return card(name_of(side), lines, role_of(side))


static func of_family(side: Dictionary, family: Dictionary) -> Dictionary:
	var lines: Array = ["%s in %s" % [Words.men(int(family["men"])),
		Words.plural(int(family["companies"]), "company", "companies")]]
	for kind: Dictionary in family.get("kinds", []):
		lines.append("%s: %s" % [str(kind["name"]), Words.men(int(kind["men"]))])
	lines.append(["Strong against %s" % str(family["strong_words"]), GOOD])
	lines.append(["Weak against %s" % str(family["weak_words"]), BAD])
	return card("%s: %s" % [name_of(side), str(family["name"])], lines)


static func of_morale(side: Dictionary, flee: int, line_up: bool) -> Dictionary:
	var lines: Array = []
	var front := int(side["front"])
	var before := int(side.get("front_before", front))
	if not line_up and before != front:
		lines.append("Before this round: %d %%" % roundi(before / 10.0))
	lines.append("The morale of the front line. Under %d %% (the red mark) the army flees." % roundi(flee / 10.0))
	return card("%s: morale %d %%" % [name_of(side), roundi(front / 10.0)], lines)


static func of_lost(side: Dictionary, line_up: bool) -> Dictionary:
	if line_up:
		return card("%s: men lost" % name_of(side), ["No one yet. Killed and wounded are counted together."])
	var now: Dictionary = side["round"]
	var all: Dictionary = side["total"]
	return card("%s: men lost" % name_of(side), [
		"This round: %s" % _losses(now), "The whole battle: %s" % _losses(all)])


## "40 killed, 31 wounded", and ", 12 captured" after a surrender.
static func _losses(losses: Dictionary) -> String:
	var out := "%s killed, %s wounded" % [Words.number(int(losses["killed"])), Words.number(int(losses["wounded"]))]
	if int(losses.get("captured", 0)) > 0:
		out += ", %s captured" % Words.number(int(losses["captured"]))
	return out


static func of_die(side: Dictionary) -> Dictionary:
	var die: Dictionary = side["die"]
	var words := "Each side rolls a die once a round."
	if int(die["roll"]) > 0:
		words = "Rolled %d of 6: its hits this round count %s." % [int(die["roll"]), str(die["text"])]
	return card("%s: the die" % name_of(side), [words])


## The round shown. `live_max` is the most rounds a battle fought now may last (0 for a kept battle, which is over).
static func of_round(day: int, days: int, line_up: bool, live_max: int = 0) -> Dictionary:
	if live_max > 0:
		var most := "A battle lasts at most %s." % Words.plural(live_max, "round", "rounds")
		if line_up:
			return card("The line-up", ["Both armies before round 1. %s" % most])
		return card("Round %d" % day, ["One round is one day of the fight. %s" % most])
	if line_up:
		return card("The line-up", ["Both armies before round 1. The battle took %s." % Words.plural(days, "round", "rounds")])
	return card("Round %d of %d" % [day, days], ["One round is one day of the fight."])


static func of_sign(side: Dictionary, entry: Dictionary) -> Dictionary:
	return card("%s: %s" % [name_of(side), str(entry["label"])], [str(entry["explanation"])])


## The ground chip: the front's width and what the ground does.
static func of_width(view: Dictionary) -> Dictionary:
	var width := int(view["width"])
	var lines: Array = ["A front of %d lanes: the two companies of a lane fight each other." % width]
	var ground: Dictionary = view.get("ground", {})
	for chip: Dictionary in ground.get("chips", []):
		lines.append("%s: helps the defender." % str(chip["text"]))
	if int(ground.get("lanes_open", width)) < width:
		lines.append("The ground is narrow: one lane is closed.")
	return card(str(ground.get("text", "%d lanes" % width)), lines)


static func of_centre(width: int, narrow: bool) -> Dictionary:
	var need := "one other lane" if narrow else "%d of its lanes" % ceili(width / 2.0)
	return card("The centre", ["With no one waiting, an army breaks when its centre, or %s, stands empty." % need])


## A row's label or the reserve strip.
static func of_row(row: StringName) -> Dictionary:
	match row:
		BattleCompanyTile.FRONT:
			return card("Front line", ["The two companies of a lane fight each other. With nobody in front, a company "
				+ "strikes the nearest enemy from the side."])
		BattleCompanyTile.BACK:
			return card("Back row", ["The next of the reserve, guns and shot first: they shoot from here, the others wait "
				+ "to step up."])
	return card("Reserve", ["Companies beyond the two rows wait here until a lane empties. Those who ran are greyed."])


## A wing's label: the field's lanes in three named groups (BattleLook.wing_lanes).
static func of_wing(wing: String) -> Dictionary:
	return card(wing, ["The lanes of this wing fight their own opposite numbers. A wing is a place on the field, not a "
		+ "separate fight."])


## A plan card's hover card (BattlePlans.card's dictionary): its name and key, its maths, and why a side cannot use it.
static func of_plan(plan: Dictionary) -> Dictionary:
	var lines: Array = [str(plan["maths"])]
	if not bool(plan.get("usable", true)):
		lines.append([str(plan["reason"]), WARN])
	return card(str(plan["name"]), lines, "Key %d" % int(plan["key"]))


## A button's card. `live` for a battle fought now: its footer decides the battle instead of showing it.
static func of_button(id: StringName, next: int, live: bool = false) -> Dictionary:
	if live:
		match id:
			&"fight":
				return card("Fight round %d" % next, ["Fights the next round of the battle. Enter does the same."])
			&"auto":
				return card("Auto", ["Fights every round left at once. It never pulls your army out.",
					"%s does the same." % _keys(&"battle_auto")])
			&"close":
				return card("Close", ["Asks whether to fight the rest automatically. Esc does the same."])
	match id:
		&"fight":
			return card("Fight round %d" % next, ["Shows the next round of the battle. Enter does the same."])
		&"auto":
			return card("Auto", ["Shows the end of the battle at once."])
		&"close":
			return card("Close", ["Back to the map. Esc does the same."])
		&"again":
			return card("Watch again", ["Back to the line-up, round by round."])
		&"field":
			return card("Show the field", ["Puts the result card away to read the board."])
		&"result":
			return card("Show the result", ["Brings the result card back."])
	return {}


## Withdraw's card in a battle fought now (spec R29): the rules' refusal when there is one, what a withdrawal does and
## costs and what a flight costs, every number from the war's own (`prices`, BattleWindowView.of_live's).
static func of_withdraw(prices: Dictionary, refusal: String) -> Dictionary:
	var lines: Array = []
	if refusal != "":
		lines.append([refusal, BAD])
	var from := int(prices["withdraw_day"])
	var earliest := " (round %d at the earliest)" % from if from > 1 else ""
	lines.append("The next round is fought%s, then your army falls back to your own land." % earliest)
	lines.append(["Price: %s of your men are lost (%s as the attacker) and morale falls to %s." % [
		_share(int(prices["withdraw"])), _share(int(prices["withdraw_attacker"])),
		_share(int(prices["withdraw_morale"]))], WARN])
	var flight := "Under %s front morale an army flees instead: %s of its men and its guns are lost, morale falls to %s."
	lines.append(flight % [_share(int(prices["flee_morale"])), _share(int(prices["flee"])),
		_share(int(prices["flee_left"]))])
	lines.append("%s does the same." % _keys(&"battle_withdraw"))
	return card("Withdraw", lines)


## "10 %", "2.5 %": a permille as a share, its sign never wrapped away from it.
static func _share(permille: int) -> String:
	var number := str(permille / 10) if permille % 10 == 0 else "%.1f" % (permille / 10.0)
	return number + SHARE_SIGN


static func _keys(action: StringName) -> String:
	return "+".join(Bindings.key_caps_for(action))


## A column of the result card: a side's losses in full.
static func of_result(card_view: Dictionary, side: Dictionary) -> Dictionary:
	var at := int(side["side"])
	var all: Dictionary = side["total"]
	var lines: Array = ["%s killed, %s wounded" % [Words.number(int(all["killed"])), Words.number(int(all["wounded"]))]]
	var returned := int((card_view["returned"] as PackedInt32Array)[at])
	if returned > 0:
		lines.append("%s of the wounded went back to their companies" % Words.number(returned))
	var captured := int((card_view["captured"] as PackedInt32Array)[at])
	if captured > 0:
		lines.append("%s captured" % Words.number(captured))
	lines.append("%s left on the field" % Words.men(int((card_view["left"] as PackedInt32Array)[at])))
	return card(name_of(side), lines)
