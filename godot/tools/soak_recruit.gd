## The soak's raising measures (docs/design/recruitment-queue.md section 9, task RQ12), per country over one game: the seasons
## it could not raise anywhere (and the longest run of them), the companies that came ready, the queued companies found still
## waiting at a season's start, the queues lost with their companies and ducats, the capital's moves, the districts it took,
## the barracks it holds at the end and the season its men first met its war goal. SoakGame counts (look before each season,
## tally after it, finish at the end); SoakRanges prints (rows) with the per-country table (markdown). A season's start is what
## a country's player would find in its turn: the same question as the reminder (Recruiting.has_usable_place; money, men and a
## full queue do not count). A queued company stands at a season's start only when its queue waited (in an all-computer game a
## company queued into an empty queue is ready in the same End season). Tools only.
@warning_ignore_start("integer_division")
class_name SoakRecruit
extends RefCounted

## The counted fields of a country's row; `no_raise_run` (the run going on) is the count's own and is left out of the record.
const FIELDS: Array[String] = ["no_raise", "no_raise_longest", "raised", "waited", "queues_lost", "companies_lost",
	"ducats_lost", "capital_moves", "captures", "barracks", "goal_season"]
## goal_season of a country whose men never met its war goal.
const NEVER := -1


## A game's count before its first season: {tag: row}.
static func start(g: Game) -> Dictionary:
	var out := {}
	for c: Country in g.countries:
		var row := {"no_raise_run": 0}
		for key: String in FIELDS:
			row[key] = 0
		row["goal_season"] = NEVER
		out[String(c.tag)] = row
	return out


## The state at a season's start, `played` seasons after the game began.
static func look(g: Game, count: Dictionary, played: int) -> void:
	for c: Country in g.countries:
		if not c.alive:
			continue
		var row: Dictionary = count[String(c.tag)]
		if Recruiting.has_usable_place(g, c.tag):
			row["no_raise_run"] = 0
		else:
			row["no_raise"] += 1
			row["no_raise_run"] += 1
			row["no_raise_longest"] = maxi(row["no_raise_longest"], row["no_raise_run"])
		_goal(g, c.tag, row, played)
	for m: Muster in g.musters:
		count[String(m.tag)]["waited"] += 1


## The season's events.
static func tally(events: Array, count: Dictionary) -> void:
	for e: Dictionary in events:
		var tag := str(e.get("tag", ""))
		if not count.has(tag):
			continue
		var row: Dictionary = count[tag]
		match str(e.get("kind", "")):
			"army_raised":
				row["raised"] += int(e.get("count", 1))
			"muster_lost":
				row["queues_lost"] += 1
				row["companies_lost"] += int(e.get("count", 0))
				row["ducats_lost"] += int(e.get("ducats", 0))
			Capitals.MOVED:
				row["capital_moves"] += 1
			Occupation.DISTRICT_CAPTURED:
				var owner := str(e.get("owner", ""))
				if owner != "" and owner != tag:  # a retake of its own land takes nothing
					row["captures"] += 1


## The end of the game, `played` seasons after it began: the fields go into the records' rows ({tag: row}).
static func finish(g: Game, count: Dictionary, played: int, rows: Dictionary) -> void:
	for c: Country in g.countries:
		var key := String(c.tag)
		var row: Dictionary = count[key]
		if c.alive:
			_goal(g, c.tag, row, played)
		var held := 0
		for i: int in Territory.districts(g, c.id):
			held += 1 if Recruiting.has_barracks(g, g.map.hex_of(i)) else 0
		row["barracks"] = held
		if not rows.has(key):
			rows[key] = {}
		for field: String in FIELDS:
			rows[key][field] = row[field]


## The men of the war goal of `tag` now (section 7: the temperament's war share of its people, at least AiDef.min_army_men,
## whether or not there is a war; AiBarracks.wanted reads the same).
static func war_goal(g: Game, tag: StringName) -> int:
	var temper := AiPlayers.temper_of(g, tag)
	var share := temper.war_army_permille if temper != null else 0
	return maxi(g.defs.ai.min_army_men, AiKnow.people(g, tag) * share / 1000)


static func _goal(g: Game, tag: StringName, row: Dictionary, played: int) -> void:
	if int(row["goal_season"]) == NEVER and Armies.men_of_country(g, tag) >= war_goal(g, tag):
		row["goal_season"] = played


# --- the report (the records may be read back from JSON: every number is read through int or float) --------------------------


## The measures of section 9 over the games played: [{measure, value}], none judged here.
static func rows(games: Array) -> Array[Dictionary]:
	var seasons := 0
	var without := 0
	var longest := 0
	var lost := 0
	var companies := 0
	var moves := 0
	var captures := 0
	var wars := 0
	var met := 0
	var countries := 0
	var men_lead: Array[float] = []
	var land_lead: Array[float] = []
	var goals: Array[float] = []
	var counted := 0
	for r: Dictionary in games:
		var by_tag: Dictionary = r.get("rows", {})
		if by_tag.is_empty() or not (by_tag.values()[0] as Dictionary).has("no_raise"):
			continue  # a record without the raising measures
		counted += 1
		wars += int(r.get("wars", 0))
		var men: Array = []
		var land: Array = []
		for row: Dictionary in by_tag.values():
			countries += 1
			seasons += int(r["played"])
			without += int(row["no_raise"])
			longest = maxi(longest, int(row["no_raise_longest"]))
			lost += int(row["queues_lost"])
			companies += int(row["companies_lost"])
			moves += int(row["capital_moves"])
			captures += int(row["captures"])
			if int(row["goal_season"]) != NEVER:
				met += 1
				goals.append(float(row["goal_season"]))
			men.append(float(row.get("men", 0)))
			land.append(float(row.get("land", 0)))
		men_lead.append(_against_median(men))
		land_lead.append(_against_median(land))
	var out: Array[Dictionary] = []
	if counted == 0:
		return out
	var n := float(counted)
	out.append({"measure": "country-seasons with nowhere to raise, permille", "value": "%d" % (1000 * without / maxi(seasons, 1))})
	out.append({"measure": "the longest run with nowhere to raise, seasons (worst)", "value": str(longest)})
	out.append({"measure": "queues lost a game (mean), with their companies", "value": "%.2f (%.2f)" % [lost / n, companies / n]})
	out.append({"measure": "capital moves a game (mean)", "value": "%.2f" % (moves / n)})
	out.append({"measure": "districts taken a war", "value": "%.2f" % (float(captures) / float(maxi(wars, 1)))})
	out.append({"measure": "men under arms, the leader against the median (median)", "value": "%.2f" % _median(men_lead)})
	out.append({"measure": "land, the leader against the median (median)", "value": "%.2f" % _median(land_lead)})
	out.append({"measure": "country-games whose men met the war goal (median season)", "value": "%d of %d (%s)" % [met, countries,
		"%.0f" % _median(goals) if not goals.is_empty() else "-"]})
	return out


## The per-country table: means a game, the longest run and the war goal over the games.
static func markdown(games: Array) -> String:
	var tags: Array[String] = []
	var by_tag := {}
	for r: Dictionary in games:
		var records: Dictionary = r.get("rows", {})
		for tag: String in records:
			if not (records[tag] as Dictionary).has("no_raise"):
				continue
			if not tags.has(tag):
				tags.append(tag)
				var none: Array[Dictionary] = []
				by_tag[tag] = none
			(by_tag[tag] as Array[Dictionary]).append(records[tag])
	if tags.is_empty():
		return ""
	var out := "\nRaising (recruitment-queue.md 9). A game's mean unless said: seasons with nowhere to raise (and the longest run in "
	out += "any game), companies ready, queued companies found waiting (company-seasons), queues and companies lost, capital moves, "
	out += "districts taken, barracks at the end; the war goal: games whose men met it, with the median season.\n\n"
	out += "| Country | No raise | Longest | Ready | Waited | Queues lost | Companies lost | Capital moves | Taken | Barracks | War goal |\n"
	out += "|---|---|---|---|---|---|---|---|---|---|---|\n"
	for tag: String in tags:
		var list: Array[Dictionary] = by_tag[tag]
		var longest := 0
		var goals: Array[float] = []
		for row: Dictionary in list:
			longest = maxi(longest, int(row["no_raise_longest"]))
			if int(row["goal_season"]) != NEVER:
				goals.append(float(row["goal_season"]))
		out += "| %s | %.1f | %d | %.1f | %.1f | %.2f | %.2f | %.2f | %.1f | %.1f | %s |\n" % [tag, _mean(list, "no_raise"), longest,
			_mean(list, "raised"), _mean(list, "waited"), _mean(list, "queues_lost"), _mean(list, "companies_lost"),
			_mean(list, "capital_moves"), _mean(list, "captures"), _mean(list, "barracks"),
			"%d of %d (%.0f)" % [goals.size(), list.size(), _median(goals)] if not goals.is_empty() else "0 of %d" % list.size()]
	return out


static func _mean(list: Array[Dictionary], key: String) -> float:
	var total := 0.0
	for row: Dictionary in list:
		total += float(row[key])
	return total / float(maxi(list.size(), 1))


## The largest value over the median one (a median under 1 reads as 1).
static func _against_median(values: Array) -> float:
	var top := 0.0
	for v: float in values:
		top = maxf(top, v)
	return top / maxf(_median(values), 1.0)


static func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return float(sorted[sorted.size() / 2])
