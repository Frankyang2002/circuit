extends RefCounted
## Player-pause snapshot: per-subsystem paused flags and spawn_paused.
class_name RunPauseSnapshot

var prior_run_state: int = 0
var sink_paused: bool = false
var dispatcher_paused: bool = false
var generator_paused: bool = false
var transformer_paused: bool = false
var packet_paused: bool = false
var spawn_paused: bool = false


func to_dictionary() -> Dictionary:
	return {
		"prior_run_state": prior_run_state,
		"sink_paused": sink_paused,
		"dispatcher_paused": dispatcher_paused,
		"generator_paused": generator_paused,
		"transformer_paused": transformer_paused,
		"packet_paused": packet_paused,
		"spawn_paused": spawn_paused,
	}


static func from_dictionary(data: Dictionary) -> RunPauseSnapshot:
	var snapshot := RunPauseSnapshot.new()
	snapshot.prior_run_state = int(data.get("prior_run_state", 0))
	snapshot.sink_paused = bool(data.get("sink_paused", false))
	snapshot.dispatcher_paused = bool(data.get("dispatcher_paused", false))
	snapshot.generator_paused = bool(data.get("generator_paused", false))
	snapshot.transformer_paused = bool(data.get("transformer_paused", false))
	snapshot.packet_paused = bool(data.get("packet_paused", false))
	snapshot.spawn_paused = bool(data.get("spawn_paused", false))
	return snapshot
