extends RefCounted

const GameplaySafeArea = preload("../camera/gameplay_safe_area.gd")

## Hard floor for auto-zoom. The camera must never go below this value.
const MIN_GAMEPLAY_ZOOM := 0.35
const REFERENCE_VIEWPORT_SIZE := Vector2(1920.0, 1080.0)
const DEFAULT_CELL_SIZE := Vector2(64.0, 64.0)
## One cell of surrounding world around currently PLAYABLE territory.
const PLAYABLE_FRAME_MARGIN_CELLS := 1
const DEFAULT_MARGIN_CELLS := PLAYABLE_FRAME_MARGIN_CELLS


static func min_gameplay_zoom() -> float:
	return MIN_GAMEPLAY_ZOOM


static func playable_frame_rect(
	origin: Vector2i,
	size: Vector2i,
	margin_cells: int = PLAYABLE_FRAME_MARGIN_CELLS,
) -> Rect2i:
	if size.x <= 0 or size.y <= 0:
		return Rect2i()
	var margin: int = maxi(0, margin_cells)
	return Rect2i(
		origin.x - margin,
		origin.y - margin,
		size.x + margin * 2,
		size.y + margin * 2,
	)


static func playable_center_cells(origin: Vector2i, size: Vector2i) -> Vector2:
	if size.x <= 0 or size.y <= 0:
		return Vector2.ZERO
	return Vector2(origin) + (Vector2(size) - Vector2.ONE) * 0.5


static func playable_world_rect(origin: Vector2i, size: Vector2i, cell_size: Vector2) -> Rect2:
	if size.x <= 0 or size.y <= 0 or cell_size.x <= 0.0 or cell_size.y <= 0.0:
		return Rect2()
	var top_left := Vector2(
		(float(origin.x) - 0.5) * cell_size.x,
		(float(origin.y) - 0.5) * cell_size.y,
	)
	return Rect2(
		top_left,
		Vector2(float(size.x) * cell_size.x, float(size.y) * cell_size.y),
	)


static func snap_to_half_cell(world: Vector2, cell_size: Vector2) -> Vector2:
	if cell_size.x <= 0.0 or cell_size.y <= 0.0:
		return world
	var step := cell_size * 0.5
	return Vector2(
		round(world.x / step.x) * step.x,
		round(world.y / step.y) * step.y,
	)


## Camera2D.position that projects `world_center` onto `safe_rect.get_center()`.
## Godot maps world W to screen: (W - camera_position) * zoom + viewport_size * 0.5
static func world_position_for_safe_rect_center(
	world_center: Vector2,
	safe_rect: Rect2,
	viewport_size: Vector2,
	zoom_value: float,
) -> Vector2:
	if zoom_value <= 0.0:
		return world_center
	var viewport_center: Vector2 = viewport_size * 0.5
	return world_center + (viewport_center - safe_rect.get_center()) / zoom_value


static func world_point_at_safe_center(
	camera_pos: Vector2,
	viewport_size: Vector2,
	zoom_value: float,
	safe_rect: Rect2,
) -> Vector2:
	if zoom_value <= 0.0:
		return camera_pos
	var viewport_center: Vector2 = viewport_size * 0.5
	return camera_pos + (safe_rect.get_center() - viewport_center) / zoom_value


static func project_world_to_screen(
	world_pos: Vector2,
	camera_pos: Vector2,
	zoom_value: float,
	viewport_size: Vector2,
) -> Vector2:
	return (world_pos - camera_pos) * zoom_value + viewport_size * 0.5


static func fit_uniform_zoom(
	padded_px: Vector2,
	safe_size: Vector2,
	min_zoom_value: float = MIN_GAMEPLAY_ZOOM,
	max_zoom_value: float = 1.0,
) -> float:
	if padded_px.x <= 0.0 or padded_px.y <= 0.0 or safe_size.x <= 0.0 or safe_size.y <= 0.0:
		return maxf(min_zoom_value, 1.0)
	var uniform: float = minf(safe_size.x / padded_px.x, safe_size.y / padded_px.y)
	if uniform < min_zoom_value:
		uniform = min_zoom_value
	return minf(uniform, max_zoom_value)


static func viewport_world_rect(camera_pos: Vector2, viewport_size: Vector2, zoom_value: float) -> Rect2:
	if zoom_value <= 0.0:
		return Rect2()
	var world_size: Vector2 = viewport_size / zoom_value
	return Rect2(camera_pos - world_size * 0.5, world_size)


static func safe_world_rect(
	camera_pos: Vector2,
	viewport_size: Vector2,
	zoom_value: float,
	safe_rect: Rect2,
) -> Rect2:
	if zoom_value <= 0.0:
		return Rect2()
	var viewport_center: Vector2 = viewport_size * 0.5
	return Rect2(
		camera_pos + (safe_rect.position - viewport_center) / zoom_value,
		safe_rect.size / zoom_value,
	)


## Keep `current_pos` unless the camera must pan so `world_rect` stays inside the safe view.
static func camera_pos_to_cover_world_rect(
	current_pos: Vector2,
	world_rect: Rect2,
	viewport_size: Vector2,
	zoom_value: float,
	safe_rect: Rect2,
) -> Vector2:
	var visible: Rect2 = safe_world_rect(current_pos, viewport_size, zoom_value, safe_rect)
	if visible.size.x <= 0.0 or visible.size.y <= 0.0 or world_rect.size.x <= 0.0 or world_rect.size.y <= 0.0:
		return current_pos
	var shift := Vector2.ZERO
	if world_rect.size.x > visible.size.x + 0.01:
		shift.x = world_rect.get_center().x - visible.get_center().x
	elif world_rect.position.x < visible.position.x:
		shift.x = world_rect.position.x - visible.position.x
	elif world_rect.position.x + world_rect.size.x > visible.position.x + visible.size.x:
		shift.x = (world_rect.position.x + world_rect.size.x) - (visible.position.x + visible.size.x)
	if world_rect.size.y > visible.size.y + 0.01:
		shift.y = world_rect.get_center().y - visible.get_center().y
	elif world_rect.position.y < visible.position.y:
		shift.y = world_rect.position.y - visible.position.y
	elif world_rect.position.y + world_rect.size.y > visible.position.y + visible.size.y:
		shift.y = (world_rect.position.y + world_rect.size.y) - (visible.position.y + visible.size.y)
	return current_pos + shift


## Grow visual-terrain limits so they never clamp away from the intended view.
static func limits_containing_view(visual_rect: Rect2, view_rect: Rect2) -> Rect2:
	if visual_rect.size.x <= 0.0 or visual_rect.size.y <= 0.0:
		return view_rect
	if view_rect.size.x <= 0.0 or view_rect.size.y <= 0.0:
		return visual_rect
	return visual_rect.merge(view_rect).grow(1.0)


static func safe_rect_margins(
	playable_world: Rect2,
	camera_pos: Vector2,
	zoom_value: float,
	viewport_size: Vector2,
	safe_rect: Rect2,
) -> Dictionary:
	var top_left: Vector2 = project_world_to_screen(
		playable_world.position, camera_pos, zoom_value, viewport_size
	)
	var bottom_right: Vector2 = project_world_to_screen(
		playable_world.position + playable_world.size, camera_pos, zoom_value, viewport_size
	)
	return {
		"left": top_left.x - safe_rect.position.x,
		"right": safe_rect.position.x + safe_rect.size.x - bottom_right.x,
		"top": top_left.y - safe_rect.position.y,
		"bottom": safe_rect.position.y + safe_rect.size.y - bottom_right.y,
	}


static func reference_safe_size() -> Vector2:
	var bottom: float = GameplaySafeArea.DEFAULT_BOTTOM_INVENTORY_HEIGHT + GameplaySafeArea.BOTTOM_MARGIN
	return Vector2(
		REFERENCE_VIEWPORT_SIZE.x,
		maxf(1.0, REFERENCE_VIEWPORT_SIZE.y - bottom),
	)


static func required_zoom(
	playable_size_cells: Vector2i,
	cell_size: Vector2 = DEFAULT_CELL_SIZE,
	safe_size: Vector2 = Vector2.ZERO,
	margin_cells: float = DEFAULT_MARGIN_CELLS,
) -> float:
	if playable_size_cells.x <= 0 or playable_size_cells.y <= 0:
		return 1.0
	if safe_size.x <= 0.0 or safe_size.y <= 0.0:
		safe_size = reference_safe_size()
	var padded := Vector2(
		(float(playable_size_cells.x) + margin_cells * 2.0) * cell_size.x,
		(float(playable_size_cells.y) + margin_cells * 2.0) * cell_size.y,
	)
	if padded.x <= 0.0 or padded.y <= 0.0:
		return 1.0
	return minf(safe_size.x / padded.x, safe_size.y / padded.y)


static func fits_min_zoom(
	playable_size_cells: Vector2i,
	cell_size: Vector2 = DEFAULT_CELL_SIZE,
	safe_size: Vector2 = Vector2.ZERO,
	margin_cells: float = DEFAULT_MARGIN_CELLS,
	min_zoom: float = MIN_GAMEPLAY_ZOOM,
) -> bool:
	return required_zoom(playable_size_cells, cell_size, safe_size, margin_cells) >= min_zoom - 0.0001


static func validate_stage_set(
	stage_set,
	cell_size: Vector2 = DEFAULT_CELL_SIZE,
	safe_size: Vector2 = Vector2.ZERO,
	margin_cells: float = DEFAULT_MARGIN_CELLS,
	min_zoom: float = MIN_GAMEPLAY_ZOOM,
) -> Dictionary:
	var failing: Array[int] = []
	var zooms: Array[float] = []
	if stage_set == null:
		return {"ok": false, "failing_stages": failing, "zooms": zooms, "reason": "no_stage_set"}
	for stage in range(stage_set.stage_count()):
		var bounds: Rect2i = stage_set.bounding_rect(stage)
		var zoom: float = required_zoom(bounds.size, cell_size, safe_size, margin_cells)
		zooms.append(zoom)
		if zoom < min_zoom - 0.0001:
			failing.append(stage)
	return {
		"ok": failing.is_empty(),
		"failing_stages": failing,
		"zooms": zooms,
		"min_zoom": min_zoom,
	}


static func validate_map_definition(
	map_def: MapDefinition,
	cell_size: Vector2 = DEFAULT_CELL_SIZE,
	safe_size: Vector2 = Vector2.ZERO,
	margin_cells: float = DEFAULT_MARGIN_CELLS,
	min_zoom: float = MIN_GAMEPLAY_ZOOM,
) -> Dictionary:
	var ExpansionGeneratorScript = load("res://scripts/map/expansion_generator.gd")
	var stage_set = ExpansionGeneratorScript.build_stage_set(map_def)
	var result := validate_stage_set(stage_set, cell_size, safe_size, margin_cells, min_zoom)
	result["map_id"] = map_def.map_id if map_def != null else &""
	return result
