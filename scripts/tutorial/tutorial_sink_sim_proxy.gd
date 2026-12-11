extends RefCounted
class_name TutorialSinkSimProxy

## Minimal simulation shell so tutorial PowerSink nodes use production visuals/state.

const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SinkTimingConfig = preload("res://scripts/sim/sink/sink_timing_config.gd")

var sinks: SinkSystem
var dispatcher = null


func _init(failure_countdown: float) -> void:
	sinks = SinkSystem.new()
	sinks.timing = SinkTimingConfig.new()
	sinks.timing.failure_countdown = maxf(0.1, failure_countdown)
