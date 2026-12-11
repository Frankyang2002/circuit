extends RefCounted
class_name PacketMovementConfig
## Packet travel. Designer speeds live on GameBalance.
## The constants below are simulation-step internals, not balance knobs.

const FIXED_STEP_SECONDS: float = 1.0 / 60.0
const MINIMUM_PACKET_SPACING: float = 0.5
const MAX_STEPS_PER_FRAME: int = 8
const PROGRESS_EPSILON: float = 1.0e-5


static func speed_cells_per_second(tier: int) -> float:
	return base_speed_cells_per_second(tier)


static func packet_speed_multiplier(tier: int) -> float:
	return GameBalance.load_default().packet_speed_multiplier(tier)


static func base_speed_cells_per_second(tier: int) -> float:
	return GameBalance.load_default().packet_speed_for_tier(tier)


static func power_line_travel_speed_multiplier() -> float:
	return maxf(0.0, GameBalance.load_default().power_line_travel_speed_multiplier)


## Applies the power-line travel bonus to a packet's current movement speed.
static func apply_power_line_travel_speed(current_speed: float) -> float:
	return current_speed * power_line_travel_speed_multiplier()
