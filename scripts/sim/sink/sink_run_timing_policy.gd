extends RefCounted
## Run-level sink timing overrides supplied by RunDirector (not level IDs).

var starting_sink_grace_period: float = 0.0
## Negative values mean "use SinkTimingConfig.powered_duration".
var dynamic_sink_initial_powered_duration: float = -1.0
var dynamic_sink_first_request_deadline: float = 25.0
var starting_sink_first_request_deadline: float = 30.0


func duplicate_policy():
	var copy = get_script().new()
	copy.starting_sink_grace_period = starting_sink_grace_period
	copy.dynamic_sink_initial_powered_duration = dynamic_sink_initial_powered_duration
	copy.dynamic_sink_first_request_deadline = dynamic_sink_first_request_deadline
	copy.starting_sink_first_request_deadline = starting_sink_first_request_deadline
	return copy
