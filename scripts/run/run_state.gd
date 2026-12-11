extends RefCounted
class_name RunState

## Lifecycle enum for a run. Mutable session values live on RunDirector
## (failure_count, phase timers, spawn timers via SinkSpawnSystem, elapsed time)
## and on the systems that own them (UpgradeService inventory, ProgressionSystem score).
## RunConfig is the resolved snapshot and must not change as those values tick.

enum State {
	PRE_RUN,
	RUNNING,
	PAUSED,
	REWARD_SELECT,
	WON,
	LOST,
}


static func lives_remaining(starting_lives: int, failure_count: int) -> int:
	return maxi(0, starting_lives - failure_count)
