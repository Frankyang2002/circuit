class_name EnergyTier

const MIN_TIER := 1
const MAX_TIER := 5
## Yellow zone under Universal Generators. Any sink colour may spawn here.
const UNIVERSAL_ZONE_TIER := 6
## Visual-only zone under transformers. Not a sink spawn colour.
const TRANSFORMER_ZONE_TIER := 7

const NAMES: Dictionary = {
	1: "GREEN",
	2: "BLUE",
	3: "CYAN",
	4: "ORANGE",
	5: "RED",
	6: "YELLOW",
	7: "PURPLE",
}


static func is_valid(tier: int) -> bool:
	return tier >= MIN_TIER and tier <= MAX_TIER


static func clamp_energy_tier(tier: int) -> int:
	return clampi(tier, MIN_TIER, MAX_TIER)


static func is_zone_visual_tier(tier: int) -> bool:
	return is_valid(tier) or tier == UNIVERSAL_ZONE_TIER or tier == TRANSFORMER_ZONE_TIER


## zone_tier 0 = unzoned/neutral land: any sink is allowed.
## UNIVERSAL_ZONE_TIER (yellow) also allows any sink colour.
## TRANSFORMER_ZONE_TIER (purple) is visual-only and does not restrict spawn.
## Otherwise the sink tier must match the zone tier.
static func is_sink_zone_compatible(sink_tier: int, zone_tier: int) -> bool:
	if zone_tier <= 0:
		return true
	if zone_tier == UNIVERSAL_ZONE_TIER:
		return true
	if zone_tier == TRANSFORMER_ZONE_TIER:
		return true
	if sink_tier <= 0:
		return true
	return zone_tier == sink_tier


static func zone_tier_for_generator(is_universal: bool, supply_tier: int) -> int:
	if is_universal:
		return UNIVERSAL_ZONE_TIER
	if is_valid(supply_tier):
		return supply_tier
	return 0


static func zone_tier_for_transformer() -> int:
	return TRANSFORMER_ZONE_TIER


static func debug_name(tier: int) -> String:
	return NAMES.get(tier, "TIER_%d" % tier)


static func all_tiers() -> Array[int]:
	return [1, 2, 3, 4, 5] as Array[int]
