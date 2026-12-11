# GridDrawer.gd — zone overlays only; terrain ground/grid handled by MapRoot.
extends Node2D

const ZoneRegionVisual = preload("res://scripts/visual/zone_region_visual.gd")
const UpgradeStateScript = preload("res://scripts/upgrades/upgrade_state.gd")

@export var line_color: Color = Color(185.0 / 255.0, 200.0 / 255.0, 215.0 / 255.0, 0.10)
@export var field_fill_color: Color = Color("#303A49")
@export var line_thickness := 1.0
@export var zone_corner_radius: float = 12.0

var _cells_by_tier: Dictionary = {}
var _membership_dirty: bool = true
var _drawn_zoom: float = -1.0
var _preview_end: Vector3i = Vector3i(999999, 999999, 0)
var _connected_zone_placement = null
var _membership_rebuild_count: int = 0
var _draw_count: int = 0


func _ready() -> void:
	set_process(false)
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if not MapRuntime.playfield_expanded.is_connected(_on_playfield_expanded):
		MapRuntime.playfield_expanded.connect(_on_playfield_expanded)
	if not MapRuntime.region_unlocked.is_connected(_on_playfield_expanded):
		MapRuntime.region_unlocked.connect(_on_playfield_expanded)
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_viewport_resized):
		viewport.size_changed.connect(_on_viewport_resized)
	if InputManager != null:
		if not InputManager.zone_drag_started.is_connected(_on_zone_drag_started):
			InputManager.zone_drag_started.connect(_on_zone_drag_started)
		if not InputManager.zone_drag_updated.is_connected(_on_zone_drag_updated):
			InputManager.zone_drag_updated.connect(_on_zone_drag_updated)
		if not InputManager.zone_drag_ended.is_connected(_on_zone_drag_ended):
			InputManager.zone_drag_ended.connect(_on_zone_drag_ended)
	_connect_zone_placement()
	call_deferred("_connect_zone_placement")
	_mark_membership_dirty()


func _draw() -> void:
	_draw_count += 1
	var cam := get_viewport().get_camera_2d()
	var zoom: float = cam.zoom.x if cam != null else 1.0
	_drawn_zoom = zoom
	var draw_range := GridManager.draw_range
	var cell_size := GridManager.cell_size
	var half_width: int = draw_range.x / 2
	var half_height: int = draw_range.y / 2
	var outline_width: float = maxf(2.5, line_thickness * 2.5) / zoom
	var corner_radius: float = minf(zone_corner_radius, cell_size.x * 0.42)

	if not MapRuntime.active:
		for x in range(-half_width, half_width + 1):
			for y in range(-half_height, half_height + 1):
				var cell := Vector3i(x, y, GameState.BASE)
				var world_pos := GridManager.grid_to_world(cell)
				var top_left := world_pos - cell_size * 0.5
				draw_rect(Rect2(top_left, cell_size), field_fill_color, true)
				draw_rect(Rect2(top_left, cell_size), line_color, false, line_thickness / zoom)

	_ensure_membership()
	ZoneRegionVisual.draw_placed_regions(
		self,
		_cells_by_tier,
		cell_size,
		corner_radius,
		outline_width,
	)
	_draw_zone_drag_preview(cell_size, corner_radius, outline_width)


func _draw_zone_drag_preview(
	cell_size: Vector2,
	corner_radius: float,
	outline_width: float,
) -> void:
	if not InputManager.is_zone_dragging():
		return
	var sim = _get_level_simulation()
	if sim == null or sim.upgrade_service == null or sim.zone_placement == null:
		return
	var tier: int = sim.upgrade_service.get_pending_zone_tier()
	if tier <= 0:
		return
	var preview: Dictionary = sim.zone_placement.evaluate_rectangle(
		InputManager.get_zone_drag_anchor(),
		InputManager.get_zone_drag_end(),
		tier,
	)
	var preview_cells: Array = preview.get("valid_cells", [])
	if preview_cells.is_empty():
		return
	var placeable_count: int = int(preview.get("placeable_count", preview_cells.size()))
	var will_place: Array = preview_cells.slice(0, placeable_count)
	var preview_set: Dictionary = ZoneRegionVisual.cell_set_from_cells(will_place)
	var all_valid: bool = (
		int(preview.get("invalid_count", 0)) == 0
		and placeable_count == preview_cells.size()
	)
	ZoneRegionVisual.draw_preview_region(
		self,
		preview_set,
		tier,
		cell_size,
		corner_radius,
		outline_width,
		all_valid,
	)


func _ensure_membership() -> void:
	if not _membership_dirty:
		return
	_cells_by_tier = ZoneRegionVisual.group_coords_by_tier(
		_gather_zone_coords(),
		_get_zone_tier,
	)
	_membership_dirty = false
	_membership_rebuild_count += 1


func _gather_zone_coords() -> Dictionary:
	var coords: Dictionary = {}
	var half: Vector2i = _visual_half()
	if MapRuntime.active and MapRuntime.map_definition != null:
		var lookup: Dictionary = MapRuntime.map_definition.get_authored_zone_lookup()
		for cell in lookup.keys():
			if _is_in_visual(cell, half):
				coords[cell] = true
	var sim = _get_level_simulation()
	if sim == null or sim.upgrade_service == null:
		return coords
	var state = sim.upgrade_service.state
	for key in state.zone_tier_by_cell.keys():
		var cell: Vector3i = UpgradeStateScript.cell_from_key(String(key))
		var coord := Vector2i(cell.x, cell.y)
		if _is_in_visual(coord, half):
			coords[coord] = true
	for key in state.infrastructure_zone_tier_by_cell.keys():
		var cell: Vector3i = UpgradeStateScript.cell_from_key(String(key))
		var coord := Vector2i(cell.x, cell.y)
		if _is_in_visual(coord, half):
			coords[coord] = true
	return coords


func _visual_half() -> Vector2i:
	if MapRuntime.active:
		return MapRuntime.get_visual_half_extents()
	return Vector2i(GridManager.draw_range.x / 2, GridManager.draw_range.y / 2)


func _is_in_visual(coord: Vector2i, half: Vector2i) -> bool:
	return (
		coord.x >= -half.x
		and coord.x <= half.x
		and coord.y >= -half.y
		and coord.y <= half.y
	)


func _get_zone_tier(cell: Vector3i) -> int:
	var coord := Vector2i(cell.x, cell.y)
	var sim = _get_level_simulation()
	if sim != null and sim.upgrade_service != null:
		var sim_tier: int = sim.upgrade_service.state.get_zone_tier(cell)
		if sim_tier > 0:
			return sim_tier
		if MapRuntime.active and MapRuntime.is_cell_in_maximum_map(coord):
			return sim_tier
	if MapRuntime.active and MapRuntime.map_definition != null:
		return MapRuntime.map_definition.get_zone_tier_at(coord)
	return 0


func _get_level_simulation():
	var main = get_parent()
	if main == null:
		return null
	return main.get_node_or_null("LevelSimulation")


func _connect_zone_placement() -> void:
	var sim = _get_level_simulation()
	if sim == null or sim.zone_placement == null:
		return
	if _connected_zone_placement == sim.zone_placement:
		return
	if (
		_connected_zone_placement != null
		and _connected_zone_placement.zones_changed.is_connected(_on_zones_changed)
	):
		_connected_zone_placement.zones_changed.disconnect(_on_zones_changed)
	_connected_zone_placement = sim.zone_placement
	if not _connected_zone_placement.zones_changed.is_connected(_on_zones_changed):
		_connected_zone_placement.zones_changed.connect(_on_zones_changed)


func _mark_membership_dirty() -> void:
	_membership_dirty = true
	queue_redraw()


func _on_zones_changed() -> void:
	_mark_membership_dirty()


func _on_map_loaded(_map_def: MapDefinition) -> void:
	_connect_zone_placement()
	_mark_membership_dirty()
	_begin_zoom_tracking()


func _on_map_cleared() -> void:
	_cells_by_tier = {}
	_mark_membership_dirty()


func _on_playfield_expanded(_new_playable_size: Vector2i) -> void:
	queue_redraw()
	_begin_zoom_tracking()


func _on_viewport_resized() -> void:
	_begin_zoom_tracking()
	queue_redraw()


func _on_zone_drag_started() -> void:
	_preview_end = InputManager.get_zone_drag_end()
	queue_redraw()


func _on_zone_drag_updated(end_cell: Vector3i) -> void:
	if end_cell == _preview_end:
		return
	_preview_end = end_cell
	queue_redraw()


func _on_zone_drag_ended() -> void:
	_preview_end = Vector3i(999999, 999999, 0)
	queue_redraw()


func _begin_zoom_tracking() -> void:
	_drawn_zoom = -1.0
	set_process(true)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var zoom: float = cam.zoom.x if cam != null else 1.0
	if _drawn_zoom < 0.0 or not is_equal_approx(zoom, _drawn_zoom):
		queue_redraw()
		return
	set_process(false)


func get_membership_rebuild_count_for_tests() -> int:
	return _membership_rebuild_count


func get_draw_count_for_tests() -> int:
	return _draw_count


func is_zone_process_enabled_for_tests() -> bool:
	return is_processing()


func get_cached_cells_by_tier_for_tests() -> Dictionary:
	_ensure_membership()
	return _cells_by_tier


func mark_zones_dirty_for_tests() -> void:
	_mark_membership_dirty()


func _exit_tree() -> void:
	if MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.disconnect(_on_map_loaded)
	if MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.disconnect(_on_map_cleared)
	if MapRuntime.playfield_expanded.is_connected(_on_playfield_expanded):
		MapRuntime.playfield_expanded.disconnect(_on_playfield_expanded)
	if MapRuntime.region_unlocked.is_connected(_on_playfield_expanded):
		MapRuntime.region_unlocked.disconnect(_on_playfield_expanded)
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_resized):
		viewport.size_changed.disconnect(_on_viewport_resized)
	if InputManager != null:
		if InputManager.zone_drag_started.is_connected(_on_zone_drag_started):
			InputManager.zone_drag_started.disconnect(_on_zone_drag_started)
		if InputManager.zone_drag_updated.is_connected(_on_zone_drag_updated):
			InputManager.zone_drag_updated.disconnect(_on_zone_drag_updated)
		if InputManager.zone_drag_ended.is_connected(_on_zone_drag_ended):
			InputManager.zone_drag_ended.disconnect(_on_zone_drag_ended)
	if (
		_connected_zone_placement != null
		and _connected_zone_placement.zones_changed.is_connected(_on_zones_changed)
	):
		_connected_zone_placement.zones_changed.disconnect(_on_zones_changed)
	_connected_zone_placement = null
