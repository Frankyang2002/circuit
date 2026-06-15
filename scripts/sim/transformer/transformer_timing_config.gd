extends RefCounted
class_name TransformerTimingConfig

const BASE_DURATION_BY_TIER: Dictionary = {
	1: 1.5,
	2: 2.0,
	3: 2.5,
	4: 3.0,
	5: 3.5,
}


static func duration_for_input_tier(input_tier: int) -> float:
	return base_duration_for_input_tier(input_tier)


static func base_duration_for_input_tier(input_tier: int) -> float:
	return float(BASE_DURATION_BY_TIER.get(input_tier, 0.0))
