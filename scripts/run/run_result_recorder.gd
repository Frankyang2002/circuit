extends RefCounted
## Persists completed-run results (campaign stars/scores, free-play bests, daily scores).
## Called by RunDirector after loss; does not own run lifecycle or outcome detection.

const RunSummary = preload("run_summary.gd")
const RunConfig = preload("run_config.gd")
const RunBootstrapScript = preload("run_bootstrap.gd")


static func record_on_loss(
	summary: RunSummary,
	config: RunConfig,
	bootstrap: RunBootstrap,
	progression,
	total_elapsed: float,
	peak_active_sinks: int,
	is_endless_campaign: bool,
) -> void:
	if is_endless_campaign:
		if progression != null:
			summary.campaign_score = progression.total_progress
			summary.campaign_stars = progression.campaign_stars_earned
		record_campaign_level_result(config, summary.campaign_score, summary.campaign_stars)
	elif bootstrap != null and bootstrap.is_daily():
		record_daily_result(summary, config, bootstrap, progression, total_elapsed, peak_active_sinks)
	elif bootstrap != null and bootstrap.is_free_play():
		record_free_play_result(summary, config, bootstrap, progression, total_elapsed, peak_active_sinks)


static func record_campaign_level_result(config: RunConfig, score: int, stars: int) -> void:
	if config == null or config.campaign_level_id.is_empty():
		return
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var scene_manager = tree.root.get_node_or_null("SceneManager")
		if scene_manager != null and scene_manager.has_method("record_campaign_level_result"):
			scene_manager.record_campaign_level_result(
				StringName(config.campaign_level_id),
				score,
				stars,
			)


static func record_free_play_result(
	summary: RunSummary,
	config: RunConfig,
	bootstrap: RunBootstrap,
	progression,
	total_elapsed: float,
	peak_active_sinks: int,
) -> void:
	var map_id: StringName = bootstrap.free_play_map_id if bootstrap != null else &""
	if map_id == &"" and config != null:
		map_id = StringName(config.free_play_map_id)
	if map_id == &"":
		return
	var score: int = progression.total_progress if progression != null else 0
	summary.free_play_score = score
	summary.free_play_map_id = String(map_id)
	summary.peak_active_sinks = peak_active_sinks
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var scene_manager = tree.root.get_node_or_null("SceneManager")
		if scene_manager != null and scene_manager.has_method("record_free_play_result"):
			var settings_snapshot: Dictionary = {}
			if config != null:
				settings_snapshot = config.free_play_settings.duplicate(true) if config.free_play_settings is Dictionary else {}
			var record: Dictionary = scene_manager.record_free_play_result(
				map_id,
				score,
				total_elapsed,
				peak_active_sinks,
				settings_snapshot,
			)
			summary.free_play_best_score = int(record.get("best_score", 0))
			summary.free_play_is_new_best = bool(record.get("is_new_best", false))


static func record_daily_result(
	summary: RunSummary,
	config: RunConfig,
	bootstrap: RunBootstrap,
	progression,
	total_elapsed: float,
	peak_active_sinks: int,
) -> void:
	var challenge_id: StringName = (
		bootstrap.daily_challenge_id if bootstrap != null else &""
	)
	if challenge_id == &"" and config != null and config.free_play_settings is Dictionary:
		challenge_id = StringName(String(config.free_play_settings.get("daily_challenge_id", "")))
	if challenge_id == &"":
		return
	## Use eligibility stored on the run at start — never recompute from "today".
	var leaderboard_eligible: bool = false
	if bootstrap != null:
		leaderboard_eligible = bool(bootstrap.leaderboard_eligible)
	elif config != null and config.free_play_settings is Dictionary:
		leaderboard_eligible = bool(config.free_play_settings.get("leaderboard_eligible", false))
	var score: int = progression.total_progress if progression != null else 0
	summary.free_play_score = score
	summary.peak_active_sinks = peak_active_sinks
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		var scene_manager = tree.root.get_node_or_null("SceneManager")
		if scene_manager != null and scene_manager.has_method("record_daily_result"):
			var meta: Dictionary = {}
			if bootstrap != null and bootstrap.daily_challenge_config != null:
				meta = bootstrap.daily_challenge_config.to_dictionary()
			meta["leaderboard_eligible"] = leaderboard_eligible
			if bootstrap != null:
				meta["daily_started_at_date_key"] = bootstrap.daily_started_at_date_key
			var record: Dictionary = scene_manager.record_daily_result(
				challenge_id,
				score,
				total_elapsed,
				peak_active_sinks,
				meta,
				leaderboard_eligible,
			)
			summary.free_play_best_score = int(record.get("best_score", 0))
			summary.free_play_is_new_best = bool(record.get("is_new_best", false))
