extends Node2D
class_name EdgeDirectConnector

const WirePathGeometry = preload("wire_path_geometry.gd")
const VisualLayers = preload("../visual/visual_layers.gd")

var graph_edge_id: int = -1
var wire_style: int = 0
var _from_cell: Vector3i = Vector3i.ZERO
var _to_cell: Vector3i = Vector3i.ZERO
var _grid_to_world: Callable = Callable()
var lines: Array[Line2D] = []


func configure(
	edge_id: int,
	from_cell: Vector3i,
	to_cell: Vector3i,
	grid_to_world: Callable = Callable(),
	style: int = 0,
) -> void:
	graph_edge_id = edge_id
	_from_cell = from_cell
	_to_cell = to_cell
	wire_style = style
	if grid_to_world.is_valid():
		_grid_to_world = grid_to_world
	VisualLayers.apply_wire_root(self)
	if is_inside_tree():
		update_visuals()
	else:
		call_deferred("update_visuals")


func _ready() -> void:
	VisualLayers.apply_wire_root(self)
	if _from_cell != Vector3i.ZERO or _to_cell != Vector3i.ZERO:
		update_visuals()


func update_visuals() -> void:
	for line in lines:
		if line != null and line.is_inside_tree():
			remove_child(line)
		if line != null:
			line.queue_free()
	lines.clear()

	if not _grid_to_world.is_valid() or (_from_cell == Vector3i.ZERO and _to_cell == Vector3i.ZERO):
		return

	global_position = _grid_to_world.call(_from_cell)
	var end_local: Vector2 = _grid_to_world.call(_to_cell) - global_position
	_add_sheathed_segment(Vector2.ZERO, end_local)


func loop_indication() -> void:
	for line in lines:
		if line == null or not line.is_inside_tree():
			continue
		var tween := get_tree().create_tween()
		var original_color = line.default_color
		var flash_color = Color(
			lerp(original_color.r, 1.0, 0.7),
			lerp(original_color.g, 0.0, 0.7),
			lerp(original_color.b, 0.0, 0.7),
			original_color.a,
		)
		tween.tween_property(line, "default_color", flash_color, 0.1)
		tween.tween_property(line, "default_color", original_color, 0.3).set_delay(0.05)


func _add_sheathed_segment(
	start: Vector2,
	end: Vector2,
	core_color: Color = Color("#00B7C2"),
	sheath_color: Color = Color("#003C42"),
) -> void:
	var style := _style_colors()
	var sheath := Line2D.new()
	sheath.width = WirePathGeometry.SHEATH_WIDTH * style["width_mult"]
	sheath.default_color = style["sheath"]
	sheath.add_point(start)
	sheath.add_point(end)
	VisualLayers.apply_wire_child(sheath, VisualLayers.WIRE_LINE_SHEATH)
	lines.append(sheath)
	add_child(sheath)

	var core := Line2D.new()
	core.width = WirePathGeometry.CORE_WIDTH * style["width_mult"]
	core.default_color = style["core"]
	core.add_point(start)
	core.add_point(end)
	VisualLayers.apply_wire_child(core, VisualLayers.WIRE_LINE_CORE)
	lines.append(core)
	add_child(core)


func _style_colors() -> Dictionary:
	if wire_style == 1:
		return {
			"core": Color("#FFB347"),
			"sheath": Color("#5C3D1E"),
			"width_mult": 1.25,
		}
	return {
		"core": Color("#00B7C2"),
		"sheath": Color("#003C42"),
		"width_mult": 1.0,
	}
