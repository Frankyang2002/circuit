extends Resource
class_name PowerScoreConfig
## Optional per-test / per-run score override. Canonical values live on GameBalance.

const EnergyTier = preload("../sim/energy/energy_tier.gd")

@export var power_score_values: Dictionary = {
	EnergyTier.MIN_TIER: 1,
	2: 2,
	3: 4,
	4: 7,
	EnergyTier.MAX_TIER: 10,
}
@export var fallback_score: int = 1


func _init() -> void:
	var balance: GameBalance = GameBalance.load_default()
	if balance == null:
		return
	power_score_values = balance.power_score_values.duplicate()
	fallback_score = balance.fallback_score


func get_score_value_for_tier(tier: int) -> int:
	return int(power_score_values.get(tier, fallback_score))
