extends Resource
class_name GameBalance
## Canonical global gameplay tuning. Edit this resource (or these defaults) first.
## Level-specific overrides live on LevelDefinition / map presets, not here.

const SCRIPT = preload("res://scripts/balance/game_balance.gd")

@export_group("Run")
@export var starting_lives: int = 5
@export var starting_standard_wire_length: int = 30
@export var starting_power_line_count: int = 0
@export var failed_sink_cleanup_delay: float = 2.0
@export var min_building_distance: int = 2
@export var min_starting_infrastructure_distance: int = 2
@export var starting_sink_grace_period: float = 0.0
@export var power_line_max_range_cells: int = 5

@export_group("Scoring")
@export var power_score_values: Dictionary = {
	1: 1,
	2: 2,
	3: 3,
	4: 5,
	5: 8,
}
@export var fallback_score: int = 1

@export_group("Sink Spawning")
@export var sink_spawn_intervals: Array[float] = [30.0, 27.0, 24.0, 22.0, 20.0, 18.0, 15.0]
@export var sink_spawn_interval_floor: float = 17.0
@export var spawn_retry_delay: float = 2.0
@export var initial_sink_count: int = 2
@export var initial_sink_spawn_delay: float = 0.25
@export var dynamic_sink_first_request_deadline: float = 25.0
@export var starting_sink_first_request_deadline: float = 30.0

@export_group("Sink Development")
@export var sink_development_duration: float = 3.0
@export var sink_max_visual_tier: int = 3
@export var sink_energy_per_delivery: float = 1.0
## Cumulative stored energy to reach visual tier 2, then tier 3.
@export var sink_energy_required_for_upgrade: Array[float] = [20.0, 60.0]
@export var sink_power_reserve_required: Array[float] = [0.0, 2.0, 4.0]
@export var sink_powered_duration_by_visual_tier: Array[float] = [10.0, 20.0, 30.0]

@export_group("Sink Timing")
@export var sink_failure_countdown: float = 20.0
@export_range(0.0, 1.0) var sink_critical_threshold_fraction: float = 0.33
@export var sink_base_powered_duration: float = 10.0
@export var sink_powered_duration_by_energy_tier: Dictionary = {
	1: 10.0,
	2: 12.0,
	3: 14.0,
	4: 16.0,
	5: 18.0,
}

@export_group("Generator Production")
@export var generator_t1_base_duration: float = 2.0
@export var generator_production_time_multiplier_by_tier: Dictionary = {
	1: 1.0,
	2: 1.2,
	3: 1.4,
	4: 1.7,
	5: 2.0,
}

@export_group("Packet Movement")
@export var packet_t1_base_speed: float = 3.0
@export var packet_speed_multiplier_by_tier: Dictionary = {
	1: 1.0,
	2: 1.2,
	3: 1.5,
	4: 2.0,
	5: 2.5,
}
## Multiplies current packet travel speed only while moving between power-line poles.
@export var power_line_travel_speed_multiplier: float = 1.25

@export_group("Transformers")
## Shared hop duration for every power tier. Per-tier differences come only from
## Infrastructure Efficiency upgrades, not from this base value.
@export var transformer_base_duration: float = 1.5

@export_group("Power Line Processing")
@export var power_line_load_time: float = 1.0
@export var power_line_unload_time: float = 1.0

@export_group("Progression / Rewards")
@export var minors_per_cycle: int = 5
## Every Nth major-cycle endpoint is a Super (replaces that cycle's Major).
@export var majors_per_super: int = 3
@export var authored_cycle_count: int = 12
## Additional score required for each consecutive Minor (not cumulative).
@export var minor_reward_costs: Array[int] = [
	10, 15, 20, 30, 40, 50, 65, 80, 100, 120, 140, 160, 180, 200, 225, 250
]
@export var minor_tier_baseline: float = 1.0
@export var minor_tier_exponent: float = 0.8
@export var major_generator_baseline: float = 2.0
@export var major_generator_exponent: float = 0.6
@export var powered_sink_weight: float = 10.0
@export var requesting_sink_weight: float = 10.0
@export var critical_sink_weight: float = 15.0
@export var minority_baseline_chance: float = 0.0
@export var inventory_power_line_discourage_threshold: int = 5
@export var inventory_wire_discourage_threshold: int = 30
@export var inventory_surplus_weight_multiplier: float = 0.25

@export_group("Upgrades")
@export var standard_wire_bundle_amount: int = 10
@export var power_line_bundle_amount: int = 2
@export var production_speed_tokens_per_reward: int = 1
@export var demolish_tokens_per_reward: int = 3
@export var generator_tokens_per_reward: int = 1
@export var transformer_pairs_per_reward: int = 1
@export var universal_generator_tokens_per_reward: int = 1
@export var zone_tokens_per_reward: int = 10
@export var zone_bonus_wire_amount: int = 5
@export var zone_bonus_power_line_amount: int = 1
@export var infrastructure_wire_amount: int = 10
@export var infrastructure_power_line_amount: int = 2
@export var infrastructure_demolish_amount: int = 3
@export var local_production_speed_bonus: float = 0.20
@export var max_local_speed_tokens_per_building: int = 3
@export var global_production_speed_bonus_per_level: float = 0.15
@export var global_production_duration_penalty_per_level: float = 0.10
@export var global_duration_bonus_per_level: float = 0.10
@export var global_duration_score_bonus_per_level: float = 0.15
@export var global_packet_speed_bonus_per_level: float = 0.15
@export var global_transformer_speed_bonus_per_level: float = 0.15
@export var global_transport_duration_penalty_per_level: float = 0.05
@export var infrastructure_efficiency_bonus_per_level: float = 0.15
@export var infrastructure_efficiency_duration_penalty_per_level: float = 0.10
@export var universal_generator_duration_multiplier: float = 1.0
@export var universal_generator_production_speed_multiplier: float = 2.0

@export_group("Menu UI")
@export var menu_transition_speed: float = 8000.0
@export var card_expand_duration: float = 0.65
@export var carousel_input_cooldown: float = 0.16
@export var critical_shake_strength: float = 2.0
@export var critical_shake_interval: float = 0.04


static var _cached: GameBalance = null


static func load_default() -> GameBalance:
	if _cached != null:
		return _cached
	var path := "res://resources/balance/game_balance.tres"
	if ResourceLoader.exists(path):
		_cached = load(path) as GameBalance
	if _cached == null:
		_cached = SCRIPT.new()
	return _cached


static func replace_cached_for_tests(balance: GameBalance) -> void:
	_cached = balance


func _dict_float(table: Dictionary, key: int, fallback: float) -> float:
	if table.has(key):
		return float(table[key])
	if table.has(str(key)):
		return float(table[str(key)])
	return fallback


func _dict_int(table: Dictionary, key: int, fallback: int) -> int:
	if table.has(key):
		return int(table[key])
	if table.has(str(key)):
		return int(table[str(key)])
	return fallback


func get_score_value_for_tier(tier: int) -> int:
	return _dict_int(power_score_values, tier, fallback_score)


func production_time_multiplier(tier: int) -> float:
	return _dict_float(generator_production_time_multiplier_by_tier, tier, 1.0)


func production_duration_for_tier(tier: int) -> float:
	return generator_t1_base_duration * production_time_multiplier(tier)


func packet_speed_multiplier(tier: int) -> float:
	return _dict_float(packet_speed_multiplier_by_tier, tier, 1.0)


func packet_speed_for_tier(tier: int) -> float:
	return packet_t1_base_speed * packet_speed_multiplier(tier)


func transformer_duration_for_input_tier(_input_tier: int) -> float:
	return maxf(0.0, transformer_base_duration)


func power_line_load_time_for_tier(_tier: int) -> float:
	return maxf(0.0, power_line_load_time)


func power_line_unload_time_for_tier(_tier: int) -> float:
	return maxf(0.0, power_line_unload_time)


func sink_powered_duration_for_energy_tier(tier: int) -> float:
	return _dict_float(sink_powered_duration_by_energy_tier, tier, sink_base_powered_duration)


func spawn_interval_for_index(index: int) -> float:
	if sink_spawn_intervals.is_empty():
		return sink_spawn_interval_floor
	var clamped: int = maxi(0, index)
	var raw: float = sink_spawn_intervals[sink_spawn_intervals.size() - 1]
	if clamped < sink_spawn_intervals.size():
		raw = sink_spawn_intervals[clamped]
	return maxf(sink_spawn_interval_floor, raw)


func apply_to_upgrade_balance(target) -> void:
	if target == null:
		return
	target.starting_standard_wire_length = starting_standard_wire_length
	target.standard_wire_bundle_amount = standard_wire_bundle_amount
	target.power_line_bundle_amount = power_line_bundle_amount
	target.production_speed_tokens_per_reward = production_speed_tokens_per_reward
	target.demolish_tokens_per_reward = demolish_tokens_per_reward
	target.generator_tokens_per_reward = generator_tokens_per_reward
	target.transformer_pairs_per_reward = transformer_pairs_per_reward
	target.universal_generator_tokens_per_reward = universal_generator_tokens_per_reward
	target.zone_tokens_per_reward = zone_tokens_per_reward
	target.zone_bonus_wire_amount = zone_bonus_wire_amount
	target.zone_bonus_power_line_amount = zone_bonus_power_line_amount
	target.infrastructure_wire_amount = infrastructure_wire_amount
	target.infrastructure_power_line_amount = infrastructure_power_line_amount
	target.infrastructure_demolish_amount = infrastructure_demolish_amount
	target.local_production_speed_bonus = local_production_speed_bonus
	target.max_local_speed_tokens_per_building = max_local_speed_tokens_per_building
	target.global_production_speed_bonus_per_level = global_production_speed_bonus_per_level
	target.global_production_duration_penalty_per_level = global_production_duration_penalty_per_level
	target.global_duration_bonus_per_level = global_duration_bonus_per_level
	target.global_duration_score_bonus_per_level = global_duration_score_bonus_per_level
	target.global_packet_speed_bonus_per_level = global_packet_speed_bonus_per_level
	target.global_transformer_speed_bonus_per_level = global_transformer_speed_bonus_per_level
	target.global_transport_duration_penalty_per_level = global_transport_duration_penalty_per_level
	target.infrastructure_efficiency_bonus_per_level = infrastructure_efficiency_bonus_per_level
	target.infrastructure_efficiency_duration_penalty_per_level = infrastructure_efficiency_duration_penalty_per_level
	target.universal_generator_duration_multiplier = universal_generator_duration_multiplier
	target.universal_generator_production_speed_multiplier = universal_generator_production_speed_multiplier


func apply_to_reward_weights(target) -> void:
	if target == null:
		return
	target.minor_tier_baseline = minor_tier_baseline
	target.minor_tier_exponent = minor_tier_exponent
	target.major_generator_baseline = major_generator_baseline
	target.major_generator_exponent = major_generator_exponent
	target.powered_sink_weight = powered_sink_weight
	target.requesting_sink_weight = requesting_sink_weight
	target.critical_sink_weight = critical_sink_weight
	target.minority_baseline_chance = minority_baseline_chance
	target.inventory_power_line_discourage_threshold = inventory_power_line_discourage_threshold
	target.inventory_wire_discourage_threshold = inventory_wire_discourage_threshold
	target.inventory_surplus_weight_multiplier = inventory_surplus_weight_multiplier


func apply_to_sink_timing(target) -> void:
	if target == null:
		return
	target.failure_countdown = sink_failure_countdown
	target.critical_threshold_fraction = sink_critical_threshold_fraction
	target.powered_duration = sink_base_powered_duration


func apply_to_sink_tier_config(target) -> void:
	if target == null:
		return
	target.max_visual_tier = sink_max_visual_tier
	target.energy_per_delivery = sink_energy_per_delivery
	target.energy_required_for_upgrade = sink_energy_required_for_upgrade.duplicate()
	target.power_reserve_required = sink_power_reserve_required.duplicate()
	target.powered_duration_by_visual_tier = sink_powered_duration_by_visual_tier.duplicate()


func apply_to_run_config(target) -> void:
	if target == null:
		return
	target.starting_lives = starting_lives
	target.starting_standard_wire = starting_standard_wire_length
	target.starting_power_line_count = starting_power_line_count
	target.failed_sink_cleanup_delay = failed_sink_cleanup_delay
	target.min_building_distance = min_building_distance
	target.min_starting_infrastructure_distance = min_starting_infrastructure_distance
	target.sink_development_duration = sink_development_duration
	target.starting_sink_grace_period = starting_sink_grace_period
	target.dynamic_sink_first_request_deadline = dynamic_sink_first_request_deadline
	target.starting_sink_first_request_deadline = starting_sink_first_request_deadline
	target.spawn_retry_delay = spawn_retry_delay
	target.initial_sink_count = initial_sink_count
	target.initial_sink_spawn_delay = initial_sink_spawn_delay


func apply_to_placement(placement) -> void:
	if placement == null:
		return
	placement.max_power_line_radius_cells = power_line_max_range_cells


func apply_to_power_sink(sink) -> void:
	if sink == null:
		return
	if "critical_shake_strength" in sink:
		sink.critical_shake_strength = critical_shake_strength
	if "critical_shake_interval" in sink:
		sink.critical_shake_interval = critical_shake_interval


func apply_to_carousel(carousel) -> void:
	if carousel == null:
		return
	if "carousel_input_cooldown" in carousel:
		carousel.carousel_input_cooldown = carousel_input_cooldown


func apply_to_menu_transition(target) -> void:
	if target == null:
		return
	if "transition_speed_pixels_per_second" in target:
		target.transition_speed_pixels_per_second = menu_transition_speed
	if "card_expand_duration" in target:
		target.card_expand_duration = card_expand_duration
