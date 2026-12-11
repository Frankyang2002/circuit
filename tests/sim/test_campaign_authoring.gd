extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const LevelDefinition = preload("res://scripts/level/level_definition.gd")
const MapDefinition = preload("res://scripts/map/map_definition.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const StartingEntityPlacement = preload("res://scripts/map/starting_entity_placement.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_resolution_tests()
	_run_star_and_entity_tests()
	_run_special_mechanic_tests()
	_run_override_and_dead_field_tests()
	_runner.summary("Campaign authoring tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_resolution_tests() -> void:
	_runner.run_case("every_campaign_level_resolves_unique_ids", func() -> void:
		var levels := LevelPresets.get_all_levels()
		_runner.assert_eq(levels.size(), 15, "CA1 fifteen campaign levels")
		var ids: Dictionary = {}
		var numbers: Dictionary = {}
		for level in levels:
			_runner.assert_true(level != null, "CA1 level not null")
			_runner.assert_false(String(level.level_id).is_empty(), "CA1 id present")
			_runner.assert_false(ids.has(level.level_id), "CA1 duplicate id %s" % String(level.level_id))
			ids[level.level_id] = true
			_runner.assert_false(numbers.has(level.level_number), "CA1 duplicate number %d" % level.level_number)
			numbers[level.level_number] = true
			_runner.assert_eq(LevelPresets.get_by_id(level.level_id).level_id, level.level_id, "CA1 lookup %s" % String(level.level_id))
			var validation: Dictionary = LevelValidator.validate(level)
			_runner.assert_true(validation.get("ok", false), "CA1 validate %s: %s" % [String(level.level_id), str(validation)])
			var config := LevelRunBuilder.build_run_config(level)
			_runner.assert_eq(config.campaign_level_id, String(level.level_id), "CA1 run id %s" % String(level.level_id))
			_runner.assert_eq(config.star_1_score, level.star_1_score, "CA1 stars copied %s" % String(level.level_id))
			_runner.assert_eq(config.phases.size(), level.phases.size(), "CA1 phase count %s" % String(level.level_id))
			for phase_index in range(level.phases.size()):
				if phase_index == 0:
					_runner.assert_eq(config.phases[0].progress_threshold, 0, "CA1 p1 immediate %s" % String(level.level_id))
				else:
					_runner.assert_eq(
						config.phases[phase_index].progress_threshold,
						level.phases[phase_index].begins_at_progress,
						"CA1 progress %s p%d" % [String(level.level_id), phase_index],
					)
				_runner.assert_eq(config.phases[phase_index].spawn_interval_min, 0.0, "CA1 no campaign spawn min %s" % String(level.level_id))
	)

	_runner.run_case("every_referenced_map_resolves", func() -> void:
		MapCatalog.reset()
		var map_ids: Dictionary = {}
		for level in LevelPresets.get_all_levels():
			_runner.assert_true(level.map_definition != null, "CA2 map on %s" % String(level.level_id))
			var map_id: StringName = level.map_definition.map_id
			_runner.assert_false(String(map_id).is_empty(), "CA2 map id %s" % String(level.level_id))
			var resolved := MapPresets.get_by_id(map_id)
			_runner.assert_true(resolved != null, "CA2 MapPresets %s" % String(map_id))
			_runner.assert_eq(resolved.map_id, map_id, "CA2 map id match %s" % String(map_id))
			var catalog_entry = MapCatalog.get_entry(map_id)
			_runner.assert_true(catalog_entry != null, "CA2 catalog %s" % String(map_id))
			map_ids[map_id] = true
		_runner.assert_eq(map_ids.size(), 15, "CA2 fifteen campaign maps")
		_runner.assert_true(MapPresets.get_by_id(&"shared_load") != null, "CA2 free-play shared_load")
		_runner.assert_true(MapPresets.get_by_id(&"river_divide") != null, "CA2 free-play river_divide")
		_runner.assert_true(MapPresets.get_by_id(&"medium_blocked") != null, "CA2 extra medium_blocked")
	)

	_runner.run_case("retired_level_ids_still_resolve", func() -> void:
		_runner.assert_eq(LevelPresets.get_by_id(&"shared_load").level_id, &"separate_supplies", "CA3 shared_load alias")
		_runner.assert_eq(LevelPresets.get_by_id(&"across_the_divide").level_id, &"growing_grid", "CA3 across_the_divide alias")
		_runner.assert_eq(LevelPresets.get_by_id(&"first_steps").level_id, &"converter_ring", "CA3 first_steps alias")
		_runner.assert_true(LevelPresets.get_by_id(&"missing_level") == null, "CA3 unknown id")
	)


func _run_star_and_entity_tests() -> void:
	_runner.run_case("star_thresholds_strictly_increasing", func() -> void:
		for level in LevelPresets.get_all_levels():
			_runner.assert_true(level.star_1_score > 0, "CA4 star1 %s" % String(level.level_id))
			_runner.assert_true(level.star_2_score > level.star_1_score, "CA4 star2 %s" % String(level.level_id))
			_runner.assert_true(level.star_3_score > level.star_2_score, "CA4 star3 %s" % String(level.level_id))
	)

	_runner.run_case("starting_entities_are_valid", func() -> void:
		for level in LevelPresets.get_all_levels():
			var sinks: Dictionary = LevelValidator.validate_preset_sinks(level)
			_runner.assert_true(sinks.get("ok", false), "CA5 sinks %s: %s" % [String(level.level_id), str(sinks)])
			for entity in level.starting_entities:
				_runner.assert_true(entity != null, "CA5 entity null %s" % String(level.level_id))
				var cell := Vector2i(entity.cell_x, entity.cell_y)
				if level.map_definition != null:
					_runner.assert_false(level.map_definition.is_water_cell(cell), "CA5 water %s %s" % [String(level.level_id), str(cell)])
				_runner.assert_true(level.starting_entities.size() > 0, "CA5 entities %s" % String(level.level_id))
	)


func _run_special_mechanic_tests() -> void:
	_runner.run_case("special_level_mechanics_resolve", func() -> void:
		var first := LevelPresets.first_connection()
		_runner.assert_eq(first.starting_generator_tokens_t1, 1, "CA6 L1 token")
		_runner.assert_false(first.super_rewards_enabled, "CA6 L1 no super")
		var has_start_gen := false
		for entity in first.starting_entities:
			if entity.entity_type == StartingEntityPlacement.EntityType.GENERATOR:
				has_start_gen = true
		_runner.assert_false(has_start_gen, "CA6 L1 no starting generator")

		var shores := LevelPresets.uneven_shores()
		_runner.assert_true(shores.map_definition.generator_free_zone_cells.size() >= 10, "CA6 L5 GFZ")

		var ring := LevelPresets.converter_ring()
		var fixed_gates := 0
		for entity in ring.starting_entities:
			if entity.entity_type == StartingEntityPlacement.EntityType.TRANSFORMER and entity.is_fixed_infrastructure:
				fixed_gates += 1
		_runner.assert_eq(fixed_gates, 0, "CA6 L10 no ring gates")

		var islands := LevelPresets.island_planner()
		_runner.assert_true(islands.map_definition.expansion_stage_cells.size() > 0, "CA6 L9 island expansion")
		_runner.assert_true(islands.starting_power_line_count > 0, "CA6 L9 power lines")

		var cycle := LevelPresets.colour_cycle()
		_runner.assert_eq(cycle.level_number, 7, "CA6 L7 colour cycle")
		_runner.assert_eq(cycle.starting_power_line_count, 3, "CA6 L7 power lines")

		var districts := LevelPresets.four_districts()
		_runner.assert_eq(districts.level_number, 8, "CA6 L8 four districts")
		_runner.assert_true(districts.map_definition.sink_spawn_zones.size() >= 4, "CA6 L8 districts")
	)


func _run_override_and_dead_field_tests() -> void:
	_runner.run_case("level_overrides_beat_game_balance", func() -> void:
		var balance: GameBalance = GameBalance.load_default()
		var first := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_eq(first.starting_standard_wire, 24, "CA7 L1 wire override")
		_runner.assert_eq(first.starting_sink_first_request_deadline, 35.0, "CA7 L1 deadline override")
		_runner.assert_eq(first.starting_lives, balance.starting_lives, "CA7 L1 lives inherit")
		var original: GameBalance = balance.duplicate(true) as GameBalance
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.starting_lives = 9
		edited.sink_development_duration = 3.5
		GameBalance.replace_cached_for_tests(edited)
		var inherited := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_eq(inherited.starting_lives, 9, "CA7 inherit lives from GameBalance")
		_runner.assert_eq(inherited.starting_standard_wire, 24, "CA7 wire still level override")
		var custom := LevelDefinition.new()
		custom.level_id = &"authoring_override"
		custom.starting_lives = 2
		custom.sink_development_duration_override = 12.0
		custom.packet_speed_multiplier_override = 1.25
		var resolved := LevelRunBuilder.build_run_config(custom)
		_runner.assert_eq(resolved.starting_lives, 2, "CA7 custom lives")
		_runner.assert_eq(resolved.sink_development_duration, 12.0, "CA7 custom development")
		_runner.assert_eq(resolved.packet_speed_multiplier_override, 1.25, "CA7 custom packet")
		GameBalance.replace_cached_for_tests(original)
	)

	_runner.run_case("deleted_level_definition_fields_absent", func() -> void:
		var level := LevelDefinition.new()
		_runner.assert_false(_has_property(level, "target_power_delivered"), "CA8 no target_power_delivered")
		_runner.assert_false(_has_property(level, "starting_transformer_count"), "CA8 no starting_transformer_count")
		_runner.assert_false(_has_property(level, "starting_junction_count"), "CA8 no starting_junction_count")
		_runner.assert_false(_has_property(level, "spawn_requires_placed_zone"), "CA8 no spawn_requires on level")
		var map := MapDefinition.new()
		_runner.assert_true(_has_property(map, "spawn_requires_placed_zone"), "CA8 map still owns spawn_requires")
		var config := LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_false(_has_property(config, "target_power_delivered"), "CA8 no run target_power_delivered")
		var phase_def := LevelPresets.first_connection().phases[0]
		_runner.assert_false(_has_property(phase_def, "sink_spawn_interval"), "CA8 no campaign spawn_min")
		_runner.assert_false(_has_property(phase_def, "sink_spawn_interval_max"), "CA8 no campaign spawn_max")
		_runner.assert_true(_has_property(phase_def, "begins_at_progress"), "CA8 phase starts at progress")
	)


func _has_property(obj: Object, property_name: String) -> bool:
	for info in obj.get_property_list():
		if String(info.name) == property_name:
			return true
	return false
