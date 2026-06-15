extends RefCounted
class_name RewardQueueEntry

const RewardType = preload("reward_type.gd")
const _SELF = preload("reward_queue_entry.gd")

var milestone_key: String = ""
var milestone_id: String = ""
var cycle_id: String = ""
var reward_type: RewardType.Type = RewardType.Type.MINOR
var threshold: int = 0
var cycle_index: int = 0


func to_dictionary() -> Dictionary:
	return {
		"milestone_key": milestone_key,
		"milestone_id": milestone_id,
		"cycle_id": cycle_id,
		"reward_type": reward_type,
		"threshold": threshold,
		"cycle_index": cycle_index,
	}


static func from_dictionary(data: Dictionary):
	var entry = _SELF.new()
	entry.milestone_key = String(data.get("milestone_key", ""))
	entry.milestone_id = String(data.get("milestone_id", ""))
	entry.cycle_id = String(data.get("cycle_id", ""))
	entry.reward_type = int(data.get("reward_type", RewardType.Type.MINOR))
	entry.threshold = int(data.get("threshold", 0))
	entry.cycle_index = int(data.get("cycle_index", 0))
	return entry
