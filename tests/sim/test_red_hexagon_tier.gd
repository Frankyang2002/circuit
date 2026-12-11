extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const TierVisuals = preload("res://scripts/visual/tier_visuals.gd")
const UpgradeDisplayText = preload("res://scripts/upgrades/upgrade_display_text.gd")
const InventoryCatalog = preload("res://scripts/ui/inventory/inventory_catalog.gd")
const PacketRecord = preload("res://scripts/sim/packet/packet_record.gd")
const PacketSystem = preload("res://scripts/sim/packet/packet_system.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")
const SpawnPositionFinder = preload("res://scripts/run/spawn_position_finder.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeApplicationService = preload("res://scripts/upgrades/upgrade_application_service.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const FreePlayMapConfig = preload("res://scripts/run/free_play_map_config.gd")
const StartingEntityPlacement = preload("res://scripts/map/starting_entity_placement.gd")
const MapPresetRiverLabyrinth = preload("res://scripts/map/presets/map_river_labyrinth.gd")
const PowerSinkScript = preload("res://scenes/Entities/PowerSink/power_sink.gd")
const PowerSourceScript = preload("res://scenes/Entities/PowerSource/power_source.gd")

const CANONICAL_SHAPES: Dictionary = {
	1: "circle",
	2: "triangle",
	3: "diamond",
	4: "pentagon",
	5: "hexagon",
}
const CANONICAL_COLOURS: Dictionary = {
	1: "GREEN",
	2: "BLUE",
	3: "CYAN",
	4: "ORANGE",
	5: "RED",
}

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_mapping_tests()
	_run_packet_and_sink_tests()
	_run_spawn_tests()
	_run_upgrade_isolation_tests()
	_runner.summary("Red Hexagon / Tier 5 mapping tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_mapping_tests() -> void:
	_runner.run_case("canonical_mapping_for_all_five_tiers", func() -> void:
		_runner.assert_eq(EnergyTier.MIN_TIER, 1, "RH min tier")
		_runner.assert_eq(EnergyTier.MAX_TIER, 5, "RH max tier")
		_runner.assert_eq(EnergyTier.all_tiers(), [1, 2, 3, 4, 5] as Array[int], "RH all tiers")
		for tier in EnergyTier.all_tiers():
			_runner.assert_true(EnergyTier.is_valid(tier), "RH T%d is valid" % tier)
			_runner.assert_eq(EnergyTier.clamp_energy_tier(tier), tier, "RH T%d clamp identity" % tier)
			_runner.assert_eq(EnergyTier.debug_name(tier), CANONICAL_COLOURS[tier], "RH T%d colour" % tier)
			_runner.assert_eq(InventoryCatalog.SHAPE_NAMES[tier], CANONICAL_SHAPES[tier], "RH T%d shape" % tier)
			_runner.assert_true(
				String(UpgradeDisplayText.TIER_DISPLAY_NAMES[tier]).contains(CANONICAL_SHAPES[tier].capitalize()),
				"RH T%d display names shape" % tier,
			)
			_runner.assert_false(TierVisuals.PACKET_PATHS.get(tier, "").is_empty(), "RH T%d packet path" % tier)
			_runner.assert_false(TierVisuals.GENERATOR_PATHS.get(tier, "").is_empty(), "RH T%d generator path" % tier)
			_runner.assert_false(TierVisuals.SINK_COLOUR_FOLDERS.get(tier, "").is_empty(), "RH T%d sink folder" % tier)
	)

	_runner.run_case("red_and_cyan_mappings_are_distinct", func() -> void:
		_runner.assert_eq(EnergyTier.debug_name(3), "CYAN", "RH cyan name")
		_runner.assert_eq(EnergyTier.debug_name(5), "RED", "RH red name")
		_runner.assert_eq(InventoryCatalog.SHAPE_NAMES[3], "diamond", "RH cyan shape")
		_runner.assert_eq(InventoryCatalog.SHAPE_NAMES[5], "hexagon", "RH red shape")
		_runner.assert_eq(UpgradeDisplayText.get_tier_display_name(3), "Cyan Diamond", "RH cyan display")
		_runner.assert_eq(UpgradeDisplayText.get_tier_display_name(5), "Red Hexagon", "RH red display")
		_runner.assert_ne(TierVisuals.PACKET_PATHS[3], TierVisuals.PACKET_PATHS[5], "RH packet art distinct")
		_runner.assert_ne(TierVisuals.GENERATOR_PATHS[3], TierVisuals.GENERATOR_PATHS[5], "RH generator art distinct")
		_runner.assert_ne(TierVisuals.SINK_COLOUR_FOLDERS[3], TierVisuals.SINK_COLOUR_FOLDERS[5], "RH sink folder distinct")
		_runner.assert_ne(TierVisuals.SINK_FILE_PREFIXES[3], TierVisuals.SINK_FILE_PREFIXES[5], "RH sink prefix distinct")
		_runner.assert_eq(EnergyTier.clamp_energy_tier(5), 5, "RH clamp keeps red at 5")
		_runner.assert_eq(clampi(5, 1, 3), 3, "RH documents the old 1-3 clamp mapping red onto cyan")
	)

	_runner.run_case("cyan_remains_tier_3", func() -> void:
		_runner.assert_eq(EnergyTier.debug_name(3), "CYAN", "RH cyan still T3")
		_runner.assert_eq(EnergyTier.clamp_energy_tier(3), 3, "RH cyan clamp")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(3, 3), "RH cyan matches cyan zone")
		_runner.assert_false(EnergyTier.is_sink_zone_compatible(3, 5), "RH cyan rejected on red zone")
		_runner.assert_false(EnergyTier.is_sink_zone_compatible(5, 3), "RH red rejected on cyan zone")
	)


func _run_packet_and_sink_tests() -> void:
	_runner.run_case("red_packet_reports_tier_5", func() -> void:
		var packet := PacketRecord.new()
		packet.energy_tier = 5
		_runner.assert_eq(packet.get_energy_tier(), 5, "RH packet record T5")
		var packets := PacketSystem.new()
		packets._packets[1] = packet
		packet.packet_id = 1
		packets.sync_packet_energy_tier(1, 5)
		_runner.assert_eq(packets.get_packet(1).energy_tier, 5, "RH packet system T5")
		packets.sync_packet_energy_tier(1, 3)
		_runner.assert_eq(packets.get_packet(1).energy_tier, 3, "RH packet system can still be cyan")
		packets.sync_packet_energy_tier(1, 5)
		_runner.assert_eq(packets.get_packet(1).energy_tier, 5, "RH packet restored to T5")
		packets.free()
	)

	_runner.run_case("red_sink_accepts_tier_5_and_rejects_wrong_tiers", func() -> void:
		var sink = PowerSinkScript.new()
		sink.set_tier(5)
		_runner.assert_eq(sink.demand_tier, 5, "RH sink demand T5")
		var sinks := SinkSystem.new()
		sinks.register_sink(11, sink.demand_tier)
		var runtime = sinks.get_runtime_state(11)
		_runner.assert_not_null(runtime, "RH sink runtime")
		_runner.assert_eq(runtime.required_energy_tier, 5, "RH sink accepts T5")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(runtime.required_energy_tier, 5), "RH sink vs red zone")
		_runner.assert_false(EnergyTier.is_sink_zone_compatible(runtime.required_energy_tier, 3), "RH sink rejects cyan zone")
		_runner.assert_false(EnergyTier.is_sink_zone_compatible(3, runtime.required_energy_tier), "RH cyan packet vs red sink")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(5, runtime.required_energy_tier), "RH red packet vs red sink")
		var generator = PowerSourceScript.new()
		generator.configure_generator_visual(false, 5)
		_runner.assert_eq(generator.supply_tier, 5, "RH generator supply T5")
		_runner.assert_eq(generator.infrastructure_zone_tier(), 5, "RH generator zone T5")
		sink.free()
		generator.free()
		sinks.free()
	)

	_runner.run_case("daily_and_bootstrap_keep_red_as_tier_5", func() -> void:
		var map_config := FreePlayMapConfig.new()
		var entity := StartingEntityPlacement.new()
		entity.entity_type = StartingEntityPlacement.EntityType.SINK
		entity.tier = 1
		map_config.starting_entities = [entity]
		RunBootstrap._apply_daily_starting_entities(map_config, 5)
		_runner.assert_eq(map_config.starting_entities[0].tier, 5, "RH daily starting sink stays T5")
		RunBootstrap._apply_daily_starting_entities(map_config, 3)
		_runner.assert_eq(map_config.starting_entities[0].tier, 3, "RH daily cyan still T3")
	)


func _run_spawn_tests() -> void:
	_runner.run_case("red_sink_spawns_on_known_tier_5_zone_cell", func() -> void:
		var red_cell := Vector3i(4, 2, 0)
		var cyan_cell := Vector3i(4, -2, 0)
		var state := UpgradeState.new()
		state.set_zone_tier(red_cell, 5)
		state.set_zone_tier(cyan_cell, 3)
		var sim := {
			"upgrade_service": {"state": state},
			"graph": null,
			"generators": null,
		}
		var finder := SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config(), 5, 3)
		_runner.assert_true(finder._cell_allows_sink_tier(red_cell, 5), "RH red cell allows T5")
		_runner.assert_false(finder._cell_allows_sink_tier(cyan_cell, 5), "RH cyan cell rejects T5")
		_runner.assert_true(finder._cell_allows_sink_tier(cyan_cell, 3), "RH cyan cell still allows T3")
		_runner.assert_eq(
			finder.debug_cell_spawn_rejection(cyan_cell, 5),
			"zone_mismatch",
			"RH rejection on cyan land is zone_mismatch",
		)
		_runner.assert_eq(
			finder.debug_cell_spawn_rejection(red_cell, 5),
			"",
			"RH red cell has no spawn rejection",
		)
		var attempts: Array[Dictionary] = finder.collect_prioritized_spawn_attempts(5, {})
		var found_red := false
		var found_cyan := false
		for attempt in attempts:
			var cell: Vector3i = attempt.get("cell", Vector3i.ZERO)
			if cell == red_cell:
				found_red = true
			if cell == cyan_cell:
				found_cyan = true
		_runner.assert_true(found_red, "RH spawn list includes T5 cell")
		_runner.assert_false(found_cyan, "RH spawn list excludes cyan cell for T5")
	)

	_runner.run_case("river_labyrinth_has_authored_red_zone_cells", func() -> void:
		var map = MapPresetRiverLabyrinth.build()
		var found_red := Vector2i(999, 999)
		for tz in map.tier_zone_cells:
			if tz != null and int(tz.tier) == 5:
				found_red = Vector2i(int(tz.cell_x), int(tz.cell_y))
				break
		_runner.assert_true(found_red.x < 900, "RH labyrinth authors at least one T5 cell")
		_runner.assert_eq(map.get_zone_tier_at(found_red), 5, "RH authored lookup returns T5")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(5, map.get_zone_tier_at(found_red)), "RH T5 spawn compatible")
	)


func _run_upgrade_isolation_tests() -> void:
	_runner.run_case("red_upgrades_affect_red_only_not_cyan", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state := UpgradeState.new()
		var inventory := UpgradeInventory.new()
		var modifiers := UpgradeModifiers.new()
		var balance := UpgradeBalanceConfig.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var red_def = registry.get_definition("minor_tier_production_t5")
		var cyan_def = registry.get_definition("minor_tier_production_t3")
		_runner.assert_not_null(red_def, "RH red production def")
		_runner.assert_not_null(cyan_def, "RH cyan production def")
		_runner.assert_eq(int(red_def.tier), 5, "RH red def tier")
		_runner.assert_eq(int(cyan_def.tier), 3, "RH cyan def tier")
		var before_red: float = modifiers.get_production_duration(5, 1, false)
		var before_cyan: float = modifiers.get_production_duration(3, 1, false)
		var result: Dictionary = app.apply("minor_tier_production_t5")
		_runner.assert_true(result.get("ok", false), "RH apply red production")
		_runner.assert_true(
			modifiers.get_production_duration(5, 1, false) < before_red,
			"RH red production faster",
		)
		_runner.assert_eq(
			modifiers.get_production_duration(3, 1, false),
			before_cyan,
			"RH cyan production unchanged by red upgrade",
		)
		_runner.assert_eq(state.get_tier_production_speed_level(5), 1, "RH red level 1")
		_runner.assert_eq(state.get_tier_production_speed_level(3), 0, "RH cyan level 0")
		inventory.grant_generator_token(5, 1)
		_runner.assert_eq(inventory.get_generator_token_count(5), 1, "RH red token count")
		_runner.assert_eq(inventory.get_generator_token_count(3), 0, "RH cyan tokens untouched")
	)
