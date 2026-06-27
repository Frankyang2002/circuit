extends Node
## Owns cumulative progress, milestone queue, and reward pause snapshots.
## Collaborates with UpgradeService for candidate generation and application.
## Does not own run_state or spatial simulation; RunDirector restores pause when present.
class_name ProgressionSystem

const ProgressionCycleLibrary = preload("progression_cycle_library.gd")
const ProgressionCycleConfig = preload("progression_cycle_config.gd")
const ProgressAmountConfig = preload("progress_amount_config.gd")
const PowerScoreConfig = preload("../balance/power_score_config.gd")
const ProgressionValidator = preload("progression_validator.gd")
const ProgressionMilestoneEvaluator = preload("progression_milestone_evaluator.gd")
const ProgressionBarMath = preload("progression_bar_math.gd")
const RewardQueue = preload("reward_queue.gd")
const RewardQueueEntry = preload("reward_queue_entry.gd")
const RewardType = preload("reward_type.gd")
const ProgressionDefaults = preload("progression_defaults.gd")
const SimulationPauseSnapshot = preload("simulation_pause_snapshot.gd")
const DemandRequestState = preload("../sim/demand/demand_request_state.gd")

## Emitted after a successful delivery increases total_progress (gameplay only).
signal progress_changed(old_value: int, new_value: int)
## Emitted when a milestone threshold is crossed (enqueue time, not resolution).
signal milestone_triggered(milestone_data: Dictionary)
signal reward_queue_changed(pending_count: int)
## Emitted when the reward modal should open for the FIFO queue head.
signal reward_ready(entry)
## Emitted after a reward is successfully applied and popped from the queue.
signal reward_resolved(milestone_key: String, choice_index: int)
signal cycle_completed(cycle_index: int)
## Emitted only after SUPER resolution advances the cycle, not on threshold cross.
signal cycle_changed(old_index: int, new_index: int)
signal progression_completed()
## Emitted when a SUPER reward is resolved (after apply, not on queue).
signal super_reward_resolved(cycle_index: int, milestone_key: String)
signal snapshot_changed(snapshot: Dictionary)

const SAVE_VERSION: int = 1

var active: bool = false

var _sim
var _cycle_library: ProgressionCycleLibrary
var _amount_config: ProgressAmountConfig = ProgressAmountConfig.new()
var _power_score_config: PowerScoreConfig = null
var _reward_queue: RewardQueue = RewardQueue.new()

var total_progress: int = 0
var current_cycle_index: int = 0
var current_super_target: int = 100
var cycle_start_progress: int = 0
var cycle_entry_progress: int = 0

var _claimed_milestone_keys: Dictionary = {}
var _triggered_milestone_keys: Dictionary = {}
var _processed_request_ids: Dictionary = {}
var _resolved_reward_log: Array = []
var _pending_key_set: Dictionary = {}

var _pause_snapshot: SimulationPauseSnapshot = null
var _reward_pause_active: bool = false


func configure(
	level_simulation,
	cycle_library: ProgressionCycleLibrary = null,
	power_score_config: PowerScoreConfig = null,
) -> void:
	_sim = level_simulation
	_power_score_config = power_score_config
	if _power_score_config == null:
		_power_score_config = PowerScoreConfig.new()
	_amount_config.mode = ProgressAmountConfig.Mode.POWER_TIER_SCORE
	_cycle_library = (
		cycle_library if cycle_library != null
		else ProgressionDefaults.build_default_library()
	)
	var validation: Dictionary = ProgressionValidator.validate_library(_cycle_library)
	if not validation.get("ok", false):
		push_error(
			"ProgressionSystem: invalid cycle library: %s"
			% validation.get("reason", "unknown")
		)
		active = false
		return
	active = true
	_apply_cycle_index(0, false)
	_emit_snapshot()


func get_cycle_start_progress(cycle_index: int) -> int:
	if _cycle_library == null or cycle_index <= 0:
		return 0
	var previous: ProgressionCycleConfig = _cycle_library.cycles[cycle_index - 1]
	return previous.super_target if previous != null else 0


func get_current_cycle() -> ProgressionCycleConfig:
	if _cycle_library == null or current_cycle_index < 0:
		return null
	if current_cycle_index >= _cycle_library.cycles.size():
		return null
	return _cycle_library.cycles[current_cycle_index]


## Credits progress for a delivered request. Duplicate request_ids are ignored.
func on_delivery_completed(request_id: int, _sink_node_id: int) -> void:
	if not active:
		return
	if _processed_request_ids.has(request_id):
		return
	if _sim == null or _sim.sinks == null:
		return
	var request = _sim.sinks.get_request(request_id)
	if request == null:
		return
	if request.state != DemandRequestState.State.DELIVERED:
		return

	var amount: int = _progress_amount_for_request(request)
	if amount <= 0:
		return

	_processed_request_ids[request_id] = true
	var old_progress: int = total_progress
	total_progress += amount
	_evaluate_progress_change(old_progress, total_progress)
	progress_changed.emit(old_progress, total_progress)
	_emit_snapshot()


func peek_current_reward_entry():
	return _reward_queue.peek()


func resolve_current_reward(choice_index: int) -> void:
	if not active or _reward_queue.is_empty():
		return
	var entry = _reward_queue.peek()
	if entry == null:
		return
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		var candidates: Array = _sim.upgrade_service.get_candidates_for_entry(entry)
		if choice_index < 0 or choice_index >= candidates.size():
			return
		var result: Dictionary = resolve_current_reward_by_upgrade_id(String(candidates[choice_index]))
		if not result.get("ok", false):
			return
		return
	_finalize_reward_resolution(entry, choice_index)


## Applies upgrade via UpgradeService first; progression resolves only on success.
func resolve_current_reward_by_upgrade_id(upgrade_id: String) -> Dictionary:
	if not active or _reward_queue.is_empty():
		return {"ok": false, "reason": "no_active_reward"}
	var entry = _reward_queue.peek()
	if entry == null:
		return {"ok": false, "reason": "no_entry"}
	if _sim == null or not ("upgrade_service" in _sim) or _sim.upgrade_service == null:
		return {"ok": false, "reason": "no_upgrade_service"}

	var result: Dictionary = _sim.upgrade_service.apply_selected_reward(upgrade_id, entry)
	if not result.get("ok", false):
		return result

	_sim.upgrade_service.resolve_reward_completed(entry)
	_finalize_reward_resolution(entry, upgrade_id)
	return {"ok": true, "reason": ""}


func _finalize_reward_resolution(entry, choice_value) -> void:
	_resolved_reward_log.append({
		"cycle_id": entry.cycle_id,
		"milestone_id": entry.milestone_id,
		"milestone_key": entry.milestone_key,
		"reward_type": entry.reward_type,
		"choice": choice_value,
		"threshold": entry.threshold,
	})

	_claimed_milestone_keys[entry.milestone_key] = true
	_triggered_milestone_keys.erase(entry.milestone_key)
	_pending_key_set.erase(entry.milestone_key)
	_reward_queue.pop_front()
	reward_resolved.emit(entry.milestone_key, choice_value)

	var was_super: bool = entry.reward_type == RewardType.Type.SUPER
	var resolved_cycle_index: int = entry.cycle_index
	_reward_queue_changed()

	if was_super:
		super_reward_resolved.emit(resolved_cycle_index, entry.milestone_key)
		# Cycle advances here, after SUPER resolution — not when the threshold is crossed.
		_advance_cycle_after_super(resolved_cycle_index)

	if _reward_queue.is_empty():
		_restore_pause_after_rewards()
	else:
		_present_next_reward()


func get_snapshot() -> Dictionary:
	return _build_snapshot()


func to_dictionary() -> Dictionary:
	var data: Dictionary = {
		"save_version": SAVE_VERSION,
		"total_progress": total_progress,
		"current_cycle_index": current_cycle_index,
		"current_super_target": current_super_target,
		"cycle_start_progress": cycle_start_progress,
		"cycle_entry_progress": cycle_entry_progress,
		"claimed_milestone_keys": _claimed_milestone_keys.duplicate(),
		"triggered_milestone_keys": _triggered_milestone_keys.duplicate(),
		"processed_request_ids": _processed_request_ids.duplicate(),
		"pending_reward_entries": _reward_queue.to_dictionary_array(),
		"resolved_reward_log": _resolved_reward_log.duplicate(true),
		"active": active,
	}
	if _reward_pause_active and _pause_snapshot != null:
		data["pause_snapshot"] = _pause_snapshot.to_dictionary()
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		data["upgrade_state"] = _sim.upgrade_service.to_dictionary()
	return data


func load_from_dictionary(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	if int(data.get("save_version", 0)) != SAVE_VERSION:
		return false
	if _cycle_library == null:
		return false

	var cycle_index: int = int(data.get("current_cycle_index", 0))
	if cycle_index < 0 or cycle_index >= _cycle_library.cycles.size():
		return false

	total_progress = int(data.get("total_progress", 0))
	current_cycle_index = cycle_index
	_claimed_milestone_keys = data.get("claimed_milestone_keys", {}).duplicate()
	_triggered_milestone_keys = data.get("triggered_milestone_keys", {}).duplicate()
	_processed_request_ids = data.get("processed_request_ids", {}).duplicate()
	_resolved_reward_log = data.get("resolved_reward_log", []).duplicate(true)
	cycle_entry_progress = int(data.get("cycle_entry_progress", total_progress))

	_apply_cycle_index(cycle_index, false)

	var pending: Array = data.get("pending_reward_entries", [])
	if not _validate_pending_entries(pending):
		_reward_queue.load_entries([])
	else:
		_reward_queue.load_entries(
			_pending_entries_from_dictionaries(pending)
		)
	_rebuild_pending_key_set()

	if data.has("pause_snapshot") and not _reward_queue.is_empty():
		_pause_snapshot = SimulationPauseSnapshot.from_dictionary(data["pause_snapshot"])
		_reward_pause_active = true
		_apply_reward_pause()
		_present_next_reward(false)
	else:
		_pause_snapshot = null
		_reward_pause_active = false

	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null and data.has("upgrade_state"):
		_sim.upgrade_service.load_from_dictionary(data["upgrade_state"])

	_emit_snapshot()
	return true


func _progress_amount_for_request(request) -> int:
	if _amount_config == null:
		return 1
	var tier: int = request.delivered_energy_tier
	if tier <= 0:
		tier = request.required_energy_tier
	var base_amount: int = 1
	match _amount_config.mode:
		ProgressAmountConfig.Mode.POWER_TIER_SCORE:
			if _power_score_config != null:
				base_amount = _power_score_config.get_score_value_for_tier(tier)
			else:
				base_amount = maxi(1, tier)
		ProgressAmountConfig.Mode.SINK_TIER:
			base_amount = maxi(1, request.required_energy_tier)
		_:
			base_amount = maxi(1, _amount_config.fixed_amount)
	if _sim != null and "upgrade_service" in _sim and _sim.upgrade_service != null:
		var multiplier: float = _sim.upgrade_service.modifiers.get_tier_power_value_multiplier(
			tier,
		)
		return maxi(1, int(round(float(base_amount) * multiplier)))
	return base_amount


func _evaluate_progress_change(old_progress: int, new_progress: int) -> void:
	if new_progress <= old_progress:
		return
	var effective_old: int = maxi(old_progress, cycle_entry_progress)
	var cycle: ProgressionCycleConfig = get_current_cycle()
	if cycle == null:
		return
	# Milestone thresholds are relative to cycle_start_progress within the current cycle interval.
	var crossed: Array = ProgressionMilestoneEvaluator.find_crossed_milestones(
		cycle,
		cycle_start_progress,
		effective_old,
		new_progress,
		_claimed_milestone_keys,
		_triggered_milestone_keys,
	)
	for raw in crossed:
		var data: Dictionary = raw
		var key: String = String(data.get("milestone_key", ""))
		_triggered_milestone_keys[key] = true
		var entry := RewardQueueEntry.new()
		entry.milestone_key = key
		entry.milestone_id = String(data.get("milestone_id", ""))
		entry.cycle_id = String(data.get("cycle_id", ""))
		entry.reward_type = int(data.get("reward_type", RewardType.Type.MINOR))
		entry.threshold = int(data.get("threshold", 0))
		entry.cycle_index = current_cycle_index
		# FIFO enqueue preserves threshold sort order from find_crossed_milestones.
		_reward_queue.enqueue(entry)
		_pending_key_set[key] = true
		milestone_triggered.emit(data.duplicate(true))
	_reward_queue_changed()
	if not _reward_queue.is_empty() and not _reward_pause_active:
		_capture_pause_and_open_rewards()


func _advance_cycle_after_super(resolved_cycle_index: int) -> void:
	if resolved_cycle_index != current_cycle_index:
		return
	cycle_completed.emit(current_cycle_index)
	var next_index: int = current_cycle_index + 1
	if next_index >= _cycle_library.cycles.size():
		progression_completed.emit()
		_emit_snapshot()
		return
	var old_index: int = current_cycle_index
	_apply_cycle_index(next_index, true)
	cycle_changed.emit(old_index, current_cycle_index)
	_emit_snapshot()


func _apply_cycle_index(cycle_index: int, record_entry_progress: bool) -> void:
	current_cycle_index = cycle_index
	cycle_start_progress = get_cycle_start_progress(cycle_index)
	var cycle: ProgressionCycleConfig = get_current_cycle()
	current_super_target = cycle.super_target if cycle != null else 0
	if record_entry_progress:
		cycle_entry_progress = total_progress


func _capture_pause_and_open_rewards() -> void:
	if _reward_pause_active:
		_present_next_reward()
		return
	_pause_snapshot = _capture_pause_snapshot()
	_reward_pause_active = true
	_apply_reward_pause()
	_present_next_reward()


func _capture_pause_snapshot() -> SimulationPauseSnapshot:
	var snapshot := SimulationPauseSnapshot.new()
	var game_state = _get_game_state()
	if game_state != null:
		snapshot.game_state = game_state.game_state
	if _sim != null:
		if _sim.sinks != null:
			snapshot.sink_paused = _sim.sinks.paused
		if _sim.dispatcher != null:
			snapshot.dispatcher_paused = _sim.dispatcher.paused
		if _sim.generator_system != null:
			snapshot.generator_paused = _sim.generator_system.paused
		if _sim.transformer_system != null:
			snapshot.transformer_paused = _sim.transformer_system.paused
		if _sim.packet_system != null:
			snapshot.packet_paused = _sim.packet_system.paused
	return snapshot


func _apply_reward_pause() -> void:
	if _sim != null and _sim.has_method("set_simulation_paused"):
		_sim.set_simulation_paused(true, "reward")
	var game_state = _get_game_state()
	if game_state != null:
		game_state.game_state = game_state.REWARD_SELECT


func _restore_pause_after_rewards() -> void:
	if not _reward_pause_active:
		return
	# When RunDirector is present it owns pause restoration via _finish_reward_pause_restore.
	if _sim != null and _sim.get("run_director") != null and _sim.run_director != null:
		_reward_pause_active = false
		_pause_snapshot = null
		return
	var snapshot: SimulationPauseSnapshot = _pause_snapshot
	_reward_pause_active = false
	_pause_snapshot = null
	if snapshot == null:
		return
	if _sim != null and _sim.has_method("restore_simulation_pause_snapshot"):
		_sim.restore_simulation_pause_snapshot(snapshot)
	elif _sim != null and _sim.has_method("set_simulation_paused"):
		_sim.set_simulation_paused(snapshot.sink_paused, "reward_restore")
		if _sim.dispatcher != null:
			_sim.dispatcher.paused = snapshot.dispatcher_paused
		if _sim.generator_system != null:
			_sim.generator_system.paused = snapshot.generator_paused
		if _sim.transformer_system != null:
			_sim.transformer_system.paused = snapshot.transformer_paused
		if _sim.packet_system != null:
			_sim.packet_system.paused = snapshot.packet_paused
	var game_state = _get_game_state()
	if game_state != null:
		game_state.game_state = snapshot.game_state


func _get_game_state():
	if _sim != null and _sim.has_method("get_game_state"):
		var sim_state = _sim.get_game_state()
		if sim_state != null:
			return sim_state
	var tree = Engine.get_main_loop()
	if tree is SceneTree:
		return tree.root.get_node_or_null("GameState")
	return null


func _present_next_reward(emit_signal: bool = true) -> void:
	var entry = _reward_queue.peek()
	if entry == null:
		return
	if emit_signal:
		reward_ready.emit(entry)


func _reward_queue_changed() -> void:
	reward_queue_changed.emit(_reward_queue.size())


func _rebuild_pending_key_set() -> void:
	_pending_key_set.clear()
	for entry in _reward_queue.duplicate_entries():
		if entry != null and entry.get_script() == RewardQueueEntry:
			_pending_key_set[entry.milestone_key] = true


func _validate_pending_entries(entries: Array) -> bool:
	for raw in entries:
		if not (raw is Dictionary):
			return false
		var cycle_index: int = int(raw.get("cycle_index", -1))
		if cycle_index < 0 or cycle_index >= _cycle_library.cycles.size():
			return false
		var cycle: ProgressionCycleConfig = _cycle_library.cycles[cycle_index]
		var milestone_id: String = String(raw.get("milestone_id", ""))
		var key: String = ProgressionValidator.milestone_key(cycle.cycle_id, milestone_id)
		if String(raw.get("milestone_key", "")) != key:
			return false
	return true


func _pending_entries_from_dictionaries(entries: Array) -> Array:
	var out: Array = []
	for raw in entries:
		if raw is Dictionary:
			out.append(RewardQueueEntry.from_dictionary(raw))
	return out


func _build_snapshot() -> Dictionary:
	var cycle: ProgressionCycleConfig = get_current_cycle()
	var milestones: Array = ProgressionMilestoneEvaluator.build_milestone_views(
		cycle,
		current_cycle_index,
		cycle_start_progress,
		_claimed_milestone_keys,
		_triggered_milestone_keys,
		_pending_key_set,
	)
	var milestone_copies: Array = []
	for raw in milestones:
		if raw is Dictionary:
			milestone_copies.append((raw as Dictionary).duplicate(true))
	return {
		"total_progress": total_progress,
		"cycle_index": current_cycle_index,
		"cycle_id": cycle.cycle_id if cycle != null else "",
		"cycle_start_progress": cycle_start_progress,
		"current_super_target": current_super_target,
		"display_ratio": ProgressionBarMath.display_ratio(total_progress, current_super_target),
		"pending_reward_count": _reward_queue.size(),
		"milestones": milestone_copies,
	}


func _emit_snapshot() -> void:
	snapshot_changed.emit(get_snapshot())


## Clears progress and queue; total_progress does not persist across runs.
func reset_for_run() -> void:
	total_progress = 0
	current_cycle_index = 0
	current_super_target = 100
	cycle_start_progress = 0
	cycle_entry_progress = 0
	_claimed_milestone_keys.clear()
	_triggered_milestone_keys.clear()
	_processed_request_ids.clear()
	_resolved_reward_log.clear()
	_pending_key_set.clear()
	_reward_queue.load_entries([])
	_pause_snapshot = null
	_reward_pause_active = false
	_apply_cycle_index(0, false)
	_emit_snapshot()
