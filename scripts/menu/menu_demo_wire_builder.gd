extends RefCounted
class_name MenuDemoWireBuilder

const WireRenderNetwork = preload("res://scripts/sim/wire_render_network.gd")
const WireNetworkVisual = preload("res://scripts/visual/wire_network_visual.gd")


static func interior_cells_from_path(path: Array[Vector3i]) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for index in range(1, path.size() - 1):
		cells.append(path[index])
	return cells


static func spawn_wires(parent: Node2D, edge_paths: Array, grid_to_world: Callable) -> void:
	var network: WireRenderNetwork = WireRenderNetwork.build_from_paths(edge_paths)
	var visual := WireNetworkVisual.new()
	visual.name = "MenuWireNetworkVisual"
	visual.configure(grid_to_world)
	parent.add_child(visual)
	visual.rebuild(network)
