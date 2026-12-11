extends Node2D
class_name PacketVisual

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = get_node_or_null("Label")

var packet_id: int = -1
var request_id: int = -1
var energy_tier: int = 1


func _ready() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if label == null:
		label = get_node_or_null("Label") as Label
	VisualLayers.apply_packet_root(self)
	if label != null:
		VisualLayers.apply_debug_label(label)
		label.visible = _debug_labels_enabled()
		label.add_theme_font_size_override("font_size", 10)


func configure(
	new_packet_id: int,
	new_request_id: int,
	tier: int,
) -> void:
	_ensure_nodes()
	packet_id = new_packet_id
	request_id = new_request_id
	energy_tier = maxi(1, mini(5, tier))
	VisualLayers.apply_packet_root(self)
	_update_sprite()
	if label != null:
		VisualLayers.apply_debug_label(label)
		label.visible = _debug_labels_enabled()
		label.text = "p%d" % packet_id


func _ensure_nodes() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if label == null:
		label = get_node_or_null("Label") as Label


func set_energy_tier(tier: int) -> void:
	energy_tier = maxi(1, mini(5, tier))
	_update_sprite()


func _update_sprite() -> void:
	TierVisuals.apply_packet_sprite(sprite, energy_tier)
	sprite.modulate = Color.WHITE


func _debug_labels_enabled() -> bool:
	var tree := Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var game_state = tree.root.get_node_or_null("GameState")
		return game_state != null and game_state.show_debug_ui
	return false
