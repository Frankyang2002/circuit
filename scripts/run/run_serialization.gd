extends RefCounted
## Run-layer save/load only. entity_snapshot_included=false means no spatial restore.
class_name RunSerialization

const SAVE_VERSION: int = 1
const RunStateScript = preload("run_state.gd")


static func to_dictionary(director) -> Dictionary:
	if director == null:
		return {}
	if director.has_method("_sync_failure_count"):
		director._sync_failure_count()
	var data: Dictionary = {
		"save_version": SAVE_VERSION,
		"entity_snapshot_included": false,
		"config_id": director.config.config_id if director.config != null else "",
		"run_state": director.run_state,
		"phase_index": director.phase_index,
		"phase_elapsed": director.phase_elapsed,
		"total_elapsed": director.total_elapsed,
		"next_spawn_in": director.next_spawn_in,
		"failure_count": director.failure_count,
		"counted_failure_keys": director.counted_failure_keys.duplicate(),
		"starting_sink_count": director.summary.starting_sink_count,
		"dynamic_sinks_spawned": director.summary.dynamic_sinks_spawned,
		"rng_state": director.rng.state,
		"run_seed": director.config.run_seed if director.config != null else 0,
		"restart_count": director.summary.restart_count,
		"pending_run_end": director.pending_run_end,
		"spawn_paused": director.spawn_paused,
	}
	data["run_summary"] = director.summary.to_dictionary()
	if director._sim != null and director._sim.progression_system != null:
		data["progression_state"] = director._sim.progression_system.to_dictionary()
	if director._sim != null and director._sim.upgrade_service != null:
		data["upgrade_state"] = director._sim.upgrade_service.to_dictionary()
	if director._player_pause_snapshot != null:
		data["player_pause_snapshot"] = director._player_pause_snapshot.to_dictionary()
	if director._development_system != null:
		data["sink_development"] = director._development_system.to_dictionary()
	return data


static func load_into(director, data: Dictionary) -> Dictionary:
	if director == null or data.is_empty():
		return {"ok": false, "reason": "missing_data"}
	if int(data.get("save_version", 0)) != SAVE_VERSION:
		return {"ok": false, "reason": "unsupported_save_version"}
	if bool(data.get("entity_snapshot_included", false)):
		return {"ok": false, "reason": "entity_snapshot_not_supported"}
	# entity_snapshot_included=false: not a resumable spatial save; graph/entities are absent.
	if not bool(data.get("suppress_spatial_warning", false)):
		push_warning(
			"RunSerialization: spatial entity snapshot absent; wires, sink positions, packets, and routes are not restored."
		)
	director.run_state = int(data.get("run_state", RunStateScript.State.PRE_RUN))
	director.phase_index = int(data.get("phase_index", 0))
	director.phase_elapsed = float(data.get("phase_elapsed", 0.0))
	director.total_elapsed = float(data.get("total_elapsed", 0.0))
	director.next_spawn_in = float(data.get("next_spawn_in", 0.0))
	director.failure_count = int(data.get("failure_count", 0))
	director.counted_failure_keys = data.get("counted_failure_keys", {}).duplicate()
	if director.has_method("_sync_failure_count"):
		director._sync_failure_count()
	director.spawn_paused = bool(data.get("spawn_paused", false))
	director.pending_run_end = int(data.get("pending_run_end", -1))
	var summary_data: Dictionary = data.get("run_summary", {})
	if not summary_data.is_empty():
		director.summary.load_from_dictionary(summary_data)
	director.summary.dynamic_sinks_spawned = int(
		data.get("dynamic_sinks_spawned", director.summary.dynamic_sinks_spawned)
	)
	director.summary.starting_sink_count = int(
		data.get("starting_sink_count", director.summary.starting_sink_count)
	)
	director.summary.restart_count = int(data.get("restart_count", director.summary.restart_count))
	if director.config != null:
		director.rng.seed = int(data.get("run_seed", director.config.run_seed))
		director.rng.state = int(data.get("rng_state", director.rng.state))
	if director._sim != null and director._sim.progression_system != null and data.has("progression_state"):
		director._sim.progression_system.load_from_dictionary(data["progression_state"])
	if director._sim != null and director._sim.upgrade_service != null and data.has("upgrade_state"):
		director._sim.upgrade_service.load_from_dictionary(data["upgrade_state"])
	if data.has("player_pause_snapshot"):
		director._player_pause_snapshot = RunPauseSnapshot.from_dictionary(
			data["player_pause_snapshot"]
		)
	if data.has("sink_development") and director._development_system != null:
		director._development_system.load_from_dictionary(data["sink_development"])
	return {"ok": true, "reason": ""}
