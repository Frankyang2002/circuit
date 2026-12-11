extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const CampaignStarMath = preload("res://scripts/level/campaign_star_math.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_campaign_bar_tests()
	_runner.summary("Campaign progress bar tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_progression() -> ProgressionSystem:
	var progression = ProgressionSystem.new()
	progression.configure(null, RewardProgressionConfig.build_library(), null)
	return progression


func _grant(progression: ProgressionSystem, amount: int) -> void:
	var old_progress: int = progression.total_progress
	progression.total_progress = old_progress + amount
	progression.refresh_campaign_stars()
	progression.call("_evaluate_progress_change", old_progress, progression.total_progress)


func _run_campaign_bar_tests() -> void:
	_runner.run_case("level1_bar_target_is_major_cycle", func() -> void:
		var progression = _make_progression()
		progression.super_rewards_enabled = false
		progression.set_campaign_star_thresholds(35, 60, 90)
		progression.total_progress = 17
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_true(snap.get("campaign_mode", false), "CPB1 campaign mode")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "CPB1 target next major")
		_runner.assert_true(absf(float(snap.get("display_ratio", 0.0)) - (17.0 / 215.0)) < 0.01, "CPB1 ratio")
		_runner.assert_eq(int(snap.get("bar_current", -1)), 17, "CPB1 bar current")
		_runner.assert_eq(int(snap.get("bar_span", 0)), 215, "CPB1 bar span")
	)

	_runner.run_case("stars_update_with_progress", func() -> void:
		var progression = _make_progression()
		progression.set_campaign_star_thresholds(35, 60, 90)
		progression.total_progress = 35
		progression.refresh_campaign_stars()
		_runner.assert_eq(progression.campaign_stars_earned, 1, "CPB2 one star")
		progression.total_progress = 60
		progression.refresh_campaign_stars()
		_runner.assert_eq(progression.campaign_stars_earned, 2, "CPB2 two stars")
	)

	_runner.run_case("reward_ticks_not_star_ticks_on_bar", func() -> void:
		var progression = _make_progression()
		progression.set_campaign_star_thresholds(35, 60, 90)
		var snap: Dictionary = progression.get_snapshot()
		var star_count: int = 0
		var minor_count: int = 0
		var endpoint_count: int = 0
		for raw in snap.get("milestones", []):
			var kind: String = String(raw.get("marker_kind", "reward"))
			if kind == "star":
				star_count += 1
			elif kind == "endpoint":
				endpoint_count += 1
			elif kind == "reward":
				minor_count += 1
		_runner.assert_eq(star_count, 0, "CPB3 no star ticks on reward bar")
		_runner.assert_eq(minor_count, 5, "CPB3 five minor checkpoints")
		_runner.assert_eq(endpoint_count, 1, "CPB3 major endpoint marker")
	)

	_runner.run_case("score_beyond_three_stars", func() -> void:
		var progression = _make_progression()
		progression.super_rewards_enabled = false
		progression.set_campaign_star_thresholds(35, 60, 90)
		_grant(progression, 120)
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(progression.campaign_stars_earned, 3, "CPB6 three stars")
		_runner.assert_eq(String(snap.get("bar_mode", "")), "reward_cycle", "CPB6 reward cycle bar")
		_runner.assert_eq(int(snap.get("display_start", 0)), 0, "CPB6 cycle start")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "CPB6 cycle end")
		_runner.assert_true(float(snap.get("display_ratio", 0.0)) < 1.0, "CPB6 bar not frozen full")
		_runner.assert_eq(int(snap.get("live_score", 0)), 120, "CPB6 live score shown")
	)

	_runner.run_case("free_play_uses_cycle_target", func() -> void:
		var progression = _make_progression()
		progression.clear_campaign_star_thresholds()
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_false(snap.get("campaign_mode", true), "CPB4 free play mode")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "CPB4 cycle target")
	)

	_runner.run_case("level_configs_match_star_thresholds", func() -> void:
		var l1 := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		var l2 := LevelRunBuilder.build_run_config(LevelPresets.separate_supplies())
		var l3 := LevelRunBuilder.build_run_config(LevelPresets.growing_grid())
		_runner.assert_true(CampaignStarMath.validate_thresholds(l1.star_1_score, l1.star_2_score, l1.star_3_score), "CPB5 L1 stars valid")
		_runner.assert_eq(l1.star_1_score, 35, "CPB5 L1 star 1")
		_runner.assert_eq(l2.star_3_score, 260, "CPB5 L2 star 3")
		_runner.assert_eq(l3.star_3_score, 420, "CPB5 L3 star 3")
	)
