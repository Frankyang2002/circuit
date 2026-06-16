
extends Entity
class_name PowerSource

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const UNIVERSAL_GENERATOR_TEXTURE := preload("res://assets/universal_generator/universal_generator.png")

var supply_tier: int = 1
var production_slot_count: int = 1
var is_universal: bool = true
var universal_texture: Texture2D
var universal_scale: Vector2 = Vector2(1.15, 1.15)

@onready var sprite: Sprite2D = $Sprite2D
@onready var label: Label = get_node_or_null("Label")

var _sim = null
var _generator_node_id: int = -1
var _debug_refresh_accum: float = 0.0
var _signals_connected: bool = false

const DEBUG_REFRESH_INTERVAL: float = 0.25


func _ready() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if label == null:
		label = get_node_or_null("Label") as Label
	entity_sprite = sprite
	VisualLayers.apply_building_root(self)
	_refresh_sprite_when_ready()
	if label != null:
		VisualLayers.apply_debug_label(label)
	_refresh_debug_label()


func _process(delta: float) -> void:
	_debug_refresh_accum += delta
	if _debug_refresh_accum < DEBUG_REFRESH_INTERVAL:
		return
	_debug_refresh_accum = 0.0
	_refresh_debug_label()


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
	_connect_simulation_signals()
	_refresh_debug_label()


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
	_refresh_debug_label()


func _on_generator_job_changed(
	_arg_1 = null,
	_arg_2 = null,
	_arg_3 = null,
	_arg_4 = null
) -> void:
	_refresh_debug_label()


func _refresh_debug_label() -> void:
	if label == null:
		return

	if (
		_sim == null
		or _generator_node_id <= 0
		or _sim.generator_system == null
	):
		label.text = "gen"
		return

	var debug_state: Dictionary = (
		_sim.generator_system.get_debug_state(_generator_node_id)
	)

	var active_text := ""
	for entry in debug_state.get("active_jobs", []):
		active_text += " j%d=%.1f" % [
			entry.get("job_id", 0),
			entry.get("remaining", 0.0),
		]

	label.text = "g%d slots=%d q=%d ready=%d rev=%d%s" % [
		_generator_node_id,
		debug_state.get("slot_count", 0),
		debug_state.get("queue_length", 0),
		debug_state.get("ready_count", 0),
		debug_state.get("availability_revision", 0),
		active_text,
	]
