extends RefCounted
class_name SinkPoweredDurationConfig
## Powered duration by energy tier. Designer values live on GameBalance.


static func base_duration_for_tier(tier: int) -> float:
	return GameBalance.load_default().sink_powered_duration_for_energy_tier(tier)
