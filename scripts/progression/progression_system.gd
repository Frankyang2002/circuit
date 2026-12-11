extends Node
## Score → milestone → FIFO queue → pause → UpgradeService candidates → apply.
## Does not own run_state or spatial simulation; RunDirector restores pause when present.
class_name ProgressionSystem

const ProgressionCycleLibrary = preload("progression_cycle_library.gd")
const ProgressionCycleConfig = preload("progression_cycle_config.gd")
const PowerScoreConfig = preload("../balance/power_score_config.gd")
const ProgressionValidator = preload("progression_validator.gd")
const ProgressionMilestoneEvaluator = preload("progression_milestone_evaluator.gd")
const CampaignStarMath = preload("../level/campaign_star_math.gd")
const ProgressionBarMath = preload("progression_bar_math.gd")
const RewardQueue = preload("reward_queue.gd")
const RewardQueueEntry = preload("reward_queue_entry.gd")
const RewardType = preload("reward_type.gd")
const RewardProgressionConfig = preload("reward_progression_config.gd")
const SimulationPauseSnapshot = preload("simulation_pause_snapshot.gd")
const DemandRequestState = preload("../sim/demand/demand_request_state.gd")
const ScoreThroughputTracker = preload("../run/score_throughput_tracker.gd")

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
## Emitted when a five-Minor cycle completes and the bar resets to the next cycle.
signal cycle_changed(old_index: int, new_index: int)
signal progression_completed()
## Emitted when a SUPER reward is resolved (after apply, not on queue).
signal super_reward_resolved(cycle_index: int, milestone_key: String)
signal snapshot_changed(snapshot: Dictionary)

const SAVE_VERSION: int = 1

var active: bool = false

var super_rewards_enabled: bool = true
var campaign_star_1_score: int = 0
var campaign_star_2_score: int = 0
var campaign_star_3_score: int = 0
var campaign_stars_earned: int = 0

var _sim
var _cycle_library: ProgressionCycleLibrary
var _power_score_config: PowerScoreConfig = null
var _reward_queue: RewardQueue = RewardQueue.new()

var total_progress: int = 0
var current_cycle_index: int = 0
var current_super_target: int = 0
var cycle_start_progress: int = 0
var cycle_entry_progress: int = 0
var majors_earned_toward_super: int = 0


## HUD phase number: first bar is 1, then 2, 3... with no cap. Matches bar fills.
func get_display_phase_number() -> int:
	return maxi(1, current_cycle_index + 1)

var _claimed_milestone_keys: Dictionary = {}
var _triggered_milestone_keys: Dictionary = {}
var _processed_request_ids: Dictionary = {}
var _resolved_reward_log: Array = []
var _pending_key_set: Dictionary = {}

var _pause_snapshot: SimulationPauseSnapshot = null
var _reward_pause_active: bool = false
var score_throughput: ScoreThroughputTracker = ScoreThroughputTracker.new()


func set_campaign_star_thresholds(star_1: int, star_2: int, star_3: int) -> void:
	campaign_star_1_score = maxi(0, star_1)
	campaign_star_2_score = maxi(0, star_2)
	campaign_star_3_score = maxi(0, star_3)
	campaign_stars_earned = 0
	_emit_snapshot()


func clear_campaign_star_thresholds() -> void:
	campaign_star_1_score = 0
	campaign_star_2_score = 0
	campaign_star_3_score = 0
	campaign_stars_earned = 0
	_emit_snapshot()


func get_campaign_stars_for_progress(progress: int = total_progress) -> int:
	if campaign_star_3_score <= 0:
		return 0
	return CampaignStarMath.stars_for_score(
		progress,
		campaign_star_1_score,
		campaign_star_2_score,
		campaign_star_3_score,
	)


func refresh_campaign_stars() -> void:
	_refresh_campaign_stars()
	_emit_snapshot()


func _refresh_campaign_stars() -> void:
	if campaign_star_3_score <= 0:
		return
	var earned: int = get_campaign_stars_for_progress(total_progress)
	if earned > campaign_stars_earned:
		campaign_stars_earned = earned


func configure(
	level_simulation,
	cycle_library: ProgressionCycleLibrary = null,
	power_score_config: PowerScoreConfig = null,
) -> void:
	_sim = level_simulation
	_power_score_config = power_score_config
	_cycle_library = (
		cycle_library if cycle_library != null
		else RewardProgressionConfig.build_library()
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
	return RewardProgressionConfig.cycle_start_score(cycle_index)


func get_current_cycle() -> ProgressionCycleConfig:
	if _cycle_library == null or current_cycle_index < 0:
		return null
	return _resolve_cycle_at_index(current_cycle_index)


func _resolve_cycle_at_index(cycle_index: int) -> ProgressionCycleConfig:
	if cycle_index < 0:
		return null
	if _cycle_library != null and cycle_index < _cycle_library.cycles.size():
		return _cycle_library.cycles[cycle_index]
	return RewardProgressionConfig.build_cycle(cycle_index)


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
	score_throughput.record_score(amount)
	_refresh_campaign_stars()
	_evaluate_progress_change(old_progress, total_progress)
	progress_changed.emit(old_progress, total_progress)
	_emit_snapshot()


func get_score_output_per_second() -> float:
	return score_throughput.get_output_per_second()


func advance_score_throughput(delta: float) -> void:
	score_throughput.advance_gameplay(delta)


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
		# Cycle already advanced when the five-Minor bar completed; keep this as a safety no-op.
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
		"majors_earned_toward_super": majors_earned_toward_super,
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
	if cycle_index < 0:
		return false

	total_progress = int(data.get("total_progress", 0))
	current_cycle_index = cycle_index
	_claimed_milestone_keys = data.get("claimed_milestone_keys", {}).duplicate()
	_triggered_milestone_keys = data.get("triggered_milestone_keys", {}).duplicate()
	_processed_request_ids = data.get("processed_request_ids", {}).duplicate()
	_resolved_reward_log = data.get("resolved_reward_log", []).duplicate(true)
	cycle_entry_progress = int(data.get("cycle_entry_progress", total_progress))
	majors_earned_toward_super = maxi(0, int(data.get("majors_earned_toward_super", 0)))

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
	var tier: int = request.delivered_energy_tier
	if tier <= 0:
		tier = request.required_energy_tier
	var base_amount: int = 1
	if _power_score_config != null:
		base_amount = _power_score_config.get_score_value_for_tier(tier)
	else:
		base_amount = GameBalance.load_default().get_score_value_for_tier(tier)
	return _apply_score_upgrades(base_amount, request)


func _apply_score_upgrades(base_amount: int, request) -> int:
	if _sim == null or _sim.upgrade_service == null:
		return maxi(1, base_amount)
	var modifiers = _sim.upgrade_service.modifiers
	if modifiers == null:
		return maxi(1, base_amount)
	if modifiers.has_method("get_score_for_tier"):
		var tier: int = request.delivered_energy_tier
		if tier <= 0:
			tier = request.required_energy_tier
		return modifiers.get_score_for_tier(tier, base_amount)
	return maxi(1, base_amount)


func _evaluate_progress_change(old_progress: int, new_progress: int) -> void:
	if new_progress <= old_progress:
		return
	var eval_from: int = old_progress
	var safety: int = 0
	while eval_from < new_progress and safety < 256:
		safety += 1
		var cycle: ProgressionCycleConfig = get_current_cycle()
		if cycle == null:
			break
		var crossed: Array = ProgressionMilestoneEvaluator.find_crossed_milestones(
			cycle,
			cycle_start_progress,
			eval_from,
			new_progress,
			_claimed_milestone_keys,
			_triggered_milestone_keys,
		)
		var completed_cycle := false
		var completed_target: int = cycle.super_target
		for raw in crossed:
			var data: Dictionary = raw
			_enqueue_milestone(cycle, data)
			if RewardProgressionConfig.is_final_minor_id(String(data.get("milestone_id", ""))):
				_enqueue_cycle_endpoint(cycle, int(data.get("threshold", cycle.super_target)))
				completed_cycle = true
		if completed_cycle:
			if _advance_cycle_index(current_cycle_index):
				eval_from = completed_target
				continue
		break
	_reward_queue_changed()
	if not _reward_queue.is_empty() and not _reward_pause_active:
		_capture_pause_and_open_rewards()


func _enqueue_milestone(cycle: ProgressionCycleConfig, data: Dictionary) -> void:
	var key: String = String(data.get("milestone_key", ""))
	if key.is_empty() or _claimed_milestone_keys.has(key) or _triggered_milestone_keys.has(key):
		return
	_triggered_milestone_keys[key] = true
	var entry := RewardQueueEntry.new()
	entry.milestone_key = key
	entry.milestone_id = String(data.get("milestone_id", ""))
	entry.cycle_id = String(data.get("cycle_id", cycle.cycle_id if cycle != null else ""))
	entry.reward_type = int(data.get("reward_type", RewardType.Type.MINOR))
	entry.threshold = int(data.get("threshold", 0))
	entry.cycle_index = current_cycle_index
	_reward_queue.enqueue(entry)
	_pending_key_set[key] = true
	milestone_triggered.emit(data.duplicate(true))


func _enqueue_cycle_endpoint(cycle: ProgressionCycleConfig, threshold: int) -> void:
	if cycle == null:
		return
	var is_super: bool = RewardProgressionConfig.endpoint_is_super(
		super_rewards_enabled,
		majors_earned_toward_super,
	)
	var reward_type: int = RewardType.Type.SUPER if is_super else RewardType.Type.MAJOR
	var milestone_id: String = "super" if is_super else "major"
	var key: String = ProgressionValidator.milestone_key(cycle.cycle_id, milestone_id)
	if _claimed_milestone_keys.has(key) or _triggered_milestone_keys.has(key):
		return
	if is_super:
		majors_earned_toward_super = 0
	else:
		majors_earned_toward_super += 1
	_enqueue_milestone(cycle, {
		"milestone_key": key,
		"milestone_id": milestone_id,
		"cycle_id": cycle.cycle_id,
		"reward_type": reward_type,
		"threshold": threshold,
		"normalized_position": 1.0,
	})


func _advance_cycle_after_super(resolved_cycle_index: int) -> void:
	if not _advance_cycle_index(resolved_cycle_index):
		return
	_evaluate_progress_change(cycle_start_progress, total_progress)
	_emit_snapshot()


func _advance_cycle_index(resolved_cycle_index: int) -> bool:
	if resolved_cycle_index != current_cycle_index:
		return false
	cycle_completed.emit(current_cycle_index)
	var old_index: int = current_cycle_index
	var next_index: int = current_cycle_index + 1
	_apply_cycle_index(next_index, true)
	cycle_changed.emit(old_index, current_cycle_index)
	return true


func _apply_cycle_index(cycle_index: int, record_entry_progress: bool) -> void:
	current_cycle_index = cycle_index
	cycle_start_progress = get_cycle_start_progress(cycle_index)
	var cycle: ProgressionCycleConfig = get_current_cycle()
	current_super_target = cycle.super_target if cycle != null else 0
	if record_entry_progress:
		cycle_entry_progress = cycle_start_progress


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
		if cycle_index < 0:
			return false
		var cycle: ProgressionCycleConfig = _resolve_cycle_at_index(cycle_index)
		if cycle == null:
			return false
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
	var campaign_mode: bool = campaign_star_3_score > 0
	var bar_mode: String = "reward_cycle" if campaign_star_3_score > 0 else "cycle"
	var display_start: int = cycle_start_progress
	var display_target: int = current_super_target
	var display_ratio: float = ProgressionBarMath.display_ratio_in_range(
		total_progress,
		display_start,
		display_target,
	)
	var milestones: Array = ProgressionMilestoneEvaluator.build_milestone_views(
		cycle,
		current_cycle_index,
		cycle_start_progress,
		_claimed_milestone_keys,
		_triggered_milestone_keys,
		_pending_key_set,
	)
	if not super_rewards_enabled:
		milestones = _filter_super_milestones(milestones)
	milestones = _apply_bar_positions(milestones, display_start, display_target)
	var endpoint_is_super: bool = RewardProgressionConfig.endpoint_is_super(
		super_rewards_enabled,
		majors_earned_toward_super,
	)
	var endpoint_type: int = RewardType.Type.SUPER if endpoint_is_super else RewardType.Type.MAJOR
	milestones.append(_build_endpoint_marker(cycle, display_target, endpoint_type, endpoint_is_super))
	var milestone_copies: Array = []
	for raw in milestones:
		if raw is Dictionary:
			milestone_copies.append((raw as Dictionary).duplicate(true))
	var bar_span: int = maxi(0, display_target - display_start)
	return {
		"total_progress": total_progress,
		"live_score": total_progress,
		"cycle_index": current_cycle_index,
		"cycle_id": cycle.cycle_id if cycle != null else "",
		"cycle_start_progress": cycle_start_progress,
		"current_super_target": display_target,
		"display_start": display_start,
		"bar_mode": bar_mode,
		"bar_current": clampi(total_progress - display_start, 0, bar_span),
		"bar_span": bar_span,
		"reward_cycle_target": current_super_target,
		"campaign_mode": campaign_mode,
		"campaign_stars_earned": campaign_stars_earned,
		"campaign_star_thresholds": [
			campaign_star_1_score,
			campaign_star_2_score,
			campaign_star_3_score,
		],
		"display_ratio": display_ratio,
		"pending_reward_count": _reward_queue.size(),
		"milestones": milestone_copies,
		"endpoint_reward_type": endpoint_type,
		"endpoint_label": RewardType.type_name(endpoint_type).to_upper(),
		"majors_earned_toward_super": majors_earned_toward_super,
	}


func _build_endpoint_marker(
	cycle: ProgressionCycleConfig,
	display_target: int,
	endpoint_type: int,
	endpoint_is_super: bool,
) -> Dictionary:
	var milestone_id: String = "super" if endpoint_is_super else "major"
	var cycle_id: String = cycle.cycle_id if cycle != null else ""
	var key: String = ProgressionValidator.milestone_key(cycle_id, milestone_id)
	var state: String = "UPCOMING"
	if _claimed_milestone_keys.has(key):
		state = "CLAIMED"
	elif _pending_key_set.has(key):
		state = "PENDING"
	elif _triggered_milestone_keys.has(key):
		state = "CROSSED"
	return {
		"milestone_key": key,
		"milestone_id": milestone_id,
		"cycle_id": cycle_id,
		"cycle_index": current_cycle_index,
		"reward_type": endpoint_type,
		"normalized_position": 1.0,
		"bar_normalized_position": 1.0,
		"absolute_threshold": display_target,
		"state": state,
		"marker_kind": "endpoint",
	}


func _apply_bar_positions(milestones: Array, display_start: int, display_end: int) -> Array:
	var positioned: Array = []
	for raw in milestones:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = (raw as Dictionary).duplicate(true)
		if not data.has("marker_kind"):
			data["marker_kind"] = "reward"
		var threshold: int = int(data.get("absolute_threshold", 0))
		data["bar_normalized_position"] = ProgressionBarMath.display_ratio_in_range(
			threshold,
			display_start,
			display_end,
		)
		positioned.append(data)
	return positioned


func _filter_super_milestones(milestones: Array) -> Array:
	var filtered: Array = []
	for raw in milestones:
		if not (raw is Dictionary):
			continue
		if int((raw as Dictionary).get("reward_type", 0)) == RewardType.Type.SUPER:
			continue
		filtered.append(raw)
	return filtered


func _emit_snapshot() -> void:
	snapshot_changed.emit(get_snapshot())


## Clears progress and queue; total_progress does not persist across runs.
func reset_for_run() -> void:
	total_progress = 0
	current_cycle_index = 0
	current_super_target = 0
	campaign_star_1_score = 0
	campaign_star_2_score = 0
	campaign_star_3_score = 0
	campaign_stars_earned = 0
	cycle_start_progress = 0
	cycle_entry_progress = 0
	majors_earned_toward_super = 0
	_claimed_milestone_keys.clear()
	_triggered_milestone_keys.clear()
	_processed_request_ids.clear()
	_resolved_reward_log.clear()
	_pending_key_set.clear()
	_reward_queue.load_entries([])
	_pause_snapshot = null
	_reward_pause_active = false
	score_throughput.reset()
	_apply_cycle_index(0, false)
	_emit_snapshot()
