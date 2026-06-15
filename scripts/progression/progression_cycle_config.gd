extends Resource
class_name ProgressionCycleConfig

const ProgressMilestoneConfig = preload("progress_milestone_config.gd")
const RewardType = preload("reward_type.gd")

@export var cycle_id: String = ""
@export var super_target: int = 100
@export var milestones: Array[ProgressMilestoneConfig] = []
