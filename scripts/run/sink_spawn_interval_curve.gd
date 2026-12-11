extends RefCounted
## Recurring sink-spawn waits for campaign / standard runs.
## Designer values live on GameBalance (Sink Spawning).
## Free Play and Daily keep their own overrides.
class_name SinkSpawnIntervalCurve


static var INTERVAL_FLOOR: float:
	get:
		return GameBalance.load_default().sink_spawn_interval_floor


static func interval_for_index(index: int) -> float:
	return GameBalance.load_default().spawn_interval_for_index(index)
