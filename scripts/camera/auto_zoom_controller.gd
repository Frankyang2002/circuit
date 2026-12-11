extends Camera2D

const GameplaySafeArea = preload("gameplay_safe_area.gd")
const CameraReadability = preload("camera_readability.gd")

@export var auto_zoom_enabled := true
## One cell of surrounding world around currently PLAYABLE territory.
@export var playable_frame_margin_cells := 1
@export var min_zoom := Vector2(0.35, 0.35)
@export var max_zoom := Vector2(1.0, 1.0)
## Mid-level expansion zoom-out. Level-start framing stays immediate.
@export var zoom_transition_duration := 1.8

var _target_zoom := Vector2.ONE
var _target_position := Vector2.ZERO
var _zoom_tween: Tween = null
var _has_framed := false
var _framed_playable_origin := Vector2i.ZERO
var _framed_playable_size := Vector2i.ZERO


func _ready() -> void:
	_target_zoom = zoom
	_target_position = position
	ignore_rotation = true
	limit_smoothed = false
	var grid = get_node_or_null("/root/GridManager")
	if grid != null and not grid.field_expanded.is_connected(_on_field_expanded):
		grid.field_expanded.connect(_on_field_expanded)
	if MapRuntime != null and not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if MapRuntime != null and not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if MapRuntime != null and not MapRuntime.playfield_expanded.is_connected(_on_playfield_expanded):
		MapRuntime.playfield_expanded.connect(_on_playfield_expanded)
	if MapRuntime != null and not MapRuntime.region_unlocked.is_connected(_on_playfield_expanded):
		MapRuntime.region_unlocked.connect(_on_playfield_expanded)
	if not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)
	call_deferred("_bind_ui_resize_signals")
	call_deferred("_refresh_target_zoom")


func _on_viewport_resized() -> void:
	_refresh_target_zoom()


func _bind_ui_resize_signals() -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var inventory_bar = GameplaySafeArea.find_inventory_bar(viewport)
	if inventory_bar == null:
		return
	if inventory_bar.has_signal("layout_changed") and not inventory_bar.layout_changed.is_connected(_on_ui_layout_changed):
		inventory_bar.layout_changed.connect(_on_ui_layout_changed)
	var panel = inventory_bar.get_node_or_null("Root/BottomPanel")
	if panel is Control and not panel.resized.is_connected(_on_ui_layout_changed):
		panel.resized.connect(_on_ui_layout_changed)


func _on_ui_layout_changed() -> void:
	_refresh_target_zoom()


func _on_playfield_expanded(_new_playable_size: Vector2i) -> void:
	_refresh_target_zoom(true)


func _on_field_expanded(_new_draw_range: Vector2i) -> void:
	_refresh_target_zoom(true)


func _on_map_loaded(_map_def: MapDefinition) -> void:
	_has_framed = false
	_framed_playable_origin = Vector2i.ZERO
	_framed_playable_size = Vector2i.ZERO
	_refresh_target_zoom(false)


func _on_map_cleared() -> void:
	_has_framed = false
	_framed_playable_origin = Vector2i.ZERO
	_framed_playable_size = Vector2i.ZERO
	_refresh_target_zoom(false)


func _world_position_for_safe_rect_center(
	world_center: Vector2,
	safe_rect: Rect2,
	viewport_size: Vector2,
	zoom_value: float,
) -> Vector2:
	return CameraReadability.world_position_for_safe_rect_center(
		world_center,
		safe_rect,
		viewport_size,
		zoom_value,
	)


func _refresh_target_zoom(animate: bool = false) -> void:
	if not auto_zoom_enabled:
		return
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	var cell_size: Vector2 = grid.cell_size
	var viewport := get_viewport()
	var viewport_size: Vector2 = viewport.get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var safe_rect := GameplaySafeArea.get_gameplay_safe_rect(viewport)
	var safe_size: Vector2 = safe_rect.size
	if safe_size.x <= 0.0 or safe_size.y <= 0.0:
		return
	var origin := Vector2i.ZERO
	var size := Vector2i.ZERO
	var padded: Vector2 = Vector2.ZERO
	var world_center := Vector2.ZERO
	var visual_rect := Rect2()
	var frame_world := Rect2()
	if MapRuntime.active:
		origin = MapRuntime.get_playable_origin()
		size = MapRuntime.get_playable_size()
		if animate and _has_framed and origin == _framed_playable_origin and size == _framed_playable_size:
			return
		var playable_world: Rect2 = CameraReadability.playable_world_rect(origin, size, cell_size)
		world_center = CameraReadability.snap_to_half_cell(playable_world.get_center(), cell_size)
		var margin_cells: float = float(maxi(0, playable_frame_margin_cells))
		padded = playable_world.size + cell_size * margin_cells * 2.0
		frame_world = Rect2(playable_world.position - cell_size * margin_cells, padded)
		var vis_half: Vector2i = MapRuntime.get_visual_half_extents()
		visual_rect = CameraReadability.playable_world_rect(
			Vector2i(-vis_half.x, -vis_half.y),
			Vector2i(vis_half.x * 2 + 1, vis_half.y * 2 + 1),
			cell_size,
		)
	else:
		var half: Vector2i = grid.get_half_extents()
		origin = Vector2i(-half.x, -half.y)
		size = Vector2i(half.x * 2 + 1, half.y * 2 + 1)
		var fallback_world: Rect2 = CameraReadability.playable_world_rect(origin, size, cell_size)
		world_center = CameraReadability.snap_to_half_cell(fallback_world.get_center(), cell_size)
		padded = fallback_world.size + cell_size * 2.0
		frame_world = Rect2(fallback_world.position - cell_size, padded)
		visual_rect = fallback_world
	var floor_zoom: float = maxf(min_zoom.x, CameraReadability.MIN_GAMEPLAY_ZOOM)
	var uniform_zoom: float = CameraReadability.fit_uniform_zoom(
		padded,
		safe_size,
		floor_zoom,
		max_zoom.x,
	)
	if MapRuntime.active and uniform_zoom <= floor_zoom + 0.0001:
		var raw_zoom: float = minf(safe_size.x / padded.x, safe_size.y / padded.y) if padded.x > 0.0 and padded.y > 0.0 else floor_zoom
		if raw_zoom < floor_zoom:
			push_warning(
				"Playable territory %dx%d requires zoom %.3f below MIN_GAMEPLAY_ZOOM %.2f; clamping."
				% [size.x, size.y, raw_zoom, floor_zoom]
			)
	_target_zoom = Vector2(uniform_zoom, uniform_zoom)
	var should_animate: bool = animate and _has_framed and (
		origin != _framed_playable_origin or size != _framed_playable_size
	)
	if should_animate:
		var look_at: Vector2 = CameraReadability.world_point_at_safe_center(
			position,
			viewport_size,
			zoom.x,
			safe_rect,
		)
		var kept_center_pos: Vector2 = CameraReadability.world_position_for_safe_rect_center(
			look_at,
			safe_rect,
			viewport_size,
			uniform_zoom,
		)
		_target_position = CameraReadability.camera_pos_to_cover_world_rect(
			kept_center_pos,
			frame_world,
			viewport_size,
			uniform_zoom,
			safe_rect,
		)
	else:
		_target_position = _world_position_for_safe_rect_center(
			world_center,
			safe_rect,
			viewport_size,
			uniform_zoom,
		)
	var target_view: Rect2 = CameraReadability.viewport_world_rect(
		_target_position,
		viewport_size,
		uniform_zoom,
	)
	var limits: Rect2 = CameraReadability.limits_containing_view(visual_rect, target_view)
	if should_animate:
		var current_view: Rect2 = CameraReadability.viewport_world_rect(
			position,
			viewport_size,
			zoom.x,
		)
		limits = CameraReadability.limits_containing_view(limits, current_view)
	_apply_camera_limits(limits)
	_framed_playable_origin = origin
	_framed_playable_size = size
	_animate_to_target(should_animate, visual_rect, target_view)
	_has_framed = true


func _apply_camera_limits(limits: Rect2) -> void:
	limit_left = limits.position.x
	limit_top = limits.position.y
	limit_right = limits.position.x + limits.size.x
	limit_bottom = limits.position.y + limits.size.y
	limit_smoothed = false


func _animate_to_target(animate: bool, visual_rect: Rect2 = Rect2(), target_view: Rect2 = Rect2()) -> void:
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
		_zoom_tween = null
	if not animate or zoom_transition_duration <= 0.0:
		zoom = _target_zoom
		position = _target_position
		return
	_zoom_tween = create_tween()
	_zoom_tween.set_trans(Tween.TRANS_SINE)
	_zoom_tween.set_ease(Tween.EASE_OUT)
	_zoom_tween.set_parallel(true)
	_zoom_tween.tween_property(self, "zoom", _target_zoom, zoom_transition_duration)
	_zoom_tween.tween_property(self, "position", _target_position, zoom_transition_duration)
	if visual_rect.size.x > 0.0 and target_view.size.x > 0.0:
		_zoom_tween.finished.connect(
			func() -> void:
				_apply_camera_limits(CameraReadability.limits_containing_view(visual_rect, target_view))
		)
