extends Node2D

const BASE = GameState.BASE
const PlacementDraftScript = preload("res://scripts/sim/placement_draft.gd")
const PlacementSnapScript = preload("res://scripts/sim/placement_snap.gd")
const PowerLineDraftScript = preload("res://scripts/sim/power_line_draft.gd")
const GraphOpResultScript = preload("res://scripts/sim/graph/graph_op_result.gd")
const PlacementRejectionScript = preload("res://scripts/sim/placement_rejection.gd")
const GraphNodeKindScript = preload("res://scripts/sim/graph/graph_node_kind.gd")
const WirePathGeometryScript = preload("res://scripts/sim/wire_path_geometry.gd")
const VisualLayersScript = preload("../scripts/visual/visual_layers.gd")
const TierVisualsScript = preload("res://scripts/visual/tier_visuals.gd")
const PowerLineTowerMarkerScript = preload("res://scenes/Entities/power_line/power_line_tower_marker.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

signal zone_drag_started()
signal zone_drag_updated(end_cell: Vector3i)
signal zone_drag_ended()

var lines: Array[Line2D] = [] as Array[Line2D]
var preview_joints: Array[Node2D] = [] as Array[Node2D]
var CARDINAL_DIRECTIONS = [
	Vector2.RIGHT,
	Vector2.UP,
	Vector2.LEFT,
	Vector2.DOWN,
]

var curr_position: Vector3i
var prev_position: Vector3i
var is_dragging = false
var is_deleting = false
var layer_view = BASE
var preview_circle: Polygon2D = null
var preview_ring: Line2D = null
var _draft = null
var _power_line_draft = null
var _power_line_drag_active := false
var _proposed_cycle_color: Color = Color("#FF5A36")
var _zone_drag_active := false
var _zone_drag_anchor := Vector3i.ZERO
var _zone_drag_end := Vector3i.ZERO


func _ready() -> void:
	position = Vector2(0, 0)
	_proposed_cycle_color = GlobalColoursScript.WIRE_PREVIEW_INVALID
	create_preview_circle()


func create_preview_circle() -> void:
	preview_circle = Polygon2D.new()
	preview_ring = Line2D.new()
	var circle_points: Array[Vector2] = WirePathGeometryScript.make_joint_points()
	preview_circle.polygon = circle_points
	preview_circle.color = GlobalColoursScript.WIRE_NODE
	VisualLayersScript.apply_wire_child(preview_circle, VisualLayersScript.WIRE_JOINT_FILL)
	add_child(preview_circle)

	preview_ring.width = WirePathGeometryScript.JOINT_STROKE_WIDTH
	preview_ring.default_color = GlobalColoursScript.WIRE_NODE_RING
	preview_ring.closed = true
	for p in circle_points:
		preview_ring.add_point(p)
	VisualLayersScript.apply_wire_child(preview_ring, VisualLayersScript.WIRE_JOINT_RING)
	add_child(preview_ring)
	preview_circle.hide()
	preview_ring.hide()


func reset_previews_for_run() -> void:
	if is_dragging:
		return
	is_dragging = false
	is_deleting = false
	_power_line_drag_active = false
	var was_zone_drag: bool = _zone_drag_active
	_zone_drag_active = false
	_draft = null
	_power_line_draft = null
	clear_preview_lines()
	if preview_circle != null:
		preview_circle.hide()
	if preview_ring != null:
		preview_ring.hide()
	if was_zone_drag:
		zone_drag_ended.emit()


func _process(_delta: float) -> void:
	if _zone_drag_active:
		_emit_zone_drag_if_end_changed()
	layer_view = BASE
	if is_dragging:
		preview_circle.show()
		preview_ring.show()
		extend_active_draft()
		_update_drag_preview()
	elif _power_line_draft != null and _power_line_draft.is_active:
		preview_circle.hide()
		preview_ring.hide()
		_update_power_line_preview()
	elif _is_power_line_mode(_get_sim()):
		preview_circle.hide()
		preview_ring.hide()
		_update_power_line_start_preview()
	elif is_deleting:
		var sim = _get_sim()
		if _has_active_token_or_building_placement(sim):
			is_deleting = false
			return
		manage_wire_deletion()
	else:
		if preview_circle != null:
			preview_circle.hide()
		if preview_ring != null:
			preview_ring.hide()
		## Clear leftover power-line pole previews when leaving the mode.
		if not preview_joints.is_empty() and not is_dragging:
			clear_preview_lines()


func _get_sim():
	return GridManager.get_level_simulation()


func extend_active_draft() -> void:
	if _draft == null or not _draft.is_active:
		return

	var sim = _get_sim()
	if sim == null:
		return

	var mouse_world := get_global_mouse_position()
	var snap: Dictionary = sim.placement.resolve_snap_target(mouse_world)

	var target_cell: Vector3i = snap["cell"]
	if not is_dragging:
		return

	if curr_position == target_cell:
		return

	prev_position = curr_position
	var step := PlacementSnapScript.dominant_cardinal_step(
		GridManager.grid_to_world(curr_position),
		GridManager.grid_to_world(target_cell),
	)
	if step == Vector2i.ZERO:
		step = dominant_cardinal_step_world(
			GridManager.grid_to_world(curr_position),
			mouse_world,
		)
	if step == Vector2i.ZERO:
		return

	curr_position = prev_position + Vector3i(step.x, step.y, BASE)
	if not sim.placement.extend_draft(_draft, curr_position):
		curr_position = prev_position


func dominant_cardinal_step_world(from_world: Vector2, to_world: Vector2) -> Vector2i:
	var delta := to_world - from_world
	if absf(delta.x) >= absf(delta.y):
		if absf(delta.x) < 0.001:
			return Vector2i.ZERO
		return Vector2i(int(sign(delta.x)), 0)
	if absf(delta.y) < 0.001:
		return Vector2i.ZERO
	return Vector2i(0, int(sign(delta.y)))


func _update_drag_preview() -> void:
	if _draft == null:
		return
	var sim = _get_sim()
	if sim == null:
		return

	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var endpoint: Vector3i = snap["cell"]
	var preview_state: Dictionary = sim.placement.get_draft_preview_state(_draft, endpoint)
	var blocked: bool = (
		preview_state.get("blocked_by_inventory", false)
		or preview_state.get("blocked_by_reverse_overlap", false)
		or preview_state.get("blocked_by_obstruction", false)
	)
	var core_color := GlobalColoursScript.WIRE_CORE
	var sheath_color := GlobalColoursScript.WIRE_SHEATH
	if blocked:
		core_color = GlobalColoursScript.WIRE_PREVIEW_INVALID
		sheath_color = GlobalColoursScript.WIRE_PREVIEW_INVALID
	draw_draft_preview(
		preview_state["path_cells"],
		preview_state["proposed_endpoint"],
		false,
		core_color,
		sheath_color,
		preview_state.get("blocked_endpoint", Vector3i.ZERO),
		blocked,
	)


func draw_draft_preview(
	path_cells: Array[Vector3i],
	proposed_endpoint: Vector3i = Vector3i.ZERO,
	endpoint_snapped: bool = false,
	core_color := Color("3d3d3dff"),
	sheath_color := Color("000000ff"),
	blocked_endpoint: Vector3i = Vector3i.ZERO,
	show_blocked_endpoint: bool = false,
) -> void:
	clear_preview_lines()
	var full_path: Array[Vector3i] = WirePathGeometryScript.build_ordered_path(
		path_cells,
		proposed_endpoint,
		proposed_endpoint != Vector3i.ZERO,
	)
	var geometry: Dictionary = WirePathGeometryScript.derive(full_path)
	## Preview = centre-to-centre unique path segments only (no floating joint discs).
	for segment in geometry["segments"]:
		_draw_preview_segment(segment["from"], segment["to"], core_color, sheath_color)

	if not full_path.is_empty():
		var end_world := GridManager.grid_to_world(full_path[full_path.size() - 1])
		preview_circle.global_position = end_world
		preview_ring.global_position = end_world
		preview_circle.show()
		preview_ring.show()
		if endpoint_snapped:
			preview_circle.color = GlobalColoursScript.WIRE_CORE
			preview_ring.default_color = GlobalColoursScript.WIRE_SHEATH
		else:
			preview_circle.color = core_color
			preview_ring.default_color = sheath_color

	if show_blocked_endpoint and blocked_endpoint != Vector3i.ZERO:
		var blocked_world := GridManager.grid_to_world(blocked_endpoint)
		preview_circle.global_position = blocked_world
		preview_ring.global_position = blocked_world
		preview_circle.color = GlobalColoursScript.WIRE_PREVIEW_INVALID
		preview_ring.default_color = GlobalColoursScript.WIRE_PREVIEW_INVALID
		preview_circle.show()
		preview_ring.show()


func _draw_preview_joint(cell: Vector3i, core_color: Color, sheath_color: Color) -> void:
	var world := GridManager.grid_to_world(cell)
	var holder := Node2D.new()
	holder.global_position = world
	VisualLayersScript.apply_wire_preview_root(holder)

	var polygon := Polygon2D.new()
	polygon.polygon = WirePathGeometryScript.make_joint_points()
	polygon.color = core_color
	VisualLayersScript.apply_wire_child(polygon, VisualLayersScript.WIRE_JOINT_FILL)
	holder.add_child(polygon)

	var ring := Line2D.new()
	ring.width = WirePathGeometryScript.JOINT_STROKE_WIDTH
	ring.default_color = sheath_color
	ring.closed = true
	for point in WirePathGeometryScript.make_joint_points():
		ring.add_point(point)
	VisualLayersScript.apply_wire_child(ring, VisualLayersScript.WIRE_JOINT_RING)
	holder.add_child(ring)

	preview_joints.append(holder)
	add_child(holder)


func _draw_preview_segment(
	from_cell: Vector3i,
	to_cell: Vector3i,
	core_color: Color,
	sheath_color: Color,
	use_power_line_width: bool = false,
) -> void:
	var world_from := GridManager.grid_to_world(from_cell)
	var world_to := GridManager.grid_to_world(to_cell)

	var sheath = Line2D.new()
	sheath.width = (
		WirePathGeometryScript.POWER_LINE_SHEATH_WIDTH
		if use_power_line_width
		else WirePathGeometryScript.SHEATH_WIDTH
	)
	sheath.begin_cap_mode = Line2D.LINE_CAP_ROUND
	sheath.end_cap_mode = Line2D.LINE_CAP_ROUND
	sheath.joint_mode = Line2D.LINE_JOINT_ROUND
	sheath.antialiased = true
	sheath.default_color = sheath_color
	sheath.add_point(world_from)
	sheath.add_point(world_to)
	VisualLayersScript.apply_wire_child(sheath, VisualLayersScript.WIRE_LINE_SHEATH)
	lines.append(sheath)
	add_child(sheath)

	var core = Line2D.new()
	core.width = (
		WirePathGeometryScript.POWER_LINE_CORE_WIDTH
		if use_power_line_width
		else WirePathGeometryScript.CORE_WIDTH
	)
	core.begin_cap_mode = Line2D.LINE_CAP_ROUND
	core.end_cap_mode = Line2D.LINE_CAP_ROUND
	core.joint_mode = Line2D.LINE_JOINT_ROUND
	core.antialiased = true
	core.default_color = core_color
	core.add_point(world_from)
	core.add_point(world_to)
	VisualLayersScript.apply_wire_child(core, VisualLayersScript.WIRE_LINE_CORE)
	lines.append(core)
	add_child(core)


func clear_preview_lines() -> void:
	for line in lines:
		if line:
			line.queue_free()
	lines.clear()
	for joint in preview_joints:
		if joint:
			joint.queue_free()
	preview_joints.clear()


func _placement_input_allowed() -> bool:
	if GameState.is_token_drag_active():
		return false
	if GameState.game_state != GameState.NORMAL:
		return false
	var sim = _get_level_simulation()
	if sim != null and sim.has_method("is_placement_input_allowed"):
		return sim.is_placement_input_allowed()
	return true


func _has_active_token_or_building_placement(sim) -> bool:
	if sim == null or sim.upgrade_service == null:
		return false
	var service = sim.upgrade_service
	if service.is_building_placement_mode():
		return true
	if service.is_zone_placement_mode():
		return true
	if service.is_power_line_placement_mode():
		return true
	if service.demolish_mode_active or service.speed_token_mode_active:
		return true
	if service.placement_mode == "standard_wire":
		return true
	return false


func _debug_log_placement_input(message: String) -> void:
	if not GameState.show_debug_ui:
		return
	print("[PlacementInput] %s" % message)


func _get_level_simulation():
	if GridManager != null:
		return GridManager.get_level_simulation()
	return null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_D and _placement_input_allowed():
			_debug_deliver_sink_under_cursor()
		if event.keycode == KEY_U and _placement_input_allowed():
			_try_speed_token_at_cursor()
		if event.keycode == KEY_ESCAPE and _placement_input_allowed():
			if _cancel_power_line_placement():
				get_viewport().set_input_as_handled()
				return
			var sim = _get_sim()
			if is_dragging:
				is_dragging = false
				_draft = null
				clear_preview_lines()
				get_viewport().set_input_as_handled()
				return
			if sim != null and sim.upgrade_service != null and _has_active_token_or_building_placement(sim):
				sim.upgrade_service.cancel_placement_mode()
				get_viewport().set_input_as_handled()
				return
	if event is InputEventMouseButton:
		if _placement_input_allowed():
			var sim = _get_sim()
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				_debug_log_placement_input(
					"left_press mode=%s cell=%s"
					% [
						_sim_placement_mode_label(sim),
						str(GridManager.world_to_grid(get_global_mouse_position(), BASE)),
					]
				)
				if _try_demolish_at_cursor():
					return
				if _try_speed_token_at_cursor():
					return
				if _start_zone_drag():
					return
				if _try_place_building_at_cursor():
					return
				if _handle_power_line_press():
					return
				start_wire_drag()
			elif event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
				if _release_zone_drag():
					return
				if _handle_power_line_release():
					return
				release_drag()
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				if _has_active_token_or_building_placement(sim):
					_debug_log_placement_input(
						"right_press blocked deletion mode=%s"
						% _sim_placement_mode_label(sim)
					)
					if sim != null and sim.upgrade_service != null:
						sim.upgrade_service.cancel_placement_mode()
					is_deleting = false
					return
				if _cancel_power_line_placement():
					return
				if _try_reclaim_building_at_cursor():
					return
				is_deleting = true
				manage_wire_deletion()
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.is_released():
				is_deleting = false


func start_wire_drag() -> void:
	var sim = _get_sim()
	if sim == null:
		return
	if sim.upgrade_service != null and sim.upgrade_service.is_power_line_placement_mode():
		return
	if not _can_begin_wire_placement(sim):
		return

	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var cell: Vector3i = snap["cell"]
	if not _is_placeable_cell(cell):
		return

	_draft = sim.placement.begin_draft(cell)
	if not _draft.is_active:
		_show_invalid_start_feedback(cell)
		return

	is_dragging = true
	curr_position = _draft.start_cell
	prev_position = _draft.start_cell
	_update_drag_preview()


func _show_invalid_start_feedback(cell: Vector3i) -> void:
	var entity: Entity = GridManager.get_infrastructure(cell)
	if entity != null and entity.has_method("loop_indication"):
		entity.loop_indication()
	preview_circle.global_position = GridManager.grid_to_world(cell)
	preview_circle.color = GlobalColoursScript.WIRE_PREVIEW_INVALID
	preview_circle.show()
	preview_ring.show()
	preview_ring.default_color = GlobalColoursScript.WIRE_PREVIEW_INVALID


func release_drag() -> void:
	if preview_circle:
		preview_circle.hide()
	if preview_ring:
		preview_ring.hide()
	if not is_dragging:
		clear_preview_lines()
		return
	is_dragging = false

	var sim = _get_sim()
	if sim == null:
		clear_preview_lines()
		_draft = null
		return

	if _draft == null or not _draft.is_active:
		_log_release_rejection(_inactive_draft_result(_draft), 0)
		clear_preview_lines()
		_draft = null
		return

	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var endpoint: Vector3i = snap["cell"]
	if not _draft.draft_cells.is_empty():
		var last_cell: Vector3i = _draft.draft_cells[_draft.draft_cells.size() - 1]
		if PlacementDraftScript.is_cardinal_adjacent(last_cell, endpoint):
			if sim.placement.extend_draft(_draft, endpoint):
				curr_position = endpoint

	var path_length: int = _draft.get_ordered_path().size()
	var preview = sim.placement.preview_commit(_draft)
	if preview == null:
		_log_release_rejection(
			GraphOpResultScript.failure(
				GraphOpResultScript.Code.INVALID_PATH,
				"Preview returned no result.",
			),
			path_length,
		)
		draw_draft_preview(_draft.get_ordered_path(), endpoint, snap["snapped"], _proposed_cycle_color, Color("#7A2200"))
		_draft = null
		clear_preview_lines()
		return
	if not preview.ok:
		_log_release_rejection(preview, path_length)
		draw_draft_preview(_draft.get_ordered_path(), endpoint, snap["snapped"], _proposed_cycle_color, Color("#7A2200"))
		if preview.code == GraphOpResultScript.Code.CYCLE_DETECTED:
			_show_cycle_feedback(preview)
		_draft = null
		clear_preview_lines()
		return

	var result = sim.placement.commit_draft(_draft)
	if result == null or not result.ok:
		var failure = result
		if failure == null:
			failure = GraphOpResultScript.failure(
				GraphOpResultScript.Code.INVALID_PATH,
				"Commit returned no result.",
			)
		_log_release_rejection(failure, path_length)
		draw_draft_preview(_draft.get_ordered_path(), endpoint, snap["snapped"], _proposed_cycle_color, Color("#7A2200"))
		if failure.code == GraphOpResultScript.Code.CYCLE_DETECTED:
			_show_cycle_feedback(failure)
	clear_preview_lines()
	_draft = null


func _inactive_draft_result(draft):
	if draft != null and draft.reject_code != GraphOpResultScript.Code.OK:
		return GraphOpResultScript.failure(draft.reject_code, draft.reject_reason)
	return GraphOpResultScript.failure(
		GraphOpResultScript.Code.INCOMPLETE_DRAFT,
		"No active draft.",
	)


func _log_release_rejection(result, path_length: int) -> void:
	if result == null:
		return
	var sim = _get_sim()
	if sim != null and sim.placement != null:
		sim.placement.last_rejection_code = result.code
		sim.placement.last_draft_state = "rejected"


func _show_cycle_feedback(result) -> void:
	if result == null:
		return
	for edge_id in result.cycle_edge_ids:
		sim_highlight_edge(edge_id)


func sim_highlight_edge(edge_id: int) -> void:
	var sim = _get_sim()
	if sim == null:
		return
	sim.placement.highlight_logical_edge(edge_id)


func manage_wire_deletion() -> void:
	var sim = _get_sim()
	if sim == null:
		return
	var mouse_world: Vector2 = get_global_mouse_position()
	var selection: Dictionary = sim.placement.resolve_delete_selection(mouse_world)
	var edge_id: int = selection.get("edge_id", -1)
	if edge_id == -1:
		var failure = GraphOpResultScript.failure(
			GraphOpResultScript.Code.EDGE_NOT_FOUND,
			"No logical edge at the selected position.",
		)
		PlacementRejectionScript.log_delete_failure(
			selection.get("cell", Vector3i.ZERO),
			edge_id,
			false,
			false,
			failure,
		)
		return
	sim.placement.highlight_deletion_preview_selection(selection)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		sim.placement.delete_connection_selection(selection)


func _debug_deliver_sink_under_cursor() -> void:
	var sim = _get_sim()
	if sim == null or sim.sinks == null:
		return
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	var node = sim.graph.get_node_at_cell(cell)
	if node == null:
		return
	if node.get_kind() != GraphNodeKindScript.Kind.SINK:
		return
	sim.sinks.debug_deliver_active_request_for_sink(node.get_id())


func _can_begin_power_line_placement(sim) -> bool:
	if sim.placement != null and sim.placement.placement_debug_free_wires:
		return true
	if sim.upgrade_service != null:
		return sim.upgrade_service.get_power_line_available() > 0
	return false


func _is_power_line_mode(sim) -> bool:
	return sim != null and sim.upgrade_service != null and sim.upgrade_service.is_power_line_placement_mode()


func _handle_power_line_press() -> bool:
	var sim = _get_sim()
	if not _is_power_line_mode(sim):
		return false
	if not _can_begin_power_line_placement(sim):
		return true
	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var cell: Vector3i = snap["cell"]
	if not _is_placeable_cell(cell):
		return true
	_power_line_drag_active = true
	if _power_line_draft == null or not _power_line_draft.is_active:
		_power_line_draft = sim.placement.begin_power_line_draft(cell)
		if not _power_line_draft.is_active:
			_show_invalid_start_feedback(cell)
			_power_line_draft = null
		return true
	if _power_line_draft.awaiting_second:
		_commit_power_line_at(cell)
	return true


func _handle_power_line_release() -> bool:
	if not _power_line_drag_active:
		return false
	_power_line_drag_active = false
	var sim = _get_sim()
	if not _is_power_line_mode(sim):
		return false
	if _power_line_draft == null or not _power_line_draft.is_active or not _power_line_draft.awaiting_second:
		return true
	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var cell: Vector3i = snap["cell"]
	if cell != _power_line_draft.start_cell:
		_commit_power_line_at(cell)
	return true


func _commit_power_line_at(cell: Vector3i) -> void:
	var sim = _get_sim()
	if sim == null or _power_line_draft == null:
		return
	var preview = sim.placement.preview_power_line_commit(_power_line_draft, cell)
	if preview == null or not preview.ok:
		if preview != null and preview.code == GraphOpResultScript.Code.CYCLE_DETECTED:
			_show_cycle_feedback(preview)
		clear_preview_lines()
		sim.placement.cancel_power_line_draft(_power_line_draft)
		_power_line_draft = null
		return
	var result = sim.placement.commit_power_line_draft(_power_line_draft, cell)
	if result == null or not result.ok:
		if result != null and result.code == GraphOpResultScript.Code.CYCLE_DETECTED:
			_show_cycle_feedback(result)
	clear_preview_lines()
	_power_line_draft = null
	if sim.upgrade_service != null and sim.upgrade_service.get_power_line_available() <= 0:
		if not sim.placement.placement_debug_free_wires:
			sim.upgrade_service.cancel_placement_mode()


func _cancel_power_line_placement() -> bool:
	if _power_line_draft == null or not _power_line_draft.is_active:
		return false
	var sim = _get_sim()
	if sim != null:
		sim.placement.cancel_power_line_draft(_power_line_draft)
	clear_preview_lines()
	_power_line_draft = null
	_power_line_drag_active = false
	return true


func _update_power_line_preview() -> void:
	var sim = _get_sim()
	if sim == null or _power_line_draft == null or not _power_line_draft.is_active:
		return
	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var end_cell: Vector3i = snap["cell"]
	clear_preview_lines()
	var state: Dictionary = sim.placement.get_power_line_preview_state(_power_line_draft, end_cell)
	var valid: bool = state.get("valid", false) and not state.get("blocked_by_inventory", false)
	var core_color := GlobalColoursScript.WIRE_CORE if valid else GlobalColoursScript.WIRE_PREVIEW_INVALID
	var sheath_color := GlobalColoursScript.WIRE_SHEATH if valid else Color("#7A2200")
	_draw_preview_segment(_power_line_draft.start_cell, end_cell, core_color, sheath_color, true)
	_draw_power_line_preview_icon(_power_line_draft.start_cell, valid)
	_draw_power_line_preview_icon(end_cell, valid)


func _update_power_line_start_preview() -> void:
	var sim = _get_sim()
	if sim == null or sim.placement == null:
		return
	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var cell: Vector3i = snap["cell"]
	clear_preview_lines()
	var valid: bool = (
		_is_placeable_cell(cell)
		and sim.placement.can_begin_power_line_at(cell)
		and _can_begin_power_line_placement(sim)
	)
	_draw_power_line_preview_icon(cell, valid)


func _draw_power_line_preview_icon(cell: Vector3i, valid: bool) -> void:
	var world := GridManager.grid_to_world(cell)
	var holder := Node2D.new()
	holder.global_position = world
	VisualLayersScript.apply_wire_preview_root(holder)
	var sprite := Sprite2D.new()
	## Reuse the placed tower art (pgplace), not the inventory token icon.
	sprite.texture = PowerLineTowerMarkerScript.placed_texture()
	sprite.centered = true
	if sprite.texture != null:
		TierVisualsScript.fit_sprite_to_cell(sprite, TierVisualsScript.BUILDING_TARGET_PIXELS)
	if valid:
		sprite.modulate = Color(1.0, 1.0, 1.0, 0.72)
	else:
		sprite.modulate = Color(
			GlobalColoursScript.WIRE_PREVIEW_INVALID.r,
			GlobalColoursScript.WIRE_PREVIEW_INVALID.g,
			GlobalColoursScript.WIRE_PREVIEW_INVALID.b,
			0.78,
		)
	holder.add_child(sprite)
	preview_joints.append(holder)
	add_child(holder)


func _can_begin_wire_placement(sim) -> bool:
	if sim.placement != null and sim.placement.placement_debug_free_wires:
		return true
	if sim.upgrade_service != null:
		return sim.upgrade_service.get_wire_length_available() > 0
	return false


func _is_placeable_cell(cell: Vector3i) -> bool:
	if GridManager.has_method("is_base_cell_in_bounds"):
		return GridManager.is_base_cell_in_bounds(cell)
	return GridManager.grid.has(cell)


func _try_demolish_at_cursor() -> bool:
	var sim = _get_sim()
	if sim == null or sim.upgrade_service == null or not sim.upgrade_service.demolish_mode_active:
		return false
	if sim.sink_demolish == null:
		return false
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	var entity: Entity = GridManager.get_infrastructure(cell)
	if entity == null:
		return false
	var result: Dictionary = sim.sink_demolish.try_demolish(entity)
	if result.get("ok", false):
		sim.upgrade_service.summary_changed.emit()
		if not sim.upgrade_service.has_inventory_for_slot("demolish"):
			sim.upgrade_service.cancel_placement_mode()
		return true
	return false


func _try_speed_token_at_cursor() -> bool:
	var sim = _get_sim()
	if sim == null or sim.upgrade_service == null or not sim.upgrade_service.speed_token_mode_active:
		return false
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	var result: Dictionary = sim.upgrade_service.try_apply_inventory_to_cell("speed_token", cell)
	return result.get("ok", false)


func is_zone_dragging() -> bool:
	return _zone_drag_active


func get_zone_drag_anchor() -> Vector3i:
	return _zone_drag_anchor


func get_zone_drag_end() -> Vector3i:
	if _zone_drag_active:
		return _zone_drag_end
	return _zone_cell_at_mouse()


func _emit_zone_drag_if_end_changed() -> void:
	var end_cell: Vector3i = _zone_cell_at_mouse()
	if end_cell == _zone_drag_end:
		return
	_zone_drag_end = end_cell
	zone_drag_updated.emit(end_cell)


func _zone_cell_at_mouse() -> Vector3i:
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	if GridManager.has_method("clamp_to_base_cell"):
		return GridManager.clamp_to_base_cell(cell)
	if GridManager.has_method("is_base_cell_in_bounds"):
		return cell if GridManager.is_base_cell_in_bounds(cell) else _zone_drag_anchor
	return cell


func _start_zone_drag() -> bool:
	var sim = _get_sim()
	if sim == null or sim.upgrade_service == null:
		return false
	if not sim.upgrade_service.is_zone_placement_mode():
		return false
	if sim.upgrade_service.get_pending_zone_tier() <= 0:
		return false
	var tier: int = sim.upgrade_service.get_pending_zone_tier()
	if not sim.upgrade_service.has_inventory_for_slot("zone_t%d" % tier):
		return false
	_zone_drag_active = true
	_zone_drag_anchor = _zone_cell_at_mouse()
	_zone_drag_end = _zone_drag_anchor
	zone_drag_started.emit()
	zone_drag_updated.emit(_zone_drag_end)
	return true


func _release_zone_drag() -> bool:
	if not _zone_drag_active:
		return false
	_zone_drag_active = false
	zone_drag_ended.emit()
	var sim = _get_sim()
	if sim == null or sim.upgrade_service == null or sim.zone_placement == null:
		return true
	var tier: int = sim.upgrade_service.get_pending_zone_tier()
	if tier <= 0:
		return true
	var end_cell: Vector3i = get_zone_drag_end()
	sim.zone_placement.commit_rectangle(_zone_drag_anchor, end_cell, tier)
	if not sim.upgrade_service.has_inventory_for_slot("zone_t%d" % tier):
		sim.upgrade_service.cancel_placement_mode()
	return true


func _try_place_building_at_cursor() -> bool:
	var sim = _get_sim()
	if sim == null or sim.upgrade_service == null or sim.building_placement == null:
		return false
	if not sim.upgrade_service.is_building_placement_mode():
		return false
	var slot_id: String = sim.upgrade_service.get_building_slot_id_for_mode()
	if slot_id.is_empty():
		return false
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	var tokens_before: int = _inventory_count_for_slot(sim.upgrade_service, slot_id)
	var can_apply: bool = sim.upgrade_service.can_apply_inventory_to_cell(slot_id, cell)
	_debug_log_placement_input(
		"building slot=%s cell=%s can_apply=%s tokens_before=%d"
		% [slot_id, str(cell), str(can_apply).to_lower(), tokens_before]
	)
	var result: Dictionary = sim.building_placement.commit_place(cell, slot_id)
	if not result.get("ok", false):
		_debug_log_placement_input(
			"building rejected reason=%s tokens_after=%d"
			% [
				String(result.get("reason", "unknown")),
				_inventory_count_for_slot(sim.upgrade_service, slot_id),
			]
		)
		return true
	sim.upgrade_service.cancel_placement_mode()
	_debug_log_placement_input(
		"building placed slot=%s tokens_after=%d"
		% [slot_id, _inventory_count_for_slot(sim.upgrade_service, slot_id)]
	)
	return true


func _inventory_count_for_slot(service, slot_id: String) -> int:
	if service == null or service.inventory == null:
		return 0
	match slot_id:
		"universal_generator":
			return service.inventory.universal_generator_tokens
		"transformer_up":
			return service.inventory.generic_step_up_tokens
		"transformer_down":
			return service.inventory.generic_step_down_tokens
		_:
			if slot_id.begins_with("generator_t"):
				return service.inventory.get_generator_token_count(
					int(slot_id.substr("generator_t".length()))
				)
	return 0


func _sim_placement_mode_label(sim) -> String:
	if sim == null or sim.upgrade_service == null:
		return "none"
	return String(sim.upgrade_service.placement_mode)


func _try_reclaim_building_at_cursor() -> bool:
	var sim = _get_sim()
	if sim == null or sim.building_placement == null:
		return false
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	var entity: Entity = GridManager.get_infrastructure(cell)
	if not sim.building_placement.is_reclaimable(entity):
		return false
	var result: Dictionary = sim.building_placement.reclaim_building(entity)
	return result.get("ok", false)
