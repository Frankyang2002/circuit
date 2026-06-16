extends RefCounted
class_name RunState

enum State {
	PRE_RUN,
	RUNNING,
	PAUSED,
	REWARD_SELECT,
	WON,
	LOST,
}
