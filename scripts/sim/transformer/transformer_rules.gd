extends RefCounted
class_name TransformerRules

const EnergyTier = preload("../energy/energy_tier.gd")

enum Direction {
	STEP_UP,
	STEP_DOWN,
}

const INVALID_TIER := -1

const ORDERED_TIERS: Array[int] = [1, 2, 3, 4, 5]


static func get_step_up_output(input_tier: int) -> int:
	var index := ORDERED_TIERS.find(input_tier)
	if index < 0 or index >= ORDERED_TIERS.size() - 1:
		return INVALID_TIER
	return ORDERED_TIERS[index + 1]


static func get_step_down_output(input_tier: int) -> int:
	var index := ORDERED_TIERS.find(input_tier)
	if index <= 0:
		return INVALID_TIER
	return ORDERED_TIERS[index - 1]


static func get_output_tier(direction: int, input_tier: int) -> int:
	match direction:
		Direction.STEP_UP:
			return get_step_up_output(input_tier)
		Direction.STEP_DOWN:
			return get_step_down_output(input_tier)
	return INVALID_TIER


static func get_input_tier_for_output(direction: int, output_tier: int) -> int:
	match direction:
		Direction.STEP_UP:
			var index := ORDERED_TIERS.find(output_tier)
			if index <= 0:
				return INVALID_TIER
			return ORDERED_TIERS[index - 1]
		Direction.STEP_DOWN:
			var index := ORDERED_TIERS.find(output_tier)
			if index < 0 or index >= ORDERED_TIERS.size() - 1:
				return INVALID_TIER
			return ORDERED_TIERS[index + 1]
	return INVALID_TIER


static func can_accept_input(direction: int, input_tier: int) -> bool:
	return not get_output_tiers_for_input(direction, input_tier).is_empty()


static func is_valid_transition(direction: int, input_tier: int, output_tier: int) -> bool:
	if not EnergyTier.is_valid(input_tier) or not EnergyTier.is_valid(output_tier):
		return false
	if input_tier == output_tier:
		return false
	match direction:
		Direction.STEP_UP:
			return output_tier > input_tier
		Direction.STEP_DOWN:
			return output_tier < input_tier
	return false


static func get_output_tiers_for_input(direction: int, input_tier: int) -> Array[int]:
	var result: Array[int] = []
	if not EnergyTier.is_valid(input_tier):
		return result
	for tier in ORDERED_TIERS:
		if is_valid_transition(direction, input_tier, tier):
			result.append(tier)
	return result


static func get_input_tiers_for_output(direction: int, output_tier: int) -> Array[int]:
	var result: Array[int] = []
	if not EnergyTier.is_valid(output_tier):
		return result
	for tier in ORDERED_TIERS:
		if is_valid_transition(direction, tier, output_tier):
			result.append(tier)
	return result


static func inclusive_tier_path(input_tier: int, output_tier: int) -> Array[int]:
	var path: Array[int] = []
	if not EnergyTier.is_valid(input_tier) or not EnergyTier.is_valid(output_tier):
		return path
	var step: int = 1 if output_tier >= input_tier else -1
	var tier: int = input_tier
	while true:
		path.append(tier)
		if tier == output_tier:
			break
		tier += step
	return path


static func hop_count(input_tier: int, output_tier: int) -> int:
	if not EnergyTier.is_valid(input_tier) or not EnergyTier.is_valid(output_tier):
		return 0
	return absi(output_tier - input_tier)


static func direction_from_tiers(input_tier: int, output_tier: int) -> int:
	if output_tier > input_tier:
		return Direction.STEP_UP
	if output_tier < input_tier:
		return Direction.STEP_DOWN
	return Direction.STEP_UP
