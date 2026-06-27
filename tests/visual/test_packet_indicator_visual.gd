extends Node2D

const TierVisuals = preload("res://scripts/visual/tier_visuals.gd")
const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")

var _remaining := 1.0

@onready var powered_indicator: Control = $PoweredIndicator
@onready var demand_indicator: Control = $DemandIndicator
@onready var generator_indicator: Control = $GeneratorIndicator


func _ready() -> void:
	var texture: Texture2D = TierVisuals.get_packet_texture(1)
	var light_colour: Color = TierVisuals.get_light_colour(1)
	var dark_colour: Color = TierVisuals.get_dark_colour(1)
	for indicator in [
		powered_indicator,
		demand_indicator,
		generator_indicator,
	]:
		if indicator == null:
			continue
		indicator.scale = Vector2(4.0, 4.0)
		indicator.configure(texture, light_colour, dark_colour)


func _process(delta: float) -> void:
	_remaining = maxf(0.0, _remaining - delta * 0.25)
	if _remaining <= 0.0:
		_remaining = 1.0

	powered_indicator.show_powered(_remaining)
	demand_indicator.show_demand_empty(_remaining)
	generator_indicator.show_production(1.0 - _remaining)
