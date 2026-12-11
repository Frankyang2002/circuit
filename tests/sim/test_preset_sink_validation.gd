extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const StartingEntityPlacementScript = preload("res://scripts/map/starting_entity_placement.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_compatibility_tests()
	_run_campaign_preset_tests()
	_runner.summary("Preset sink validation tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_compatibility_tests() -> void:
	_runner.run_case("neutral_zone_allows_any_sink", func() -> void:
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(1, 0), "PSV unzoned T1")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(5, 0), "PSV unzoned T5")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(3, EnergyTier.UNIVERSAL_ZONE_TIER), "PSV yellow allows T3")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(5, EnergyTier.UNIVERSAL_ZONE_TIER), "PSV yellow allows T5")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(2, EnergyTier.TRANSFORMER_ZONE_TIER), "PSV purple allows any")
		var level = LevelPresets.first_connection()
		var sink = _first_sink(level)
		var result: Dictionary = LevelValidator.validate_preset_sink(level, sink)
		_runner.assert_true(result.get("ok", false), "PSV L1 unzoned sink valid")
		_runner.assert_eq(int(result.get("zone_tier", -1)), 0, "PSV L1 zone neutral")
	)

	_runner.run_case("matching_zone_allows_sink", func() -> void:
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(1, 1), "PSV T1 matches T1")
		var level = LevelPresets.converter_ring()
		var sink = _sink_at(level, Vector2i(-1, 1))
		_runner.assert_not_null(sink, "PSV converter T1 sink exists")
		var result: Dictionary = LevelValidator.validate_preset_sink(level, sink)
		_runner.assert_true(result.get("ok", false), "PSV matching zone valid")
		_runner.assert_eq(int(result.get("zone_tier", 0)), 1, "PSV inner zone T1")
	)

	_runner.run_case("non_matching_zone_rejects_sink", func() -> void:
		_runner.assert_false(EnergyTier.is_sink_zone_compatible(1, 3), "PSV T1 vs T3")
		_runner.assert_false(EnergyTier.is_sink_zone_compatible(2, 1), "PSV T2 vs T1")
		var level = LevelPresets.converter_ring()
		var invalid = _make_sink(2, 1, 1)
		var result: Dictionary = LevelValidator.validate_preset_sink(level, invalid)
		_runner.assert_false(result.get("ok", false), "PSV mismatch rejected")
		_runner.assert_eq(str(result.get("reason", "")), "zone_mismatch", "PSV mismatch reason")
		_runner.assert_true(
			str(result.get("message", "")).contains("conflicts with TIER_1 zone"),
			"PSV mismatch message names zone",
		)
	)

	_runner.run_case("water_rejects_sink", func() -> void:
		var level = LevelPresets.island_planner()
		var invalid = _make_sink(1, 3, 0)
		var result: Dictionary = LevelValidator.validate_preset_sink(level, invalid)
		_runner.assert_false(result.get("ok", false), "PSV water rejected")
		_runner.assert_eq(str(result.get("reason", "")), "on_water", "PSV water reason")
	)

	_runner.run_case("locked_tile_rejects_starting_sink", func() -> void:
		var level = LevelPresets.island_planner()
		var invalid = _make_sink(1, 0, -10)
		_runner.assert_true(level.map_definition.is_land_cell(Vector2i(0, -10)), "PSV locked cell is land")
		_runner.assert_false(
			MapTerrainValidator._cell_inside_stage0(level.map_definition, Vector2i(0, -10)),
			"PSV outer island not stage 0",
		)
		var result: Dictionary = LevelValidator.validate_preset_sink(level, invalid)
		_runner.assert_false(result.get("ok", false), "PSV locked rejected")
		_runner.assert_eq(str(result.get("reason", "")), "outside_stage0", "PSV locked reason")
	)


func _run_campaign_preset_tests() -> void:
	_runner.run_case("all_campaign_preset_sinks_are_zone_valid", func() -> void:
		var levels: Array = LevelPresets.all_levels()
		_runner.assert_eq(levels.size(), 15, "PSV fifteen campaign levels")
		for level in levels:
			var result: Dictionary = LevelValidator.validate_preset_sinks(level)
			_runner.assert_true(
				result.get("ok", false),
				"PSV %s: %s" % [String(level.level_id), str(result.get("reason", ""))],
			)
			for entity in level.starting_entities:
				if entity == null:
					continue
				if entity.entity_type != StartingEntityPlacementScript.EntityType.SINK:
					continue
				var cell := Vector2i(entity.cell_x, entity.cell_y)
				_runner.assert_true(
					MapTerrainValidator._cell_inside_stage0(level.map_definition, cell),
					"PSV %s sink (%d,%d) in stage 0" % [String(level.level_id), cell.x, cell.y],
				)
				var zone_tier: int = level.map_definition.get_zone_tier_at(cell)
				_runner.assert_true(
					EnergyTier.is_sink_zone_compatible(int(entity.tier), zone_tier),
					"PSV %s sink T%d vs zone T%d at (%d,%d)" % [
						String(level.level_id), int(entity.tier), zone_tier, cell.x, cell.y
					],
				)
	)

	_runner.run_case("level_validate_includes_preset_sinks", func() -> void:
		for level in LevelPresets.all_levels():
			var validation: Dictionary = LevelValidator.validate(level)
			_runner.assert_true(
				validation.get("ok", false),
				"PSV full validate %s: %s" % [String(level.level_id), str(validation.get("reason", ""))],
			)
	)


func _first_sink(level):
	for entity in level.starting_entities:
		if entity != null and entity.entity_type == StartingEntityPlacementScript.EntityType.SINK:
			return entity
	return null


func _sink_at(level, cell: Vector2i):
	for entity in level.starting_entities:
		if entity == null:
			continue
		if entity.entity_type != StartingEntityPlacementScript.EntityType.SINK:
			continue
		if entity.cell_x == cell.x and entity.cell_y == cell.y:
			return entity
	return null


func _make_sink(tier: int, x: int, y: int):
	var entity := StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.SINK
	entity.tier = tier
	entity.cell_x = x
	entity.cell_y = y
	return entity
