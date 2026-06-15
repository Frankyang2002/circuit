extends RefCounted
class_name RewardCandidateSet

var milestone_key: String = ""
var reward_type: int = 0
var candidate_upgrade_ids: Array[String] = []
var rng_seed_used: int = 0
var reward_generation_index: int = 0


func to_dictionary() -> Dictionary:
	return {
		"milestone_key": milestone_key,
		"reward_type": reward_type,
		"candidate_upgrade_ids": candidate_upgrade_ids.duplicate(),
		"rng_seed_used": rng_seed_used,
		"reward_generation_index": reward_generation_index,
	}


static func from_dictionary(data: Dictionary):
	var set := RewardCandidateSet.new()
	set.milestone_key = String(data.get("milestone_key", ""))
	set.reward_type = int(data.get("reward_type", 0))
	var ids: Array = data.get("candidate_upgrade_ids", [])
	for raw in ids:
		set.candidate_upgrade_ids.append(String(raw))
	set.rng_seed_used = int(data.get("rng_seed_used", 0))
	set.reward_generation_index = int(data.get("reward_generation_index", 0))
	return set
