extends RefCounted
class_name ProgressionMilestoneEvaluator

const ProgressionCycleConfig = preload("progression_cycle_config.gd")
const ProgressMilestoneConfig = preload("progress_milestone_config.gd")
const ProgressionValidator = preload("progression_validator.gd")
const RewardType = preload("reward_type.gd")


static func build_milestone_views(
	cycle: ProgressionCycleConfig,
	cycle_index: int,
	cycle_start_progress: int,
	claimed_keys: Dictionary,
	triggered_keys: Dictionary,
	pending_keys: Dictionary,
) -> Array:
	var views: Array = []
	if cycle == null:
		return views
	for milestone in cycle.milestones:
		if milestone == null:
			continue
		var key: String = ProgressionValidator.milestone_key(cycle.cycle_id, milestone.milestone_id)
		var threshold: int = ProgressionValidator.compute_milestone_threshold(
			cycle_start_progress,
			cycle.super_target,
			milestone.normalized_position,
		)
		var state: String = "UPCOMING"
		if claimed_keys.has(key):
			state = "CLAIMED"
		elif pending_keys.has(key):
			state = "PENDING"
		elif triggered_keys.has(key):
			state = "CROSSED"
		views.append({
			"milestone_key": key,
			"milestone_id": milestone.milestone_id,
			"cycle_id": cycle.cycle_id,
			"cycle_index": cycle_index,
			"reward_type": milestone.reward_type,
			"normalized_position": milestone.normalized_position,
			"absolute_threshold": threshold,
			"state": state,
		})
	return views


static func find_crossed_milestones(
	cycle: ProgressionCycleConfig,
	cycle_start_progress: int,
	old_progress: int,
	new_progress: int,
	claimed_keys: Dictionary,
	triggered_keys: Dictionary,
) -> Array:
	var crossed: Array = []
	if cycle == null or new_progress <= old_progress:
		return crossed
	for milestone in cycle.milestones:
		if milestone == null:
			continue
		var key: String = ProgressionValidator.milestone_key(cycle.cycle_id, milestone.milestone_id)
		if claimed_keys.has(key) or triggered_keys.has(key):
			continue
		var threshold: int = ProgressionValidator.compute_milestone_threshold(
			cycle_start_progress,
			cycle.super_target,
			milestone.normalized_position,
		)
		if old_progress < threshold and new_progress >= threshold:
			crossed.append({
				"milestone_key": key,
				"milestone_id": milestone.milestone_id,
				"cycle_id": cycle.cycle_id,
				"reward_type": milestone.reward_type,
				"threshold": threshold,
				"normalized_position": milestone.normalized_position,
			})
	crossed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["threshold"] != b["threshold"]:
			return int(a["threshold"]) < int(b["threshold"])
		return String(a["milestone_key"]) < String(b["milestone_key"])
	)
	return crossed
