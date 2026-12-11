extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_level1_tests()
	_run_level2_tests()
	_run_level3_tests()
	_run_shared_validation_tests()
	_runner.summary("Campaign levels 1-3 tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_level1_tests() -> void:
	_runner.run_case("level1_open_map_and_starting_sinks", func() -> void:
		var level = LevelPresets.first_connection()
		_runner.assert_eq(level.map_definition.grid_width, 21, "CL1 width")
		_runner.assert_eq(level.map_definition.grid_height, 17, "CL1 height")
		_runner.assert_eq(level.map_definition.starting_grid_half_extents, Vector2i(5, 3), "CL1 start 11x7")
		_runner.assert_eq(level.map_definition.river_cells.size(), 0, "CL1 no river")
		_runner.assert_eq(level.map_definition.obstacle_cells.size(), 0, "CL1 no obstacles")
		var sink_count: int = 0
		var generator_count: int = 0
		for entity in level.starting_entities:
			if entity.entity_type == 0:
				generator_count += 1
			else:
				sink_count += 1
		_runner.assert_eq(generator_count, 0, "CL1 no starting generator")
		_runner.assert_eq(sink_count, 2, "CL1 two starting sinks")
	)

	_runner.run_case("level1_inventory_and_objective", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_eq(config.starting_standard_wire, 24, "CL1 wires")
		_runner.assert_eq(config.starting_generator_tokens_t1, 1, "CL1 green token")
		_runner.assert_false(config.has_starting_generator, "CL1 no placed generator")
		_runner.assert_eq(config.star_1_score, 35, "CL1 star 1")
		_runner.assert_eq(config.star_3_score, 120, "CL1 star 3")
		_runner.assert_eq(config.star_3_score, 120, "CL1 star 3")
		_runner.assert_eq(config.starting_lives, 5, "CL1 failure limit")
		_runner.assert_false(config.super_rewards_enabled, "CL1 no super")
	)

	_runner.run_case("level1_green_only_spawns", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		for phase in config.phases:
			_runner.assert_eq(phase.tier_2_weight, 0.0, "CL1 no blue spawn weight")
			_runner.assert_true(phase.tier_1_weight > 0.0, "CL1 green spawn weight")
	)

	_runner.run_case("level1_super_rewards_blocked", func() -> void:
		var ids: Array[StringName] = LevelPresets.first_connection().phases[0].allowed_upgrade_ids
		_runner.assert_false(ids.has(&"super_universal_generator"), "CL1 super gen blocked")
		_runner.assert_false(ids.has(&"major_infrastructure"), "CL1 infrastructure blocked")
		_runner.assert_true(ids.has(&"minor_tier_production_t1"), "CL1 green production allowed")
		_runner.assert_true(ids.has(&"minor_tier_duration_t1"), "CL1 green duration allowed")
		_runner.assert_false(ids.has(&"minor_tier_packet_speed_t1"), "CL1 no packet speed")
	)

	_runner.run_case("level1_generator_token_click_place_origin", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_false(
			config.is_starting_infrastructure_cell(Vector3i(0, 0, 0)),
			"CL1 origin not protected",
		)
		_runner.assert_eq(config.starting_generator_tokens_t1, 1, "CL1 one green token")

		var upgrade_service = _load_upgrade_service()
		var building_placement = _load_building_placement_service()
		_runner.assert_not_null(upgrade_service, "CL1 upgrade service script")
		_runner.assert_not_null(building_placement, "CL1 building placement script")

		var sim := _placement_test_sim(config, Vector3i(0, 0, 0))
		sim.upgrade_service = upgrade_service.new()
		sim.upgrade_service.configure(sim)
		sim.upgrade_service.apply_starting_token_inventory(config)
		sim.building_placement = building_placement.new()
		sim.building_placement.configure(sim)

		_runner.assert_eq(sim.upgrade_service.inventory.get_generator_token_count(1), 1, "CL1 runtime token")
		_runner.assert_true(
			sim.upgrade_service.begin_inventory_slot("generator_t1"),
			"CL1 select activates generator placement",
		)
		_runner.assert_true(sim.upgrade_service.is_building_placement_mode(), "CL1 building mode")
		_runner.assert_eq(sim.upgrade_service.placement_mode, "dedicated_generator", "CL1 dedicated mode")
		_runner.assert_true(
			sim.upgrade_service.can_apply_inventory_to_cell("generator_t1", Vector3i(0, 0, 0)),
			"CL1 origin valid",
		)

		var result: Dictionary = sim.upgrade_service.try_apply_inventory_to_cell("generator_t1", Vector3i(0, 0, 0))
		_runner.assert_true(result.get("ok", false), "CL1 places green generator at origin")
		_runner.assert_eq(sim.upgrade_service.inventory.get_generator_token_count(1), 0, "CL1 token consumed")

		var reject_sim := _placement_test_sim(config, Vector3i(0, 0, 0), true)
		reject_sim.upgrade_service = upgrade_service.new()
		reject_sim.upgrade_service.configure(reject_sim)
		reject_sim.upgrade_service.apply_starting_token_inventory(config)
		reject_sim.building_placement = building_placement.new()
		reject_sim.building_placement.configure(reject_sim)
		var reject: Dictionary = reject_sim.upgrade_service.try_apply_inventory_to_cell(
			"generator_t1",
			Vector3i(0, 0, 0),
		)
		_runner.assert_false(reject.get("ok", false), "CL1 invalid placement rejected")
		_runner.assert_eq(
			reject_sim.upgrade_service.inventory.get_generator_token_count(1),
			1,
			"CL1 invalid placement keeps token",
		)
	)


func _run_level2_tests() -> void:
	_runner.run_case("level2_map_and_generators", func() -> void:
		var level = LevelPresets.separate_supplies()
		_runner.assert_eq(level.map_definition.grid_width, 23, "CL2 width")
		_runner.assert_eq(level.map_definition.grid_height, 17, "CL2 height")
		_runner.assert_eq(level.map_definition.starting_grid_half_extents, Vector2i(6, 3), "CL2 start 13x7")
		_runner.assert_eq(level.map_definition.river_cells.size(), 0, "CL2 no river")
		var gens: int = 0
		var sinks: int = 0
		for entity in level.starting_entities:
			if entity.entity_type == 0:
				gens += 1
				_runner.assert_false(entity.is_universal, "CL2 dedicated generator")
			else:
				sinks += 1
		_runner.assert_eq(gens, 2, "CL2 two generators")
		_runner.assert_eq(sinks, 2, "CL2 two tutorial sinks")
	)

	_runner.run_case("level2_predictable_starting_sinks", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.separate_supplies())
		_runner.assert_eq(config.starting_sinks.size(), 2, "CL2 sink configs")
		var green_deadline: float = -1.0
		var blue_deadline: float = -1.0
		var blue_delay: float = -1.0
		for sink in config.starting_sinks:
			if sink.tier == 1:
				green_deadline = sink.initial_request_deadline
			elif sink.tier == 2:
				blue_deadline = sink.initial_request_deadline
				blue_delay = sink.initial_demand_delay
		_runner.assert_true(absf(green_deadline - 30.0) < 0.01, "CL2 green first deadline")
		_runner.assert_true(absf(blue_deadline - 30.0) < 0.01, "CL2 blue first deadline")
		_runner.assert_true(absf(blue_delay - 6.0) < 0.01, "CL2 blue demand delay")
	)

	_runner.run_case("level2_balance_fields", func() -> void:
		var level = LevelPresets.separate_supplies()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.packet_speed_multiplier_override, 1.0, "CL2 packet speed")
		_runner.assert_eq(config.star_1_score, 80, "CL2 star 1")
		_runner.assert_eq(config.star_3_score, 260, "CL2 star 3")
		_runner.assert_eq(config.starting_lives, 5, "CL2 failure limit")
		_runner.assert_false(config.super_rewards_enabled, "CL2 no super")
		_runner.assert_eq(config.starting_generators.size(), 2, "CL2 placed generators")
	)

	_runner.run_case("level2_green_blue_spawning", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.separate_supplies())
		var phase := config.phases[0]
		_runner.assert_true(phase.tier_1_weight > 0.0 and phase.tier_2_weight > 0.0, "CL2 mixed tiers")
		_runner.assert_eq(phase.tier_3_weight, 0.0, "CL2 no red")
	)

	_runner.run_case("level2_chapter1_has_no_packet_speed", func() -> void:
		var ids: Array[StringName] = LevelPresets.separate_supplies().phases[0].allowed_upgrade_ids
		_runner.assert_true(ids.has(&"minor_tier_production_t1"), "CL2 green production allowed")
		_runner.assert_true(ids.has(&"minor_tier_duration_t1"), "CL2 green duration allowed")
		_runner.assert_false(ids.has(&"minor_tier_packet_speed_t1"), "CL2 no packet speed in chapter 1")
		_runner.assert_false(ids.has(&"minor_tier_packet_speed_t2"), "CL2 no blue packet speed in chapter 1")
	)


func _run_level3_tests() -> void:
	_runner.run_case("level3_map_and_universal_generator", func() -> void:
		var level = LevelPresets.growing_grid()
		_runner.assert_eq(level.map_definition.grid_width, 21, "CL3 width")
		_runner.assert_eq(level.map_definition.grid_height, 17, "CL3 height")
		_runner.assert_eq(level.map_definition.starting_grid_half_extents, Vector2i(5, 3), "CL3 start 11x7")
		_runner.assert_eq(level.map_definition.river_cells.size(), 0, "CL3 no river")
		var universal := false
		var sink_tiers: Array[int] = []
		for entity in level.starting_entities:
			if entity.entity_type == 0:
				universal = entity.is_universal
			else:
				sink_tiers.append(entity.tier)
		_runner.assert_true(universal, "CL3 universal generator")
		_runner.assert_true(1 in sink_tiers and 2 in sink_tiers, "CL3 green and blue sinks")
	)

	_runner.run_case("level3_super_and_targets", func() -> void:
		var level = LevelPresets.growing_grid()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_true(level.super_rewards_enabled, "CL3 super flag")
		_runner.assert_eq(config.star_1_score, 130, "CL3 star 1")
		_runner.assert_eq(config.star_3_score, 420, "CL3 star 3")
		_runner.assert_eq(config.starting_lives, 5, "CL3 failure limit")
		var ids: Array[StringName] = level.phases[0].allowed_upgrade_ids
		_runner.assert_true(ids.has(&"minor_tier_production_t1"), "CL3 green production allowed")
		_runner.assert_true(ids.has(&"minor_tier_duration_t1"), "CL3 green duration allowed")
		_runner.assert_false(ids.has(&"minor_tier_packet_speed_t1"), "CL3 no packet speed in chapter 1")
		_runner.assert_true(ids.has(&"minor_tier_production_t2"), "CL3 blue production allowed")
		_runner.assert_false(ids.has(&"minor_global_production"), "CL3 no global production")
	)


func _run_shared_validation_tests() -> void:
	for level in [LevelPresets.first_connection(), LevelPresets.separate_supplies(), LevelPresets.growing_grid()]:
		var label: String = String(level.level_id)
		_runner.run_case("validate_%s" % label, func() -> void:
			var validation := LevelValidator.validate(level)
			_runner.assert_true(validation.get("ok", false), "CLV validate %s" % label)
			var bootstrap := RunBootstrap.from_level(level)
			_runner.assert_true(bootstrap.validation_ok, "CLV bootstrap %s" % label)
			var config := bootstrap.run_config
			var half_w: int = level.map_definition.grid_width / 2
			var half_h: int = level.map_definition.grid_height / 2
			var run_validation := RunConfigValidator.validate(config, half_w, half_h)
			_runner.assert_true(run_validation.get("ok", false), "CLV run config %s" % label)
		)

	_runner.run_case("phase_thresholds_ordered", func() -> void:
		for level in [LevelPresets.first_connection(), LevelPresets.separate_supplies(), LevelPresets.growing_grid()]:
			var last: int = -1
			for phase in level.phases:
				_runner.assert_true(
					phase.begins_at_progress >= last,
					"CLV ordered thresholds %s" % String(level.level_id),
				)
				last = phase.begins_at_progress
	)

	_runner.run_case("campaign_spawn_cadence_is_global_curve", func() -> void:
		for level in [LevelPresets.first_connection(), LevelPresets.separate_supplies(), LevelPresets.growing_grid()]:
			var config := LevelRunBuilder.build_run_config(level)
			for phase in config.phases:
				_runner.assert_eq(phase.spawn_interval_min, 0.0, "CLV campaign phase has no local spawn min")
				_runner.assert_eq(phase.spawn_interval_max, 0.0, "CLV campaign phase has no local spawn max")
				_runner.assert_true(phase.continuous_sink_spawning, "CLV continuous spawning")
	)

	_runner.run_case("level1_starting_deadline_and_stars", func() -> void:
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_eq(config.starting_sink_first_request_deadline, 35.0, "CL1 starting deadline fallback")
		_runner.assert_eq(config.phases[1].progress_threshold, 8, "CL1 p2 progress")
		_runner.assert_eq(config.phases[2].progress_threshold, 20, "CL1 p3 progress")
	)

	_runner.run_case("upgrade_pools_exclude_invalid_tiers", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for level in [LevelPresets.first_connection(), LevelPresets.separate_supplies(), LevelPresets.growing_grid()]:
			for phase in level.phases:
				for upgrade_id in phase.allowed_upgrade_ids:
					var def = registry.get_definition(String(upgrade_id))
					_runner.assert_not_null(def, "CLV upgrade exists %s" % upgrade_id)
					if def.tier > 0:
						_runner.assert_true(def.tier <= 2, "CLV tier in pool %s" % upgrade_id)
					_runner.assert_ne(String(upgrade_id), "major_infrastructure", "CLV chapter 1 no infrastructure")
	)

	_runner.run_case("menu_order_first_six", func() -> void:
		var levels := LevelPresets.all_levels()
		_runner.assert_eq(levels[0].display_name, "First Connections", "CLV menu 1")
		_runner.assert_eq(levels[1].display_name, "Separate Supplies", "CLV menu 2")
		_runner.assert_eq(levels[2].display_name, "Growing Grid", "CLV menu 3")
		_runner.assert_eq(levels[3].display_name, "Two Banks", "CLV menu 4")
		_runner.assert_eq(levels[4].display_name, "Uneven Shores", "CLV menu 5")
		_runner.assert_eq(levels[5].display_name, "Three Regions", "CLV menu 6")
	)


func _load_upgrade_service():
	return load("res://scripts/upgrades/upgrade_service.gd")


func _load_building_placement_service():
	return load("res://scripts/sim/building_placement_service.gd")


func _placement_test_sim(config, cell: Vector3i, occupied: bool = false) -> Dictionary:
	var graph = load("res://scripts/sim/graph/grid_graph.gd").new()
	var test_grid = _PlacementTestGrid.new()
	test_grid.seed_cell(cell, occupied)
	var placement = load("res://scripts/sim/placement_controller.gd").new({"graph": graph, "binding": null})
	placement.placement_debug_free_wires = true
	return {
		"graph": graph,
		"run_director": {"config": config},
		"test_grid_manager": test_grid,
		"binding": null,
		"placement": placement,
	}


class _PlacementTestGrid:
	var grid: Dictionary = {}


	func seed_cell(cell: Vector3i, occupied: bool) -> void:
		grid[cell] = {} if occupied else null


	func is_base_cell_in_bounds(_cell: Vector3i) -> bool:
		return true


	func get_infrastructure(cell: Vector3i):
		return grid.get(cell)


	func add_entity(cell: Vector3i, entity) -> void:
		grid[cell] = entity
