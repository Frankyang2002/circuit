extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")
const ExpansionGenerator = preload("res://scripts/map/expansion_generator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_level4_tests()
	_run_level5_tests()
	_run_level6_tests()
	_run_chapter_shared_tests()
	_runner.summary("Campaign levels 4-6 tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_level4_tests() -> void:
	_runner.run_case("level4_map_dimensions_and_river", func() -> void:
		var map = MapPresets.two_banks()
		_runner.assert_eq(map.grid_width, 23, "CL4 map width")
		_runner.assert_eq(map.grid_height, 19, "CL4 map height")
		_runner.assert_eq(map.starting_grid_half_extents, Vector2i(6, 4), "CL4 start 13x9")
		_runner.assert_eq(map.river_cells.size(), 19, "CL4 river height")
		for cell in map.river_cells:
			_runner.assert_eq(cell.x, 0, "CL4 vertical river at x=0")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL4 terrain valid")
	)

	_runner.run_case("level4_starting_entities_and_inventory", func() -> void:
		var level = LevelPresets.two_banks()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_standard_wire, 40, "CL4 wires")
		_runner.assert_eq(config.starting_power_line_count, 2, "CL4 power lines")
		_runner.assert_eq(config.starting_generators.size(), 2, "CL4 generators")
		_runner.assert_eq(config.starting_sinks.size(), 2, "CL4 sinks")
		_runner.assert_eq(config.star_1_score, 150, "CL4 star 1")
		_runner.assert_eq(config.star_3_score, 500, "CL4 star 3")
		_runner.assert_eq(config.starting_lives, 5, "CL4 failure limit")
		_runner.assert_eq(String(level.objective_hint), "Use power lines to carry electricity across the river.", "CL4 hint")
	)

	_runner.run_case("level4_phase_zones_and_spawning", func() -> void:
		var level = LevelPresets.two_banks()
		_runner.assert_eq(level.phases[0].active_zone_ids, [&"west"], "CL4 p1 west only")
		_runner.assert_eq(level.phases[1].active_zone_ids, [&"west", &"east"], "CL4 p2 both banks")
		_runner.assert_eq(level.phases[0].begins_at_progress, 0, "CL4 p1 threshold")
		_runner.assert_eq(level.phases[1].begins_at_progress, 40, "CL4 p2 threshold")
		_runner.assert_eq(level.phases[2].begins_at_progress, 100, "CL4 p3 threshold")
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_true(config.phases[2].continuous_sink_spawning, "CL4 continuous final phase")
		_runner.assert_eq(config.phases[2].progress_threshold, 100, "CL4 p3 progress")
	)


func _run_level5_tests() -> void:
	_runner.run_case("level5_map_dimensions_and_river", func() -> void:
		var map = MapPresets.uneven_shores()
		_runner.assert_eq(map.grid_width, 23, "CL5 map width")
		_runner.assert_eq(map.grid_height, 19, "CL5 map height")
		_runner.assert_eq(map.starting_grid_half_extents, Vector2i(6, 4), "CL5 start 13x9")
		_runner.assert_true(map.river_cells.size() >= 11, "CL5 stepped river")
		var small_count: int = 0
		var large_count: int = 0
		for zone in map.sink_spawn_zones:
			if zone.zone_id == &"small_shore":
				small_count = zone.cells.size()
			elif zone.zone_id == &"large_shore":
				large_count = zone.cells.size()
		_runner.assert_true(small_count > 0 and large_count > small_count, "CL5 uneven shore split")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL5 terrain valid")
	)

	_runner.run_case("level5_starting_entities_and_inventory", func() -> void:
		var level = LevelPresets.uneven_shores()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_standard_wire, 46, "CL5 wires")
		_runner.assert_eq(config.starting_power_line_count, 2, "CL5 power lines")
		_runner.assert_eq(config.starting_generators.size(), 1, "CL5 universal generator")
		_runner.assert_true(config.starting_generators[0].is_universal, "CL5 universal flag")
		_runner.assert_eq(config.star_1_score, 220, "CL5 star 1")
		_runner.assert_eq(config.star_3_score, 700, "CL5 star 3")
	)

	_runner.run_case("level5_generator_free_zones", func() -> void:
		var map = MapPresets.uneven_shores()
		_runner.assert_true(map.generator_free_zone_cells.size() >= 10, "CL5 GFZ strip")
		for cell in map.generator_free_zone_cells:
			_runner.assert_false(map.is_water_cell(cell), "CL5 GFZ on land")
	)

	_runner.run_case("level5_cyan_rewards_only_in_phase3", func() -> void:
		var level = LevelPresets.uneven_shores()
		for upgrade_id in level.phases[0].allowed_upgrade_ids:
			_runner.assert_false(String(upgrade_id).contains("t3"), "CL5 p1 no cyan rewards")
		for upgrade_id in level.phases[1].allowed_upgrade_ids:
			_runner.assert_false(String(upgrade_id).contains("t3"), "CL5 p2 no cyan rewards")
		_runner.assert_true(
			level.phases[2].allowed_upgrade_ids.has(&"major_generator_t3"),
			"CL5 p3 cyan generator",
		)
		_runner.assert_eq(level.phases[2].tier_3_weight, 0.25, "CL5 p3 cyan spawn weight")
	)

	_runner.run_case("level5_eastward_expansion_keeps_left_edge_fixed", func() -> void:
		var map = MapPresets.uneven_shores()
		_runner.assert_eq(map.expansion_stage_cells.size(), 6, "CL5 six authored expansion stages")
		var stages = ExpansionGenerator.build_stage_set(map)
		_runner.assert_true(stages.is_monotonic(), "CL5 expansion monotonic")
		var start: Rect2i = stages.bounding_rect(0)
		_runner.assert_eq(start, Rect2i(-6, -4, 13, 9), "CL5 stage 0 13x9 at origin")
		var left_edge: int = start.position.x
		var expected_rights: Array[int] = [6, 8, 10, 11, 11, 11]
		var expected_tops: Array[int] = [-4, -5, -6, -7, -8, -9]
		var expected_bottoms: Array[int] = [4, 5, 6, 7, 8, 9]
		for stage in range(6):
			var bounds: Rect2i = stages.bounding_rect(stage)
			_runner.assert_eq(bounds.position.x, left_edge, "CL5 stage %d left fixed" % stage)
			_runner.assert_eq(bounds.position.x + bounds.size.x - 1, expected_rights[stage], "CL5 stage %d right" % stage)
			_runner.assert_eq(bounds.position.y, expected_tops[stage], "CL5 stage %d top" % stage)
			_runner.assert_eq(bounds.position.y + bounds.size.y - 1, expected_bottoms[stage], "CL5 stage %d bottom" % stage)
			if stage > 0:
				var prev: Rect2i = stages.bounding_rect(stage - 1)
				var right_delta: int = (bounds.position.x + bounds.size.x - 1) - (prev.position.x + prev.size.x - 1)
				_runner.assert_true(right_delta >= 0 and right_delta <= 2, "CL5 stage %d right grows at most +2" % stage)
				if expected_rights[stage] < map.get_maximum_half_extents().x:
					_runner.assert_eq(right_delta, 2, "CL5 stage %d right +2 while map space remains" % stage)
				_runner.assert_eq(bounds.position.y, prev.position.y - 1, "CL5 stage %d top -1" % stage)
				_runner.assert_eq(
					bounds.position.y + bounds.size.y - 1,
					prev.position.y + prev.size.y,
					"CL5 stage %d bottom +1" % stage,
				)
			var max_half: Vector2i = map.get_maximum_half_extents()
			_runner.assert_true(bounds.position.x >= -max_half.x, "CL5 stage %d min_x in map" % stage)
			_runner.assert_true(bounds.position.x + bounds.size.x - 1 <= max_half.x, "CL5 stage %d max_x in map" % stage)
			_runner.assert_true(bounds.position.y >= -max_half.y, "CL5 stage %d min_y in map" % stage)
			_runner.assert_true(bounds.position.y + bounds.size.y - 1 <= max_half.y, "CL5 stage %d max_y in map" % stage)
		var other_start: Rect2i = ExpansionGenerator.build_stage_set(MapPresets.two_banks()).bounding_rect(1)
		_runner.assert_eq(other_start.position.x, -7, "CL5 other campaign levels still expand left")
		var three_stage1: Rect2i = ExpansionGenerator.build_stage_set(MapPresets.three_regions()).bounding_rect(1)
		_runner.assert_eq(three_stage1.position.x, -7, "CL5 three_regions still expands left")
	)


func _run_level6_tests() -> void:
	_runner.run_case("level6_map_and_three_regions", func() -> void:
		var map = MapPresets.three_regions()
		_runner.assert_eq(map.grid_width, 23, "CL6 map width")
		_runner.assert_eq(map.grid_height, 19, "CL6 map height")
		_runner.assert_eq(map.starting_grid_half_extents, Vector2i(6, 4), "CL6 start 13x9")
		_runner.assert_eq(map.river_cells.size(), 38, "CL6 two full vertical rivers")
		_runner.assert_eq(map.sink_spawn_zones.size(), 3, "CL6 three spawn regions")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL6 terrain valid")
	)

	_runner.run_case("level6_planning_start_and_inventory", func() -> void:
		var level = LevelPresets.three_regions()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(level.starting_entities.size(), 3, "CL6 three starting sinks")
		_runner.assert_eq(config.starting_sinks.size(), 3, "CL6 three starting sinks")
		_runner.assert_eq(config.starting_standard_wire, 52, "CL6 wires")
		_runner.assert_eq(config.starting_power_line_count, 5, "CL6 power lines")
		_runner.assert_eq(config.starting_generator_tokens_t1, 1, "CL6 green token")
		_runner.assert_eq(config.starting_generator_tokens_t2, 1, "CL6 blue token")
		_runner.assert_eq(config.starting_generator_tokens_t3, 1, "CL6 cyan token")
		_runner.assert_eq(config.phases[0].progress_threshold, 0, "CL6 p1 immediate")
		_runner.assert_eq(config.phases[1].progress_threshold, 70, "CL6 p2 progress")
	)

	_runner.run_case("level6_phase_regions", func() -> void:
		var level = LevelPresets.three_regions()
		_runner.assert_eq(
			level.phases[0].active_zone_ids,
			[&"west_region", &"middle_region"],
			"CL6 p1 two regions",
		)
		_runner.assert_eq(level.phases[1].begins_at_progress, 70, "CL6 p2 threshold")
		_runner.assert_eq(level.phases[2].begins_at_progress, 180, "CL6 p3 threshold")
	)


func _run_chapter_shared_tests() -> void:
	for level in [LevelPresets.two_banks(), LevelPresets.uneven_shores(), LevelPresets.three_regions()]:
		var label: String = String(level.level_id)
		_runner.run_case("validate_%s" % label, func() -> void:
			var validation := LevelValidator.validate(level)
			_runner.assert_true(validation.get("ok", false), "CL46 validate %s" % label)
			var bootstrap := RunBootstrap.from_level(level)
			_runner.assert_true(bootstrap.validation_ok, "CL46 bootstrap %s" % label)
			var config := bootstrap.run_config
			var half_w: int = level.map_definition.grid_width / 2
			var half_h: int = level.map_definition.grid_height / 2
			var run_validation := RunConfigValidator.validate(config, half_w, half_h)
			_runner.assert_true(run_validation.get("ok", false), "CL46 run config %s" % label)
		)

	_runner.run_case("menu_order_levels_4_to_6", func() -> void:
		var levels := LevelPresets.all_levels()
		_runner.assert_eq(levels[3].display_name, "Two Banks", "CL46 menu 4")
		_runner.assert_eq(levels[4].display_name, "Uneven Shores", "CL46 menu 5")
		_runner.assert_eq(levels[5].display_name, "Three Regions", "CL46 menu 6")
		_runner.assert_true(levels[6].is_playable, "CL46 level 7 playable")
	)

	_runner.run_case("chapter_reward_pools_exclude_zones_transformers", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for level in [LevelPresets.two_banks(), LevelPresets.uneven_shores(), LevelPresets.three_regions()]:
			for phase in level.phases:
				for upgrade_id in phase.allowed_upgrade_ids:
					var id_text := String(upgrade_id)
					_runner.assert_false(id_text.contains("zone"), "CL46 no zones %s" % id_text)
					_runner.assert_false(id_text.contains("transformer"), "CL46 no transformers %s" % id_text)
					var def = registry.get_definition(id_text)
					if def != null and def.tier >= 4:
						_runner.assert_false(true, "CL46 no red/orange %s" % id_text)
	)

	_runner.run_case("chapter_power_line_and_super_rules", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for level in [LevelPresets.two_banks(), LevelPresets.uneven_shores(), LevelPresets.three_regions()]:
			var ids: Array[StringName] = level.phases[0].allowed_upgrade_ids
			_runner.assert_true(ids.has(&"minor_power_line_bundle"), "CL46 power line in pool")
			_runner.assert_true(ids.has(&"super_universal_generator"), "CL46 super universal allowed")
			_runner.assert_true(ids.has(&"minor_tier_production_t1"), "CL46 green production allowed")
			_runner.assert_true(ids.has(&"minor_tier_duration_t1"), "CL46 green duration allowed")
			_runner.assert_true(ids.has(&"minor_tier_packet_speed_t1"), "CL46 green transport allowed")
			_runner.assert_true(ids.has(&"minor_tier_production_t2"), "CL46 blue production allowed")
			_runner.assert_true(ids.has(&"major_infrastructure"), "CL46 infrastructure unlocked")
			_runner.assert_false(ids.has(&"minor_global_production"), "CL46 no global production")
			var universal = registry.get_definition("super_universal_generator")
			_runner.assert_eq(int(universal.reward_type), int(RewardType.Type.SUPER), "CL46 universal is super rarity")
	)
