extends RefCounted
class_name DailyArchiveStats

## Year/month archive summary helpers. Official-history focused.

const DailyChallengeGeneratorScript = preload("daily_challenge_generator.gd")
const DailyChallengeSaveDataScript = preload("daily_challenge_save_data.gd")


static func summarize_month(
	year: int,
	month: int,
	today: Dictionary = {},
	scores: Dictionary = {},
) -> Dictionary:
	var anchor: Dictionary = (
		today if not today.is_empty() else DailyChallengeGeneratorScript.local_date_dict()
	)
	var store: Dictionary = scores if not scores.is_empty() else DailyChallengeSaveDataScript.load_scores()
	var enabled: bool = DailyChallengeGeneratorScript.can_browse_month(year, month, anchor)
	var is_current: bool = (
		int(anchor.get("year", 0)) == year and int(anchor.get("month", 0)) == month
	)
	var day_count: int = days_in_month(year, month)

	var played: int = 0
	var valid: int = 0
	var best_rank: int = 0
	var best_rank_date: Dictionary = {}
	var best_rank_name: String = ""
	var best_daily_score: int = 0
	var best_score_date: Dictionary = {}
	var best_score_name: String = ""

	for day in range(1, day_count + 1):
		var date := {"year": year, "month": month, "day": day}
		if not DailyChallengeGeneratorScript.can_select_date(date, anchor):
			continue
		valid += 1
		var config = DailyChallengeGeneratorScript.resolve_for_date(date)
		var challenge_id: StringName = config.challenge_id
		var rank: int = DailyChallengeSaveDataScript.get_daily_rank(challenge_id, store)
		var daily_score: int = DailyChallengeSaveDataScript.get_daily_score(challenge_id, store)
		var attempts: int = DailyChallengeSaveDataScript.get_attempts(challenge_id, store)
		var has_result: bool = attempts > 0 or daily_score > 0
		if has_result:
			played += 1
		if rank > 0 and (best_rank <= 0 or rank < best_rank):
			best_rank = rank
			best_rank_date = date.duplicate()
			best_rank_name = String(config.display_name)
		if daily_score > best_daily_score:
			best_daily_score = daily_score
			best_score_date = date.duplicate()
			best_score_name = String(config.display_name)

	return {
		"year": year,
		"month": month,
		"enabled": enabled,
		"is_current": is_current,
		"played": played,
		"valid": valid,
		"best_rank": best_rank,
		"best_rank_date": best_rank_date,
		"best_rank_challenge_name": best_rank_name,
		"best_daily_score": best_daily_score,
		"best_score_date": best_score_date,
		"best_score_challenge_name": best_score_name,
	}


static func summarize_year(
	year: int,
	today: Dictionary = {},
	scores: Dictionary = {},
) -> Dictionary:
	var anchor: Dictionary = (
		today if not today.is_empty() else DailyChallengeGeneratorScript.local_date_dict()
	)
	var store: Dictionary = scores if not scores.is_empty() else DailyChallengeSaveDataScript.load_scores()
	var played: int = 0
	var valid: int = 0
	var best_rank: int = 0
	var best_rank_date: Dictionary = {}
	var best_rank_name: String = ""
	var best_daily_score: int = 0
	var best_score_date: Dictionary = {}
	var best_score_name: String = ""
	var best_month: int = 0
	var best_month_score: int = 0

	for month in range(1, 13):
		var month_summary: Dictionary = summarize_month(year, month, anchor, store)
		played += int(month_summary.get("played", 0))
		valid += int(month_summary.get("valid", 0))
		var month_rank: int = int(month_summary.get("best_rank", 0))
		if month_rank > 0 and (best_rank <= 0 or month_rank < best_rank):
			best_rank = month_rank
			best_rank_date = month_summary.get("best_rank_date", {}).duplicate()
			best_rank_name = String(month_summary.get("best_rank_challenge_name", ""))
		var month_score: int = int(month_summary.get("best_daily_score", 0))
		if month_score > best_daily_score:
			best_daily_score = month_score
			best_score_date = month_summary.get("best_score_date", {}).duplicate()
			best_score_name = String(month_summary.get("best_score_challenge_name", ""))
		if month_score > best_month_score:
			best_month_score = month_score
			best_month = month

	return {
		"year": year,
		"played": played,
		"valid": valid,
		"best_rank": best_rank,
		"best_rank_date": best_rank_date,
		"best_rank_challenge_name": best_rank_name,
		"best_daily_score": best_daily_score,
		"best_score_date": best_score_date,
		"best_score_challenge_name": best_score_name,
		"best_month": best_month,
		"best_month_score": best_month_score,
	}


static func format_played(played: int, valid: int) -> String:
	if valid <= 0:
		return "—"
	return "%d / %d" % [played, valid]


static func format_rank(rank: int) -> String:
	if rank <= 0:
		return "—"
	return "#%d" % rank


static func format_score(score: int) -> String:
	if score <= 0:
		return "—"
	var text := str(score)
	var result := ""
	var count := 0
	for i in range(text.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			result = "," + result
		result = text[i] + result
		count += 1
	return result


static func format_rank_day_line(date: Dictionary, challenge_name: String) -> String:
	if date.is_empty():
		return "—"
	var day_label: String = DailyChallengeGeneratorScript.format_short_date_label(date)
	var name := challenge_name.strip_edges()
	if name.is_empty():
		return day_label
	return "%s · %s" % [day_label, name]


static func days_in_month(year: int, month: int) -> int:
	var next_month: int = month + 1
	var next_year: int = year
	if next_month > 12:
		next_month = 1
		next_year += 1
	var first_next: int = Time.get_unix_time_from_datetime_dict({
		"year": next_year,
		"month": next_month,
		"day": 1,
		"hour": 12,
		"minute": 0,
		"second": 0,
	})
	var first_this: int = Time.get_unix_time_from_datetime_dict({
		"year": year,
		"month": month,
		"day": 1,
		"hour": 12,
		"minute": 0,
		"second": 0,
	})
	return int(round(float(first_next - first_this) / 86400.0))
