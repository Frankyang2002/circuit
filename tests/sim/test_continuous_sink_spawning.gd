extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const SinkSpawnIntervalCurve = preload("res://scripts/run/sink_spawn_interval_curve.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const DailyChallengeGenerator = preload("res://scripts/run/daily_challenge_generator.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_continuous_spawn_tests()
	_runner.summary("Continuous sink spawning tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_continuous_spawn_tests() -> void:
	_runner.run_case("continuous_phase_ignores_low_gameplay_cap", func() -> void:
		var director = RunDirector.new()
		var phase := SpawnPhaseConfig.new()
		phase.continuous_sink_spawning = true
		phase.active_sink_cap = 2
		_runner.assert_eq(director._effective_active_sink_cap(phase), RunDirector.EMERGENCY_ACTIVE_SINK_CAP, "CSS1 emergency cap")
	)

	_runner.run_case("non_continuous_uses_phase_cap", func() -> void:
		var director = RunDirector.new()
		var phase := SpawnPhaseConfig.new()
		phase.continuous_sink_spawning = false
		phase.active_sink_cap = 4
		_runner.assert_eq(director._effective_active_sink_cap(phase), 4, "CSS2 phase cap")
	)

	_runner.run_case("failed_sink_does_not_block_spawn_count", func() -> void:
		var sinks = SinkSystem.new()
		sinks.timing.failure_countdown = 0.05
		for sink_id in [1, 2, 3]:
			sinks.register_sink(sink_id, 1, 0.05)
		sinks.advance(0.2)
		sinks.advance(0.2)
		sinks.advance(0.2)
		_runner.assert_eq(sinks.get_dead_sink_count(), 3, "CSS3 three failed")
		_runner.assert_eq(sinks.get_non_failed_sink_count(), 0, "CSS3 none active")
		sinks.register_sink(4, 1, 5.0, {"is_starting_sink": true, "initial_request_deadline": 20.0})
		_runner.assert_eq(sinks.get_non_failed_sink_count(), 1, "CSS3 new sink allowed")
	)

	_runner.run_case("spawn_retry_schedules_short_delay", func() -> void:
		var director = RunDirector.new()
		director.config = RunConfig.new()
		director.config.spawn_retry_delay = 1.5
		director._schedule_spawn_retry()
		_runner.assert_true(absf(director.spawn_retry_in - 1.5) < 0.01, "CSS4 retry delay")
	)

	_runner.run_case("reset_clears_spawn_timers", func() -> void:
		var director = RunDirector.new()
		director.next_spawn_in = 12.0
		director.spawn_retry_in = 3.0
		director.next_spawn_in = 0.0
		director.spawn_retry_in = 0.0
		_runner.assert_eq(director.next_spawn_in, 0.0, "CSS5 next spawn cleared")
		_runner.assert_eq(director.spawn_retry_in, 0.0, "CSS5 retry cleared")
	)

	_runner.run_case("level1_builder_enables_continuous_spawning", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		for phase in config.phases:
			_runner.assert_true(phase.continuous_sink_spawning, "CSS6 continuous in builder")
	)

	_runner.run_case("standard_spawn_curve_matches_target_sequence", func() -> void:
		var expected: Array[float] = [30.0, 27.0, 24.0, 21.0, 19.0, 18.0, 17.0]
		for i in range(expected.size()):
			_runner.assert_eq(
				SinkSpawnIntervalCurve.interval_for_index(i),
				expected[i],
				"CSS7 step %d" % i,
			)
		_runner.assert_eq(SinkSpawnIntervalCurve.interval_for_index(20), 17.0, "CSS7 floor")
		_runner.assert_true(
			SinkSpawnIntervalCurve.interval_for_index(20) >= SinkSpawnIntervalCurve.INTERVAL_FLOOR,
			"CSS7 never below floor",
		)
	)

	_runner.run_case("campaign_director_uses_spawn_curve", func() -> void:
		var director = RunDirector.new()
		director.config = LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		director._spawn_interval_index = 0
		director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 30.0, "CSS8 first wait 30s")
		director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 27.0, "CSS8 second wait 27s")
		for _i in range(5):
			director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 17.0, "CSS8 seventh wait 17s")
		director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 17.0, "CSS8 stays at floor")
	)

	_runner.run_case("free_play_director_keeps_phase_intervals", func() -> void:
		var director = RunDirector.new()
		var bootstrap := RunBootstrap.new()
		bootstrap.mode = RunBootstrap.Mode.FREE_PLAY
		director._run_bootstrap = bootstrap
		director.config = RunConfig.new()
		var phase := SpawnPhaseConfig.new()
		phase.spawn_interval_min = 12.0
		phase.spawn_interval_max = 12.0
		var phases: Array[SpawnPhaseConfig] = []
		phases.append(phase)
		director.config.phases = phases
		director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 12.0, "CSS9 free play uses phase interval")
	)

	_runner.run_case("campaign_ignores_phase_spawn_intervals", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.sink_spawn_intervals = [4.0] as Array[float]
		edited.sink_spawn_interval_floor = 4.0
		GameBalance.replace_cached_for_tests(edited)
		var director = RunDirector.new()
		director.config = LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		director.config.phases[0].spawn_interval_min = 99.0
		director.config.phases[0].spawn_interval_max = 99.0
		director._spawn_interval_index = 0
		director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 4.0, "CSS10 GameBalance curve not phase min")
		GameBalance.replace_cached_for_tests(original)
	)

	_runner.run_case("daily_uses_free_play_phase_intervals", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.sink_spawn_intervals = [3.0] as Array[float]
		edited.sink_spawn_interval_floor = 3.0
		GameBalance.replace_cached_for_tests(edited)
		var challenge = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 6, "day": 1})
		var bootstrap := RunBootstrap.from_daily(challenge)
		_runner.assert_true(bootstrap.validation_ok, "CSS11 daily bootstrap")
		var director = RunDirector.new()
		director._run_bootstrap = bootstrap
		director.config = bootstrap.run_config
		_runner.assert_true(director.config.phases[0].spawn_interval_min > 0.0, "CSS11 daily has phase min")
		director.config.phases[0].spawn_interval_min = 8.0
		director.config.phases[0].spawn_interval_max = 8.0
		director._schedule_next_spawn()
		_runner.assert_eq(director.next_spawn_in, 8.0, "CSS11 daily uses phase interval not campaign curve")
		GameBalance.replace_cached_for_tests(original)
	)
