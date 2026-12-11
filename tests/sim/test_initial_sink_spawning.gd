extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const StartingSinkConfig = preload("res://scripts/run/starting_sink_config.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelDefinition = preload("res://scripts/level/level_definition.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_initial_sink_tests()
	_runner.summary("Initial sink spawning tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _config_with_starting_sinks(count: int) -> RunConfig:
	var config := RunConfig.new()
	config.initial_sink_count = 2
	config.initial_sink_spawn_delay = 0.25
	for i in range(count):
		var sink := StartingSinkConfig.new()
		sink.tier = 1
		sink.cell_x = i + 1
		sink.cell_y = 0
		config.starting_sinks.append(sink)
	var phase := SpawnPhaseConfig.new()
	phase.spawn_interval_min = 16.0
	phase.spawn_interval_max = 20.0
	config.phases = [phase]
	return config


func _run_initial_sink_tests() -> void:
	_runner.run_case("configured_starting_sinks_skip_procedural_batch", func() -> void:
		var director = RunDirector.new()
		director.config = _config_with_starting_sinks(2)
		director.spawn_initial_sinks()
		_runner.assert_true(director._initial_sinks_complete, "IS1 batch complete when configured count met")
		_runner.assert_eq(director._initial_sink_spawn_remaining, 0, "IS1 no procedural remainder")
	)

	_runner.run_case("procedural_batch_scheduled_when_below_target", func() -> void:
		var director = RunDirector.new()
		director.config = _config_with_starting_sinks(0)
		director.spawn_initial_sinks()
		_runner.assert_false(director._initial_sinks_complete, "IS2 procedural batch pending")
		_runner.assert_eq(director._initial_sink_spawn_remaining, 2, "IS2 two procedural sinks queued")
		_runner.assert_true(director._initial_sink_spawn_timer >= 0.0, "IS2 delay timer set")
	)

	_runner.run_case("tutorial_override_zero_initial_count", func() -> void:
		var level := LevelDefinition.new()
		level.initial_sink_count = 0
		level.starting_entities = []
		var config := LevelRunBuilder.build_run_config(level)
		var director = RunDirector.new()
		director.config = config
		director.spawn_initial_sinks()
		_runner.assert_true(director._initial_sinks_complete, "IS3 tutorial zero count skips batch")
		_runner.assert_eq(director._initial_sink_spawn_remaining, 0, "IS3 no procedural queue")
	)

	_runner.run_case("level1_builder_wires_initial_sink_defaults", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_eq(config.initial_sink_count, 2, "IS4 default initial count")
		_runner.assert_true(config.initial_sink_spawn_delay >= 0.0, "IS4 delay configured")
		_runner.assert_eq(config.starting_sinks.size(), 2, "IS4 two configured starting sinks")
	)

	_runner.run_case("recurring_spawn_starts_after_initial_batch", func() -> void:
		var director = RunDirector.new()
		director.config = _config_with_starting_sinks(0)
		director.rng.seed = 12345
		director.spawn_initial_sinks()
		director.start_recurring_sink_spawns()
		_runner.assert_true(director.next_spawn_in > 0.0, "IS5 recurring timer scheduled")
		_runner.assert_true(
			director.next_spawn_in >= director.config.phases[0].spawn_interval_min,
			"IS5 uses phase interval not zero",
		)
	)

	_runner.run_case("no_duplicate_when_starting_exceeds_target", func() -> void:
		var director = RunDirector.new()
		var config := _config_with_starting_sinks(3)
		config.initial_sink_count = 2
		director.config = config
		director.spawn_initial_sinks()
		_runner.assert_true(director._initial_sinks_complete, "IS6 no extra batch when starting exceeds target")
		_runner.assert_eq(director._initial_sink_spawn_remaining, 0, "IS6 zero remainder")
	)
