extends RefCounted
class_name SinkSpawnSystem

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const SpawnPhaseConfig = preload("spawn_phase_config.gd")
const SpawnPositionFinder = preload("spawn_position_finder.gd")

var _sim
var _config: RunConfig
var _position_finder: SpawnPositionFinder = SpawnPositionFinder.new()


func configure(
	level_simulation,
	config: RunConfig,
	grid_half_width: int = 5,
	grid_half_height: int = 3,
) -> void:
	_sim = level_simulation
	_config = config
	_position_finder.configure(level_simulation, config, grid_half_width, grid_half_height)


func select_tier(phase: SpawnPhaseConfig, rng: RandomNumberGenerator) -> int:
	if phase == null:
		return EnergyTier.MIN_TIER
	var weights: Dictionary = phase.get_tier_weights()
	var valid: Array[Dictionary] = []
	var total: float = 0.0
	for tier_key in weights.keys():
		var tier: int = int(tier_key)
		var weight: float = float(weights[tier_key])
		if weight <= 0.0 or not EnergyTier.is_valid(tier):
			continue
		valid.append({"tier": tier, "weight": weight})
		total += weight
	if valid.is_empty() or total <= 0.0:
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
	occupied_cells: Dictionary,
	extra_blocked: Dictionary = {},
) -> Dictionary:
	var tier: int = select_tier(phase, rng)
	var cell: Vector3i = _position_finder.find_spawn_cell_for_tier(
		tier,
		rng,
		occupied_cells,
		extra_blocked,
	)
	if cell == Vector3i(999999, 999999, 999999):
		return {"ok": false, "reason": "no_valid_cell"}
	return {"ok": true, "tier": tier, "cell": cell}
