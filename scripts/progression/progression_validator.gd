extends RefCounted
class_name ProgressionValidator

const ProgressionCycleLibrary = preload("progression_cycle_library.gd")
const ProgressionCycleConfig = preload("progression_cycle_config.gd")
const ProgressMilestoneConfig = preload("progress_milestone_config.gd")
const RewardType = preload("reward_type.gd")


static func validate_library(library: ProgressionCycleLibrary) -> Dictionary:
	if library == null:
		return {"ok": false, "reason": "missing_library"}
	if library.cycles.is_empty():
		return {"ok": false, "reason": "empty_library"}

	var seen_cycle_ids: Dictionary = {}
	var previous_super_target: int = -1
	var previous_start: int = 0

	for cycle_index in range(library.cycles.size()):
		var cycle: ProgressionCycleConfig = library.cycles[cycle_index]
		var cycle_start: int = 0 if cycle_index == 0 else previous_super_target
		var cycle_result: Dictionary = validate_cycle(cycle, cycle_start, cycle_index)
		if not cycle_result.get("ok", false):
			return cycle_result

		if seen_cycle_ids.has(cycle.cycle_id):
			return {"ok": false, "reason": "duplicate_cycle_id", "cycle_id": cycle.cycle_id}
		seen_cycle_ids[cycle.cycle_id] = true

		if previous_super_target >= 0 and cycle.super_target <= previous_super_target:
			return {
				"ok": false,
				"reason": "super_targets_not_increasing",
				"cycle_id": cycle.cycle_id,
			}

		previous_super_target = cycle.super_target
		previous_start = cycle_start

	return {"ok": true, "reason": ""}


static func validate_cycle(
	cycle: ProgressionCycleConfig,
	cycle_start_progress: int,
	_cycle_index: int = 0,
) -> Dictionary:
	if cycle == null:
		return {"ok": false, "reason": "missing_cycle"}
	if cycle.cycle_id.is_empty():
		return {"ok": false, "reason": "empty_cycle_id"}
	if cycle.super_target <= cycle_start_progress:
		return {"ok": false, "reason": "super_target_not_above_start"}
	if cycle.milestones.is_empty():
		return {"ok": false, "reason": "empty_milestones"}

	var seen_ids: Dictionary = {}
	var previous_position: float = 0.0
	var previous_threshold: int = cycle_start_progress
	var cycle_length: int = cycle.super_target - cycle_start_progress

	for milestone in cycle.milestones:
		if milestone == null:
			return {"ok": false, "reason": "null_milestone"}
		if milestone.milestone_id.is_empty():
			return {"ok": false, "reason": "empty_milestone_id"}
		if seen_ids.has(milestone.milestone_id):
			return {"ok": false, "reason": "duplicate_milestone_id", "id": milestone.milestone_id}
		seen_ids[milestone.milestone_id] = true

		if milestone.normalized_position <= 0.0 or milestone.normalized_position > 1.0:
			return {"ok": false, "reason": "invalid_position", "id": milestone.milestone_id}
		if milestone.normalized_position <= previous_position:
			return {"ok": false, "reason": "positions_not_increasing", "id": milestone.milestone_id}

		var threshold: int = cycle_start_progress + roundi(
			float(cycle_length) * milestone.normalized_position
		)
		if threshold <= previous_threshold:
			return {"ok": false, "reason": "thresholds_not_increasing", "id": milestone.milestone_id}
		if threshold <= cycle_start_progress:
			return {"ok": false, "reason": "threshold_not_above_start", "id": milestone.milestone_id}

		previous_position = milestone.normalized_position
		previous_threshold = threshold

	var final_milestone: ProgressMilestoneConfig = cycle.milestones[cycle.milestones.size() - 1]
	if final_milestone.reward_type != RewardType.Type.SUPER:
		return {"ok": false, "reason": "final_not_super"}
	if not is_equal_approx(final_milestone.normalized_position, 1.0):
		return {"ok": false, "reason": "final_position_not_one"}
	if previous_threshold != cycle.super_target:
		return {"ok": false, "reason": "final_threshold_mismatch", "expected": cycle.super_target}

	return {"ok": true, "reason": ""}


static func compute_milestone_threshold(
	cycle_start_progress: int,
	super_target: int,
	normalized_position: float,
) -> int:
	var cycle_length: int = super_target - cycle_start_progress
	return cycle_start_progress + roundi(float(cycle_length) * normalized_position)


static func milestone_key(cycle_id: String, milestone_id: String) -> String:
	return "%s:%s" % [cycle_id, milestone_id]
