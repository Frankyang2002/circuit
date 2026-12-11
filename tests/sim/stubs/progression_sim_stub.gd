extends RefCounted

var sinks = null
var dispatcher = null
var generator_system = null
var transformer_system = null
var packet_system = null
var game_state_node = null
var upgrade_service = null
var playfield_expansions: Array[int] = []
var graph = null
var generators = null
var transformers = null
var placement = null
var run_director = null
var progression_system = null


func expand_playfield(cells_per_axis: int) -> void:
	playfield_expansions.append(cells_per_axis)


func unlock_next_playfield_region(cells_per_axis: int = 1) -> bool:
	playfield_expansions.append(cells_per_axis)
	return true


func get_game_state():
	return game_state_node


func set_simulation_paused(paused: bool, _reason: String = "") -> void:
	if sinks != null:
		sinks.paused = paused
	if dispatcher != null:
		dispatcher.paused = paused
	if generator_system != null:
		generator_system.paused = paused
	if transformer_system != null:
		transformer_system.paused = paused
	if packet_system != null:
		packet_system.paused = paused


func restore_simulation_pause_snapshot(snapshot) -> void:
	if snapshot == null:
		return
	if sinks != null:
		sinks.paused = snapshot.sink_paused
	if dispatcher != null:
		dispatcher.paused = snapshot.dispatcher_paused
	if generator_system != null:
		generator_system.paused = snapshot.generator_paused
	if transformer_system != null:
		transformer_system.paused = snapshot.transformer_paused
	if packet_system != null:
		packet_system.paused = snapshot.packet_paused
