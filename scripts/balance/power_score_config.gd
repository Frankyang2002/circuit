extends Resource
class_name PowerScoreConfig

const EnergyTier = preload("../sim/energy/energy_tier.gd")

@export var power_score_values: Dictionary = {
	EnergyTier.MIN_TIER: 1,
	2: 2,
	3: 3,
	4: 4,
	EnergyTier.MAX_TIER: 5,
}
@export var fallback_score: int = 1


func get_score_value_for_tier(tier: int) -> int:
	return int(power_score_values.get(tier, fallback_score))
