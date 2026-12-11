extends Control
class_name TransformerStageDisplay

const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")
const TierVisuals = preload("tier_visuals.gd")

const STAGE_SIZE := Vector2(14.0, 14.0)
const STAGE_GAP := 3.0
const FUTURE_MODULATE := Color(1.0, 1.0, 1.0, 0.38)
const ACTIVE_MODULATE := Color(1.0, 1.0, 1.0, 1.0)

var _indicators: Array[Control] = []
var _tracked_signature: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_stage_progress(stage_tiers: Array, fills: Array) -> void:
	if stage_tiers.is_empty():
		set_display_visible(false)
		return
	var signature := _signature_for(stage_tiers)
	if signature != _tracked_signature:
		_rebuild(stage_tiers)
		_tracked_signature = signature
	var current_index: int = 0
	for i in range(fills.size()):
		current_index = i
		if float(fills[i]) < 0.999:
			break
	for i in range(_indicators.size()):
		var indicator: Control = _indicators[i]
		var fill: float = 0.0
		if i < fills.size():
			fill = clampf(float(fills[i]), 0.0, 1.0)
		if indicator.has_method("show_production"):
			indicator.show_production(fill)
		if i > current_index:
			indicator.modulate = FUTURE_MODULATE
		else:
			indicator.modulate = ACTIVE_MODULATE
	set_display_visible(true)
	_recenter()


func set_display_visible(value: bool) -> void:
	visible = value


func reset() -> void:
	_tracked_signature = ""
	set_display_visible(false)


func _rebuild(stage_tiers: Array) -> void:
	for child in get_children():
		child.queue_free()
	_indicators.clear()
	var x: float = 0.0
	for stage_tier in stage_tiers:
		var tier: int = maxi(1, mini(5, int(stage_tier)))
		var indicator: Control = PacketIndicatorScene.instantiate() as Control
		indicator.custom_minimum_size = STAGE_SIZE
		indicator.size = STAGE_SIZE
		indicator.position = Vector2(x, 0.0)
		indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(indicator)
		if indicator.has_method("configure"):
			indicator.configure(
				TierVisuals.get_packet_texture(tier),
				TierVisuals.get_light_colour(tier),
				TierVisuals.get_dark_colour(tier),
			)
		if indicator.has_method("show_production"):
			indicator.show_production(0.0)
		_indicators.append(indicator)
		x += STAGE_SIZE.x + STAGE_GAP
	custom_minimum_size = Vector2(
		maxi(0, stage_tiers.size()) * STAGE_SIZE.x + maxi(0, stage_tiers.size() - 1) * STAGE_GAP,
		STAGE_SIZE.y,
	)
	size = custom_minimum_size


func _recenter() -> void:
	position.x = -size.x * 0.5
	position.y = 0.0


func _signature_for(stage_tiers: Array) -> String:
	var parts: PackedStringArray = []
	for stage_tier in stage_tiers:
		parts.append(str(int(stage_tier)))
	return ",".join(parts)
