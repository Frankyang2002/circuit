extends Control

const INDICATOR_SIZE: Vector2 = Vector2(16.0, 16.0)
const RADIAL_SHADER: Shader = preload(
	"res://scenes/ui/PacketIndicator/radial_packet_fill.gdshader"
)
const SILHOUETTE_SHADER: Shader = preload(
	"res://scenes/ui/PacketIndicator/packet_silhouette_colour.gdshader"
)

@onready var background_shape: TextureRect = $BackgroundShape
@onready var progress_shape: TextureRect = $ProgressShape
@onready var failure_overlay: TextureRect = $FailureOverlay

var _configured_texture: Texture2D
var _light_colour: Color = Color.WHITE
var _dark_colour: Color = Color.DARK_GRAY
var _is_configured: bool = false
var _background_material: ShaderMaterial
var _progress_material: ShaderMaterial
var _failure_material: ShaderMaterial


func _ready() -> void:
	custom_minimum_size = INDICATOR_SIZE
	size = INDICATOR_SIZE
	modulate = Color.WHITE
	_fit_layers_to_root()
	_background_material = _duplicate_shader_material(background_shape)
	_progress_material = _duplicate_shader_material(progress_shape)
	_failure_material = _duplicate_shader_material(failure_overlay)
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _background_material == null:
		background_shape.visible = false
	if _progress_material == null:
		progress_shape.visible = false
	if _failure_material == null:
		failure_overlay.visible = false
	_apply_configuration()
	var leftover_glow := get_node_or_null("RouteWarningGlow")
	if leftover_glow != null:
		leftover_glow.visible = false
	var leftover_outline := get_node_or_null("OutlineShape")
	if leftover_outline != null:
		leftover_outline.visible = false
	set_indicator_visible(true)


func configure(texture: Texture2D, light_colour: Color, dark_colour: Color) -> void:
	_configured_texture = texture
	_light_colour = light_colour
	_dark_colour = dark_colour
	_is_configured = true
	_apply_configuration()


## powered_remaining_ratio: 1.0 = full power, 0.0 = expired.
func show_powered(remaining_ratio: float) -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(_dark_colour)
	progress_shape.visible = true
	_set_progress_colour(_light_colour)
	_set_progress(
		clampf(remaining_ratio, 0.0, 1.0),
		true,
		true
	)


## Dark base; light tier fill grows anticlockwise from empty to full.
func show_production(production_ratio: float) -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(_dark_colour)
	progress_shape.visible = true
	_set_progress_colour(_light_colour)
	_set_progress(
		clampf(production_ratio, 0.0, 1.0),
		false,
		false
	)


func show_demand_filled(
	failure_remaining_ratio: float,
	is_critical: bool = false,
	_critical_window_fraction: float = -1.0,
) -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(Color.BLACK)
	progress_shape.visible = true
	var fill_ratio: float = clampf(failure_remaining_ratio, 0.0, 1.0)
	if is_critical:
		_set_progress_colour(Color(1.0, 1.0, 1.0, 1.0))
	else:
		_set_progress_colour(_light_colour)
	_set_progress(fill_ratio, true, true)
	failure_overlay.visible = false


func show_demand_empty(
	failure_remaining_ratio: float,
	is_critical: bool = false,
	_critical_window_fraction: float = -1.0,
) -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(Color.BLACK)
	progress_shape.visible = true
	var fill_ratio: float = clampf(failure_remaining_ratio, 0.0, 1.0)
	if is_critical:
		_set_progress_colour(Color(1.0, 1.0, 1.0, 1.0))
	else:
		_set_progress_colour(_dark_colour)
	_set_progress(fill_ratio, true, true)
	failure_overlay.visible = false


func get_demand_empty_fill_for_tests() -> float:
	if not progress_shape.visible:
		return -1.0
	if _progress_material == null:
		return -1.0
	return float(_progress_material.get_shader_parameter("progress"))


func show_demand_unpowered_slot() -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(_dark_colour)


func show_failed() -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(Color.BLACK)


func set_indicator_visible(value: bool) -> void:
	visible = value


func debug_show_fill(progress: float, clockwise: bool) -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(_dark_colour)
	progress_shape.visible = true
	_set_progress_colour(_light_colour)
	_set_progress(progress, clockwise, false)


func debug_show_overlay(overlay_progress: float) -> void:
	_reset_layers()
	background_shape.visible = true
	_set_background_colour(_light_colour)
	var amount: float = clampf(overlay_progress, 0.0, 1.0)
	if amount > 0.0:
		failure_overlay.visible = true
		_set_failure_colour(_dark_colour)
		_set_failure_progress(amount, true)


func _apply_configuration() -> void:
	if not is_node_ready() or not _is_configured:
		return
	if _configured_texture == null:
		return
	background_shape.texture = _configured_texture
	progress_shape.texture = _configured_texture
	failure_overlay.texture = _configured_texture


func _reset_layers() -> void:
	background_shape.visible = false
	progress_shape.visible = false
	failure_overlay.visible = false


func _set_background_colour(colour: Color) -> void:
	if _background_material == null:
		return
	if _background_material.shader == null:
		return
	background_shape.modulate = Color.WHITE
	_background_material.set_shader_parameter("fill_colour", colour)


func _set_progress_colour(colour: Color) -> void:
	if _progress_material == null:
		return
	if _progress_material.shader == null:
		return
	progress_shape.modulate = Color.WHITE
	_progress_material.set_shader_parameter("fill_colour", colour)


func _set_failure_colour(colour: Color) -> void:
	if _failure_material == null:
		return
	if _failure_material.shader == null:
		return
	failure_overlay.modulate = Color.WHITE
	_failure_material.set_shader_parameter("fill_colour", colour)


func _set_progress(value: float, clockwise: bool, removal_mode: bool) -> void:
	if _progress_material == null:
		return
	if _progress_material.shader == null:
		return
	_progress_material.set_shader_parameter(
		"progress",
		clampf(value, 0.0, 1.0)
	)
	_progress_material.set_shader_parameter("clockwise", clockwise)
	_progress_material.set_shader_parameter("removal_mode", removal_mode)


func _set_failure_progress(value: float, clockwise: bool) -> void:
	if _failure_material == null:
		return
	if _failure_material.shader == null:
		return
	_failure_material.set_shader_parameter(
		"progress",
		clampf(value, 0.0, 1.0)
	)
	_failure_material.set_shader_parameter("clockwise", clockwise)


func _duplicate_shader_material(node: CanvasItem) -> ShaderMaterial:
	var source := node.material as ShaderMaterial
	if source == null:
		push_error("PacketIndicator: %s has no ShaderMaterial" % node.name)
		return null
	if source.shader == null:
		push_error("PacketIndicator: %s ShaderMaterial has no shader assigned" % node.name)
		return _assign_fallback_material(node)
	var duplicated := source.duplicate(true) as ShaderMaterial
	if duplicated == null:
		push_error("PacketIndicator: failed to duplicate material on %s" % node.name)
		return _assign_fallback_material(node)
	if duplicated.shader == null:
		push_error("PacketIndicator: duplicated material on %s lost its shader" % node.name)
		duplicated.shader = _shader_for_node(node)
	if duplicated.shader == null:
		push_error("PacketIndicator: unable to recover shader on %s" % node.name)
		return null
	node.material = duplicated
	return duplicated


func _assign_fallback_material(node: CanvasItem) -> ShaderMaterial:
	var shader: Shader = _shader_for_node(node)
	if shader == null:
		push_error("PacketIndicator: shader preload is null for %s" % node.name)
		return null
	var fallback := ShaderMaterial.new()
	fallback.shader = shader
	node.material = fallback
	return fallback


func _shader_for_node(node: CanvasItem) -> Shader:
	if node == background_shape:
		return SILHOUETTE_SHADER
	return RADIAL_SHADER


func _fit_layers_to_root() -> void:
	for layer in [background_shape, progress_shape, failure_overlay]:
		if layer == null:
			continue
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.modulate = Color.WHITE
