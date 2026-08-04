extends RefCounted
class_name CampaignStarMath


static func stars_for_score(score: int, star_1: int, star_2: int, star_3: int) -> int:
	if star_3 > 0 and score >= star_3:
		return 3
	if star_2 > 0 and score >= star_2:
		return 2
	if star_1 > 0 and score >= star_1:
		return 1
	return 0


static func validate_thresholds(star_1: int, star_2: int, star_3: int) -> bool:
	if star_1 <= 0 or star_2 <= 0 or star_3 <= 0:
		return false
	return star_1 < star_2 and star_2 < star_3
