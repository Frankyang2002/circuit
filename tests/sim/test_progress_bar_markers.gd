extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_marker_tests()
	_runner.summary("Progress bar reward marker tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_progression(super_enabled: bool = true) -> ProgressionSystem:
	var progression = ProgressionSystem.new()
	progression.configure(null, RewardProgressionConfig.build_library(), null)
	progression.super_rewards_enabled = super_enabled
	return progression


func _grant(progression: ProgressionSystem, amount: int) -> void:
	var old_progress: int = progression.total_progress
	progression.total_progress = old_progress + amount
	progression.refresh_campaign_stars()
	progression.call("_evaluate_progress_change", old_progress, progression.total_progress)


func _reward_milestones(snap: Dictionary) -> Array:
	var result: Array = []
	for raw in snap.get("milestones", []):
		if raw is Dictionary and String(raw.get("marker_kind", "reward")) == "reward":
			result.append(raw)
	return result


func _run_marker_tests() -> void:
	_runner.run_case("cycle_one_has_five_minor_markers", func() -> void:
		var progression = _make_progression()
		var snap: Dictionary = progression.get_snapshot()
		var rewards: Array = _reward_milestones(snap)
		var minors: int = 0
		var majors: int = 0
		var supers: int = 0
		for raw in rewards:
			match int(raw.get("reward_type", 0)):
				RewardType.Type.MINOR:
					minors += 1
				RewardType.Type.MAJOR:
					majors += 1
				RewardType.Type.SUPER:
					supers += 1
		_runner.assert_eq(minors, 5, "PBM1 cycle1 minors")
		_runner.assert_eq(majors, 0, "PBM1 majors are endpoint not ticks")
		_runner.assert_eq(supers, 0, "PBM1 super is endpoint not ticks")
		_runner.assert_eq(String(snap.get("endpoint_label", "")), "MAJOR", "PBM1 endpoint major")
		var endpoint_kind: String = ""
		for raw in snap.get("milestones", []):
			if String(raw.get("marker_kind", "")) == "endpoint":
				endpoint_kind = String(raw.get("marker_kind", ""))
				_runner.assert_eq(int(raw.get("reward_type", -1)), RewardType.Type.MAJOR, "PBM1 endpoint is major")
		_runner.assert_eq(endpoint_kind, "endpoint", "PBM1 endpoint marker present")
	)

	_runner.run_case("markers_include_bar_normalized_position", func() -> void:
		var progression = _make_progression()
		var snap: Dictionary = progression.get_snapshot()
		for raw in _reward_milestones(snap):
			_runner.assert_true(raw.has("bar_normalized_position"), "PBM2 bar position present")
			_runner.assert_true(raw.has("absolute_threshold"), "PBM2 absolute threshold present")
	)

	_runner.run_case("super_disabled_keeps_major_endpoint", func() -> void:
		var progression = _make_progression(false)
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(String(snap.get("endpoint_label", "")), "MAJOR", "PBM3 major endpoint")
		for raw in _reward_milestones(snap):
			_runner.assert_ne(int(raw.get("reward_type", 0)), RewardType.Type.SUPER, "PBM3 no super marker")
	)

	_runner.run_case("cycle_transition_updates_markers", func() -> void:
		var progression = _make_progression(false)
		_grant(progression, 215)
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(int(snap.get("cycle_index", 0)), 1, "PBM4 cycle 2")
		var rewards: Array = _reward_milestones(snap)
		_runner.assert_eq(rewards.size(), 5, "PBM4 cycle2 reward markers")
	)

	_runner.run_case("campaign_still_shows_five_minor_checkpoints", func() -> void:
		var progression = _make_progression(false)
		progression.set_campaign_star_thresholds(35, 60, 90)
		progression.total_progress = 17
		var snap: Dictionary = progression.get_snapshot()
		_runner.assert_eq(String(snap.get("bar_mode", "")), "reward_cycle", "PBM5 reward cycle during campaign")
		var star_count: int = 0
		var reward_count: int = 0
		var endpoint_type: int = -1
		for raw in snap.get("milestones", []):
			if String(raw.get("marker_kind", "")) == "star":
				star_count += 1
			elif String(raw.get("marker_kind", "")) == "reward":
				reward_count += 1
			elif String(raw.get("marker_kind", "")) == "endpoint":
				endpoint_type = int(raw.get("reward_type", -1))
		_runner.assert_eq(star_count, 0, "PBM5 no decorative stars")
		_runner.assert_eq(reward_count, 5, "PBM5 five minor ticks")
		_runner.assert_eq(endpoint_type, RewardType.Type.MAJOR, "PBM5 yellow major endpoint")
		_runner.assert_eq(int(snap.get("current_super_target", 0)), 215, "PBM5 cycle target")
	)

	_runner.run_case("completed_milestone_state_present", func() -> void:
		var progression = _make_progression()
		_grant(progression, 20)
		var snap: Dictionary = progression.get_snapshot()
		var completed: bool = false
		for raw in _reward_milestones(snap):
			var state: String = String(raw.get("state", ""))
			if state in ["CLAIMED", "PENDING", "CROSSED"]:
				completed = true
		_runner.assert_true(completed, "PBM6 completed marker state")
	)
