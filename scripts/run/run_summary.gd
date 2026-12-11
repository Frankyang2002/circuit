extends RefCounted
class_name RunSummary

var demands_delivered: int = 0
var sink_failures: int = 0
var starting_sink_count: int = 0
var dynamic_sinks_spawned: int = 0
var selected_upgrades: int = 0
var resolved_rewards: int = 0
var elapsed_time: float = 0.0
var final_phase: int = 0
var result: String = ""
var restart_count: int = 0


var campaign_score: int = 0
var campaign_stars: int = 0
var run_seed: int = 0

var free_play_score: int = 0
var free_play_map_id: String = ""
var free_play_best_score: int = 0
var free_play_is_new_best: bool = false
var peak_active_sinks: int = 0


func duplicate_summary() -> RunSummary:
	var copy := RunSummary.new()
	copy.demands_delivered = demands_delivered
	copy.sink_failures = sink_failures
	copy.starting_sink_count = starting_sink_count
	copy.dynamic_sinks_spawned = dynamic_sinks_spawned
	copy.selected_upgrades = selected_upgrades
	copy.resolved_rewards = resolved_rewards
	copy.elapsed_time = elapsed_time
	copy.final_phase = final_phase
	copy.result = result
	copy.restart_count = restart_count
	copy.campaign_score = campaign_score
	copy.campaign_stars = campaign_stars
	copy.run_seed = run_seed
	copy.free_play_score = free_play_score
	copy.free_play_map_id = free_play_map_id
	copy.free_play_best_score = free_play_best_score
	copy.free_play_is_new_best = free_play_is_new_best
	copy.peak_active_sinks = peak_active_sinks
	return copy


func to_dictionary() -> Dictionary:
	return {
		"demands_delivered": demands_delivered,
		"sink_failures": sink_failures,
		"starting_sink_count": starting_sink_count,
		"dynamic_sinks_spawned": dynamic_sinks_spawned,
		"selected_upgrades": selected_upgrades,
		"resolved_rewards": resolved_rewards,
		"elapsed_time": elapsed_time,
		"final_phase": final_phase,
		"result": result,
		"restart_count": restart_count,
		"campaign_score": campaign_score,
		"campaign_stars": campaign_stars,
		"run_seed": run_seed,
		"free_play_score": free_play_score,
		"free_play_map_id": free_play_map_id,
		"free_play_best_score": free_play_best_score,
		"free_play_is_new_best": free_play_is_new_best,
		"peak_active_sinks": peak_active_sinks,
	}


func load_from_dictionary(data: Dictionary) -> void:
	demands_delivered = int(data.get("demands_delivered", 0))
	sink_failures = int(data.get("sink_failures", 0))
	starting_sink_count = int(data.get("starting_sink_count", 0))
	dynamic_sinks_spawned = int(data.get("dynamic_sinks_spawned", 0))
	selected_upgrades = int(data.get("selected_upgrades", 0))
	resolved_rewards = int(data.get("resolved_rewards", 0))
	elapsed_time = float(data.get("elapsed_time", 0.0))
	final_phase = int(data.get("final_phase", 0))
	result = String(data.get("result", ""))
	restart_count = int(data.get("restart_count", 0))
	campaign_score = int(data.get("campaign_score", 0))
	campaign_stars = int(data.get("campaign_stars", 0))
	run_seed = int(data.get("run_seed", 0))
	free_play_score = int(data.get("free_play_score", 0))
	free_play_map_id = String(data.get("free_play_map_id", ""))
	free_play_best_score = int(data.get("free_play_best_score", 0))
	free_play_is_new_best = bool(data.get("free_play_is_new_best", false))
	peak_active_sinks = int(data.get("peak_active_sinks", 0))
