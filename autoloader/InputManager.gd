extends Node2D

const BASE = GameState.BASE
const PlacementDraftScript = preload("res://scripts/sim/placement_draft.gd")
const PlacementSnapScript = preload("res://scripts/sim/placement_snap.gd")
const GraphOpResultScript = preload("res://scripts/sim/graph/graph_op_result.gd")
const PlacementRejectionScript = preload("res://scripts/sim/placement_rejection.gd")
const GraphNodeKindScript = preload("res://scripts/sim/graph/graph_node_kind.gd")
const WirePathGeometryScript = preload("res://scripts/sim/wire_path_geometry.gd")
const VisualLayersScript = preload("../scripts/visual/visual_layers.gd")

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
var _proposed_cycle_color := Color("#FF5A36")
var _snap_highlight: Line2D = null
var _snap_target_cell: Vector3i = Vector3i.ZERO
var _snap_active := false


func _ready() -> void:
	position = Vector2(0, 0)
	create_preview_circle()
	_create_snap_highlight()


func create_preview_circle() -> void:
	preview_circle = Polygon2D.new()
	preview_ring = Line2D.new()
	var radius = 12.0
	var points = 32
	var circle_points: Array[Vector2] = []
	for i in points:
		var angle = TAU * i / points
		var p = Vector2(cos(angle), sin(angle)) * radius
		circle_points.append(p)

	preview_circle.polygon = circle_points
	preview_circle.color = Color("#00B7C2")
	VisualLayersScript.apply_wire_child(preview_circle, VisualLayersScript.WIRE_JOINT_FILL)
	add_child(preview_circle)

	preview_ring.width = 4.0
	preview_ring.default_color = Color("#003C42")
	preview_ring.closed = true
	for p in circle_points:
		preview_ring.add_point(p)
	VisualLayersScript.apply_wire_child(preview_ring, VisualLayersScript.WIRE_JOINT_RING)
	add_child(preview_ring)


func _create_snap_highlight() -> void:
	_snap_highlight = Line2D.new()
	_snap_highlight.width = 36.0
	_snap_highlight.default_color = Color("#FFD45A")
	_snap_highlight.closed = true
	_snap_highlight.visible = false
	VisualLayersScript.apply_wire_child(_snap_highlight, VisualLayersScript.WIRE_JOINT_RING + 1)
	add_child(_snap_highlight)


func _process(_delta: float) -> void:
	layer_view = BASE
	if is_dragging:
		preview_circle.show()
		preview_ring.show()
		extend_active_draft()
		_update_drag_preview()
	elif is_deleting:
		manage_wire_deletion()
	else:
		_clear_snap_highlight()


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
	_update_snap_highlight(snap)

	var target_cell: Vector3i = snap["cell"]
	if not is_dragging:
		return

	if curr_position == target_cell:
		return
	if GridManager.grid_radius_check(mouse_world, curr_position, 64):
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
	sim.placement.extend_draft(_draft, curr_position)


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
	var blocked: bool = preview_state.get("blocked_by_inventory", false)
	var core_color := Color("#00B7C2")
	var sheath_color := Color("#003C42")
	if blocked:
		core_color = Color("#FF5A36")
		sheath_color = Color("#7A2200")
	draw_draft_preview(
		preview_state["path_cells"],
		preview_state["proposed_endpoint"],
		snap["snapped"] and not blocked,
		core_color,
		sheath_color,
		preview_state.get("blocked_endpoint", Vector3i.ZERO),
		blocked,
	)


func draw_draft_preview(
	path_cells: Array[Vector3i],
	proposed_endpoint: Vector3i = Vector3i.ZERO,
	endpoint_snapped: bool = false,
	core_color := Color("#00B7C2"),
	sheath_color := Color("#003C42"),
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
	for segment in geometry["segments"]:
		_draw_preview_segment(segment["from"], segment["to"], core_color, sheath_color)

	for joint_cell in geometry["wire_joint_cells"]:
		_draw_preview_joint(joint_cell, core_color, sheath_color)

	if not full_path.is_empty():
		var end_world := GridManager.grid_to_world(full_path[full_path.size() - 1])
		preview_circle.global_position = end_world
		preview_ring.global_position = end_world
		if endpoint_snapped:
			preview_circle.color = Color("#FFD45A")
			preview_ring.default_color = Color("#7A5A00")
		else:
			preview_circle.color = core_color
			preview_ring.default_color = sheath_color

	if show_blocked_endpoint and blocked_endpoint != Vector3i.ZERO:
		var blocked_world := GridManager.grid_to_world(blocked_endpoint)
		_draw_preview_joint(blocked_endpoint, Color("#FF5A36"), Color("#7A2200"))
		preview_circle.global_position = blocked_world
		preview_ring.global_position = blocked_world
		preview_circle.color = Color("#FF5A36")
		preview_ring.default_color = Color("#7A2200")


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
) -> void:
	var world_from := GridManager.grid_to_world(from_cell)
	var world_to := GridManager.grid_to_world(to_cell)

	var sheath = Line2D.new()
	sheath.width = WirePathGeometryScript.SHEATH_WIDTH
	sheath.default_color = sheath_color
	sheath.add_point(world_from)
	sheath.add_point(world_to)
	VisualLayersScript.apply_wire_child(sheath, VisualLayersScript.WIRE_LINE_SHEATH)
	lines.append(sheath)
	add_child(sheath)

	var core = Line2D.new()
	core.width = WirePathGeometryScript.CORE_WIDTH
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


func _update_snap_highlight(snap: Dictionary) -> void:
	if not is_dragging:
		_clear_snap_highlight()
		return
	if not snap.get("snapped", false):
		_clear_snap_highlight()
		return

	_snap_active = true
	_snap_target_cell = snap["cell"]
	var center := GridManager.grid_to_world(_snap_target_cell)
	var radius := 28.0
	_snap_highlight.clear_points()
	for i in range(32):
		var angle := TAU * i / 32.0
		_snap_highlight.add_point(center + Vector2(cos(angle), sin(angle)) * radius)
	_snap_highlight.visible = true


func _clear_snap_highlight() -> void:
	_snap_active = false
	_snap_target_cell = Vector3i.ZERO
	if _snap_highlight:
		_snap_highlight.visible = false
		_snap_highlight.clear_points()


func _placement_input_allowed() -> bool:
	if GameState.game_state != GameState.NORMAL:
		return false
	var sim = _get_level_simulation()
	if sim != null and sim.has_method("is_placement_input_allowed"):
		return sim.is_placement_input_allowed()
	return true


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
	if event is InputEventMouseButton:
		if _placement_input_allowed():
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				if _try_speed_token_at_cursor():
					return
				if _try_place_building_at_cursor():
					return
				start_wire_drag()
			elif event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
				release_drag()
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				if _try_reclaim_building_at_cursor():
					return
				is_deleting = true
				manage_wire_deletion()
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.is_released():
				is_deleting = false
		elif GameState.game_state == GameState.CHOOSING:
			clear_preview_lines()
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and GameState.chosen_entity:
				var entity: Entity = GridManager.get_infrastructure(
					GridManager.world_to_grid(get_global_mouse_position(), BASE)
				)
				if entity == null:
					GridManager.add_entity(
						GridManager.world_to_grid(get_global_mouse_position(), BASE),
						GameState.chosen_entity,
					)
					GameManager.transition_state_normal()
				elif entity is Wire:
					var new_entity = GameState.chosen_entity
					GridManager.remove_entity(entity)
					GridManager.add_entity(
						GridManager.world_to_grid(get_global_mouse_position(), BASE),
						GameState.chosen_entity,
					)
					GameManager.transition_state_normal()


func start_wire_drag() -> void:
	var sim = _get_sim()
	if sim == null:
		return
	if not _can_begin_wire_placement(sim):
		return

	var snap: Dictionary = sim.placement.resolve_snap_target(get_global_mouse_position())
	var cell: Vector3i = snap["cell"]
	if not GridManager.grid.has(cell):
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
	preview_circle.color = Color("#FF5A36")
	preview_circle.show()
	preview_ring.show()
	preview_ring.default_color = Color("#7A2200")


func release_drag() -> void:
	_clear_snap_highlight()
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
			sim.placement.extend_draft(_draft, endpoint)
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
		PlacementRejectionScript.log_rejection(null, path_length)
		return
	var sim = _get_sim()
	if sim != null and sim.placement != null:
		sim.placement.last_rejection_code = result.code
		sim.placement.last_draft_state = "rejected"
	PlacementRejectionScript.log_rejection(result, path_length)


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


func _can_begin_wire_placement(sim) -> bool:
	if sim.placement != null and sim.placement.placement_debug_free_wires:
		return true
	if sim.upgrade_service != null:
		var wire_type: int = sim.placement.draft_wire_type if sim.placement != null else 0
		return sim.upgrade_service.get_wire_length_available(wire_type) > 0
	return GameState.wire_inventory[BASE] > 0


func _try_speed_token_at_cursor() -> bool:
	var sim = _get_sim()
	if sim == null or sim.upgrade_service == null or not sim.upgrade_service.speed_token_mode_active:
		return false
	var cell: Vector3i = GridManager.world_to_grid(get_global_mouse_position(), BASE)
	var node = sim.graph.get_node_at_cell(cell) if sim.graph != null else null
	if node == null:
		return false
	var result: Dictionary = sim.upgrade_service.try_apply_speed_token(node.get_id())
	return result.get("ok", false)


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
	var result: Dictionary = sim.building_placement.commit_place(cell, slot_id)
	if result.get("ok", false):
		sim.upgrade_service.cancel_placement_mode()
		return true
	return false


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
