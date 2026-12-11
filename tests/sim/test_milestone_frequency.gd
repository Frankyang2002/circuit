extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionValidator = preload("res://scripts/progression/progression_validator.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_milestone_frequency_tests()
	_runner.summary("Milestone frequency tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _minor_count(cycle) -> int:
	var count: int = 0
	for milestone in cycle.milestones:
		if milestone.reward_type == RewardType.Type.MINOR:
			count += 1
	return count


func _positions(cycle) -> Array:
	var values: Array = []
	for milestone in cycle.milestones:
		values.append(milestone.normalized_position)
	return values


func _run_milestone_frequency_tests() -> void:
	_runner.run_case("library_validates_with_scaled_patterns", func() -> void:
		var library = RewardProgressionConfig.build_library()
		var validation: Dictionary = ProgressionValidator.validate_library(library)
		_runner.assert_true(validation.get("ok", false), "MF1 library validates")
	)

	_runner.run_case("every_cycle_has_five_minors", func() -> void:
		var library = RewardProgressionConfig.build_library()
		for cycle in library.cycles:
			_runner.assert_eq(_minor_count(cycle), 5, "MF2 five minors in %s" % cycle.cycle_id)
	)

	_runner.run_case("cycle_positions_match_cumulative_costs", func() -> void:
		var library = RewardProgressionConfig.build_library()
		var expected: Array = [
			20.0 / 215.0,
			50.0 / 215.0,
			90.0 / 215.0,
			145.0 / 215.0,
			1.0,
		]
		var actual: Array = _positions(library.cycles[0])
		_runner.assert_eq(actual.size(), expected.size(), "MF3 cycle1 tick count")
		for index in range(expected.size()):
			_runner.assert_true(
				absf(float(actual[index]) - float(expected[index])) < 0.001,
				"MF3 cycle1 position %d" % index,
			)
	)

	_runner.run_case("endless_cycles_follow_the_same_curve", func() -> void:
		var endless = RewardProgressionConfig.build_cycle(12)
		_runner.assert_eq(_minor_count(endless), 5, "MF4 endless five minors")
		_runner.assert_eq(endless.cycle_id, "cycle_13", "MF4 endless id")
		_runner.assert_eq(
			endless.super_target,
			RewardProgressionConfig.cycle_end_score(12),
			"MF4 endless target from curve",
		)
	)

	_runner.run_case("super_cycles_are_every_third_major", func() -> void:
		_runner.assert_eq(RewardProgressionConfig.majors_per_super(), 3, "MF5 cadence constant")
		_runner.assert_false(RewardProgressionConfig.cycle_would_be_super(0), "MF5 cycle1 major")
		_runner.assert_false(RewardProgressionConfig.cycle_would_be_super(1), "MF5 cycle2 major")
		_runner.assert_true(RewardProgressionConfig.cycle_would_be_super(2), "MF5 cycle3 super")
		_runner.assert_false(RewardProgressionConfig.cycle_would_be_super(3), "MF5 cycle4 major")
		_runner.assert_false(RewardProgressionConfig.cycle_would_be_super(4), "MF5 cycle5 major")
		_runner.assert_true(RewardProgressionConfig.cycle_would_be_super(5), "MF5 cycle6 super")
		_runner.assert_true(RewardProgressionConfig.cycle_would_be_super(8), "MF5 third super cycle")
	)
