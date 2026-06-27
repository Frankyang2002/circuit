extends RefCounted
class_name RewardContext

var weighted_demand_by_tier: Dictionary = {}
var relevant_tiers: Array[int] = []
var owned_producible_tiers: Array[int] = []
var has_universal_generator: bool = false
var transformer_input_tiers: Array[int] = []
var transformer_output_tiers: Array[int] = []
var has_step_up_token: bool = false
var has_step_down_token: bool = false
var maxed_upgrade_ids: Dictionary = {}
var spawnable_tiers: Array[int] = [1]


func duplicate_context() -> RefCounted:
	var copy := RewardContext.new()
	copy.weighted_demand_by_tier = weighted_demand_by_tier.duplicate()
	copy.relevant_tiers = relevant_tiers.duplicate()
	copy.owned_producible_tiers = owned_producible_tiers.duplicate()
	copy.has_universal_generator = has_universal_generator
	copy.transformer_input_tiers = transformer_input_tiers.duplicate()
	copy.transformer_output_tiers = transformer_output_tiers.duplicate()
	copy.has_step_up_token = has_step_up_token
	copy.has_step_down_token = has_step_down_token
	copy.maxed_upgrade_ids = maxed_upgrade_ids.duplicate()
	copy.spawnable_tiers = spawnable_tiers.duplicate()
	return copy
