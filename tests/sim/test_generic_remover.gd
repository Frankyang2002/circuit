extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelPresetHelpers = preload("res://scripts/level/level_preset_helpers.gd")
const InventoryCatalog = preload("res://scripts/ui/inventory/inventory_catalog.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const ZonePlacementService = preload("res://scripts/sim/zone_placement_service.gd")
const BuildingPlacementService = preload("res://scripts/sim/building_placement_service.gd")
const SinkDemolishService = preload("res://scripts/sim/sink_demolish_service.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const PowerSourceScript = preload("res://scenes/Entities/PowerSource/power_source.gd")
const TransformerScript = preload("res://scenes/Entities/transformer/transformer.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_pool_tests()
	_run_naming_tests()
	_run_reclaim_tests()
	_run_zone_tests()
	_run_remover_target_tests()
	_runner.summary("Generic remover and infrastructure zone tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_pool_tests() -> void:
	_runner.run_case("chapter1_levels_exclude_packet_speed", func() -> void:
		for ids in [
			LevelPresetHelpers.level1_upgrades(),
			LevelPresetHelpers.level2_upgrades(),
			LevelPresetHelpers.level3_upgrades(),
			LevelPresets.first_connection().phases[0].allowed_upgrade_ids,
		]:
			_runner.assert_true(ids.has(&"minor_tier_production_t1"), "GR1 production in chapter 1")
			_runner.assert_true(ids.has(&"minor_tier_duration_t1"), "GR1 duration in chapter 1")
			_runner.assert_false(ids.has(&"minor_tier_packet_speed_t1"), "GR1 no packet speed in chapter 1")
	)

	_runner.run_case("chapter2_levels_include_packet_speed", func() -> void:
		var ids: Array[StringName] = LevelPresets.two_banks().phases[0].allowed_upgrade_ids
		_runner.assert_true(ids.has(&"minor_tier_production_t1"), "GR2 production in chapter 2")
		_runner.assert_true(ids.has(&"minor_tier_duration_t1"), "GR2 duration in chapter 2")
		_runner.assert_true(ids.has(&"minor_tier_packet_speed_t1"), "GR2 packet speed from chapter 2")
	)


func _run_naming_tests() -> void:
	_runner.run_case("generic_remover_inventory_and_reward_text", func() -> void:
		_runner.assert_eq(InventoryCatalog.display_name_for_slot("demolish"), "Generic Remover", "GR3 slot name")
		_runner.assert_true(
			InventoryCatalog.description_for_slot("demolish").find("Generic Remover") >= 0,
			"GR3 slot description",
		)
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display("minor_demolish_token", {
			"balance": UpgradeBalanceConfig.new(),
		})
		_runner.assert_eq(display.get("display_name"), "3 Demolish Tokens", "GR3 reward title")
		_runner.assert_true(
			String(display.get("description")).find("demolish") >= 0
			or String(display.get("description")).find("Generic Remover") >= 0
			or String(display.get("description")).find("remover") >= 0,
			"GR3 reward description",
		)
	)


func _run_reclaim_tests() -> void:
	_runner.run_case("placed_generators_and_transformers_are_not_reclaimable", func() -> void:
		var service := BuildingPlacementService.new()
		var generator := PowerSourceScript.new()
		generator.placed_from_inventory = true
		generator.inventory_slot_id = "generator_t1"
		generator.is_fixed_infrastructure = false
		_runner.assert_false(service.is_reclaimable(generator), "GR4 generator not reclaimable")
		var transformer := TransformerScript.new()
		transformer.placed_from_inventory = true
		transformer.inventory_slot_id = "transformer_up"
		transformer.is_fixed_infrastructure = false
		_runner.assert_false(service.is_reclaimable(transformer), "GR4 transformer not reclaimable")
		generator.free()
		transformer.free()
	)


func _run_zone_tests() -> void:
	_runner.run_case("infrastructure_zone_overlays_without_erasing_authored_zone", func() -> void:
		var state := UpgradeState.new()
		var cell := Vector3i(2, 1, 0)
		state.set_zone_tier(cell, 2)
		state.set_infrastructure_zone(7, cell, 1)
		_runner.assert_eq(state.get_base_zone_tier(cell), 2, "GR5 authored zone kept")
		_runner.assert_eq(state.get_zone_tier(cell), 1, "GR5 overlay wins while building exists")
		state.clear_infrastructure_zone(7)
		_runner.assert_eq(state.get_zone_tier(cell), 2, "GR5 authored zone restored after overlay clear")
	)

	_runner.run_case("transformer_and_universal_zone_rules", func() -> void:
		var state := UpgradeState.new()
		var cell := Vector3i(0, 0, 0)
		state.set_infrastructure_zone(3, cell, EnergyTier.TRANSFORMER_ZONE_TIER)
		_runner.assert_eq(state.get_zone_tier(cell), EnergyTier.TRANSFORMER_ZONE_TIER, "GR6 purple transformer zone")
		_runner.assert_true(EnergyTier.is_zone_visual_tier(EnergyTier.TRANSFORMER_ZONE_TIER), "GR6 visual tier")
		_runner.assert_false(EnergyTier.is_valid(EnergyTier.TRANSFORMER_ZONE_TIER), "GR6 not a sink spawn tier")
	)

	_runner.run_case("zone_service_applies_and_clears_owned_overlay", func() -> void:
		var sim := _zone_sim()
		var zones: ZonePlacementService = sim.zone_placement
		var cell := Vector3i(1, 0, 0)
		sim.upgrade_service.state.set_zone_tier(cell, 4)
		_runner.assert_true(zones.apply_infrastructure_zone(11, cell, 3), "GR7 apply cyan generator overlay")
		_runner.assert_eq(zones.get_zone_tier(cell), 3, "GR7 overlay visible")
		_runner.assert_eq(zones.get_base_zone_tier(cell), 4, "GR7 authored orange kept")
		_runner.assert_true(zones.clear_infrastructure_zone(11), "GR7 clear overlay")
		_runner.assert_eq(zones.get_zone_tier(cell), 4, "GR7 authored zone remains")
	)

	_runner.run_case("universal_generator_reports_yellow_zone", func() -> void:
		var generator := PowerSourceScript.new()
		generator.configure_generator_visual(true, 0)
		_runner.assert_eq(
			generator.infrastructure_zone_tier(),
			EnergyTier.UNIVERSAL_ZONE_TIER,
			"GR9 universal yellow zone",
		)
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(1, generator.infrastructure_zone_tier()), "GR9 T1 in yellow")
		_runner.assert_true(EnergyTier.is_sink_zone_compatible(5, generator.infrastructure_zone_tier()), "GR9 T5 in yellow")
		generator.configure_generator_visual(false, 3)
		_runner.assert_eq(generator.infrastructure_zone_tier(), 3, "GR9 dedicated cyan zone")
		generator.free()
	)


func _run_remover_target_tests() -> void:
	_runner.run_case("generic_remover_targets_placed_buildings_not_fixed", func() -> void:
		var demolish := SinkDemolishService.new()
		var sim := {"binding": null, "sinks": null}
		demolish.configure(sim)
		var placed := PowerSourceScript.new()
		placed.placed_from_inventory = true
		placed.inventory_slot_id = "generator_t2"
		placed.is_fixed_infrastructure = false
		_runner.assert_true(demolish.can_demolish(placed), "GR8 placed generator is a target")
		var fixed := PowerSourceScript.new()
		fixed.placed_from_inventory = false
		fixed.inventory_slot_id = "generator_t2"
		fixed.is_fixed_infrastructure = true
		_runner.assert_false(demolish.can_demolish(fixed), "GR8 fixed generator is not a target")
		var transformer := TransformerScript.new()
		transformer.placed_from_inventory = true
		transformer.inventory_slot_id = "transformer_down"
		transformer.is_fixed_infrastructure = false
		_runner.assert_true(demolish.can_demolish(transformer), "GR8 placed transformer is a target")
		placed.free()
		fixed.free()
		transformer.free()
	)


func _zone_sim() -> Dictionary:
	var upgrade_service := UpgradeService.new()
	var zones := ZonePlacementService.new()
	var sim := {
		"upgrade_service": upgrade_service,
		"zone_placement": zones,
		"run_director": null,
		"graph": null,
	}
	upgrade_service.configure(sim)
	zones.configure(sim)
	return sim
