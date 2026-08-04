extends RefCounted
class_name MenuDemoWireBuilder

const WireScene = preload("res://scenes/Entities/wire/wire.tscn")


static func interior_cells_from_path(path: Array[Vector3i]) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for index in range(1, path.size() - 1):
		cells.append(path[index])
	return cells


static func spawn_wires(parent: Node2D, edge_paths: Array, grid_to_world: Callable) -> void:
	var cell_paths: Dictionary = {}
	for path_variant in edge_paths:
		var path: Array[Vector3i] = path_variant
		for cell in interior_cells_from_path(path):
			var key := _cell_key(cell)
			if not cell_paths.has(key):
				cell_paths[key] = path
	for key in cell_paths.keys():
		var path: Array[Vector3i] = cell_paths[key]
		var cell: Vector3i = _key_to_cell(key)
		var path_index: int = path.find(cell)
		if path_index <= 0 or path_index >= path.size() - 1:
			continue
		var wire = WireScene.instantiate()
		wire.grid_position = cell
		wire.position = grid_to_world.call(cell)
		wire.set_path_context(path[path_index - 1], path[path_index + 1])
		if grid_to_world.is_valid() and wire.has_method("set_grid_to_world_override"):
			wire.set_grid_to_world_override(grid_to_world)
		parent.add_child(wire)
		wire.update_visuals()


static func _cell_key(cell: Vector3i) -> String:
	return "%d:%d:%d" % [cell.x, cell.y, cell.z]


static func _key_to_cell(key: String) -> Vector3i:
	var parts := key.split(":")
	return Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))
