extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const ProgressionBarMath = preload("res://scripts/progression/progression_bar_math.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_progress_bar_tests()
	_runner.summary("Progress bar endless tests")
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


func _run_progress_bar_tests() -> void:
	_runner.run_case("before_three_stars_still_uses_reward_cycle", func() -> void:
		var progression = _make_progression()
		progression.set_campaign_star_thresholds(35, 60, 90)
		progression.total_progress = 45
		progression.refresh_campaign_stars()
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(String(snap.get("bar_mode", "")), "reward_cycle", "PBE1 reward cycle bar")
		_runner.assert_eq(int(snap.get("display_start", -1)), 0, "PBE1 start at zero")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "PBE1 major cycle target")
		var star_count: int = 0
		var minor_count: int = 0
		var endpoint_count: int = 0
		for raw in snap.get("milestones", []):
			if not (raw is Dictionary):
				continue
			var kind: String = String(raw.get("marker_kind", "reward"))
			if kind == "star":
				star_count += 1
			elif kind == "endpoint":
				endpoint_count += 1
			elif kind == "reward":
				minor_count += 1
		_runner.assert_eq(star_count, 0, "PBE1 no decorative star ticks")
		_runner.assert_eq(minor_count, 5, "PBE1 five minor checkpoints")
		_runner.assert_eq(endpoint_count, 1, "PBE1 one endpoint marker")
	)

	_runner.run_case("exactly_three_stars_all_lit", func() -> void:
		var progression = _make_progression()
		progression.set_campaign_star_thresholds(35, 60, 90)
		progression.total_progress = 90
		progression.refresh_campaign_stars()
		_runner.assert_eq(progression.campaign_stars_earned, 3, "PBE2 three stars")
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(String(snap.get("bar_mode", "")), "reward_cycle", "PBE2 switched to reward cycle")
	)

	_runner.run_case("after_three_stars_uses_cycle_range", func() -> void:
		var progression = _make_progression()
		progression.super_rewards_enabled = false
		progression.set_campaign_star_thresholds(35, 60, 90)
		_grant(progression, 120)
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(String(snap.get("bar_mode", "")), "reward_cycle", "PBE3 reward cycle mode")
		_runner.assert_eq(progression.campaign_stars_earned, 3, "PBE3 stars remain 3")
		_runner.assert_eq(int(snap.get("display_start", 0)), 0, "PBE3 cycle start")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "PBE3 cycle end")
		var expected_ratio: float = ProgressionBarMath.display_ratio_in_range(120, 0, 215)
		_runner.assert_true(absf(float(snap.get("display_ratio", 0.0)) - expected_ratio) < 0.01, "PBE3 cycle ratio")
	)

	_runner.run_case("score_above_three_stars_updates_bar", func() -> void:
		var progression = _make_progression()
		progression.super_rewards_enabled = false
		progression.set_campaign_star_thresholds(35, 60, 90)
		_grant(progression, 175)
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_true(float(snap.get("display_ratio", 0.0)) < 1.0, "PBE4 bar not frozen full")
		_runner.assert_true(float(snap.get("display_ratio", 0.0)) > 0.0, "PBE4 bar shows progress")
	)

	_runner.run_case("endless_cycle_updates_range", func() -> void:
		var progression = _make_progression()
		progression.super_rewards_enabled = false
		progression.set_campaign_star_thresholds(35, 60, 90)
		_grant(progression, 1100)
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(int(snap.get("display_start", 0)), RewardProgressionConfig.cycle_start_score(2), "PBE5 cycle start")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), RewardProgressionConfig.cycle_end_score(2), "PBE5 cycle end")
	)

	_runner.run_case("free_play_unchanged", func() -> void:
		var progression = _make_progression()
		progression.clear_campaign_star_thresholds()
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(String(snap.get("bar_mode", "")), "cycle", "PBE6 free play cycle mode")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "PBE6 first cycle target")
	)
