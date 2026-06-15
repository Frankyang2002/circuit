extends RefCounted
class_name ProductionTimingConfig

const BASE_DURATION_BY_TIER: Dictionary = {
	1: 2.0,
	2: 3.0,
	3: 4.0,
	4: 5.0,
	5: 6.0,
}


static func duration_for_tier(tier: int, _runtime = null) -> float:
	return base_duration_for_tier(tier)


static func base_duration_for_tier(tier: int) -> float:
	return float(BASE_DURATION_BY_TIER.get(tier, 0.0))
