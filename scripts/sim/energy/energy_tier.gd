class_name EnergyTier

const MIN_TIER := 1
const MAX_TIER := 5

const NAMES: Dictionary = {
	1: "GREEN",
	2: "BLUE",
	3: "CYAN",
	4: "ORANGE",
	5: "RED",
}


static func is_valid(tier: int) -> bool:
	return tier >= MIN_TIER and tier <= MAX_TIER


static func debug_name(tier: int) -> String:
	return NAMES.get(tier, "TIER_%d" % tier)


static func all_tiers() -> Array[int]:
	return [1, 2, 3, 4, 5] as Array[int]
