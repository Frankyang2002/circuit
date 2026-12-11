extends RefCounted
class_name RunConfigValidator

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const RewardProgressionConfig = preload("../progression/reward_progression_config.gd")
const ProgressionValidator = preload("../progression/progression_validator.gd")
const RewardType = preload("../progression/reward_type.gd")
const SpawnPhaseConfig = preload("spawn_phase_config.gd")
const CampaignStarMath = preload("../level/campaign_star_math.gd")


static func validate(config: RunConfig, grid_half_width: int = 9, grid_half_height: int = 5) -> Dictionary:
	if config == null:
		return {"ok": false, "reason": "missing_config"}
	if config.starting_lives <= 0:
		return {"ok": false, "reason": "starting_lives_must_be_positive"}
	if config.starting_standard_wire < 0:
		return {"ok": false, "reason": "negative_starting_inventory"}
	if config.phases.is_empty():
		return {"ok": false, "reason": "no_phases"}
	if config.phases[0].trigger_type != SpawnPhaseConfig.TriggerType.IMMEDIATE:
		return {"ok": false, "reason": "first_phase_must_be_immediate"}

	var library = RewardProgressionConfig.build_library()
	var lib_validation: Dictionary = ProgressionValidator.validate_library(library)
	if not lib_validation.get("ok", false):
		return {"ok": false, "reason": "invalid_progression_library"}

	var final_cycle = _find_cycle(library, config.final_progression_cycle_id)
	if not config.campaign_level_id.is_empty():
		if not CampaignStarMath.validate_thresholds(
			config.star_1_score,
			config.star_2_score,
			config.star_3_score,
		):
			return {"ok": false, "reason": "campaign_invalid_star_thresholds"}
	elif not config.has_victory_condition:
		pass
	elif final_cycle == null:
		return {"ok": false, "reason": "missing_final_progression_cycle"}
	elif not _cycle_has_super(final_cycle):
		return {"ok": false, "reason": "final_cycle_missing_super"}

	var gen_cell: Vector3i = config.get_starting_generator_cell()
	var generator_cells: Array[Vector3i] = []
	if not config.starting_generators.is_empty():
		for gen in config.starting_generators:
			if gen == null:
				return {"ok": false, "reason": "null_starting_generator"}
			var cell: Vector3i = gen.get_cell()
			if not _cell_in_bounds(cell, grid_half_width, grid_half_height):
				return {"ok": false, "reason": "invalid_starting_generator_cell"}
			if generator_cells.has(cell):
				return {"ok": false, "reason": "duplicate_starting_generator_cell_%s" % str(cell)}
			generator_cells.append(cell)
	elif config.has_starting_generator:
		if not _cell_in_bounds(gen_cell, grid_half_width, grid_half_height):
			return {"ok": false, "reason": "invalid_starting_generator_cell"}
		generator_cells.append(gen_cell)

	var occupied: Dictionary = {}
	for cell in generator_cells:
		occupied[cell] = true
	for sink in config.starting_sinks:
		if sink == null:
			return {"ok": false, "reason": "null_starting_sink"}
		if not EnergyTier.is_valid(sink.tier):
			return {"ok": false, "reason": "invalid_starting_sink_tier"}
		var sink_cell: Vector3i = sink.get_cell()
		if not _cell_in_bounds(sink_cell, grid_half_width, grid_half_height):
			return {"ok": false, "reason": "invalid_starting_sink_cell_%s" % str(sink_cell)}
		if occupied.has(sink_cell):
			return {"ok": false, "reason": "duplicate_starting_cell_%s" % str(sink_cell)}
		var too_close := false
		for gen_pos in generator_cells:
			if _manhattan_distance(gen_pos, sink_cell) < config.min_starting_infrastructure_distance:
				too_close = true
				break
		if too_close:
			return {"ok": false, "reason": "starting_sink_too_close_to_generator"}
		occupied[sink_cell] = true

	for transformer in config.starting_transformers:
		if transformer == null:
			return {"ok": false, "reason": "null_starting_transformer"}
		var tx_cell: Vector3i = transformer.get_cell()
		if not _cell_in_bounds(tx_cell, grid_half_width, grid_half_height):
			return {"ok": false, "reason": "invalid_starting_transformer_cell_%s" % str(tx_cell)}
		if occupied.has(tx_cell):
			return {"ok": false, "reason": "duplicate_starting_cell_%s" % str(tx_cell)}
		occupied[tx_cell] = true

	for i in range(config.starting_sinks.size()):
		for j in range(i + 1, config.starting_sinks.size()):
			var a: Vector3i = config.starting_sinks[i].get_cell()
			var b: Vector3i = config.starting_sinks[j].get_cell()
			if _manhattan_distance(a, b) < config.min_starting_infrastructure_distance:
				return {"ok": false, "reason": "starting_sinks_too_close"}

	var last_progress: int = -1
	var last_cycle_index: int = -1
	for phase_index in range(config.phases.size()):
		var phase: SpawnPhaseConfig = config.phases[phase_index]
		if phase == null:
			return {"ok": false, "reason": "null_phase_%d" % phase_index}
		if phase.phase_id.is_empty():
			return {"ok": false, "reason": "empty_phase_id_%d" % phase_index}
		if phase.active_sink_cap <= 0:
			return {"ok": false, "reason": "invalid_active_sink_cap_%s" % phase.phase_id}
		var campaign_uses_global_curve: bool = not config.campaign_level_id.is_empty()
		if not campaign_uses_global_curve:
			if phase.spawn_interval_min <= 0.0 or phase.spawn_interval_max <= 0.0:
				return {"ok": false, "reason": "invalid_spawn_interval_%s" % phase.phase_id}
			if phase.spawn_interval_min > phase.spawn_interval_max:
				return {"ok": false, "reason": "spawn_interval_min_gt_max_%s" % phase.phase_id}
		if phase.min_duration < 0.0:
			return {"ok": false, "reason": "negative_min_duration_%s" % phase.phase_id}

		var has_positive_weight := false
		for tier in phase.get_tier_weights().keys():
			var weight: float = float(phase.get_tier_weights()[tier])
			if weight < 0.0:
				return {"ok": false, "reason": "negative_tier_weight_%s" % phase.phase_id}
			if weight > 0.0 and EnergyTier.is_valid(int(tier)):
				has_positive_weight = true
		if not has_positive_weight:
			return {"ok": false, "reason": "no_positive_tier_weight_%s" % phase.phase_id}

		match phase.trigger_type:
			SpawnPhaseConfig.TriggerType.PROGRESS:
				if phase.progress_threshold < last_progress:
					return {"ok": false, "reason": "progress_threshold_not_nondecreasing_%s" % phase.phase_id}
				last_progress = phase.progress_threshold
			SpawnPhaseConfig.TriggerType.CYCLE_INDEX:
				if phase.cycle_index_threshold < last_cycle_index:
					return {"ok": false, "reason": "cycle_index_not_nondecreasing_%s" % phase.phase_id}
				last_cycle_index = phase.cycle_index_threshold

	return {"ok": true, "reason": ""}


static func _find_cycle(library, cycle_id: String):
	for cycle in library.cycles:
		if cycle != null and cycle.cycle_id == cycle_id:
			return cycle
	return null


static func _cycle_has_super(cycle) -> bool:
	if cycle == null:
		return false
	for milestone in cycle.milestones:
		if milestone != null and milestone.reward_type == RewardType.Type.SUPER:
			return true
	return RewardProgressionConfig.cycle_would_be_super(
		RewardProgressionConfig.cycle_index_from_id(cycle.cycle_id)
	)


static func _cell_in_bounds(cell: Vector3i, half_width: int, half_height: int) -> bool:
	return (
		cell.x >= -half_width
		and cell.x <= half_width
		and cell.y >= -half_height
		and cell.y <= half_height
	)


static func _manhattan_distance(a: Vector3i, b: Vector3i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
