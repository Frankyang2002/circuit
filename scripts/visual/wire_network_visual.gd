extends Node2D
class_name WireNetworkVisual

## Single renderer for the merged standard-wire network.
## Draws each unique undirected edge as a full centre-to-centre segment.
## No half-cell trimming. No custom corner / T geometry.

const WirePathGeometry = preload("../sim/wire_path_geometry.gd")
const WireRenderNetwork = preload("../sim/wire_render_network.gd")
const VisualLayers = preload("visual_layers.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")

## Temporary debug overlay: red node dots + cyan unique edges.
static var DEBUG_DRAW: bool = false

var _grid_to_world: Callable = Callable()
var _network: WireRenderNetwork = null
var _segment_lines: Array[Line2D] = []
var _node_fills: Array[Polygon2D] = []
var _debug_nodes: Array[Node2D] = []


func configure(grid_to_world: Callable) -> void:
	_grid_to_world = grid_to_world
	VisualLayers.apply_wire_root(self)
	position = Vector2.ZERO


func rebuild(network: WireRenderNetwork) -> void:
	_network = network
	_clear_visuals()
	if network == null or not _grid_to_world.is_valid():
		return

	## 1) Full centre-to-centre cable segments (unique edges only).
	for segment in network.get_unique_segments():
		var a_cell: Vector3i = segment["a"]
		var b_cell: Vector3i = segment["b"]
		var a_world: Vector2 = _grid_to_world.call(a_cell)
		var b_world: Vector2 = _grid_to_world.call(b_cell)
		_add_sheathed_segment(a_world, b_world)

	## 2) Small centre fill at shared nodes (degree >= 2) to hide AA seams.
	for cell in network.get_all_nodes():
		if network.get_degree(cell) < 2:
			continue
		_add_centre_fill(_grid_to_world.call(cell))

	## 3) Optional debug overlay.
	if DEBUG_DRAW:
		_draw_debug(network)


func get_segment_count_for_tests() -> int:
	## Each segment contributes sheath + core + highlight.
	return int(_segment_lines.size() / 3.0)


func get_node_fill_count_for_tests() -> int:
	return _node_fills.size()


func _add_sheathed_segment(a_world: Vector2, b_world: Vector2) -> void:
	if a_world.is_equal_approx(b_world):
		return

	var sheath := _make_line(
		a_world,
		b_world,
		WirePathGeometry.SHEATH_WIDTH,
		GlobalColoursScript.WIRE_SHEATH,
		VisualLayers.WIRE_LINE_SHEATH,
	)
	_segment_lines.append(sheath)
	add_child(sheath)

	var core := _make_line(
		a_world,
		b_world,
		WirePathGeometry.CORE_WIDTH,
		GlobalColoursScript.WIRE_CORE,
		VisualLayers.WIRE_LINE_CORE,
	)
	_segment_lines.append(core)
	add_child(core)

	var highlight := _make_line(
		a_world,
		b_world,
		WirePathGeometry.HIGHLIGHT_WIDTH,
		GlobalColoursScript.WIRE_HIGHLIGHT,
		VisualLayers.WIRE_LINE_CORE + 1,
	)
	_segment_lines.append(highlight)
	add_child(highlight)


func _make_line(
	a_world: Vector2,
	b_world: Vector2,
	width: float,
	color: Color,
	layer_offset: int,
) -> Line2D:
	var line := Line2D.new()
	line.width = width
	line.default_color = color
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.antialiased = true
	line.add_point(a_world)
	line.add_point(b_world)
	VisualLayers.apply_wire_child(line, layer_offset)
	return line


func _add_centre_fill(world: Vector2) -> void:
	var fill := Polygon2D.new()
	var radius := WirePathGeometry.CORE_WIDTH * 0.5
	var points: PackedVector2Array = []
	for i in range(WirePathGeometry.JOINT_POINTS):
		var angle := TAU * float(i) / float(WirePathGeometry.JOINT_POINTS)
		points.append(world + Vector2(cos(angle), sin(angle)) * radius)
	fill.polygon = points
	fill.color = GlobalColoursScript.WIRE_CORE
	VisualLayers.apply_wire_child(fill, VisualLayers.WIRE_JOINT_FILL)
	_node_fills.append(fill)
	add_child(fill)


func _draw_debug(network: WireRenderNetwork) -> void:
	for segment in network.get_unique_segments():
		var a_world: Vector2 = _grid_to_world.call(segment["a"])
		var b_world: Vector2 = _grid_to_world.call(segment["b"])
		var cyan := _make_line(a_world, b_world, 2.0, Color(0.2, 0.9, 1.0, 0.85), 8)
		_debug_nodes.append(cyan)
		add_child(cyan)

	for cell in network.get_all_nodes():
		var world: Vector2 = _grid_to_world.call(cell)
		var holder := Node2D.new()
		holder.position = world
		VisualLayers.apply_debug_label(holder)

		var dot := Polygon2D.new()
		var pts: PackedVector2Array = []
		for i in range(8):
			var angle := TAU * float(i) / 8.0
			pts.append(Vector2(cos(angle), sin(angle)) * 4.0)
		dot.polygon = pts
		dot.color = Color(1.0, 0.15, 0.15, 0.95)
		holder.add_child(dot)

		var label := Label.new()
		label.text = "%d,%d" % [cell.x, cell.y]
		label.position = Vector2(6, -10)
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", Color(1, 0.35, 0.35))
		holder.add_child(label)

		_debug_nodes.append(holder)
		add_child(holder)


func _clear_visuals() -> void:
	for line in _segment_lines:
		if line != null and is_instance_valid(line):
			line.queue_free()
	_segment_lines.clear()
	for fill in _node_fills:
		if fill != null and is_instance_valid(fill):
			fill.queue_free()
	_node_fills.clear()
	for node in _debug_nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_debug_nodes.clear()


func reset_for_run() -> void:
	_clear_visuals()
	_network = null
