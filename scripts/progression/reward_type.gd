class_name RewardType

enum Type {
	MINOR,
	MAJOR,
	SUPER,
}


static func type_name(reward_type: Type) -> String:
	match reward_type:
		Type.MINOR:
			return "Minor"
		Type.MAJOR:
			return "Major"
		Type.SUPER:
			return "Super"
	return "Unknown"
