extends Resource
class_name ProgressMilestoneConfig

const RewardType = preload("reward_type.gd")

@export var milestone_id: String = ""
@export var reward_type: RewardType.Type = RewardType.Type.MINOR
@export_range(0.0, 1.0, 0.01) var normalized_position: float = 1.0
