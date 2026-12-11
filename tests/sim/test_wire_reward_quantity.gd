extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeApplicationService = preload("res://scripts/upgrades/upgrade_application_service.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const UpgradeService = preload("res://scripts/upgrades/upgrade_service.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const RewardCandidateSet = preload("res://scripts/upgrades/reward_candidate_set.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_wire_reward_tests()
	_runner.summary("Wire reward quantity tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _wire_service_harness() -> Dictionary:
	var sim = ProgressionSimStub.new()
	sim.graph = GridGraph.new()
	sim.sinks = SinkSystem.new()
	var service = UpgradeService.new()
	service.configure(sim)
	service.registry = UpgradeDefaults.build_registry()
	return {"sim": sim, "service": service}


func _run_wire_reward_tests() -> void:
	_runner.run_case("balance_config_grants_five", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		_runner.assert_eq(balance.standard_wire_bundle_amount, 10, "WRQ1 bundle amount is 10")
	)

	_runner.run_case("application_service_returns_five", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		inventory.standard_wire_length = 10
		var modifiers = UpgradeModifiers.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var def = registry.get_definition("minor_standard_wire_bundle")
		var result: Dictionary = app.apply(def.upgrade_id)
		_runner.assert_true(result.get("ok", false), "WRQ2 reward applies")
		_runner.assert_eq(inventory.standard_wire_length, 20, "WRQ2 adds exactly ten wires")
	)

	_runner.run_case("resolved_reward_grants_five_wires", func() -> void:
		var ctx = _wire_service_harness()
		var service: UpgradeService = ctx.service
		service.balance.standard_wire_bundle_amount = 10
		service.inventory.standard_wire_length = 10
		var set := RewardCandidateSet.new()
		set.milestone_key = "test:wire"
		set.candidate_upgrade_ids = ["minor_standard_wire_bundle"]
		service.candidate_sets_by_milestone_key["test:wire"] = set
		var result = service.apply_selected_reward(
			"minor_standard_wire_bundle",
			{"milestone_key": "test:wire", "reward_type": RewardType.Type.MINOR},
		)
		_runner.assert_true(result.get("ok", false), "WRQ3 reward applies")
		_runner.assert_eq(service.inventory.standard_wire_length, 20, "WRQ3 adds exactly ten wires")
	)

	_runner.run_case("wire_bundle_description_mentions_five", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display(
			"minor_standard_wire_bundle",
			{"balance": balance},
		)
		var text := "%s %s" % [display.get("display_name", ""), display.get("description", "")]
		_runner.assert_true(String(text).contains("10"), "WRQ4 display mentions 10")
	)

	_runner.run_case("infrastructure_efficiency_minor_does_not_grant_wires", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		inventory.standard_wire_length = 10
		var modifiers = UpgradeModifiers.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var speed_result: Dictionary = app.apply("minor_tier_packet_speed_t1")
		_runner.assert_true(speed_result.get("ok", false), "WRQ5 infrastructure efficiency applies")
		_runner.assert_eq(inventory.standard_wire_length, 10, "WRQ5 infrastructure efficiency grants no wires")
		_runner.assert_eq(state.get_tier_packet_speed_level(1), 1, "WRQ5 infrastructure efficiency stat still increments")
		var display: Dictionary = registry.get_display(
			"minor_tier_packet_speed_t1",
			{"balance": balance},
		)
		_runner.assert_eq(display.get("display_name"), "Infrastructure Efficiency", "WRQ5 uses infrastructure title")
		_runner.assert_true(String(display.get("description", "")).contains("Infrastructure Efficiency +15%"), "WRQ5 describes efficiency")
		_runner.assert_false(String(display.get("description", "")).contains("Wires"), "WRQ5 description has no wire grant")
	)
