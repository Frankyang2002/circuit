extends RefCounted
class_name PowerLineTimingConfig
## Power-line load/unload durations. Designer values live on GameBalance.


static func load_time_for_tier(tier: int) -> float:
	return GameBalance.load_default().power_line_load_time_for_tier(tier)


static func unload_time_for_tier(tier: int) -> float:
	return GameBalance.load_default().power_line_unload_time_for_tier(tier)


static func total_processing_time_for_tier(tier: int) -> float:
	return load_time_for_tier(tier) + unload_time_for_tier(tier)
