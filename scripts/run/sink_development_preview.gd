extends Node2D
class_name SinkDevelopmentPreview

const VisualLayers = preload("../visual/visual_layers.gd")
const TierVisuals = preload("../visual/tier_visuals.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")

var tier: int = 1

var _sprite: Sprite2D


func _ready() -> void:
	add_to_group("sink_development_preview")
	VisualLayers.apply_building_root(self)
	_sprite = Sprite2D.new()
	_sprite.name = "PreviewSprite"
	add_child(_sprite)
	_refresh_visual()


func configure(value_tier: int) -> void:
	tier = maxi(1, mini(5, value_tier))
	if is_node_ready():
		_refresh_visual()
	else:
		call_deferred("_refresh_visual")


func _refresh_visual() -> void:
	if _sprite == null:
		return
	TierVisuals.apply_sink_sprite(_sprite, tier)
	var tint := GlobalColoursScript.tier_fill(tier)
	tint.a = 0.55
	_sprite.modulate = tint
