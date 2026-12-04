## The army tokens of the map (docs/architecture/m6-build-spec.md 6.3; L16; z 88, y-sorted among themselves): one ArmyToken a
## (hex, country) that ArmyView.tokens lists for the viewer, so a foreign army the viewer cannot see has no token. `refresh`
## adds, updates and frees the tokens to match; `set_selected` rings the token that holds the selected army. Reads the game
## through ArmyView and MapModes (the country's colour) only.
## The replay (L15) draws walking armies with show_poses: each walking army gets its own walker token that moves between two
## hexes, and the token that stands for it on the map is hidden while it walks (a foreign token, which carries no army ids,
## is drawn without it: ArmyView.foreign_walking). Walkers are drawn from the replay's poses only.
class_name ArmyTokens
extends Node2D

const LAYER_Z := 88

## The poses show_poses drew (issue 520: the route line of a walk follows them).
signal poses_shown(poses: Array[Dictionary])

var _view: TileMapView = null
var _tokens: Dictionary = {}  # "x,y,tag" -> ArmyToken
## "x,y,tag" -> {token (ArmyView's dictionary), colour, walking (the walking army ids drawn now)}: what a token is redrawn from.
var _sources: Dictionary = {}
var _selected := -1
## The other armies of a group selection (ArmyGroup): their tokens ring like the main one's.
var _also := PackedInt32Array()
var _zoom := 1.0
var _game: Game = null
var _viewer := &""
var _colour_blind := false
## army id -> ArmyToken, the walkers of the replay (none outside it).
var _walkers: Dictionary = {}
var _poses_up := false
## The motion (the figures' idle breathing and the walkers' step bounce, ArmyToken.set_motion): one clock for every token, in
## seconds of SimClock.delta; the setting accessibility/reduce_motion turns it off. Nothing moves in the far form.
var _clock := 0.0
var _reduce_motion := false
var _resting := true
## How far outside the screen (px of the map) a token still moves; the ones beyond it are left as they are.
const MOTION_MARGIN := 90.0


func _init() -> void:
	z_index = LAYER_Z
	y_sort_enabled = true


## Moves the figures of the tokens on the screen by the shared clock. Waits while the world is paused (this node's _process
## stops with the tree), does nothing under reduce motion or in the far form, and puts every figure back at rest once.
func _process(delta: float) -> void:
	advance(SimClock.delta(delta))


## Advances the clock by `delta` seconds and moves the figures of the tokens near the screen (_process calls it each frame).
func advance(delta: float) -> void:
	_clock += delta
	if not is_moving():
		if not _resting:
			_rest_all()
		return
	_resting = false
	var area := motion_area()
	for node: ArmyToken in tokens():
		_move(node, area)
	for id: Variant in _walkers.keys():
		_move(_walkers[id] as ArmyToken, area)


func _move(node: ArmyToken, area: Rect2) -> void:
	if not node.visible:
		return
	if area.has_area() and not area.has_point(node.position):
		node.rest_figure()  # off the screen: nothing to animate
		return
	node.set_motion(_clock, true)


## The screen in this node's space, grown by MOTION_MARGIN; an empty Rect2 when it cannot be told (the tokens then all move).
func motion_area() -> Rect2:
	if not is_inside_tree() or get_viewport() == null:
		return Rect2()
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var screen := get_viewport().get_visible_rect()
	var area := Rect2(inverse * screen.position, Vector2.ZERO)
	area = area.expand(inverse * Vector2(screen.end.x, screen.position.y)).expand(inverse * screen.end)
	return area.expand(inverse * Vector2(screen.position.x, screen.end.y)).grow(MOTION_MARGIN)


func _rest_all() -> void:
	_resting = true
	for node: ArmyToken in tokens():
		node.rest_figure()
	for id: Variant in _walkers.keys():
		(_walkers[id] as ArmyToken).rest_figure()


## The setting accessibility/reduce_motion: on, every figure stands still at once.
func set_reduce_motion(on: bool) -> void:
	_reduce_motion = on
	if on:
		_rest_all()


## Whether the figures move now (not under reduce motion, not in the far form).
func is_moving() -> bool:
	return not _reduce_motion and ArmyToken.form_for(_zoom) != ArmyToken.FORM_FAR


## The motion clock in seconds (tests).
func motion_clock() -> float:
	return _clock


## Takes the tile view whose centres place the tokens.
func setup(view: TileMapView) -> void:
	_view = view


## Makes the tokens of `viewer` match ArmyView.tokens(game, viewer): new ones made, the rest updated, the others freed.
## `colour_blind` picks the palette the plates take (the map's accessibility/country_colours).
func refresh(game: Game, viewer: StringName, colour_blind: bool = false) -> void:
	_game = game
	_viewer = viewer
	_colour_blind = colour_blind
	var keep := {}
	var colours := _colours(game, colour_blind)
	if _view != null:
		for token: Dictionary in ArmyView.tokens(game, viewer):
			var key := _key(token)
			var node := _tokens.get(key) as ArmyToken
			if node == null:
				node = ArmyToken.new()
				add_child(node)
				_tokens[key] = node
			var colour := _colour_of(colours, game, StringName(token.tag))
			node.position = _view.centre_of(token.hex as Vector2i)
			node.show_token(token, colour)
			_sources[key] = {"token": token, "colour": colour, "walking": PackedInt32Array()}
			node.set_zoom(_zoom)
			node.set_ring(_ringed_in(node.armies))
			keep[key] = true
	for key: String in _tokens.keys():
		if not keep.has(key):
			var gone := _tokens[key] as ArmyToken
			remove_child(gone)
			gone.queue_free()
			_tokens.erase(key)
			_sources.erase(key)
	_apply_visibility()


## Rings the token of the army `army_id` (-1: no ring) and the tokens of `also`, the other armies of a group selection.
func set_selected(army_id: int, also: PackedInt32Array = PackedInt32Array()) -> void:
	_selected = army_id
	_also = also if army_id >= 0 else PackedInt32Array()
	for node: ArmyToken in tokens():
		node.set_ring(_ringed_in(node.armies))
	for id: Variant in _walkers.keys():
		(_walkers[id] as ArmyToken).set_ring(_is_selected(int(id)))


## True when the army is the main selected one or one of the group's others.
func _is_selected(army_id: int) -> bool:
	return army_id >= 0 and (army_id == _selected or _also.has(army_id))


## True when one of `armies` is selected (a token's ring).
func _ringed_in(armies: PackedInt32Array) -> bool:
	for id: int in armies:
		if _is_selected(id):
			return true
	return false


## The viewer's own token under the viewport point `screen`, the lower one on the map when several overlap (the one drawn
## on top); null for none. Only the shown static tokens are units: a walker is not, nor a token hidden while its army
## walks, and a foreign token never is (ArmyView lists only the armies the viewer sees, so an unseen one cannot be picked).
func own_token_at(screen: Vector2) -> ArmyToken:
	var best: ArmyToken = null
	if _viewer == &"":
		return null
	for node: ArmyToken in tokens():
		if not node.visible or node.tag != _viewer or not node.hit_screen(screen):
			continue
		if best == null or node.position.y > best.position.y:
			best = node
	return best


## The hover text of the points mark under `screen` ("8 of 12 move points left this season"), "" when none is there. Only
## an own token has a mark, so a foreign one never answers.
func points_tip_at(screen: Vector2) -> String:
	for node: ArmyToken in tokens():
		if node.visible and node.tag == _viewer and node.points_hit_screen(screen):
			return node.points_tip()
	return ""


## The walker of army `army_id` while the replay draws it, or null.
func walker(army_id: int) -> ArmyToken:
	return _walkers.get(army_id) as ArmyToken


## Sizes every token for the camera's zoom (ArmyToken.set_zoom).
func set_zoom(zoom: float) -> void:
	_zoom = zoom
	for node: ArmyToken in tokens():
		node.set_zoom(zoom)
	for id: Variant in _walkers.keys():
		(_walkers[id] as ArmyToken).set_zoom(zoom)


## Draws the replay's walkers (ReplayPlan.poses): each pose is {army, tag, from, to, t, shown}. A walker stands between `from`
## and `to` at fraction `t`, and is hidden for a step the viewer did not see. The token of a walking army is hidden while it
## walks. An empty list takes the walkers away and shows every token again.
func show_poses(poses: Array[Dictionary]) -> void:
	poses_shown.emit(poses)
	if poses.is_empty():
		_free_walkers()
		_poses_up = false
		_apply_visibility()
		return
	_poses_up = true
	var live := {}
	for pose: Dictionary in poses:
		var id := int(pose["army"])
		live[id] = true
		var node := _walkers.get(id) as ArmyToken
		if node == null:
			node = _make_walker(id, StringName(pose["tag"]))
			_walkers[id] = node
		if _view != null:
			node.position = _view.centre_of(pose["from"] as Vector2i).lerp(_view.centre_of(pose["to"] as Vector2i),
					float(pose["t"]))
		node.visible = bool(pose["shown"])
		node.set_gait(clampf(float(pose["t"]), 0.0, 1.0))
		node.set_ring(_is_selected(id))
	for id: Variant in _walkers.keys():
		if not live.has(id):
			_free_walker(int(id))
	_apply_visibility()


## The number of walkers on the map now (0 outside a replay).
func walker_count() -> int:
	return _walkers.size()


## The token of `tag` on `hex`, or null.
func token_at(hex: Vector2i, tag: StringName) -> ArmyToken:
	return _tokens.get(_key({"hex": hex, "tag": tag})) as ArmyToken


## Every token now (in no fixed order).
func tokens() -> Array[ArmyToken]:
	var out: Array[ArmyToken] = []
	for node: Variant in _tokens.values():
		out.append(node as ArmyToken)
	return out


func token_count() -> int:
	return _tokens.size()


static func _key(token: Dictionary) -> String:
	var hex := token.hex as Vector2i
	return "%d,%d,%s" % [hex.x, hex.y, String(token.tag)]


## The palette of the scenario's countries (MapModes.palette, colour-blind or not), or empty with no countries.
static func _colours(game: Game, colour_blind: bool) -> PackedColorArray:
	if game == null or not game.has_countries():
		return PackedColorArray()
	return MapModes.palette(game, colour_blind)


static func _colour_of(colours: PackedColorArray, game: Game, tag: StringName) -> Color:
	var c: Country = Countries.by_tag(game, tag) if game != null else null
	if c == null or c.id < 0 or c.id >= colours.size():
		return Color.WHITE
	return colours[c.id]


## A walker for army `id`: the token ArmyView lists for it (one army of it) or a seen foreign army's own, else a plain one
## with no figure or badge.
func _make_walker(id: int, tag: StringName) -> ArmyToken:
	var dict: Dictionary = {}
	if _game != null:
		dict = ArmyView.walker(_game, _viewer, id)  # this army alone: its own men, kinds and figure
	if dict.is_empty():
		dict = {"hex": Vector2i.ZERO, "tag": tag, "figure": &"", "text": "", "armies": PackedInt32Array([id]) if tag == _viewer else PackedInt32Array()}
	dict["marching"] = true
	dict["waiting"] = false
	dict["hungry"] = false
	var colours := _colours(_game, _colour_blind)
	var node := ArmyToken.new()
	add_child(node)
	node.show_token(dict, _colour_of(colours, _game, tag))
	node.set_phase_seed(id)
	node.set_zoom(_zoom)
	return node


func _free_walker(id: int) -> void:
	var node := _walkers.get(id) as ArmyToken
	_walkers.erase(id)
	if node != null:
		remove_child(node)
		node.queue_free()


func _free_walkers() -> void:
	for id: Variant in _walkers.keys():
		_free_walker(int(id))


## A token whose armies all walk is hidden (their walkers stand for them). One with some walking armies is drawn again
## with the standing ones only, so no army shows twice. It is redrawn only when the walking set changes.
func _apply_visibility() -> void:
	var foreign := {}
	if _poses_up and _game != null:
		foreign = ArmyView.foreign_walking(_game, _viewer, _walkers)
	for key: String in _tokens.keys():
		var node := _tokens[key] as ArmyToken
		var source := _sources.get(key, {}) as Dictionary
		if source.is_empty():
			node.visible = true
			continue
		var all_armies := (source["token"] as Dictionary)["armies"] as PackedInt32Array
		if all_armies.is_empty():  # a foreign token carries no army ids (ArmyView, fog D7)
			_apply_foreign(node, source, foreign.get(key, {}) as Dictionary)
			continue
		var walking := _walking_in(all_armies)
		node.visible = walking.size() < all_armies.size()
		if walking == (source["walking"] as PackedInt32Array):
			continue
		source["walking"] = walking
		var rest := PackedInt32Array()
		for id: int in all_armies:
			if not walking.has(id):
				rest.append(id)
		# The armies that stay are counted by themselves (men, kinds, figure); with none walking it is the whole token.
		var dict := ArmyView.subset(_game, _viewer, rest) if not walking.is_empty() else {}
		if dict.is_empty():
			dict = (source["token"] as Dictionary).duplicate()
			dict["armies"] = rest
		node.show_token(dict, source["colour"] as Color)
		node.set_ring(_ringed_in(node.armies))  # the ring goes with the army that stays here


## A foreign token with armies that walk now (`part` of ArmyView.foreign_walking; {} for none) is drawn with the standing
## ones only, or hidden when all of them walk.
func _apply_foreign(node: ArmyToken, source: Dictionary, part: Dictionary) -> void:
	var walking: PackedInt32Array = part.get("walking", PackedInt32Array())
	var rest: Dictionary = part.get("rest", {})
	node.visible = walking.is_empty() or not rest.is_empty()
	if walking == (source["walking"] as PackedInt32Array):
		return
	source["walking"] = walking
	if node.visible:
		node.show_token(source["token"] as Dictionary if walking.is_empty() else rest, source["colour"] as Color)


## The armies of `armies` that have a walker now (none outside a replay).
func _walking_in(armies: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not _poses_up:
		return out
	for id: int in armies:
		if _walkers.has(id):
			out.append(id)
	return out
