extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const LevelDefinition = preload("res://scripts/level/level_definition.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const FreePlaySettings = preload("res://scripts/run/free_play_settings.gd")
const FreePlayRunResolver = preload("res://scripts/run/free_play_run_resolver.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const FreePlayMapConfig = preload("res://scripts/run/free_play_map_config.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const RunState = preload("res://scripts/run/run_state.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_precedence_tests()
	_run_runtime_separation_tests()
	_runner.summary("Run config resolution tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_precedence_tests() -> void:
	_runner.run_case("game_balance_fills_run_config_without_override", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.starting_lives = 8
		edited.starting_standard_wire_length = 17
		edited.sink_development_duration = 9.5
		edited.packet_t1_base_speed = original.packet_t1_base_speed
		GameBalance.replace_cached_for_tests(edited)
		var config := RunConfig.new()
		_runner.assert_eq(config.starting_lives, 8, "RCR1 lives from GameBalance")
		_runner.assert_eq(config.starting_standard_wire, 17, "RCR1 wire from GameBalance")
		_runner.assert_eq(config.sink_development_duration, 9.5, "RCR1 development from GameBalance")
		var level := LevelDefinition.new()
		level.level_id = &"inherit_defaults"
		var resolved := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(resolved.starting_lives, 8, "RCR1 level inherit lives")
		_runner.assert_eq(resolved.starting_standard_wire, 17, "RCR1 level inherit wire")
		GameBalance.replace_cached_for_tests(original)
	)

	_runner.run_case("level_override_wins_over_game_balance", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.starting_lives = 8
		edited.starting_standard_wire_length = 17
		edited.sink_development_duration = 4.0
		GameBalance.replace_cached_for_tests(edited)
		var level := LevelDefinition.new()
		level.level_id = &"override_level"
		level.starting_lives = 3
		level.starting_wire_count = 44
		level.packet_speed_multiplier_override = 1.4
		level.sink_development_duration_override = 11.0
		level.starting_sink_first_request_deadline = 41.0
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_lives, 3, "RCR2 lives override")
		_runner.assert_eq(config.starting_standard_wire, 44, "RCR2 wire override")
		_runner.assert_eq(config.packet_speed_multiplier_override, 1.4, "RCR2 packet speed override")
		_runner.assert_eq(config.sink_development_duration, 11.0, "RCR2 development override")
		_runner.assert_eq(config.starting_sink_first_request_deadline, 41.0, "RCR2 starting deadline override")
		GameBalance.replace_cached_for_tests(original)
		var first := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_eq(first.starting_standard_wire, 24, "RCR2 first_connection wire")
		_runner.assert_eq(first.starting_sink_first_request_deadline, 35.0, "RCR2 first_connection deadline")
		_runner.assert_eq(first.starting_lives, GameBalance.load_default().starting_lives, "RCR2 first_connection inherits lives")
	)

	_runner.run_case("free_play_mode_overrides_intended_fields", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var settings := FreePlaySettings.standard_defaults()
		settings.lives_mode = FreePlaySettings.LivesMode.THREE
		var resolved = FreePlayRunResolver.resolve(map_config, settings)
		_runner.assert_eq(resolved.run_config.starting_lives, 3, "RCR3 settings lives")
		_runner.assert_eq(
			resolved.run_config.starting_standard_wire,
			24,
			"RCR3 free play wire is mode inventory not GameBalance 20",
		)
		_runner.assert_eq(
			resolved.run_config.starting_sink_first_request_deadline,
			35.0,
			"RCR3 free play starting deadline",
		)
		var map_override := map_config.duplicate_config() as FreePlayMapConfig
		map_override.override_starting_wire = 33
		var map_resolved_config := LevelRunBuilder.build_free_play_config(map_override)
		_runner.assert_eq(map_resolved_config.starting_standard_wire, 33, "RCR3 map wire override")
		_runner.assert_eq(original.starting_lives, 5, "RCR3 GameBalance unchanged")
	)


func _run_runtime_separation_tests() -> void:
	_runner.run_case("runtime_mutations_do_not_change_run_config", func() -> void:
		var sim = _spawn_sim()
		if sim == null:
			_runner.assert_true(false, "RCR4 sim unavailable")
			return
		sim.run_director.start_new_run(RunDefaults.mvp_config())
		var starting_lives: int = sim.run_director.config.starting_lives
		var starting_wire: int = sim.run_director.config.starting_standard_wire
		sim.run_director.failure_count = 2
		sim.run_director.total_elapsed = 12.5
		sim.run_director.phase_index = 1
		sim.progression_system.total_progress = 40
		sim.upgrade_service.inventory.standard_wire_length = 3
		_runner.assert_eq(sim.run_director.config.starting_lives, starting_lives, "RCR4 config lives")
		_runner.assert_eq(sim.run_director.config.starting_standard_wire, starting_wire, "RCR4 config wire")
		_runner.assert_eq(sim.run_director.get_lives_remaining(), starting_lives - 2, "RCR4 remaining lives")
		_teardown_sim(sim)
	)

	_runner.run_case("restart_keeps_resolved_config_and_resets_session", func() -> void:
		var sim = _spawn_sim()
		if sim == null:
			_runner.assert_true(false, "RCR5 sim unavailable")
			return
		var config := RunDefaults.mvp_config()
		config.starting_lives = 4
		sim.run_director.start_new_run(config)
		sim.run_director.failure_count = 2
		sim.run_director.total_elapsed = 20.0
		sim.progression_system.total_progress = 25
		var lives_before: int = sim.run_director.config.starting_lives
		var wire_before: int = sim.run_director.config.starting_standard_wire
		sim.run_director.restart_run()
		_runner.assert_eq(sim.run_director.config.starting_lives, lives_before, "RCR5 config lives")
		_runner.assert_eq(sim.run_director.config.starting_standard_wire, wire_before, "RCR5 config wire")
		_runner.assert_eq(sim.run_director.failure_count, 0, "RCR5 failures reset")
		_runner.assert_eq(sim.run_director.total_elapsed, 0.0, "RCR5 elapsed reset")
		_runner.assert_eq(sim.progression_system.total_progress, 0, "RCR5 score reset")
		_runner.assert_eq(sim.run_director.run_state, RunState.State.RUNNING, "RCR5 running")
		_teardown_sim(sim)
	)


func _spawn_sim():
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	var sim = LevelSimulation.new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "TestRunConfigResolutionSim"
	tree.root.add_child(sim)
	return sim


func _teardown_sim(sim) -> void:
	if sim == null:
		return
	if sim.run_director != null and sim.run_director.is_resetting() == false:
		sim.run_director._disconnect_run_signals()
	sim.queue_free()
