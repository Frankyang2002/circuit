# GridDrawer.gd
extends Node2D

const ZoneRegionVisual = preload("res://scripts/visual/zone_region_visual.gd")

@export var line_color: Color = Color(1, 1, 1, 0.25)
@export var field_fill_color: Color = Color(0.06, 0.08, 0.12, 0.55)
@export var line_thickness := 1.0
@export var zone_corner_radius: float = 12.0


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return

	var zoom := cam.zoom.x
	var draw_range := GridManager.draw_range
	var cell_size := GridManager.cell_size
	var half_width: int = draw_range.x / 2
	var half_height: int = draw_range.y / 2
	var outline_width: float = maxf(2.5, line_thickness * 2.5) / zoom
	var corner_radius: float = minf(zone_corner_radius, cell_size.x * 0.42)

	for x in range(-half_width, half_width + 1):
		for y in range(-half_height, half_height + 1):
			var cell := Vector3i(x, y, GameState.BASE)
			var world_pos := GridManager.grid_to_world(cell)
			var top_left := world_pos - cell_size * 0.5
			draw_rect(Rect2(top_left, cell_size), field_fill_color, true)

	var placed_by_tier: Dictionary = ZoneRegionVisual.collect_cells_by_tier(_get_zone_tier)
	ZoneRegionVisual.draw_placed_regions(
		self,
		placed_by_tier,
		cell_size,
		corner_radius,
		outline_width,
	)

	for x in range(-half_width, half_width + 1):
		for y in range(-half_height, half_height + 1):
			var cell := Vector3i(x, y, GameState.BASE)
			var world_pos := GridManager.grid_to_world(cell)
			var top_left := world_pos - cell_size * 0.5
			draw_rect(Rect2(top_left, cell_size), line_color, false, line_thickness / zoom)
	_draw_zone_drag_preview(placed_by_tier, cell_size, corner_radius, outline_width)


func _draw_zone_drag_preview(
	placed_by_tier: Dictionary,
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
	var existing: Dictionary = placed_by_tier.get(tier, {})
	var merged_preview: Dictionary = preview_set.duplicate()
	for key in preview_set.keys():
		for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var neighbor: Vector2i = key + offset
			if existing.has(neighbor):
				merged_preview[neighbor] = true
	var all_valid: bool = (
		int(preview.get("invalid_count", 0)) == 0
		and placeable_count == preview_cells.size()
	)
	ZoneRegionVisual.draw_preview_region(
		self,
		merged_preview,
		tier,
		cell_size,
		corner_radius,
		outline_width,
		all_valid,
	)


func _get_zone_tier(cell: Vector3i) -> int:
	var sim = _get_level_simulation()
	if sim == null or sim.upgrade_service == null:
		return 0
	return sim.upgrade_service.state.get_zone_tier(cell)


func _get_level_simulation():
	var main = get_parent()
	if main == null:
		return null
	return main.get_node_or_null("LevelSimulation")


func _process(_delta: float) -> void:
	queue_redraw()
