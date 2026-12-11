extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const RunConfigValidator = preload("res://scripts/run/run_config_validator.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_level10_tests()
	_run_level11_tests()
	_run_level12_tests()
	_run_chapter_shared_tests()
	_runner.summary("Campaign levels 10-12 tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_level10_tests() -> void:
	_runner.run_case("level10_converter_ring_map", func() -> void:
		var map = MapPresets.converter_ring()
		_runner.assert_eq(map.grid_width, 21, "CL10 map width")
		_runner.assert_eq(map.grid_height, 21, "CL10 map height")
		_runner.assert_eq(map.starting_grid_half_extents, Vector2i(5, 5), "CL10 start 11x11")
		_runner.assert_true(map.river_cells.size() >= 8, "CL10 river ring")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL10 terrain valid")
	)

	_runner.run_case("level10_starting_inventory", func() -> void:
		var level = LevelPresets.converter_ring()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(config.starting_standard_wire, 50, "CL10 wires")
		_runner.assert_eq(config.starting_step_up_transformer_tokens, 2, "CL10 step-up")
		_runner.assert_eq(config.starting_step_down_transformer_tokens, 2, "CL10 step-down")
		_runner.assert_eq(config.starting_generators.size(), 1, "CL10 generator")
		_runner.assert_eq(config.starting_transformers.size(), 0, "CL10 no fixed transformers")
		_runner.assert_eq(level.chapter_title, "Transformers", "CL10 chapter")
	)

	_runner.run_case("level10_transformer_rewards", func() -> void:
		var level = LevelPresets.converter_ring()
		_runner.assert_true(
			level.phases[0].allowed_upgrade_ids.has(&"minor_transformer_pair"),
			"CL10 transformer pair",
		)
		for upgrade_id in level.phases[0].allowed_upgrade_ids:
			_runner.assert_false(String(upgrade_id).contains("zone"), "CL10 no zones")
			_runner.assert_false(String(upgrade_id).contains("t5"), "CL10 no red rewards")
	)


func _run_level11_tests() -> void:
	_runner.run_case("level11_transformer_spine_map", func() -> void:
		var map = MapPresets.five_demands()
		_runner.assert_eq(map.display_name, "Transformer Spine", "CL11 name")
		_runner.assert_eq(map.grid_width, 27, "CL11 map width")
		_runner.assert_eq(map.grid_height, 19, "CL11 map height")
		_runner.assert_eq(map.starting_grid_half_extents, Vector2i(8, 5), "CL11 start")
		_runner.assert_true(map.river_cells.size() > 0, "CL11 corridor rivers")
		_runner.assert_true(map.generator_free_zone_cells.size() > 10, "CL11 east GFZ")
		_runner.assert_true(map.is_generator_free_zone(Vector2i(7, 1)), "CL11 east cell is GFZ")
		_runner.assert_false(map.is_generator_free_zone(Vector2i(-7, 2)), "CL11 west gen cell not GFZ")
		_runner.assert_true(map.is_water_cell(Vector2i(0, 6)), "CL11 north of spine is river")
		_runner.assert_false(map.is_water_cell(Vector2i(0, 0)), "CL11 spine land")
		_runner.assert_false(map.is_water_cell(Vector2i(13, 0)), "CL11 east edge land")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL11 terrain valid")
	)

	_runner.run_case("level11_west_generation_east_demand", func() -> void:
		var level = LevelPresets.five_demands()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(level.display_name, "Transformer Spine", "CL11 level name")
		_runner.assert_eq(config.starting_generators.size(), 2, "CL11 two west gens")
		_runner.assert_eq(config.starting_sinks.size(), 2, "CL11 east sinks")
		_runner.assert_eq(config.starting_step_up_transformer_tokens, 2, "CL11 step-up tokens")
		_runner.assert_eq(config.starting_step_down_transformer_tokens, 1, "CL11 step-down tokens")
		for gen in config.starting_generators:
			_runner.assert_true(gen.cell_x <= -5, "CL11 gens on west")
		for sink in config.starting_sinks:
			_runner.assert_true(sink.cell_x >= 5, "CL11 sinks on east")
			_runner.assert_eq(sink.tier, 3, "CL11 cyan demand")
	)

	_runner.run_case("level11_transformer_rewards", func() -> void:
		var level = LevelPresets.five_demands()
		_runner.assert_true(
			level.phases[0].allowed_upgrade_ids.has(&"minor_transformer_pair"),
			"CL11 transformer pair",
		)
		for upgrade_id in level.phases[0].allowed_upgrade_ids:
			_runner.assert_false(String(upgrade_id).contains("zone"), "CL11 no zone tokens")
	)


func _run_level12_tests() -> void:
	_runner.run_case("level12_tier_cascade_map", func() -> void:
		var map = MapPresets.river_delta()
		_runner.assert_eq(map.display_name, "Tier Cascade", "CL12 name")
		_runner.assert_eq(map.grid_width, 23, "CL12 map width")
		_runner.assert_eq(map.grid_height, 23, "CL12 map height")
		_runner.assert_true(map.river_cells.size() > 0, "CL12 rings")
		_runner.assert_true(map.tier_zone_cells.size() > 0, "CL12 zones")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, 0)), 1, "CL12 inner green")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(4, 0)), 2, "CL12 blue ring side")
		var terrain := MapTerrainValidator.validate(map)
		_runner.assert_true(terrain.get("ok", false), "CL12 terrain valid")
	)

	_runner.run_case("level12_zone_colour_layout", func() -> void:
		var map = MapPresets.river_delta()
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, 0)), 1, "CL12c centre green")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(2, 1)), 1, "CL12c centre green stays")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-1, -2)), 1, "CL12c centre green off-axis")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(6, 0)), 2, "CL12c middle side stays blue")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, -6)), 2, "CL12c middle side north stays blue")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(7, 0)), 3, "CL12c middle side stays cyan")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(5, 5)), 4, "CL12c middle corner orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(6, 6)), 4, "CL12c middle corner orange inner")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-7, 7)), 4, "CL12c middle corner orange NW")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(10, 0)), 4, "CL12c outer top/bottom-axis orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, 10)), 4, "CL12c outer side orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-11, 2)), 4, "CL12c outer left side orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(11, -3)), 4, "CL12c outer right side orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(9, 9)), 5, "CL12c outer corner red")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(11, 11)), 5, "CL12c outer corner red SE")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-9, 11)), 5, "CL12c outer corner red SW")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-11, -11)), 5, "CL12c outer corner red NW")
		var half: int = map.grid_width / 2
		for x in range(-half, half + 1):
			for y in range(-half, half + 1):
				var cell := Vector2i(x, y)
				if map.is_water_cell(cell):
					continue
				var dist: int = maxi(absi(x), absi(y))
				var tier: int = map.get_zone_tier_at(cell)
				var is_middle_corner: bool = absi(x) >= 5 and absi(y) >= 5
				var is_outer_corner: bool = absi(x) >= 9 and absi(y) >= 9
				if dist <= 3:
					_runner.assert_eq(tier, 1, "CL12c (%d,%d) centre green" % [x, y])
				elif dist <= 6:
					_runner.assert_eq(tier, 4 if is_middle_corner else 2, "CL12c (%d,%d) middle inner" % [x, y])
				elif dist <= 8:
					_runner.assert_eq(tier, 4 if is_middle_corner else 3, "CL12c (%d,%d) middle outer" % [x, y])
				else:
					_runner.assert_eq(tier, 5 if is_outer_corner else 4, "CL12c (%d,%d) outer" % [x, y])
	)

	_runner.run_case("level12_starting_setup", func() -> void:
		var level = LevelPresets.river_delta()
		var config := LevelRunBuilder.build_run_config(level)
		_runner.assert_eq(level.starting_entities.size(), 3, "CL12 starting entities")
		_runner.assert_eq(level.chapter_title, "Transformers", "CL12 chapter")
		_runner.assert_eq(config.starting_sinks.size(), 2, "CL12 starting sinks")
		_runner.assert_eq(config.starting_step_up_transformer_tokens, 2, "CL12 step-up")
		_runner.assert_eq(level.phases.size(), 4, "CL12 four phases")
	)

	_runner.run_case("level12_tier_phases", func() -> void:
		var level = LevelPresets.river_delta()
		_runner.assert_eq(level.phases[0].tier_3_weight, 0.0, "CL12 p1 no cyan yet")
		_runner.assert_true(level.phases[1].tier_3_weight > 0.0, "CL12 p2 cyan")
		_runner.assert_true(level.phases[2].tier_5_weight > 0.0, "CL12 p3 red spawn")
		_runner.assert_true(
			level.phases[2].allowed_upgrade_ids.has(&"major_generator_t5"),
			"CL12 p3 red generator reward",
		)
	)


func _run_chapter_shared_tests() -> void:
	for level in [LevelPresets.converter_ring(), LevelPresets.five_demands(), LevelPresets.river_delta()]:
		var label: String = String(level.level_id)
		_runner.run_case("validate_%s" % label, func() -> void:
			var validation := LevelValidator.validate(level)
			_runner.assert_true(validation.get("ok", false), "CL1012 validate %s" % label)
			var bootstrap := RunBootstrap.from_level(level)
			_runner.assert_true(bootstrap.validation_ok, "CL1012 bootstrap %s" % label)
			var config := bootstrap.run_config
			var half_w: int = level.map_definition.grid_width / 2
			var half_h: int = level.map_definition.grid_height / 2
			var run_validation := RunConfigValidator.validate(config, half_w, half_h)
			_runner.assert_true(run_validation.get("ok", false), "CL1012 run config %s" % label)
		)

	_runner.run_case("menu_order_levels_10_to_12", func() -> void:
		var levels := LevelPresets.all_levels()
		_runner.assert_eq(levels[9].display_name, "Converter Ring", "CL1012 menu 10")
		_runner.assert_eq(levels[10].display_name, "Transformer Spine", "CL1012 menu 11")
		_runner.assert_eq(levels[11].display_name, "Tier Cascade", "CL1012 menu 12")
		_runner.assert_eq(LevelPresets.all_levels().size(), 15, "CL1012 fifteen levels total")
	)

	_runner.run_case("chapter_reward_pools_exclude_zones", func() -> void:
		for level in [LevelPresets.converter_ring(), LevelPresets.five_demands(), LevelPresets.river_delta()]:
			for phase in level.phases:
				for upgrade_id in phase.allowed_upgrade_ids:
					_runner.assert_false(
						String(upgrade_id).contains("zone"),
						"CL1012 no zones %s" % upgrade_id,
					)
		)

	_runner.run_case("chapter_transformer_minor_reward", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for level in [LevelPresets.converter_ring(), LevelPresets.five_demands(), LevelPresets.river_delta()]:
			var ids: Array[StringName] = level.phases[0].allowed_upgrade_ids
			_runner.assert_true(ids.has(&"minor_transformer_pair"), "CL1012 transformer pair")
			_runner.assert_false(ids.has(&"major_transformer_pair"), "CL1012 no major transformer id")
			var transformer = registry.get_definition("minor_transformer_pair")
			_runner.assert_eq(int(transformer.reward_type), int(RewardType.Type.MINOR), "CL1012 transformer is minor")
			var major_transformer = registry.get_definition("major_transformer_pair")
			_runner.assert_true(major_transformer == null, "CL1012 transformer not in major catalog")
			_runner.assert_true(ids.has(&"super_universal_generator"), "CL1012 super universal allowed")
		for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MAJOR):
			_runner.assert_false(
				String(upgrade_id).contains("transformer"),
				"CL1012 major pool has no transformer %s" % upgrade_id,
			)
		var minor_has_transformer := false
		for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MINOR):
			if String(upgrade_id).contains("transformer"):
				minor_has_transformer = true
		_runner.assert_true(minor_has_transformer, "CL1012 minor pool includes transformer")
	)
