extends Entity
class_name Wire

const GlobalColoursScript = preload("../../../autoloader/GlobalColours.gd")

## Occupancy / binding marker for an interior wire cell.
## Cable geometry is drawn by WireNetworkVisual (centre-to-centre unique edges).

var lines: Array[Line2D] = [] as Array[Line2D]
var polygon: Polygon2D
var ring: Line2D
var _path_prev: Vector3i = Vector3i.ZERO
var _path_next: Vector3i = Vector3i.ZERO
var _neighbors: Array[Vector3i] = []
var _has_path_context: bool = false
var _grid_to_world_override: Callable = Callable()

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")

@export var radius: float = 0.0
@export var points: int = 0
@export var stroke_colour: Color = Color("#46583D")
@export var width: float = 0.0


func _ready() -> void:
	VisualLayers.apply_wire_root(self)
	entity_sprite = null
	## Keep empty nodes for older callers that expect polygon/ring fields.
	polygon = Polygon2D.new()
	polygon.visible = false
	add_child(polygon)
	ring = Line2D.new()
	ring.visible = false
	add_child(ring)


func update_visuals() -> void:
	## Geometry lives on WireNetworkVisual — do not draw per-cell stubs.
	for line in lines:
		if line != null and is_instance_valid(line):
			line.queue_free()
	lines.clear()
	if polygon != null:
		polygon.visible = false
	if ring != null:
		ring.visible = false


func set_path_context(prev_cell: Vector3i, next_cell: Vector3i) -> void:
	_path_prev = prev_cell
	_path_next = next_cell
	_neighbors.clear()
	if prev_cell != grid_position and prev_cell != Vector3i.ZERO:
		_neighbors.append(prev_cell)
	if next_cell != grid_position and next_cell != Vector3i.ZERO and next_cell != prev_cell:
		_neighbors.append(next_cell)
	_has_path_context = not _neighbors.is_empty()


func set_neighbors(neighbors: Array[Vector3i]) -> void:
	_neighbors.clear()
	var seen: Dictionary = {}
	for neighbor in neighbors:
		if neighbor == grid_position or neighbor == Vector3i.ZERO:
			continue
		var key := "%d,%d,%d" % [neighbor.x, neighbor.y, neighbor.z]
		if seen.has(key):
			continue
		seen[key] = true
		_neighbors.append(neighbor)
	_has_path_context = not _neighbors.is_empty()
	if _neighbors.size() >= 1:
		_path_prev = _neighbors[0]
	if _neighbors.size() >= 2:
		_path_next = _neighbors[1]


func set_grid_to_world_override(callable: Callable) -> void:
	_grid_to_world_override = callable


func get_neighbors() -> Array[Vector3i]:
	return _neighbors.duplicate()


func draw_sheathed_line(
	_from: Vector3i,
	_to: Vector3i,
	_core_color: Color = GlobalColoursScript.WIRE_CORE,
	_sheath_color: Color = GlobalColoursScript.WIRE_SHEATH,
) -> void:
	pass


func loop_indication() -> void:
	pass
