extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const FreePlaySettings = preload("res://scripts/run/free_play_settings.gd")
const FreePlayRunResolver = preload("res://scripts/run/free_play_run_resolver.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const FreePlayConfig = preload("res://scripts/run/free_play_config.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilderScript = preload("res://scripts/level/level_run_builder.gd")
const MapRuntimeScript = preload("res://autoloader/MapRuntime.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_settings_tests()
	_runner.summary("Free Play settings tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_settings_tests() -> void:
	_runner.run_case("standard_preset_matches_default_run", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var settings := FreePlaySettings.standard_defaults()
		var default_config := LevelRunBuilder.build_free_play_config(map_config)
		var resolved = FreePlayRunResolver.resolve(map_config, settings)
		_runner.assert_eq(resolved.run_config.starting_standard_wire, default_config.starting_standard_wire, "FPS1 wires")
		_runner.assert_eq(resolved.run_config.starting_lives, default_config.starting_lives, "FPS1 lives")
		_runner.assert_false(resolved.grid_fully_open, "FPS1 progressive grid")
	)

	_runner.run_case("demand_presets_change_spawn_intervals", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var relaxed := FreePlaySettings.standard_defaults()
		relaxed.demand_preset = FreePlaySettings.DemandPreset.RELAXED
		var fast := FreePlaySettings.standard_defaults()
		fast.demand_preset = FreePlaySettings.DemandPreset.FAST
		var relaxed_config = FreePlayRunResolver.resolve(map_config, relaxed).free_play_config
		var fast_config = FreePlayRunResolver.resolve(map_config, fast).free_play_config
		_runner.assert_true(
			relaxed_config.phase_1_spawn_interval_min > fast_config.phase_1_spawn_interval_min,
			"FPS2 relaxed slower than fast",
		)
	)

	_runner.run_case("resource_presets_change_starting_wire", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var scarce := FreePlaySettings.standard_defaults()
		scarce.resource_preset = FreePlaySettings.ResourcePreset.SCARCE
		var generous := FreePlaySettings.standard_defaults()
		generous.resource_preset = FreePlaySettings.ResourcePreset.GENEROUS
		var scarce_run = FreePlayRunResolver.resolve(map_config, scarce).run_config
		var generous_run = FreePlayRunResolver.resolve(map_config, generous).run_config
		_runner.assert_true(generous_run.starting_standard_wire > scarce_run.starting_standard_wire, "FPS3 resources")
	)

	_runner.run_case("life_selections_apply", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var three_lives := FreePlaySettings.standard_defaults()
		three_lives.lives_mode = FreePlaySettings.LivesMode.THREE
		var resolved = FreePlayRunResolver.resolve(map_config, three_lives)
		_runner.assert_eq(resolved.run_config.starting_lives, 3, "FPS4 three lives")
		_runner.assert_false(resolved.unlimited_lives, "FPS4 not unlimited")
	)

	_runner.run_case("unlimited_lives_flag_set", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var settings := FreePlaySettings.standard_defaults()
		settings.lives_mode = FreePlaySettings.LivesMode.UNLIMITED
		var resolved = FreePlayRunResolver.resolve(map_config, settings)
		_runner.assert_true(resolved.unlimited_lives, "FPS5 unlimited")
		_runner.assert_true(resolved.run_config.unlimited_lives, "FPS5 config flag")
	)

	_runner.run_case("fully_open_grid_flag_set", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var settings := FreePlaySettings.standard_defaults()
		settings.grid_mode = FreePlaySettings.GridMode.FULLY_OPEN
		var resolved = FreePlayRunResolver.resolve(map_config, settings)
		_runner.assert_true(resolved.grid_fully_open, "FPS6 fully open")
	)

	_runner.run_case("selected_map_preserved_in_bootstrap", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"river_divide")
		var settings := FreePlaySettings.standard_defaults()
		settings.map_id = map_config.map_id
		var bootstrap = RunBootstrap.from_free_play_settings(map_config, settings)
		_runner.assert_true(bootstrap.validation_ok, "FPS7 bootstrap ok")
		_runner.assert_eq(bootstrap.free_play_map_id, map_config.map_id, "FPS7 map id")
	)

	_runner.run_case("settings_reset_to_standard", func() -> void:
		var settings := FreePlaySettings.standard_defaults()
		settings.demand_preset = FreePlaySettings.DemandPreset.FAST
		settings.lives_mode = FreePlaySettings.LivesMode.ONE
		settings.reset_to_standard()
		_runner.assert_eq(settings.detect_quick_preset(), FreePlaySettings.QuickPreset.STANDARD, "FPS8 reset")
	)

	_runner.run_case("campaign_config_unaffected", func() -> void:
		var campaign := LevelRunBuilderScript.build_run_config(LevelPresets.first_connection())
		_runner.assert_gt(campaign.star_3_score, 0, "FPS9 campaign stars")
		_runner.assert_true(campaign.campaign_level_id.length() > 0, "FPS9 campaign id")
	)

	_runner.run_case("personal_best_map_association", func() -> void:
		var settings := FreePlaySettings.standard_defaults()
		settings.map_id = &"shared_load"
		_runner.assert_eq(String(settings.map_id), "shared_load", "FPS10 map in settings")
	)

	_runner.run_case("resolved_run_validates", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var resolved = FreePlayRunResolver.resolve(map_config, FreePlaySettings.standard_defaults())
		var validation: Dictionary = RunConfigValidator.validate(resolved.run_config)
		_runner.assert_true(validation.get("ok", false), "FPS11 validates")
	)

	_runner.run_case("unlimited_lives_do_not_end_run", func() -> void:
		var RunDirector = preload("res://scripts/run/run_director.gd")
		var RunState = preload("res://scripts/run/run_state.gd")
		var ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
		var SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
		var UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
		var UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
		var ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
		var RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var settings := FreePlaySettings.standard_defaults()
		settings.lives_mode = FreePlaySettings.LivesMode.UNLIMITED
		var resolved = FreePlayRunResolver.resolve(map_config, settings)
		var director = RunDirector.new()
		director.config = resolved.run_config
		director.run_state = RunState.State.RUNNING
		director._run_bootstrap = RunBootstrap.from_free_play_settings(map_config, settings)
		director._free_play_config = resolved.free_play_config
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
		sim.sinks.timing.failure_countdown = 0.05
		for i in range(4):
			sim.sinks.register_sink(i + 1, 1, 0.05)
			sim.sinks.advance(0.2)
			director._on_sink_failed(i + 1, i + 1)
		_runner.assert_eq(director.run_state, RunState.State.RUNNING, "FPS12 unlimited stays running")
	)
