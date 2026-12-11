extends RefCounted
class_name TransformerTimingConfig
## Transformer hop durations. Designer values live on GameBalance.

const TransformerRules = preload("transformer_rules.gd")


static func duration_for_input_tier(input_tier: int) -> float:
	return base_duration_for_input_tier(input_tier)


static func base_duration_for_input_tier(input_tier: int) -> float:
	return GameBalance.load_default().transformer_duration_for_input_tier(input_tier)


static func duration_for_conversion(input_tier: int, output_tier: int) -> float:
	var total: float = 0.0
	for from_tier in hop_from_tiers(input_tier, output_tier):
		total += duration_for_input_tier(from_tier)
	return total


static func hop_from_tiers(input_tier: int, output_tier: int) -> Array[int]:
	var from_tiers: Array[int] = []
	var path: Array[int] = TransformerRules.inclusive_tier_path(input_tier, output_tier)
	if path.size() < 2:
		return from_tiers
	for i in range(path.size() - 1):
		from_tiers.append(path[i])
	return from_tiers
