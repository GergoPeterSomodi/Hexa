## tools/army_report.gd's raising numbers (docs/design/recruitment-queue.md 4.4 and 5.1, task RQ9): the barracks, the raising
## places (the capital and the barracks) and the companies a season, one at each place whose queue does not wait.
extends GutTest

const Report := preload("res://tools/army_report.gd")


func _counts(g: Game) -> Dictionary:
	return Report.counts(g, Countries.by_tag(g, ArmyFixture.TAG))


func test_the_report_counts_the_barracks_and_the_raising_places() -> void:
	var g := ArmyFixture.game()
	var town := ArmyFixture.find_town(g)
	ArmyFixture.town(g, town)
	var start := _counts(g)
	assert_eq([start.barracks, start.places, start.companies], [0, 1, 1], "a new game: the capital alone, no barracks")
	assert_eq(start.at_hand, Military.men_at_hand(g, ArmyFixture.TAG, Countries.by_tag(g, ArmyFixture.TAG).capital))
	ArmyFixture.barracks(g, town)
	var built := _counts(g)
	assert_eq([built.barracks, built.places, built.companies], [1, 2, 2], "a barracks is a second place")
	assert_eq(built.settlements, start.settlements)
	assert_eq(built.at_hand, start.at_hand + Military.men_at_hand(g, ArmyFixture.TAG, town))


func test_a_place_whose_queue_waits_finishes_no_company() -> void:
	var g := ArmyFixture.game()
	var town := ArmyFixture.find_town(g)
	ArmyFixture.town(g, town)
	ArmyFixture.barracks(g, town)
	var enemy := ArmyFixture.other_tag(g)
	WarFixture.at_war(g, ArmyFixture.TAG, enemy)
	ArmyFixture.army(g, enemy, town, 0, 1)
	var n := _counts(g)
	assert_eq([n.barracks, n.places, n.companies], [1, 2, 1], "the barracks stands, but an enemy army halts its queue")
