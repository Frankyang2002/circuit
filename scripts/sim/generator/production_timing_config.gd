extends RefCounted
class_name ProductionTimingConfig
## Production durations. Designer values live on GameBalance.


static func duration_for_tier(tier: int, _runtime = null) -> float:
	return base_duration_for_tier(tier)


static func production_time_multiplier(tier: int) -> float:
	return GameBalance.load_default().production_time_multiplier(tier)


static func base_duration_for_tier(tier: int) -> float:
	return GameBalance.load_default().production_duration_for_tier(tier)
