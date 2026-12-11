extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_mvp_config_tests()
	_run_validation_tests()
	_run_phase_validation_tests()
	_runner.summary("Run config tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_mvp_config_tests() -> void:
	_runner.run_case("mvp_defaults_match_spec", func() -> void:
		var config = RunDefaults.mvp_config()
		_runner.assert_eq(config.starting_standard_wire, 30, "RC1 standard wire")
		_runner.assert_eq(config.starting_lives, 5, "RC3 failure limit")
		_runner.assert_eq(config.starting_sinks.size(), 2, "RC4 two starting sinks")
		_runner.assert_eq(config.phases.size(), 4, "RC5 four phases")
	)

	_runner.run_case("mvp_starting_sinks_are_green", func() -> void:
		var config = RunDefaults.mvp_config()
		for sink in config.starting_sinks:
			_runner.assert_eq(sink.tier, 1, "RC6 starting sink tier GREEN")
	)

	_runner.run_case("final_cycle_matches_library", func() -> void:
		var config = RunDefaults.mvp_config()
		var library = RewardProgressionConfig.build_library()
		var found := false
		for cycle in library.cycles:
			if cycle.cycle_id == config.final_progression_cycle_id:
				found = true
				_runner.assert_eq(
					cycle.super_target,
					RewardProgressionConfig.cycle_end_score(5),
					"RC7 final super target",
				)
				_runner.assert_true(
					RewardProgressionConfig.cycle_would_be_super(5),
					"RC7 final cycle is a super endpoint",
				)
		_runner.assert_true(found, "RC8 final cycle exists")
	)


func _run_validation_tests() -> void:
	_runner.run_case("valid_mvp_passes", func() -> void:
		var result = RunConfigValidator.validate(RunDefaults.mvp_config())
		_runner.assert_true(result.get("ok", false), "RC9 mvp valid")
	)

	_runner.run_case("invalid_starting_lives_rejected", func() -> void:
		var config = RunDefaults.mvp_config()
		config.starting_lives = 0
		var result = RunConfigValidator.validate(config)
		_runner.assert_false(result.get("ok", false), "RC10 zero failure limit rejected")
	)

	_runner.run_case("duplicate_starting_cell_rejected", func() -> void:
		var config = RunDefaults.mvp_config()
		config.starting_sinks[1].cell_x = config.starting_sinks[0].cell_x
		config.starting_sinks[1].cell_y = config.starting_sinks[0].cell_y
		var result = RunConfigValidator.validate(config)
		_runner.assert_false(result.get("ok", false), "RC11 duplicate starting cell rejected")
	)

	_runner.run_case("sink_on_generator_cell_rejected", func() -> void:
		var config = RunDefaults.mvp_config()
		config.starting_sinks[0].cell_x = config.starting_generator_cell_x
		config.starting_sinks[0].cell_y = config.starting_generator_cell_y
		var result = RunConfigValidator.validate(config)
		_runner.assert_false(result.get("ok", false), "RC12 sink on generator rejected")
	)


func _run_phase_validation_tests() -> void:
	_runner.run_case("first_phase_must_be_immediate", func() -> void:
		var config = RunDefaults.mvp_config()
		config.phases[0].trigger_type = SpawnPhaseConfig.TriggerType.PROGRESS
		var result = RunConfigValidator.validate(config)
		_runner.assert_false(result.get("ok", false), "RC13 first phase immediate required")
	)

	_runner.run_case("nondecreasing_progress_thresholds", func() -> void:
		var config = RunDefaults.mvp_config()
		config.phases[3].progress_threshold = 10
		var result = RunConfigValidator.validate(config)
		_runner.assert_false(result.get("ok", false), "RC14 progress thresholds nondecreasing")
	)

	_runner.run_case("spawn_interval_min_lte_max", func() -> void:
		var config = RunDefaults.mvp_config()
		config.phases[1].spawn_interval_min = 20.0
		config.phases[1].spawn_interval_max = 5.0
		var result = RunConfigValidator.validate(config)
		_runner.assert_false(result.get("ok", false), "RC15 spawn interval order")
	)
