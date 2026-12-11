extends RefCounted
class_name DailyLeaderboardEntry

var rank: int = 0
var display_name: String = ""
var score: int = 0
var user_id: String = ""


static func from_dictionary(data: Dictionary) -> DailyLeaderboardEntry:
	var entry := DailyLeaderboardEntry.new()
	entry.rank = int(data.get("rank", 0))
	entry.display_name = String(data.get("display_name", ""))
	entry.score = int(data.get("score", 0))
	entry.user_id = String(data.get("user_id", ""))
	return entry


func to_dictionary() -> Dictionary:
	return {
		"rank": rank,
		"display_name": display_name,
		"score": score,
		"user_id": user_id,
	}
