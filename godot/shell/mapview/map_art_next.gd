## The map art's object layer (docs/notes/map-system-step1-2026-12-04.md): draws the objects of MapScatter.objects as
## MultiMesh instances, one node a sprite (one picture of one kind). Each node's instances are sorted by y, so a
## standing thing lower on the map draws over one higher up. Nodes of different sprites do not interleave (a known
## limit of step 1). A child of PilotPiecesLayer; nothing is built unless the switch is on.
class_name MapArtNextLayer
extends Node2D

var _count := 0  # objects drawn by the last begin
var _nodes := 0  # MultiMeshInstance2D nodes of the last begin


## Builds the objects of a map into MultiMesh nodes; returns the number of objects drawn.
func begin(map: MapData, state: MapState) -> int:
	clear()
	var objects := MapScatter.objects(map, state)
	var groups: Dictionary = {}  # sprite id -> PackedFloat32Array of STRIDE values an object
	var n := floori(float(objects.size()) / MapScatter.STRIDE)
	for k: int in n:
		var o := k * MapScatter.STRIDE
		var id := MapArtSprites.id_of(int(objects[o + 2]), int(objects[o + 3]))
		if not groups.has(id):
			groups[id] = PackedFloat32Array()
		var group: PackedFloat32Array = groups[id]
		group.append_array(objects.slice(o, o + MapScatter.STRIDE))
		groups[id] = group
	var ids: Array = groups.keys()
	ids.sort()
	for id: int in ids:
		_add_group(id, groups[id])
	_count = n
	return n


## How many objects the last begin drew.
func object_count() -> int:
	return _count


## How many MultiMesh nodes the last begin made (one per sprite in use).
func node_count() -> int:
	return _nodes


func clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_count = 0
	_nodes = 0


func _add_group(id: int, group: PackedFloat32Array) -> void:
	var kind := floori(float(id) / MapScatter.VARIANTS)
	var s := MapArtSprites.scale_of(kind)
	var count := floori(float(group.size()) / MapScatter.STRIDE)
	var order: Array[int] = []
	for k: int in count:
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool: return group[a * MapScatter.STRIDE + 1] < group[b * MapScatter.STRIDE + 1])
	var quad := QuadMesh.new()
	quad.size = Vector2(MapArtSprites.SIZE, MapArtSprites.SIZE)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = count
	for slot: int in count:
		var o := order[slot] * MapScatter.STRIDE
		var size := s * float(group[o + 4])
		var mirror := -1.0 if (int(group[o + 0] * 7.0 + group[o + 1] * 3.0) & 1) == 1 else 1.0
		var origin := Vector2(group[o + 0], group[o + 1]) - Vector2(0.0, (MapArtSprites.ANCHOR.y - MapArtSprites.SIZE * 0.5) * size)
		# the y axis is flipped: a QuadMesh's top is its +y, and a 2D canvas has y down, so the picture would stand on its head
		mm.set_instance_transform_2d(slot, Transform2D(Vector2(size * mirror, 0.0), Vector2(0.0, -size), origin))
		var tint := float(group[o + 5])
		mm.set_instance_color(slot, Color(tint, tint, tint, 1.0))
	var node := MultiMeshInstance2D.new()
	node.multimesh = mm
	node.texture = MapArtSprites.texture(id)
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.name = "Sprite%d" % id
	add_child(node)
	_nodes += 1
