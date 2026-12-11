extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const SinkSpawnSystem = preload("res://scripts/run/sink_spawn_system.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_registry_tests()
	_run_bootstrap_tests()
	_run_phase_tests()
	_run_tier_spawn_tests()
	_run_map_obstacle_tests()
	_run_cleanup_tests()
	_runner.summary("Level system tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_registry_tests() -> void:
	_runner.run_case("level_select_displays_registered_levels", func() -> void:
		var levels := LevelPresets.get_all_levels()
		_runner.assert_true(levels.size() >= 3, "LS1 at least three levels")
		_runner.assert_eq(levels[0].level_id, &"first_connection", "LS2 first level id")
	)

	_runner.run_case("selecting_level_builds_matching_run_config", func() -> void:
		var level := LevelPresets.first_connection()
		var bootstrap := RunBootstrap.from_level(level)
		_runner.assert_true(bootstrap.validation_ok, "LS3 bootstrap valid")
		_runner.assert_eq(bootstrap.level_definition.level_id, level.level_id, "LS4 same level resource")
		_runner.assert_eq(bootstrap.run_config.config_id, "first_connection", "LS5 config id")
	)

	_runner.run_case("starting_inventory_from_level", func() -> void:
		var level := LevelPresets.growing_grid()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_standard_wire, 32, "LS6 wire count")
		_runner.assert_eq(config.starting_power_line_count, 0, "LS7 power line count")
	)


func _run_bootstrap_tests() -> void:
	_runner.run_case("phase_one_applied_at_bootstrap", func() -> void:
		var bootstrap := RunBootstrap.from_level(LevelPresets.separate_supplies())
		_runner.assert_eq(bootstrap.current_phase_index, 0, "LS8 phase index")
		_runner.assert_true(bootstrap.active_zone_ids.has(&"all"), "LS9 active all zone")
	)

	_runner.run_case("invalid_level_rejected", func() -> void:
		var level := LevelPresets.first_connection()
		level.phases.clear()
		var bootstrap := RunBootstrap.from_level(level)
		_runner.assert_false(bootstrap.validation_ok, "LS10 invalid level rejected")
	)


func _run_phase_tests() -> void:
	_runner.run_case("phase_transition_updates_tier_weights", func() -> void:
		var level := LevelPresets.separate_supplies()
		var bootstrap := RunBootstrap.from_level(level)
		bootstrap.apply_phase(2)
		var phase := level.phases[2]
		_runner.assert_eq(phase.tier_1_weight, 0.45, "LS11 green weight phase 3")
		_runner.assert_eq(phase.tier_2_weight, 0.55, "LS12 blue weight phase 3")
	)

	_runner.run_case("phase_transition_updates_active_zones", func() -> void:
		var bootstrap := RunBootstrap.from_level(LevelPresets.growing_grid())
		bootstrap.apply_phase(1)
		_runner.assert_true(bootstrap.active_zone_ids.has(&"all"), "LS13 all zone active")
	)

	_runner.run_case("phase_transition_updates_reward_eligibility", func() -> void:
		var bootstrap := RunBootstrap.from_level(LevelPresets.first_connection())
		bootstrap.apply_phase(0)
		_runner.assert_true(
			bootstrap.allowed_upgrade_ids.has(&"minor_tier_production_t1"),
			"LS14 phase 1 production in pool",
		)
		_runner.assert_true(
			bootstrap.allowed_upgrade_ids.has(&"minor_tier_duration_t1"),
			"LS14 phase 1 duration in pool",
		)
		_runner.assert_false(
			bootstrap.allowed_upgrade_ids.has(&"minor_tier_packet_speed_t1"),
			"LS14 chapter 1 has no packet speed",
		)
	)


func _run_tier_spawn_tests() -> void:
	_runner.run_case("level1_cannot_spawn_blue", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		var spawn := SinkSpawnSystem.new()
		var phase: SpawnPhaseConfig = config.phases[0]
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		for _i in range(32):
			var tier: int = spawn.select_tier(phase, rng)
			_runner.assert_eq(tier, 1, "LS15 only green tier")
	)

	_runner.run_case("level2_blue_in_later_phase", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.separate_supplies())
		var spawn := SinkSpawnSystem.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var phase1: SpawnPhaseConfig = config.phases[0]
		var saw_blue := false
		for _i in range(64):
			if spawn.select_tier(phase1, rng) == 2:
				saw_blue = true
				break
		_runner.assert_true(saw_blue, "LS16 phase1 can spawn blue")
		var phase2: SpawnPhaseConfig = config.phases[1]
		saw_blue = false
		for _i in range(32):
			if spawn.select_tier(phase2, rng) == 2:
				saw_blue = true
				break
		_runner.assert_true(saw_blue, "LS17 phase2 can spawn blue")
	)


func _run_map_obstacle_tests() -> void:
	_runner.run_case("campaign_maps_have_no_rivers", func() -> void:
		for map in [
			LevelPresets.first_connection().map_definition,
			LevelPresets.separate_supplies().map_definition,
			LevelPresets.growing_grid().map_definition,
		]:
			_runner.assert_eq(map.river_cells.size(), 0, "LS18 no river %s" % String(map.map_id))
	)

	_runner.run_case("legacy_river_map_still_blocks_wires", func() -> void:
		var map_runtime = _map_runtime()
		map_runtime.load_map(MapPresets.river_divide())
		_runner.assert_true(map_runtime.is_river(Vector2i(0, 0)), "LS18b river cell")
		_runner.assert_true(map_runtime.blocks_wire(Vector2i(0, 0)), "LS18c blocks wire")
		map_runtime.clear()
	)


func _run_cleanup_tests() -> void:
	_runner.run_case("validator_catches_missing_map", func() -> void:
		var level := LevelPresets.first_connection()
		level.map_definition = null
		var validation := LevelValidator.validate(level)
		_runner.assert_eq(validation.get("reason", ""), "level_has_no_map", "LS21 missing map")
	)

	_runner.run_case("campaign_run_config_passes_validation", func() -> void:
		const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		var map := LevelPresets.first_connection().map_definition
		var half_w: int = map.grid_width / 2
		var half_h: int = map.grid_height / 2
		var validation := RunConfigValidator.validate(config, half_w, half_h)
		_runner.assert_true(validation.get("ok", false), "LS23 campaign config valid")
	)

	_runner.run_case("returning_to_menu_clears_map_runtime", func() -> void:
		var map_runtime = _map_runtime()
		map_runtime.load_map(MapPresets.small_open())
		map_runtime.clear()
		_runner.assert_false(map_runtime.active, "LS22 map runtime cleared")
	)


func _map_runtime():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")
