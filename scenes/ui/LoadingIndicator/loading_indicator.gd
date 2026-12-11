extends Control
## World-space packet fill used by generators and power-line poles.

const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")
const TierVisuals = preload("res://scripts/visual/tier_visuals.gd")
const VisualLayers = preload("res://scripts/visual/visual_layers.gd")

const ANCHOR_NAME := "ProductionIndicatorAnchor"
const OFFSET := Vector2(0.0, -46.0)

var _fill: Control = null
var _tier: int = -1
var _token: int = -1


static func attach_to(host: Node) -> Control:
	if host == null:
		return null
	var existing: Node = host.get_node_or_null(ANCHOR_NAME)
	if existing != null and existing.has_method("show_progress") and existing.has_method("ensure_ready"):
		existing.ensure_ready()
		return existing as Control
	var script: GDScript = load("res://scenes/ui/LoadingIndicator/loading_indicator.gd") as GDScript
	var indicator: Control = script.new() as Control
	indicator.name = ANCHOR_NAME
	if existing != null:
		var insert_index: int = existing.get_index()
		existing.name = "_RetiredProductionAnchor"
		host.add_child(indicator)
		host.move_child(indicator, insert_index)
		existing.queue_free()
	else:
		host.add_child(indicator)
	if indicator.has_method("ensure_ready"):
		indicator.ensure_ready()
	return indicator


func _ready() -> void:
	ensure_ready()


func ensure_ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate = Color.WHITE
	position = OFFSET
	VisualLayers.apply_indicator_overlay(self)
	_ensure_fill()
	if _fill != null:
		VisualLayers.apply_indicator_overlay(_fill)


func show_progress(packet_tier: int, progress: float, token: int = 0) -> void:
	ensure_ready()
	if _fill == null:
		return
	var tier: int = maxi(1, mini(5, packet_tier))
	if tier != _tier or token != _token:
		_tier = tier
		_token = token
		_fill.configure(
			TierVisuals.get_packet_texture(tier),
			TierVisuals.get_light_colour(tier),
			TierVisuals.get_dark_colour(tier),
		)
	visible = true
	_fill.set_indicator_visible(true)
	_fill.show_production(clampf(progress, 0.0, 1.0))
	_recenter_fill()


func hide_progress() -> void:
	_tier = -1
	_token = -1
	if _fill != null:
		_fill.set_indicator_visible(false)


func is_progress_visible() -> bool:
	return _fill != null and _fill.visible


func get_packet_tier() -> int:
	return _tier


func get_fill() -> Control:
	return _fill


func _ensure_fill() -> void:
	if _fill != null:
		return
	_fill = PacketIndicatorScene.instantiate() as Control
	_fill.modulate = Color.WHITE
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	VisualLayers.apply_indicator_overlay(_fill)
	add_child(_fill)
	_recenter_fill()


func _recenter_fill() -> void:
	if _fill == null:
		return
	var indicator_width: float = _fill.size.x
	if indicator_width <= 0.0:
		indicator_width = _fill.custom_minimum_size.x
	if indicator_width <= 0.0:
		indicator_width = 16.0
	_fill.position = Vector2(-indicator_width * 0.5, 0.0)
