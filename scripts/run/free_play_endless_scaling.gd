extends RefCounted
class_name FreePlayEndlessScaling

const SpawnPhaseConfig = preload("spawn_phase_config.gd")
const FreePlayConfigScript = preload("free_play_config.gd")


static func extra_cycle_count(cycle_index: int, config: FreePlayConfig) -> int:
	if config == null:
		return 0
	return maxi(0, cycle_index - config.endless_scaling_start_cycle_index + 1)


static func scaled_active_sink_cap(base_cap: int, cycle_index: int, config: FreePlayConfig) -> int:
	var extra: int = extra_cycle_count(cycle_index, config)
	if extra <= 0:
		return base_cap
	var scaled: int = base_cap + extra * config.endless_sink_cap_increment
	return mini(scaled, config.endless_sink_cap_max)


static func scaled_spawn_interval_min(base_min: float, cycle_index: int, config: FreePlayConfig) -> float:
	var extra: int = extra_cycle_count(cycle_index, config)
	if extra <= 0 or config == null:
		return base_min
	var reduced: float = base_min - float(extra) * config.endless_spawn_interval_reduction
	return maxf(reduced, config.endless_spawn_interval_min_floor)


static func scaled_spawn_interval_max(base_max: float, cycle_index: int, config: FreePlayConfig) -> float:
	var extra: int = extra_cycle_count(cycle_index, config)
	if extra <= 0 or config == null:
		return base_max
	var reduced: float = base_max - float(extra) * config.endless_spawn_interval_reduction
	return maxf(reduced, config.endless_spawn_interval_max_floor)


static func apply_to_phase(
	base_phase: SpawnPhaseConfig,
	cycle_index: int,
	config: FreePlayConfig,
) -> SpawnPhaseConfig:
	if base_phase == null:
		return null
	if config == null or extra_cycle_count(cycle_index, config) <= 0:
		return base_phase
	var copy := base_phase.duplicate_config()
	copy.active_sink_cap = scaled_active_sink_cap(base_phase.active_sink_cap, cycle_index, config)
	copy.spawn_interval_min = scaled_spawn_interval_min(base_phase.spawn_interval_min, cycle_index, config)
	copy.spawn_interval_max = scaled_spawn_interval_max(base_phase.spawn_interval_max, cycle_index, config)
	if copy.spawn_interval_min > copy.spawn_interval_max:
		copy.spawn_interval_max = copy.spawn_interval_min
	return copy
