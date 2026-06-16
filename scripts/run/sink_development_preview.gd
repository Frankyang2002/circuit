extends Node2D
class_name SinkDevelopmentPreview

const VisualLayers = preload("../visual/visual_layers.gd")
const TierVisuals = preload("../visual/tier_visuals.gd")

var tier: int = 1

var _sprite: Sprite2D


func _ready() -> void:
	VisualLayers.apply_wire_preview_root(self)
	_sprite = Sprite2D.new()
	_sprite.name = "PreviewSprite"
	add_child(_sprite)
	_refresh_visual()


func configure(value_tier: int) -> void:
	tier = maxi(1, mini(5, value_tier))
	_refresh_visual()


func _refresh_visual() -> void:
	if _sprite == null:
		return
	TierVisuals.apply_sink_sprite(_sprite, tier)
	_sprite.modulate = Color(0.55, 0.85, 1.0, 0.55)
	_sprite.scale = Vector2(0.92, 0.92)
