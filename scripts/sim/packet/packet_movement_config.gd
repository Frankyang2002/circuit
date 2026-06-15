extends RefCounted
class_name PacketMovementConfig

const FIXED_STEP_SECONDS: float = 1.0 / 60.0
const MINIMUM_PACKET_SPACING: float = 0.5
const MAX_STEPS_PER_FRAME: int = 8
const PROGRESS_EPSILON: float = 1.0e-5

const SPEED_BY_TIER: Dictionary = {
	1: 0.5,
	2: 0.6,
	3: 0.75,
	4: 0.9,
	5: 1.0,
}


static func speed_cells_per_second(tier: int) -> float:
	return base_speed_cells_per_second(tier)


static func base_speed_cells_per_second(tier: int) -> float:
	return float(SPEED_BY_TIER.get(tier, 1.0))
