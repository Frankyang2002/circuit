extends Entity
class_name PowerLineTowerMarker

const LoadingIndicator = preload("res://scenes/ui/LoadingIndicator/loading_indicator.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")

var _sim = null
var _tower_node_id: int = -1
var _loading_indicator = null
var production_indicator_anchor: Control = null


func _ready() -> void:
	VisualLayers.apply_junction_root(self)
	if entity_sprite == null:
		entity_sprite = Sprite2D.new()
		entity_sprite.texture = _load_pgplace_texture()
		if entity_sprite.texture != null:
			entity_sprite.centered = true
			TierVisuals.fit_sprite_to_cell(entity_sprite, TierVisuals.BUILDING_TARGET_PIXELS)
			add_child(entity_sprite)
	_ensure_production_indicator()


func _process(_delta: float) -> void:
	if _sim != null and _tower_node_id > 0:
		_refresh_production_indicator()


func bind_simulation_proxy(simulation, node_id: int) -> void:
	if simulation == null or node_id <= 0:
		return
	_sim = simulation
	_tower_node_id = node_id
	set_process(true)
	_refresh_production_indicator()


func prepare_for_removal() -> void:
	reset_production_indicator()


func reset_production_indicator() -> void:
	if _loading_indicator != null:
		_loading_indicator.hide_progress()


func _refresh_production_indicator() -> void:
	_ensure_production_indicator()
	if _loading_indicator == null or _sim == null or _tower_node_id <= 0:
		reset_production_indicator()
		return
	if not ("packet_system" in _sim) or _sim.packet_system == null:
		reset_production_indicator()
		return
	if not _sim.packet_system.has_method("get_power_line_process_state"):
		reset_production_indicator()
		return
	var state: Dictionary = _sim.packet_system.get_power_line_process_state(_tower_node_id)
	var stage_tiers: Array = state.get("stage_tiers", [])
	var fills: Array = state.get("fills", [])
	if stage_tiers.is_empty() or fills.is_empty():
		reset_production_indicator()
		return
	_loading_indicator.show_progress(
		int(stage_tiers[0]),
		float(fills[0]),
		int(state.get("packet_id", 0)),
	)


func _ensure_production_indicator() -> void:
	if _loading_indicator != null:
		return
	_loading_indicator = LoadingIndicator.attach_to(self)
	production_indicator_anchor = _loading_indicator


func loop_indication() -> void:
	if entity_sprite == null or not entity_sprite.is_inside_tree():
		return
	var tween := get_tree().create_tween()
	var original := entity_sprite.modulate
	var flash := Color(1.0, 0.35, 0.35, original.a)
	tween.tween_property(entity_sprite, "modulate", flash, 0.1)
	tween.tween_property(entity_sprite, "modulate", original, 0.3).set_delay(0.05)


## Placed-world pole texture (distinct from inventory token icon).
static func placed_texture() -> Texture2D:
	return _load_pgplace_texture()


static func _load_pgplace_texture() -> Texture2D:
	var res_path := "res://assets/place/pgplace.png"
	var texture: Texture2D = load(res_path) as Texture2D
	if texture != null:
		return texture
	var project_root: String = ProjectSettings.globalize_path("res://")
	var filesystem_path: String = project_root.path_join("assets/place/pgplace.png")
	if not FileAccess.file_exists(filesystem_path):
		return null
	var image := Image.load_from_file(filesystem_path)
	if image == null:
		return null
	return ImageTexture.create_from_image(image)
