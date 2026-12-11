
extends Entity
class_name PowerSource

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const EnergyTier = preload("../../../scripts/sim/energy/energy_tier.gd")
const LoadingIndicator = preload("res://scenes/ui/LoadingIndicator/loading_indicator.gd")
const GeneratorLoadState = preload("../../../scripts/sim/generator/generator_load_state.gd")
const GeneratorLoadPulse = preload("../../../scripts/visual/generator_load_pulse.gd")

const PULSE_COLOUR_WHITE := Color(1.0, 1.0, 1.0)
const PULSE_COLOUR_YELLOW := Color(1.0, 0.95, 0.12)
const PULSE_COLOUR_ORANGE := Color(1.0, 0.52, 0.08)
const PULSE_COLOUR_RED := Color(1.0, 0.12, 0.10)
const UNIVERSAL_GENERATOR_TEXTURE := preload("res://assets/place/gen/placeunigen.png")

var supply_tier: int = 1
var production_slot_count: int = 1
var is_universal: bool = true
var universal_texture: Texture2D
var universal_scale: Vector2 = Vector2(1.15, 1.15)

@onready var sprite: Sprite2D = $Sprite2D
@onready var production_indicator_anchor: Control = get_node_or_null("ProductionIndicatorAnchor") as Control

var _sim = null
var _generator_node_id: int = -1
var _signals_connected: bool = false
var _loading_indicator = null
var _load_state = GeneratorLoadState.new()
var _load_pulse: Node2D = null
var _tutorial_load_override: float = -1.0


func _ready() -> void:
	if sprite == null:
		sprite = get_node_or_null("Sprite2D") as Sprite2D
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	_ensure_production_indicator()
	_ensure_load_pulse()
	entity_sprite = sprite
	VisualLayers.apply_building_root(self)
	_refresh_sprite_when_ready()
	_refresh_production_indicator()


func _process(delta: float) -> void:
	if _tutorial_load_override >= 0.0:
		_refresh_load_pulse_tutorial()
		return
	if _sim == null or _generator_node_id <= 0:
		return
	_refresh_production_indicator()
	_refresh_load_pulse(delta)


func configure_generator_visual(universal: bool, tier: int = 1) -> void:
	is_universal = universal
	if universal:
		supply_tier = 0
	else:
		supply_tier = maxi(1, mini(5, tier))
	_refresh_sprite_when_ready()


func infrastructure_zone_tier() -> int:
	return EnergyTier.zone_tier_for_generator(is_universal, supply_tier)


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
	if _loading_indicator != null:
		return
	_loading_indicator = LoadingIndicator.attach_to(self)
	production_indicator_anchor = _loading_indicator


func _refresh_production_indicator() -> void:
	_ensure_production_indicator()
	if _loading_indicator == null or _sim == null or _generator_node_id <= 0:
		if _loading_indicator != null:
			_loading_indicator.hide_progress()
		return
	var job = _sim.generator_system.get_primary_producing_job(_generator_node_id)
	if job != null:
		_loading_indicator.show_progress(
			job.get_required_energy_tier(),
			_sim.generator_system.get_production_progress(job),
			job.get_job_id(),
		)
		return
	if (
		"packet_system" in _sim
		and _sim.packet_system != null
		and _sim.packet_system.has_method("get_power_line_process_state")
	):
		var pl_state: Dictionary = _sim.packet_system.get_power_line_process_state(_generator_node_id)
		var stage_tiers: Array = pl_state.get("stage_tiers", [])
		var fills: Array = pl_state.get("fills", [])
		if not stage_tiers.is_empty() and not fills.is_empty():
			_loading_indicator.show_progress(
				int(stage_tiers[0]),
				float(fills[0]),
				int(pl_state.get("packet_id", 0)),
			)
			return
	_loading_indicator.hide_progress()


func show_menu_production(tier: int, progress: float) -> void:
	_ensure_production_indicator()
	if _loading_indicator == null:
		return
	_loading_indicator.visible = true
	_loading_indicator.show_progress(tier, progress)


func hide_menu_production() -> void:
	if _loading_indicator != null:
		_loading_indicator.hide_progress()


func _ensure_load_pulse() -> void:
	if _load_pulse != null:
		return
	_load_pulse = GeneratorLoadPulse.new()
	_load_pulse.name = "LoadPulse"
	add_child(_load_pulse)
	move_child(_load_pulse, 0)


func _refresh_load_pulse(delta: float) -> void:
	_ensure_load_pulse()
	if _load_pulse == null or _load_state == null:
		return
	var paused: bool = false
	if _sim != null and _sim.generator_system != null:
		paused = bool(_sim.generator_system.paused)
	_load_pulse.set_paused(paused)
	if paused:
		return
	var producing := false
	if _sim != null and _sim.generator_system != null:
		var job = _sim.generator_system.get_primary_producing_job(_generator_node_id)
		producing = job != null
	_load_state.advance(delta, producing)
	var activity: float = _load_state.get_activity()
	_load_pulse.configure(
		_load_state.get_smoothed_pulse_params(activity),
		_load_pulse_colour_for_activity(activity),
	)


func set_tutorial_load_override(load: float) -> void:
	_tutorial_load_override = clampf(load, 0.0, 1.0)
	set_process(true)
	_refresh_load_pulse_tutorial()


func clear_tutorial_load_override() -> void:
	_tutorial_load_override = -1.0


func get_tutorial_load_override_for_tests() -> float:
	return _tutorial_load_override


func get_load_pulse_params_for_tests() -> Dictionary:
	if _tutorial_load_override >= 0.0:
		return _load_state.get_smoothed_pulse_params(_tutorial_load_override)
	return _load_state.get_smoothed_pulse_params(_load_state.get_activity())


func get_load_pulse_colour_for_tests() -> Color:
	if _tutorial_load_override >= 0.0:
		return _load_pulse_colour_for_activity(_tutorial_load_override)
	return _load_pulse_colour_for_activity(_load_state.get_activity())


func _refresh_load_pulse_tutorial() -> void:
	_ensure_load_pulse()
	if _load_pulse == null or _tutorial_load_override < 0.0:
		return
	_load_pulse.set_paused(false)
	var activity: float = _tutorial_load_override
	_load_pulse.configure(
		_load_state.get_smoothed_pulse_params(activity),
		_load_pulse_colour_for_activity(activity),
	)


func _load_pulse_colour() -> Color:
	return _load_pulse_colour_for_activity(_load_state.get_activity())


func _load_pulse_colour_for_activity(activity: float) -> Color:
	var t: float = clampf(activity, 0.0, 1.0)
	if t <= 0.40:
		var blend: float = t / 0.40 if t > 0.0 else 0.0
		return PULSE_COLOUR_WHITE.lerp(PULSE_COLOUR_YELLOW, blend)
	if t <= 0.70:
		var blend: float = (t - 0.40) / 0.30
		return PULSE_COLOUR_YELLOW.lerp(PULSE_COLOUR_ORANGE, blend)
	if t <= 0.90:
		var blend: float = (t - 0.70) / 0.20
		return PULSE_COLOUR_ORANGE.lerp(PULSE_COLOUR_RED, blend)
	return PULSE_COLOUR_RED


func get_load_pulse_stage_colour_for_tests(stage: int) -> Color:
	match clampi(stage, 0, 3):
		0:
			return PULSE_COLOUR_WHITE
		1:
			return PULSE_COLOUR_YELLOW
		2:
			return PULSE_COLOUR_ORANGE
		_:
			return PULSE_COLOUR_RED
