extends Camera2D

@export var auto_zoom_enabled := true
@export var auto_zoom_padding := Vector2(96.0, 96.0)
@export var min_zoom := Vector2(0.35, 0.35)
@export var max_zoom := Vector2(1.0, 1.0)
@export var zoom_transition_duration := 0.6

var _target_zoom := Vector2.ONE
var _zoom_tween: Tween = null


func _ready() -> void:
	_target_zoom = zoom
	var grid = get_node_or_null("/root/GridManager")
	if grid != null and not grid.field_expanded.is_connected(_on_field_expanded):
		grid.field_expanded.connect(_on_field_expanded)
	call_deferred("_refresh_target_zoom")


func _on_field_expanded(_new_draw_range: Vector2i) -> void:
	_refresh_target_zoom()


func _refresh_target_zoom() -> void:
	if not auto_zoom_enabled:
		return
	var grid = get_node_or_null("/root/GridManager")
	if grid == null:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var half: Vector2i = grid.get_half_extents()
	var playable_size := Vector2(
		float(half.x * 2 + 1) * grid.cell_size.x,
		float(half.y * 2 + 1) * grid.cell_size.y,
	)
	var padded := playable_size + auto_zoom_padding
	var fit_zoom := Vector2(
		viewport_size.x / padded.x,
		viewport_size.y / padded.y,
	)
	var uniform_zoom: float = minf(fit_zoom.x, fit_zoom.y)
	uniform_zoom = clampf(uniform_zoom, min_zoom.x, max_zoom.x)
	_target_zoom = Vector2(uniform_zoom, uniform_zoom)
	_animate_to_target_zoom()


func _animate_to_target_zoom() -> void:
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	if zoom_transition_duration <= 0.0:
		zoom = _target_zoom
		return
	_zoom_tween = create_tween()
	_zoom_tween.set_trans(Tween.TRANS_SINE)
	_zoom_tween.set_ease(Tween.EASE_IN_OUT)
	_zoom_tween.tween_property(self, "zoom", _target_zoom, zoom_transition_duration)
