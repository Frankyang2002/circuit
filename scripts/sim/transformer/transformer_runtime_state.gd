extends RefCounted
class_name TransformerRuntimeState

const TransformerRules = preload("transformer_rules.gd")

var transformer_node_id: int = -1
var input_tier: int = 1
var output_tier: int = 2
var enabled: bool = true
var input_queue_capacity: int = 3
var processing_slot_count: int = 1
var output_buffer_capacity: int = 1
var is_generic: bool = false
var direction: int = TransformerRules.Direction.STEP_UP


func get_output_tier_for_input_tier(packet_tier: int) -> int:
	if is_generic:
		return TransformerRules.get_output_tier(direction, packet_tier)
	if packet_tier == input_tier:
		return output_tier
	return TransformerRules.INVALID_TIER


func get_input_tier_for_output_tier(wire_tier: int) -> int:
	if is_generic:
		return TransformerRules.get_input_tier_for_output(direction, wire_tier)
	if wire_tier == output_tier:
		return input_tier
	return TransformerRules.INVALID_TIER


func get_input_tiers_for_output_tier(wire_tier: int) -> Array[int]:
	if is_generic:
		return TransformerRules.get_input_tiers_for_output(direction, wire_tier)
	if wire_tier == output_tier:
		return [input_tier] as Array[int]
	return [] as Array[int]


func accepts_input_side_tier(tier: int) -> bool:
	if is_generic:
		return TransformerRules.can_accept_input(direction, tier)
	return get_output_tier_for_input_tier(tier) != TransformerRules.INVALID_TIER


func accepts_output_side_tier(tier: int) -> bool:
	return not get_input_tiers_for_output_tier(tier).is_empty()


func is_valid_transition(tier_before: int, tier_after: int) -> bool:
	if is_generic:
		return TransformerRules.is_valid_transition(direction, tier_before, tier_after)
	return tier_before == input_tier and tier_after == output_tier
