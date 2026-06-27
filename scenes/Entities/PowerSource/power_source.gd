
extends Entity
class_name PowerSource

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")
const UNIVERSAL_GENERATOR_TEXTURE := preload("res://assets/place/gen/placeunigen.png")

var supply_tier: int = 1
var production_slot_count: int = 1
var is_universal: bool = true
var universal_texture: Texture2D
var universal_scale: Vector2 = Vector2(1.15, 1.15)

@onready var sprite: Sprite2D = $Sprite2D
@onready var production_indicator_anchor: Control = get_node_or_null("ProductionIndicatorAnchor") as Control
@onready var production_indicator_root: Control = (
	get_node_or_null("ProductionIndicatorAnchor/ProductionIndicator") as Control
)

var _sim = null
var _generator_node_id: int = -1
var _signals_connected: bool = false
var _production_indicator: Control = null
var _tracked_job_id: int = -1


func _ready() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	_ensure_production_indicator()
	entity_sprite = sprite
	VisualLayers.apply_building_root(self)
	_refresh_sprite_when_ready()
	_refresh_production_indicator()


func _process(_delta: float) -> void:
	if _sim == null or _generator_node_id <= 0:
		return
	_refresh_production_indicator()


func configure_generator_visual(universal: bool, tier: int = 1) -> void:
	is_universal = universal
	if universal:
		supply_tier = 0
	else:
		supply_tier = maxi(1, mini(5, tier))
	_refresh_sprite_when_ready()


func _refresh_sprite_when_ready() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		return
	update_sprite()


func set_tier(value: int) -> void:
	if is_universal:
		return
	supply_tier = maxi(1, mini(5, value))
	_refresh_sprite_when_ready()


func update_sprite() -> void:
	if sprite == null:
		return

	_reset_sprite_visuals()
	if is_universal:
		_apply_universal_sprite()
	else:
		TierVisuals.apply_generator_sprite(sprite, supply_tier)


func _reset_sprite_visuals() -> void:
	sprite.modulate = Color.WHITE
	sprite.self_modulate = Color.WHITE
	sprite.scale = Vector2.ONE
	sprite.rotation = 0.0


func _apply_universal_sprite() -> void:
	if universal_texture == null:
		universal_texture = UNIVERSAL_GENERATOR_TEXTURE
	sprite.texture = universal_texture
	sprite.modulate = Color.WHITE
	TierVisuals.fit_sprite_to_cell(sprite, TierVisuals.BUILDING_TARGET_PIXELS)


func bind_simulation_proxy(simulation, node_id: int) -> void:
	if simulation == null:
		return
	if node_id <= 0:
		return
	if simulation.generator_system == null:
		return

	_sim = simulation
	_generator_node_id = node_id
	set_process(true)
	_connect_simulation_signals()
	_refresh_production_indicator()


func _connect_simulation_signals() -> void:
	if _signals_connected or _sim == null or _sim.generator_system == null:
		return

	var generator_system = _sim.generator_system

	if not generator_system.availability_changed.is_connected(
		_on_generator_availability_changed
	):
		generator_system.availability_changed.connect(
			_on_generator_availability_changed
		)

	if not generator_system.job_started.is_connected(_on_generator_job_changed):
		generator_system.job_started.connect(_on_generator_job_changed)

	if not generator_system.job_ready.is_connected(_on_generator_job_changed):
		generator_system.job_ready.connect(_on_generator_job_changed)

	_signals_connected = true


func _disconnect_simulation_signals() -> void:
	if not _signals_connected or _sim == null or _sim.generator_system == null:
		return

	var generator_system = _sim.generator_system

	if generator_system.availability_changed.is_connected(
		_on_generator_availability_changed
	):
		generator_system.availability_changed.disconnect(
			_on_generator_availability_changed
		)

	if generator_system.job_started.is_connected(_on_generator_job_changed):
		generator_system.job_started.disconnect(_on_generator_job_changed)

	if generator_system.job_ready.is_connected(_on_generator_job_changed):
		generator_system.job_ready.disconnect(_on_generator_job_changed)

	_signals_connected = false


func _exit_tree() -> void:
	_disconnect_simulation_signals()


func _on_generator_availability_changed(
	_arg_1 = null,
	_arg_2 = null,
	_arg_3 = null
) -> void:
	_refresh_production_indicator()


func _on_generator_job_changed(
	_arg_1 = null,
	_arg_2 = null,
	_arg_3 = null,
	_arg_4 = null
) -> void:
	_refresh_production_indicator()


func _ensure_production_indicator() -> void:
	if production_indicator_anchor == null:
		production_indicator_anchor = get_node_or_null("ProductionIndicatorAnchor") as Control
	if production_indicator_anchor == null:
		production_indicator_anchor = Control.new()
		production_indicator_anchor.name = "ProductionIndicatorAnchor"
		production_indicator_anchor.position = Vector2(0.0, -46.0)
		add_child(production_indicator_anchor)
	if production_indicator_root == null:
		production_indicator_root = (
			production_indicator_anchor.get_node_or_null("ProductionIndicator") as Control
		)
	if production_indicator_root == null:
		production_indicator_root = Control.new()
		production_indicator_root.name = "ProductionIndicator"
		production_indicator_anchor.add_child(production_indicator_root)
	if production_indicator_anchor != null:
		production_indicator_anchor.modulate = Color.WHITE
	if production_indicator_root != null:
		production_indicator_root.modulate = Color.WHITE
	if _production_indicator == null:
		_production_indicator = PacketIndicatorScene.instantiate() as Control
		_production_indicator.modulate = Color.WHITE
		production_indicator_root.add_child(_production_indicator)
		call_deferred("_recenter_production_indicator")


func _recenter_production_indicator() -> void:
	if _production_indicator == null or production_indicator_root == null:
		return
	await get_tree().process_frame
	if not is_instance_valid(_production_indicator):
		return
	var indicator_width: float = _production_indicator.size.x
	production_indicator_root.position.x = -indicator_width * 0.5
	production_indicator_root.position.y = 0.0


func _refresh_production_indicator() -> void:
	_ensure_production_indicator()
	if _production_indicator == null or _sim == null or _generator_node_id <= 0:
		if _production_indicator != null:
			_production_indicator.set_indicator_visible(false)
		_tracked_job_id = -1
		return
	var job = _sim.generator_system.get_primary_producing_job(_generator_node_id)
	if job == null:
		_production_indicator.set_indicator_visible(false)
		_tracked_job_id = -1
		return
	var job_id: int = job.get_job_id()
	var tier: int = maxi(1, job.get_required_energy_tier())
	var texture: Texture2D = TierVisuals.get_packet_texture(tier)
	var light_colour: Color = TierVisuals.get_light_colour(tier)
	var dark_colour: Color = TierVisuals.get_dark_colour(tier)
	var progress: float = _sim.generator_system.get_production_progress(job)
	if job_id != _tracked_job_id:
		_tracked_job_id = job_id
		_production_indicator.configure(texture, light_colour, dark_colour)
		_production_indicator.show_production(0.0)
	_production_indicator.set_indicator_visible(true)
	_production_indicator.show_production(progress)
