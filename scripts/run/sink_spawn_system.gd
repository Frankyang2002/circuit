extends RefCounted
class_name SinkSpawnSystem

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const SpawnPhaseConfig = preload("spawn_phase_config.gd")
const SpawnPositionFinder = preload("spawn_position_finder.gd")
const SinkSpawnIntervalCurve = preload("sink_spawn_interval_curve.gd")
const SupplyTierReachability = preload("../sim/transformer/supply_tier_reachability.gd")

var _sim
var _config: RunConfig
var _position_finder: SpawnPositionFinder = SpawnPositionFinder.new()
var next_spawn_in: float = 0.0
var spawn_retry_in: float = 0.0
var spawn_interval_index: int = 0
## Energy tier of the NEXT sink to spawn. Chosen when the wait is scheduled, not at spawn.
var queued_sink_tier: int = 0
var queued_sink_revision: int = 0
var scheduled_interval: float = 0.0
var retry_interval: float = 0.0


func configure(
	level_simulation,
	config: RunConfig,
	grid_half_width: int = 5,
	grid_half_height: int = 3,
) -> void:
	_sim = level_simulation
	_config = config
	_position_finder.configure(level_simulation, config, grid_half_width, grid_half_height)
	_position_finder.invalidate_spawn_cache()


func reset_schedule() -> void:
	next_spawn_in = 0.0
	spawn_retry_in = 0.0
	spawn_interval_index = 0
	queued_sink_tier = 0
	queued_sink_revision = 0
	scheduled_interval = 0.0
	retry_interval = 0.0


func schedule_retry(delay: float = -1.0) -> void:
	if delay < 0.0 and _config != null:
		delay = _config.spawn_retry_delay
	if delay < 0.0:
		delay = 2.0
	spawn_retry_in = maxf(0.1, delay)
	retry_interval = spawn_retry_in


func schedule_next(phase: SpawnPhaseConfig, rng: RandomNumberGenerator, use_standard_curve: bool) -> void:
	if phase == null:
		return
	if use_standard_curve:
		next_spawn_in = SinkSpawnIntervalCurve.interval_for_index(spawn_interval_index)
		spawn_interval_index += 1
	else:
		next_spawn_in = rng.randf_range(phase.spawn_interval_min, phase.spawn_interval_max)
	scheduled_interval = next_spawn_in
	spawn_retry_in = 0.0
	ensure_queued_tier(phase, rng)


func ensure_queued_tier(phase: SpawnPhaseConfig, rng: RandomNumberGenerator) -> int:
	if queued_sink_tier > 0:
		return queued_sink_tier
	queued_sink_tier = select_tier(phase, rng)
	queued_sink_revision += 1
	return queued_sink_tier


func consume_queued_tier() -> int:
	var tier: int = queued_sink_tier
	queued_sink_tier = 0
	return tier


func select_tier(phase: SpawnPhaseConfig, rng: RandomNumberGenerator) -> int:
	if phase == null:
		return EnergyTier.MIN_TIER
	var weights: Dictionary = phase.get_tier_weights()
	var sources: Dictionary = SupplyTierReachability.collect_from_sim(_sim)
	var filter_supply: bool = SupplyTierReachability.has_any_supply(sources)
	var reachable: Array[int] = SupplyTierReachability.reachable_sink_tiers(sources)
	var valid: Array[Dictionary] = []
	var total: float = 0.0
	for tier_key in weights.keys():
		var tier: int = int(tier_key)
		var weight: float = float(weights[tier_key])
		if weight <= 0.0 or not EnergyTier.is_valid(tier):
			continue
		if filter_supply and tier not in reachable:
			continue
		valid.append({"tier": tier, "weight": weight})
		total += weight
	if valid.is_empty() or total <= 0.0:
		if filter_supply and not reachable.is_empty():
			return reachable[0]
		push_warning("SinkSpawnSystem: no valid tier weights; falling back to GREEN")
		return EnergyTier.MIN_TIER
	var roll: float = rng.randf() * total
	var cumulative: float = 0.0
	for entry in valid:
		cumulative += float(entry["weight"])
		if roll <= cumulative:
			return int(entry["tier"])
	return int(valid[valid.size() - 1]["tier"])


func try_spawn_dynamic_sink(
	phase: SpawnPhaseConfig,
	rng: RandomNumberGenerator,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
) -> Dictionary:
	var occupied: Dictionary = occupied_cells
	if occupied.is_empty():
		occupied = _position_finder.occupied_cells_from_grid()
	var tier: int = queued_sink_tier if queued_sink_tier > 0 else select_tier(phase, rng)
	if queued_sink_tier <= 0:
		queued_sink_tier = tier
	if not _tier_is_currently_supplyable(tier):
		var supply_retarget: int = select_tier(phase, rng)
		if supply_retarget > 0 and supply_retarget != tier:
			queued_sink_tier = supply_retarget
			queued_sink_revision += 1
			tier = supply_retarget
	var attempts: Array[Dictionary] = _position_finder.collect_spawn_attempts_with_fallback(
		tier,
		occupied,
		extra_blocked,
	)
	if attempts.is_empty():
		var retarget: int = select_placeable_tier(phase, rng, occupied, extra_blocked, tier)
		if retarget > 0:
			queued_sink_tier = retarget
			queued_sink_revision += 1
			tier = retarget
			attempts = _position_finder.collect_spawn_attempts_with_fallback(
				tier,
				occupied,
				extra_blocked,
			)
	if attempts.is_empty():
		return {"ok": false, "reason": "no_valid_cell", "tier": tier}
	var pick: Dictionary = _position_finder.pick_from_attempts(attempts, rng)
	var ordered: Array[Dictionary] = []
	if bool(pick.get("ok", false)):
		ordered.append(pick)
	for attempt in attempts:
		if attempt.get("cell") == pick.get("cell"):
			continue
		ordered.append(attempt)
	if ordered.is_empty():
		return {"ok": false, "reason": "no_valid_cell", "tier": tier}
	var first: Dictionary = ordered[0].duplicate()
	first["ok"] = true
	first["tier"] = tier
	first["attempts"] = ordered
	return first


func has_candidates_for_tier(
	tier: int,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
) -> bool:
	var occupied: Dictionary = occupied_cells
	if occupied.is_empty():
		occupied = _position_finder.occupied_cells_from_grid()
	return _position_finder.has_legal_spawn_cell(
		tier,
		occupied,
		extra_blocked,
	)


## Picks a weighted phase tier that currently has at least one legal cell.
## Returns 0 when no weighted tier can be placed.
func select_placeable_tier(
	phase: SpawnPhaseConfig,
	rng: RandomNumberGenerator,
	occupied_cells: Dictionary = {},
	extra_blocked: Dictionary = {},
	exclude_tier: int = 0,
) -> int:
	if phase == null:
		return 0
	var occupied: Dictionary = occupied_cells
	if occupied.is_empty():
		occupied = _position_finder.occupied_cells_from_grid()
	var weights: Dictionary = phase.get_tier_weights()
	var valid: Array[Dictionary] = []
	var total: float = 0.0
	for tier_key in weights.keys():
		var tier: int = int(tier_key)
		var weight: float = float(weights[tier_key])
		if weight <= 0.0 or not EnergyTier.is_valid(tier) or tier == exclude_tier:
			continue
		if not has_candidates_for_tier(tier, occupied, extra_blocked):
			continue
		if not _tier_is_currently_supplyable(tier):
			continue
		valid.append({"tier": tier, "weight": weight})
		total += weight
	if valid.is_empty() or total <= 0.0:
		return 0
	var roll: float = rng.randf() * total
	var cumulative: float = 0.0
	for entry in valid:
		cumulative += float(entry["weight"])
		if roll <= cumulative:
			return int(entry["tier"])
	return int(valid[valid.size() - 1]["tier"])


func _tier_is_currently_supplyable(tier: int) -> bool:
	var sources: Dictionary = SupplyTierReachability.collect_from_sim(_sim)
	if not SupplyTierReachability.has_any_supply(sources):
		return true
	return SupplyTierReachability.can_supply_tier(tier, sources)
