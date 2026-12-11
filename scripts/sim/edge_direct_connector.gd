extends Node2D
class_name EdgeDirectConnector

## Logical binding / selection hook for a 2-cell standard edge.
## Cable geometry is drawn by WireNetworkVisual (unique centre-to-centre edges).

const VisualLayers = preload("../visual/visual_layers.gd")

var graph_edge_id: int = -1
var _from_cell: Vector3i = Vector3i.ZERO
var _to_cell: Vector3i = Vector3i.ZERO
var _grid_to_world: Callable = Callable()
var lines: Array[Line2D] = []


func configure(
	edge_id: int,
	from_cell: Vector3i,
	to_cell: Vector3i,
	grid_to_world: Callable = Callable(),
) -> void:
	graph_edge_id = edge_id
	_from_cell = from_cell
	_to_cell = to_cell
	if grid_to_world.is_valid():
		_grid_to_world = grid_to_world
	VisualLayers.apply_wire_root(self)
	if is_inside_tree():
		update_visuals()
	else:
		call_deferred("update_visuals")


func _ready() -> void:
	VisualLayers.apply_wire_root(self)
	update_visuals()


func update_visuals() -> void:
	for line in lines:
		if line != null and is_instance_valid(line):
			line.queue_free()
	lines.clear()
	## No local strokes — WireNetworkVisual owns geometry.


func loop_indication() -> void:
	pass
