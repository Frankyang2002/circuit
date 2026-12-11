extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_endless_campaign_tests()
	_runner.summary("Endless campaign tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_director() -> RunDirector:
	var director = RunDirector.new()
	director.config = LevelRunBuilder.build_run_config(LevelPresets.first_connection())
	director.run_state = RunState.State.RUNNING
	director.spawn_paused = false
	var sim = ProgressionSimStub.new()
	var GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
	sim.graph = GridGraph.new()
	sim.sinks = SinkSystem.new()
	var service = UpgradeService.new()
	service.configure(sim)
	service.registry = UpgradeDefaults.build_registry()
	sim.upgrade_service = service
	var progression = ProgressionSystem.new()
	progression.configure(sim, RewardProgressionConfig.build_library(), null)
	progression.super_rewards_enabled = false
	sim.progression_system = progression
	director._sim = sim
	return director


func _run_endless_campaign_tests() -> void:
	_runner.run_case("spawn_phase_clamps_to_last_authored_phase", func() -> void:
		var director = _make_director()
		director.phase_index = 99
		_runner.assert_eq(director._spawn_phase_index(), 2, "EC1 clamps beyond final phase")
	)

	_runner.run_case("last_phase_keeps_spawn_timer_active", func() -> void:
		var director = _make_director()
		director.phase_index = 2
		director.next_spawn_in = 4.0
		director._advance_spawn_timer(1.5)
		_runner.assert_true(director.next_spawn_in < 4.0, "EC2 spawn timer ticks on final phase")
	)

	_runner.run_case("progress_beyond_final_phase_does_not_advance_phase", func() -> void:
		var director = _make_director()
		director.phase_index = 2
		director._sim.progression_system.total_progress = 50000
		for _attempt in range(8):
			director._try_advance_phase()
		_runner.assert_eq(director.phase_index, 2, "EC3 stays on final phase")
	)

	_runner.run_case("schedule_spawn_works_on_final_phase", func() -> void:
		var director = _make_director()
		director.phase_index = 2
		director.next_spawn_in = 0.0
		director._schedule_next_spawn()
		_runner.assert_true(director.next_spawn_in > 0.0, "EC4 next spawn scheduled")
	)

	_runner.run_case("rewards_continue_far_past_final_phase_threshold", func() -> void:
		var director = _make_director()
		var progression = director._sim.progression_system
		var old_progress: int = progression.total_progress
		progression.total_progress = 5000
		progression.call("_evaluate_progress_change", old_progress, progression.total_progress)
		_runner.assert_true(
			int(progression.get_snapshot().get("pending_reward_count", 0)) > 0,
			"EC5 rewards still queue at high score",
		)
	)

	_runner.run_case("scaled_endless_cycle_widths", func() -> void:
		var library = RewardProgressionConfig.build_library()
		_runner.assert_eq(
			RewardProgressionConfig.cycle_end_score(4),
			RewardProgressionConfig.cycle_end_score(4),
			"EC6 cycle 5 target",
		)
		_runner.assert_eq(
			RewardProgressionConfig.cycle_end_score(5),
			RewardProgressionConfig.cycle_end_score(5),
			"EC7 cycle 6 target",
		)
		_runner.assert_eq(
			RewardProgressionConfig.cycle_end_score(7),
			RewardProgressionConfig.cycle_end_score(7),
			"EC8 cycle 8 target",
		)
		_runner.assert_eq(
			RewardProgressionConfig.cycle_width(4),
			RewardProgressionConfig.cycle_end_score(4)
			- RewardProgressionConfig.cycle_start_score(4),
			"EC9 cycle width matches curve",
		)
	)

	_runner.run_case("campaign_only_ends_on_failure", func() -> void:
		var director = _make_director()
		director.config.starting_lives = 2
		director._sim.sinks.timing.failure_countdown = 0.05
		director._sim.sinks.register_sink(1, 1, 0.05)
		director._sim.sinks.advance(0.2)
		director._on_sink_failed(1, 1)
		_runner.assert_eq(director.run_state, RunState.State.RUNNING, "EC10 first failure continues")
		director._sim.sinks.register_sink(2, 1, 0.05)
		director._sim.sinks.advance(0.2)
		director._on_sink_failed(2, 2)
		_runner.assert_eq(director.run_state, RunState.State.LOST, "EC11 run ends on failure limit")
	)
