extends RefCounted
class_name PlacementFailureReason

enum Reason {
	NONE,
	OUTSIDE_PLAYABLE_GRID,
	RIVER_BLOCKED,
	OCCUPIED,
	LOOP,
	INVALID_CONNECTION,
	POWER_LINE_OUTSIDE_BOUNDS,
}
