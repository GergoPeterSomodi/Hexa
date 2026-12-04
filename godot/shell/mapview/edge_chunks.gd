## The chunk nodes of an edge layer in TileMapView (rivers and roads, country borders, castle areas): one EdgeLineLayer a
## chunk under the view's node for that layer, rebuilt when the chunk's lines change. Static helpers over the view's own
## dictionary (the view keeps the state; the calls are the same as before the split).
class_name EdgeChunks
extends RefCounted


## Rebuilds the node of one chunk from `lines` ([] frees it). The node is named `prefix`_x_y.
static func set_chunk(parent: Node2D, store: Dictionary[Vector2i, EdgeLineLayer], prefix: String,
		chunk: Vector2i, lines: Array[Dictionary]) -> void:
	if store.has(chunk):
		var old := store[chunk]
		if parent != null and old.get_parent() == parent:
			parent.remove_child(old)
		old.queue_free()
		store.erase(chunk)
	if lines.is_empty():
		return
	var node := EdgeLineLayer.new()
	node.name = "%s_%d_%d" % [prefix, chunk.x, chunk.y]
	parent.add_child(node)
	node.set_lines(lines)
	store[chunk] = node


## Frees every node of the store.
static func clear_chunks(parent: Node2D, store: Dictionary[Vector2i, EdgeLineLayer]) -> void:
	for chunk: Vector2i in store:
		var old := store[chunk]
		if parent != null and old.get_parent() == parent:
			parent.remove_child(old)
		old.queue_free()
	store.clear()


## The chunks that have a node in the store.
static func keys_of(store: Dictionary[Vector2i, EdgeLineLayer]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(store.keys())
	return out
