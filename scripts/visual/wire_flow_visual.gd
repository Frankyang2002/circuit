extends Node2D
class_name WireFlowVisual

## Electricity flow follows LOGICAL connections (ordered routes).
## Particles are spaced by physical world distance along the rendered polyline
## (≈ one grid-cell width) and share one animation phase so the train stays continuous.

const PathInterpolator = preload("../sim/packet/path_interpolator.gd")
const GridGraphEdge = preload("../sim/graph/grid_graph_edge.gd")
const WirePathGeometry = preload("../sim/wire_path_geometry.gd")
const GameSettingsScript = preload("../settings/game_settings.gd")
const VisualLayers = preload("visual_layers.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")
const PowerLineVisualStyle = preload("power_line_visual_style.gd")

## One particle every grid-cell width of physical path length.
const FLOW_SPACING_CELLS: float = 1.0
const FLOW_SPEED_CELLS_PER_SECOND: float = 1.15
## Small dots — well under cable width.
const PELLET_RADIUS_MIN: float = 2.5
const PELLET_RADIUS_MAX: float = 3.5
const PELLET_RADIUS_FROM_CABLE: float = 0.35
const _FALLBACK_CELL_WORLD: float = 64.0
const MARKER_KIND_CIRCLE := "circle"
const MARKER_KIND_DASH := "dash"

## Temporary: green source / red target / route indices + arrows.
static var DEBUG_DRAW: bool = false

var _sim = null
var _visual_grid_to_world: Callable = Callable()
## One entry per logical connection route (lengths/spacing in world units).
var _routes: Array = []
var _pellets: Array[Polygon2D] = []
## Shared phase in world-space distance along each route.
var _flow_distance: float = 0.0
var _tracked_edge_ids: PackedInt32Array = PackedInt32Array()
var _debug_nodes: Array[Node2D] = []
var _flow_style: Dictionary = {}


func bind_simulation(level_simulation) -> void:
	_sim = level_simulation
	_visual_grid_to_world = Callable()
	_refresh_flow_style()
	_sync_network_routes(true)
	_refresh_process_state()
	if not _pellets.is_empty():
		_update_pellet_positions()


func bind_visual_paths(edge_paths: Array, grid_to_world: Callable, wire_types: Array = []) -> void:
	_sim = null
	_visual_grid_to_world = grid_to_world
	_tracked_edge_ids = PackedInt32Array()
	_flow_distance = 0.0
	_refresh_flow_style()
	_rebuild_from_paths(edge_paths, wire_types)
	_refresh_process_state()
	if not _pellets.is_empty():
		_update_pellet_positions()


static func marker_kind_for_wire_type(wire_type: int) -> String:
	if PathInterpolator.is_power_line_wire_type(wire_type):
		return MARKER_KIND_DASH
	return MARKER_KIND_CIRCLE


func get_marker_kind(pellet: Polygon2D) -> String:
	if pellet == null:
		return MARKER_KIND_CIRCLE
	return str(pellet.get_meta("flow_marker_kind", MARKER_KIND_CIRCLE))


func _ready() -> void:
	add_to_group("settings_visual_listeners")
	_refresh_flow_style()
	_refresh_process_state()


func on_game_settings_changed(_settings) -> void:
	_refresh_flow_style()
	_tracked_edge_ids = PackedInt32Array()
	if _sim != null:
		_sync_network_routes(true)
	elif _visual_grid_to_world.is_valid():
		## Demo paths already rebuilt; restyle existing pellets.
		_ensure_pellet_count(_pellets.size())
	_refresh_process_state()
	if bool(_flow_style.get("visible", true)) and not _pellets.is_empty():
		_update_pellet_positions()


func _refresh_flow_style() -> void:
	_flow_style = GameSettingsScript.get_settings().get_flow_style()


## Keep processing while bound to a sim/demo so new edges can create pellets.
## Only stop when flow animations are explicitly OFF.
func _refresh_process_state() -> void:
	if not bool(_flow_style.get("visible", true)):
		set_process(false)
		for pellet in _pellets:
			if pellet != null:
				pellet.visible = false
		return
	set_process(_sim != null or _visual_grid_to_world.is_valid() or not _pellets.is_empty())


func reset_for_run() -> void:
	_routes.clear()
	_tracked_edge_ids = PackedInt32Array()
	_flow_distance = 0.0
	_visual_grid_to_world = Callable()
	_sim = null
	_clear_debug()
	for pellet in _pellets:
		if is_instance_valid(pellet):
			pellet.free()
	_pellets.clear()


func _process(delta: float) -> void:
	if not bool(_flow_style.get("visible", true)):
		for pellet in _pellets:
			if pellet != null:
				pellet.visible = false
		return
	if _sim != null:
		_sync_network_routes(false)
	elif not _visual_grid_to_world.is_valid():
		return
	if _pellets.is_empty():
		return
	var speed_mult: float = float(_flow_style.get("speed", 1.0))
	var cell_world: float = _cell_world_size(_grid_to_world_callable())
	_flow_distance += FLOW_SPEED_CELLS_PER_SECOND * cell_world * speed_mult * delta
	_update_pellet_positions()


func _flow_spacing_cells() -> float:
	var spacing_mult: float = float(_flow_style.get("spacing_mult", 1.0))
	return maxf(0.35, FLOW_SPACING_CELLS * spacing_mult)


func _cell_world_size(grid_to_world: Callable) -> float:
	if not grid_to_world.is_valid():
		return _FALLBACK_CELL_WORLD
	var a: Vector2 = grid_to_world.call(Vector3i(0, 0, 0))
	var b: Vector2 = grid_to_world.call(Vector3i(1, 0, 0))
	var width: float = a.distance_to(b)
	return width if width > 0.0 else _FALLBACK_CELL_WORLD


func _flow_spacing_world(grid_to_world: Callable) -> float:
	return _cell_world_size(grid_to_world) * _flow_spacing_cells()


func _flow_spacing_world_for(wire_type: int, grid_to_world: Callable) -> float:
	if PathInterpolator.is_power_line_wire_type(wire_type):
		var spacing_mult: float = float(_flow_style.get("spacing_mult", 1.0))
		return maxf(1.0, PowerLineVisualStyle.load_default().flow_marker_spacing() * spacing_mult)
	return _flow_spacing_world(grid_to_world)


func _pellet_radius() -> float:
	var from_cable := WirePathGeometry.CORE_WIDTH * PELLET_RADIUS_FROM_CABLE
	var base := clampf(from_cable, PELLET_RADIUS_MIN, PELLET_RADIUS_MAX)
	return base * float(_flow_style.get("size", 1.0))


func _pellet_count_for_length(route_length_world: float, spacing_world: float) -> int:
	if not bool(_flow_style.get("visible", true)):
		return 0
	if spacing_world <= 0.0 or route_length_world <= 0.0:
		return 0
	## Fixed physical spacing; short routes still get one travelling dot.
	var count: int = int(floor(route_length_world / spacing_world))
	return maxi(1, count)


func _rebuild_from_paths(edge_paths: Array, wire_types: Array = []) -> void:
	_routes.clear()
	var pellet_start: int = 0
	var grid_to_world := _grid_to_world_callable()
	for path_index in range(edge_paths.size()):
		var wire_type: int = GridGraphEdge.WireType.STANDARD
		if path_index < wire_types.size():
			wire_type = int(wire_types[path_index])
		var path: Array[Vector3i] = _normalize_route(edge_paths[path_index])
		if not PathInterpolator.validate_path(path, wire_type):
			continue
		var length: float = PathInterpolator.edge_length_world(path, grid_to_world, wire_type)
		if length <= 0.0:
			continue
		var spacing: float = _flow_spacing_world_for(wire_type, grid_to_world)
		var pellet_count: int = _pellet_count_for_length(length, spacing)
		_routes.append({
			"edge_id": path_index,
			"path": path,
			"length": length,
			"spacing": spacing,
			"wire_type": wire_type,
			"pellet_start": pellet_start,
			"pellet_count": pellet_count,
			"source": path[0],
			"target": path[path.size() - 1],
		})
		pellet_start += pellet_count
	_ensure_pellet_count(pellet_start)
	_refresh_process_state()
	_refresh_debug()


func _sync_network_routes(force: bool) -> void:
	if _sim == null or _sim.graph == null:
		return
	var edge_ids: Array[int] = _sim.graph.get_all_edge_ids()
	edge_ids.sort()
	var packed := PackedInt32Array(edge_ids)
	if not force and packed == _tracked_edge_ids:
		return
	_tracked_edge_ids = packed
	_routes.clear()
	var pellet_start: int = 0
	var grid_to_world := _grid_to_world_callable()
	for edge_id in edge_ids:
		var edge = _sim.graph.get_edge(edge_id)
		if edge == null:
			continue
		var wire_type: int = (
			int(edge.get_wire_type())
			if edge.has_method("get_wire_type")
			else GridGraphEdge.WireType.STANDARD
		)
		var path: Array[Vector3i] = _ordered_route_for_edge(edge)
		if not PathInterpolator.validate_path(path, wire_type):
			continue
		var length: float = PathInterpolator.edge_length_world(path, grid_to_world, wire_type)
		if length <= 0.0:
			continue
		var spacing: float = _flow_spacing_world_for(wire_type, grid_to_world)
		var pellet_count: int = _pellet_count_for_length(length, spacing)
		_routes.append({
			"edge_id": edge_id,
			"path": path,
			"length": length,
			"spacing": spacing,
			"wire_type": wire_type,
			"pellet_start": pellet_start,
			"pellet_count": pellet_count,
			"source": path[0],
			"target": path[path.size() - 1],
		})
		pellet_start += pellet_count
	_ensure_pellet_count(pellet_start)
	_refresh_process_state()
	_refresh_debug()


func _ordered_route_for_edge(edge) -> Array[Vector3i]:
	var path: Array[Vector3i] = _normalize_route(edge.get_grid_path())
	if path.size() < 2 or _sim == null or _sim.graph == null:
		return path
	var from_node = _sim.graph.get_node(edge.get_from_node_id())
	var to_node = _sim.graph.get_node(edge.get_to_node_id())
	if from_node == null or to_node == null:
		return path
	var source_cell: Vector3i = from_node.get_anchor_cell()
	var target_cell: Vector3i = to_node.get_anchor_cell()
	if path[0] == target_cell and path[path.size() - 1] == source_cell:
		path.reverse()
	elif path[0] != source_cell and path[path.size() - 1] == source_cell:
		path.reverse()
	elif path[0] != source_cell and path[path.size() - 1] != source_cell:
		var dist_start := _cell_distance_sq(path[0], source_cell)
		var dist_end := _cell_distance_sq(path[path.size() - 1], source_cell)
		if dist_end < dist_start:
			path.reverse()
	return path


func _normalize_route(raw_path: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell_variant in raw_path:
		var cell: Vector3i = cell_variant
		if path.is_empty() or path[path.size() - 1] != cell:
			path.append(cell)
	return path


func _cell_distance_sq(a: Vector3i, b: Vector3i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy


func _ensure_pellet_count(target_count: int) -> void:
	while _pellets.size() < target_count:
		var pellet := _make_pellet()
		add_child(pellet)
		_pellets.append(pellet)
	while _pellets.size() > target_count:
		var extra: Polygon2D = _pellets.pop_back()
		if extra != null:
			extra.queue_free()
	_restyle_pellets_for_routes()


func _restyle_pellets_for_routes() -> void:
	var radius := _pellet_radius()
	for pellet in _pellets:
		if pellet == null:
			continue
		pellet.visible = true
	for route in _routes:
		var wire_type: int = int(route.get("wire_type", GridGraphEdge.WireType.STANDARD))
		var start: int = int(route.get("pellet_start", 0))
		var count: int = int(route.get("pellet_count", 0))
		for i in range(count):
			var idx: int = start + i
			if idx < 0 or idx >= _pellets.size():
				continue
			var pellet: Polygon2D = _pellets[idx]
			if pellet == null:
				continue
			_apply_marker_style(pellet, radius, wire_type)


func _update_pellet_positions() -> void:
	var grid_to_world := _grid_to_world_callable()
	## Quantized world positions already drawn this frame — hide stacked duplicates
	## when multiple logical routes share a trunk segment.
	var occupied: Dictionary = {}
	var default_spacing: float = _flow_spacing_world(grid_to_world)
	for route in _routes:
		var length: float = float(route.get("length", 0.0))
		var pellet_count: int = int(route.get("pellet_count", 0))
		var pellet_start: int = int(route.get("pellet_start", 0))
		var spacing: float = float(route.get("spacing", default_spacing))
		if length <= 0.0 or pellet_count <= 0 or spacing <= 0.0:
			continue
		var path: Array[Vector3i] = route.get("path", [] as Array[Vector3i])
		var wire_type: int = int(route.get("wire_type", GridGraphEdge.WireType.STANDARD))
		## Shared phase in world units along the full cumulative route.
		## base = (time * speed) % spacing
		## distance = (base + i * spacing) % totalLength
		var base_phase: float = fmod(_flow_distance, spacing)
		if base_phase < 0.0:
			base_phase += spacing
		for pellet_index in range(pellet_count):
			var pellet: Polygon2D = _pellets[pellet_start + pellet_index]
			if pellet == null:
				continue
			var distance: float = fmod(base_phase + float(pellet_index) * spacing, length)
			if distance < 0.0:
				distance += length
			var world_pos: Vector2 = PathInterpolator.position_along_path_world(
				path,
				distance,
				grid_to_world,
				wire_type,
			)
			pellet.position = world_pos
			if PathInterpolator.is_power_line_wire_type(wire_type):
				pellet.rotation = PathInterpolator.rotation_along_path_world(
					path,
					distance,
					grid_to_world,
					wire_type,
				)
			else:
				pellet.rotation = 0.0
			var key := "%d:%d" % [int(round(world_pos.x)), int(round(world_pos.y))]
			if occupied.has(key):
				pellet.visible = false
			else:
				occupied[key] = true
				pellet.visible = true


func _make_pellet() -> Polygon2D:
	var pellet := Polygon2D.new()
	_apply_marker_style(pellet, _pellet_radius(), GridGraphEdge.WireType.STANDARD)
	VisualLayers.apply_wire_child(pellet, VisualLayers.WIRE_LINE_CORE + 1)
	return pellet


func _apply_marker_style(pellet: Polygon2D, radius: float, wire_type: int) -> void:
	var size_mult: float = float(_flow_style.get("size", 1.0))
	var base: Color = GlobalColoursScript.WIRE_FLOW_PELLET
	if PathInterpolator.is_power_line_wire_type(wire_type):
		var style: PowerLineVisualStyle = PowerLineVisualStyle.load_default()
		var half_x: float = style.flow_marker_length() * 0.5 * size_mult
		var half_y: float = style.flow_marker_thickness() * 0.5 * size_mult
		pellet.polygon = PackedVector2Array([
			Vector2(-half_x, -half_y),
			Vector2(half_x, -half_y),
			Vector2(half_x, half_y),
			Vector2(-half_x, half_y),
		])
		pellet.set_meta("flow_marker_kind", MARKER_KIND_DASH)
		base = style.flow_marker_colour()
	else:
		var points: PackedVector2Array = []
		for i in range(8):
			var angle := TAU * float(i) / 8.0
			points.append(Vector2(cos(angle), sin(angle)) * radius)
		pellet.polygon = points
		pellet.set_meta("flow_marker_kind", MARKER_KIND_CIRCLE)
		pellet.rotation = 0.0
	var opacity_mult: float = float(_flow_style.get("opacity", 1.0))
	pellet.color = Color(base.r, base.g, base.b, clampf(base.a * opacity_mult, 0.0, 1.0))


func _grid_to_world_callable() -> Callable:
	if _visual_grid_to_world.is_valid():
		return _visual_grid_to_world
	if _sim != null and typeof(_sim) != TYPE_DICTIONARY:
		if _sim.binding != null and _sim.binding.has_method("grid_to_world"):
			return Callable(_sim.binding, "grid_to_world")
	var grid_manager: Node = get_node_or_null("/root/GridManager")
	if grid_manager != null and grid_manager.has_method("grid_to_world"):
		return Callable(grid_manager, "grid_to_world")
	return func(cell: Vector3i) -> Vector2:
		return Vector2(cell.x * 64.0, cell.y * 64.0)


func _refresh_debug() -> void:
	_clear_debug()
	if not DEBUG_DRAW:
		return
	var grid_to_world := _grid_to_world_callable()
	for route in _routes:
		var path: Array[Vector3i] = route.get("path", [] as Array[Vector3i])
		if path.is_empty():
			continue
		print(
			"WireFlowDebug edge=%s source=%s target=%s route=%s pellets=%s"
			% [
				str(route.get("edge_id", -1)),
				str(path[0]),
				str(path[path.size() - 1]),
				str(path),
				str(route.get("pellet_count", 0)),
			]
		)
		for i in range(path.size()):
			var world: Vector2 = grid_to_world.call(path[i])
			var holder := Node2D.new()
			holder.position = world
			VisualLayers.apply_debug_label(holder)

			var dot := Polygon2D.new()
			var pts: PackedVector2Array = []
			for p in range(8):
				var angle := TAU * float(p) / 8.0
				pts.append(Vector2(cos(angle), sin(angle)) * 5.0)
			dot.polygon = pts
			if i == 0:
				dot.color = Color(0.2, 0.9, 0.3, 0.95)
			elif i == path.size() - 1:
				dot.color = Color(0.95, 0.2, 0.2, 0.95)
			else:
				dot.color = Color(1.0, 0.85, 0.2, 0.85)
			holder.add_child(dot)

			var label := Label.new()
			label.text = str(i)
			label.position = Vector2(6, -12)
			label.add_theme_font_size_override("font_size", 12)
			label.add_theme_color_override("font_color", Color(1, 1, 1))
			holder.add_child(label)
			_debug_nodes.append(holder)
			add_child(holder)

			if i < path.size() - 1:
				var next_world: Vector2 = grid_to_world.call(path[i + 1])
				var arrow := Line2D.new()
				arrow.width = 2.0
				arrow.default_color = Color(1.0, 0.9, 0.2, 0.9)
				arrow.begin_cap_mode = Line2D.LINE_CAP_ROUND
				arrow.end_cap_mode = Line2D.LINE_CAP_ROUND
				arrow.add_point(world)
				arrow.add_point(next_world)
				VisualLayers.apply_debug_label(arrow)
				_debug_nodes.append(arrow)
				add_child(arrow)


func _clear_debug() -> void:
	for node in _debug_nodes:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_debug_nodes.clear()
