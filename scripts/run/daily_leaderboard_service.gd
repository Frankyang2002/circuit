extends RefCounted
class_name DailyLeaderboardService

## Generic leaderboard provider surface. Default implementation is offline / unavailable.
## Swap for Steam (or other) later without rewriting Daily UI.

const DailyLeaderboardEntryScript = preload("daily_leaderboard_entry.gd")

enum Availability {
	AVAILABLE,
	UNAVAILABLE,
	COMING_SOON,
}

var _availability: int = Availability.COMING_SOON
## Short status for UI chrome; board structure always stays visible as placeholder rows.
var _status_message: String = "Coming soon"


static func create_default() -> DailyLeaderboardService:
	return DailyLeaderboardService.new()


func get_availability() -> int:
	return _availability


func get_status_message() -> String:
	return _status_message


func is_online() -> bool:
	return _availability == Availability.AVAILABLE


func fetch_top_entries(_leaderboard_id: String, _limit: int = 10) -> Array:
	## Offline placeholder: no fabricated global scores.
	return []


func fetch_player_entry(_leaderboard_id: String) -> DailyLeaderboardEntry:
	return null


func submit_score(_leaderboard_id: String, _score: int) -> bool:
	return false


## Central eligibility gate for any future online submission path.
func submit_score_if_eligible(
	leaderboard_id: String,
	score: int,
	leaderboard_eligible: bool,
) -> bool:
	if not leaderboard_eligible:
		return false
	return submit_score(leaderboard_id, score)
