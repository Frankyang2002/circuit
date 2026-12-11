extends RefCounted
class_name SinkTimingConfig

var powered_duration: float = 10.0
var initial_duration_jitter_fraction: float = 0.2
var failure_countdown: float = 20.0
## Seconds remaining used only when critical_threshold_fraction is 0.
var critical_threshold: float = 5.0
## Remaining patience fraction (0-1) at which critical shake begins.
var critical_threshold_fraction: float = 0.33


func _init() -> void:
	GameBalance.load_default().apply_to_sink_timing(self)
