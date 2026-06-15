extends RefCounted
class_name ProgressionDefaults

const ProgressionCycleLibrary = preload("progression_cycle_library.gd")
const ProgressionCycleConfig = preload("progression_cycle_config.gd")
const ProgressMilestoneConfig = preload("progress_milestone_config.gd")
const RewardType = preload("reward_type.gd")


static func build_default_library() -> ProgressionCycleLibrary:
	var library := ProgressionCycleLibrary.new()
	library.cycles = [
		_build_cycle("cycle_01", 100),
		_build_cycle("cycle_02", 250),
	]
	return library


static func _build_cycle(cycle_id: String, super_target: int) -> ProgressionCycleConfig:
	var cycle := ProgressionCycleConfig.new()
	cycle.cycle_id = cycle_id
	cycle.super_target = super_target
	cycle.milestones = [
		_make_milestone("minor_1", RewardType.Type.MINOR, 0.12),
		_make_milestone("minor_2", RewardType.Type.MINOR, 0.24),
		_make_milestone("major_1", RewardType.Type.MAJOR, 0.38),
		_make_milestone("minor_3", RewardType.Type.MINOR, 0.50),
		_make_milestone("minor_4", RewardType.Type.MINOR, 0.62),
		_make_milestone("major_2", RewardType.Type.MAJOR, 0.76),
		_make_milestone("minor_5", RewardType.Type.MINOR, 0.88),
		_make_milestone("super", RewardType.Type.SUPER, 1.00),
	]
	return cycle


static func _make_milestone(
	milestone_id: String,
	reward_type: RewardType.Type,
	normalized_position: float,
) -> ProgressMilestoneConfig:
	var milestone := ProgressMilestoneConfig.new()
	milestone.milestone_id = milestone_id
	milestone.reward_type = reward_type
	milestone.normalized_position = normalized_position
	return milestone
