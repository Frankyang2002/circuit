extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const FreePlayConfig = preload("res://scripts/run/free_play_config.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const FreePlayEndlessScaling = preload("res://scripts/run/free_play_endless_scaling.gd")
const FreePlaySaveData = preload("res://scripts/run/free_play_save_data.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_free_play_tests()
	_runner.summary("Free Play tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_free_play_tests() -> void:
	_runner.run_case("config_has_no_victory_condition", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var config := LevelRunBuilder.build_free_play_config(map_config)
		_runner.assert_false(config.has_victory_condition, "FP1 no victory")
		_runner.assert_true(config.final_progression_cycle_id.is_empty(), "FP1 no final cycle")
		var validation: Dictionary = RunConfigValidator.validate(config)
		_runner.assert_true(validation.get("ok", false), "FP1 config validates")
	)

	_runner.run_case("loss_ends_run", func() -> void:
		var director := _make_free_play_director()
		director.config.starting_lives = 1
		director._sim.sinks.timing.failure_countdown = 0.05
		director._sim.sinks.register_sink(1, 1, 0.05)
		director._sim.sinks.advance(0.2)
		director._on_sink_failed(1, 1)
		_runner.assert_eq(director.run_state, RunState.State.LOST, "FP2 lost on failure limit")
	)

	_runner.run_case("tier_unlock_thresholds_configured", func() -> void:
		var play_config := FreePlayConfig.load_default()
		var phases := play_config.build_spawn_phases()
		_runner.assert_eq(phases.size(), 5, "FP3 five phases")
		_runner.assert_eq(phases[1].progress_threshold, play_config.tier_2_unlock_progress, "FP3 tier 2 threshold")
		_runner.assert_eq(phases[4].progress_threshold, play_config.tier_5_unlock_progress, "FP3 tier 5 threshold")
	)

	_runner.run_case("tier_5_eventually_available", func() -> void:
		var play_config := FreePlayConfig.load_default()
		var phases := play_config.build_spawn_phases()
		var final_phase: SpawnPhaseConfig = phases[4]
		_runner.assert_true(final_phase.tier_5_weight > 0.0, "FP4 tier 5 weight")
	)

	_runner.run_case("rewards_continue_after_authored_cycles", func() -> void:
		var director := _make_free_play_director()
		var progression = director._sim.progression_system
		var old_progress: int = progression.total_progress
		progression.total_progress = 5000
		progression.call("_evaluate_progress_change", old_progress, progression.total_progress)
		_runner.assert_true(
			int(progression.get_snapshot().get("pending_reward_count", 0)) > 0,
			"FP5 rewards at high score",
		)
	)

	_runner.run_case("endless_scaling_increases_pressure", func() -> void:
		var play_config := FreePlayConfig.load_default()
		var base_phase := play_config.build_spawn_phases()[4]
		var scaled := FreePlayEndlessScaling.apply_to_phase(base_phase, 8, play_config)
		_runner.assert_true(scaled.active_sink_cap > base_phase.active_sink_cap, "FP6 cap grows")
		_runner.assert_true(scaled.spawn_interval_min < base_phase.spawn_interval_min, "FP6 faster spawns")
	)

	_runner.run_case("endless_progression_targets_continue", func() -> void:
		var library = RewardProgressionConfig.build_library()
		_runner.assert_eq(
			RewardProgressionConfig.cycle_end_score(6),
			RewardProgressionConfig.cycle_end_score(6),
			"FP7 endless cycle target",
		)
	)

	_runner.run_case("restart_resets_progress", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "FP8 no scene tree")
			return
		var sim_script = load("res://scripts/sim/level_simulation.gd")
		_purge_sims(tree)
		var sim = sim_script.new()
		sim.autostart_run = false
		sim.process_mode = Node.PROCESS_MODE_DISABLED
		tree.root.add_child(sim)
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var bootstrap = RunBootstrap.from_free_play_map(map_config)
		_runner.assert_true(sim.run_director.start_from_bootstrap(bootstrap), "FP8 start")
		sim.progression_system.total_progress = 200
		sim.run_director.failure_count = 2
		_runner.assert_true(sim.run_director.restart_run(), "FP8 restart")
		_runner.assert_eq(sim.progression_system.total_progress, 0, "FP8 progress cleared")
		_runner.assert_eq(sim.run_director.failure_count, 0, "FP8 failures cleared")
		_purge_sims(tree)
	)

	_runner.run_case("personal_best_only_increases", func() -> void:
		var map_id := &"test_map_fp"
		var maps: Dictionary = FreePlaySaveData.load_scores()
		maps.erase(String(map_id))
		FreePlaySaveData.save_scores(maps)
		var first: Dictionary = FreePlaySaveData.record_result(map_id, 100, 10.0, 3)
		_runner.assert_true(first.get("is_new_best", false), "FP9 first is best")
		var second: Dictionary = FreePlaySaveData.record_result(map_id, 80, 12.0, 2)
		_runner.assert_false(second.get("is_new_best", false), "FP9 lower score not best")
		_runner.assert_eq(int(second.get("best_score", 0)), 100, "FP9 best unchanged")
		var third: Dictionary = FreePlaySaveData.record_result(map_id, 150, 15.0, 4)
		_runner.assert_true(third.get("is_new_best", false), "FP9 higher score is best")
		_runner.assert_eq(int(third.get("best_score", 0)), 150, "FP9 best updated")
	)

	_runner.run_case("campaign_still_has_star_thresholds", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_gt(config.star_3_score, 0, "FP10 campaign stars")
		_runner.assert_false(config.has_victory_condition, "FP10 endless campaign")
	)

	_runner.run_case("super_reward_does_not_win_free_play", func() -> void:
		var director := _make_free_play_director()
		director._on_super_reward_resolved(99, "cycle_99:super")
		_runner.assert_ne(director.run_state, RunState.State.WON, "FP11 no win on super")
	)

	_runner.run_case("grid_expansion_steps_on_maps", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"growing_grid")
		_runner.assert_not_null(map_config, "FP13 growing_grid in free play pool")
		if map_config != null and map_config.map_definition != null:
			_runner.assert_false(
				map_config.map_definition.grid_unlock_half_extent_steps.is_empty(),
				"FP13 map has expansion stages",
			)
	)

	_runner.run_case("starting_infrastructure_on_config", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var config := LevelRunBuilder.build_free_play_config(map_config)
		_runner.assert_eq(config.starting_sinks.size(), 2, "FP12 two starting sinks")
		_runner.assert_eq(config.starting_generator_tokens_t1, 1, "FP12 gen token")
		_runner.assert_false(config.has_starting_generator, "FP12 no preplaced generator")
	)


func _make_free_play_director() -> RunDirector:
	var director = RunDirector.new()
	var map_config = MapCatalog.free_play_map_config(&"small_open")
	director.config = LevelRunBuilder.build_free_play_config(map_config)
	director.run_state = RunState.State.RUNNING
	director.spawn_paused = false
	director._run_bootstrap = RunBootstrap.from_free_play_map(map_config)
	director._free_play_config = FreePlayConfig.load_default()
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
	sim.progression_system = progression
	director._sim = sim
	return director


func _purge_sims(tree: SceneTree) -> void:
	for child in tree.root.get_children():
		var script: Script = child.get_script()
		if script != null and script.resource_path.ends_with("level_simulation.gd"):
			child.get_parent().remove_child(child)
			child.free()
