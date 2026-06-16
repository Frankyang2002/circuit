extends RefCounted
## Reward-pause snapshot: subsystem paused flags and GameState before reward modal.
class_name SimulationPauseSnapshot

const _SELF = preload("simulation_pause_snapshot.gd")

var game_state: int = 0
var sink_paused: bool = false
var dispatcher_paused: bool = false
var generator_paused: bool = false
var transformer_paused: bool = false
var packet_paused: bool = false


func to_dictionary() -> Dictionary:
	return {
		"game_state": game_state,
		"sink_paused": sink_paused,
		"dispatcher_paused": dispatcher_paused,
		"generator_paused": generator_paused,
		"transformer_paused": transformer_paused,
		"packet_paused": packet_paused,
	}


static func from_dictionary(data: Dictionary):
	var snapshot = _SELF.new()
	snapshot.game_state = int(data.get("game_state", 0))
	snapshot.sink_paused = bool(data.get("sink_paused", false))
	snapshot.dispatcher_paused = bool(data.get("dispatcher_paused", false))
	snapshot.generator_paused = bool(data.get("generator_paused", false))
	snapshot.transformer_paused = bool(data.get("transformer_paused", false))
	snapshot.packet_paused = bool(data.get("packet_paused", false))
	return snapshot
