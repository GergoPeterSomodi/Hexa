## The route line of the armies that walk (issue 520): while a walk plays (the live walk of an order, the End-turn replay) the part
## of the player's own walks not yet walked is drawn as the route, from the walker's token to the walk's end; the walked part is
## gone behind it. One PathMarks a walking army, fed by ArmyTokens.poses_shown (ReplayPlan's poses carry `ahead`, the hexes after
## the step in progress). Display only: nothing here reads the rules.
class_name WalkLines
extends Node2D

var _view: TileMapView = null
var _marks: Dictionary = {}  # army id -> PathMarks
var _look: StringName = PathMarks.LOOK_RIBBON
var _zoom := 1.0
var _viewer: StringName = &""


func setup(view: TileMapView) -> void:
	_view = view


func set_look(look: StringName) -> void:
	_look = look
	for id: Variant in _marks:
		(_marks[id] as PathMarks).set_look(look)


func set_zoom(zoom: float) -> void:
	_zoom = zoom
	for id: Variant in _marks:
		(_marks[id] as PathMarks).set_zoom(zoom)


## The viewer's own walkers get a line; the other countries' keep none (their route is not the viewer's to see).
func set_viewer(tag: StringName) -> void:
	_viewer = tag


## Draws the line of each shown walker of the viewer's: its token's place, the step's end, the hexes after it. A walker that
## is gone (the plan ended) loses its line.
func show_poses(poses: Array[Dictionary]) -> void:
	var live := {}
	for pose: Dictionary in poses:
		if _view == null or StringName(pose["tag"]) != _viewer or not bool(pose["shown"]):
			continue
		var from := _view.centre_of(pose["from"] as Vector2i)
		var to := _view.centre_of(pose["to"] as Vector2i)
		var pts: Array[Vector2] = [from.lerp(to, float(pose["t"]))]
		if pose["from"] != pose["to"]:
			pts.append(to)
		for hex: Vector2i in pose.get("ahead", []) as Array:
			pts.append(_view.centre_of(hex))
		var id := int(pose["army"])
		live[id] = true
		_marks_of(id).show_points(pts)
	for id: Variant in _marks.keys():
		if not live.has(id):
			(_marks[id] as PathMarks).queue_free()
			_marks.erase(id)


## The points of the line of army `army_id` (empty with none), for the tests and the pictures.
func points_of(army_id: int) -> Array[Vector2]:
	var marks := _marks.get(army_id) as PathMarks
	var none: Array[Vector2] = []
	return none if marks == null else marks.points()


func line_count() -> int:
	return _marks.size()


func _marks_of(army_id: int) -> PathMarks:
	var marks := _marks.get(army_id) as PathMarks
	if marks == null:
		marks = PathMarks.new()
		marks.setup(_view)
		marks.set_look(_look)
		marks.set_zoom(_zoom)
		add_child(marks)
		_marks[army_id] = marks
	return marks
