extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RewardGenerator = preload("res://scripts/upgrades/reward_generator.gd")
const RewardContext = preload("res://scripts/upgrades/reward_context.gd")
const RewardWeightConfig = preload("res://scripts/upgrades/reward_weight_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeType = preload("res://scripts/upgrades/upgrade_type.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_eligibility_tests()
	_run_weight_tests()
	_runner.summary("Reward eligibility tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _registry():
	return UpgradeDefaults.build_registry()


func _generator() -> RewardGenerator:
	return RewardGenerator.new()


func _base_context() -> RewardContext:
	var context := RewardContext.new()
	context.spawnable_tiers = [1, 2]
	context.owned_producible_tiers = [1]
	context.relevant_tiers = [1, 2]
	context.infrastructure_available = true
	context.weighted_demand_by_tier = {1: 1.0, 2: 1.0}
	return context


func _run_eligibility_tests() -> void:
	_runner.run_case("production_upgrade_requires_generator_capability", func() -> void:
		var gen := _generator()
		var registry = _registry()
		var context := _base_context()
		context.owned_producible_tiers = [1]
		_runner.assert_true(
			gen._upgrade_allowed(registry.get_definition("minor_tier_production_t1"), context),
			"RE1 green production eligible with green generator",
		)
		_runner.assert_false(
			gen._upgrade_allowed(registry.get_definition("minor_tier_production_t2"), context),
			"RE1 blue production excluded without blue generator",
		)
		context.owned_producible_tiers = [1, 2]
		_runner.assert_true(
			gen._upgrade_allowed(registry.get_definition("minor_tier_production_t2"), context),
			"RE1 blue production eligible once blue generator exists",
		)
	)

	_runner.run_case("universal_generator_unlocks_all_production_colours", func() -> void:
		var gen := _generator()
		var registry = _registry()
		var context := _base_context()
		context.spawnable_tiers = [1, 2, 3]
		context.owned_producible_tiers = EnergyTier.all_tiers()
		context.has_universal_generator = true
		_runner.assert_true(
			gen._upgrade_allowed(registry.get_definition("minor_tier_production_t3"), context),
			"RE2 cyan production eligible with universal generator",
		)
	)

	_runner.run_case("duration_upgrade_requires_spawnable_sink_colour", func() -> void:
		var gen := _generator()
		var registry = _registry()
		var context := _base_context()
		context.spawnable_tiers = [1]
		_runner.assert_true(
			gen._upgrade_allowed(registry.get_definition("minor_tier_duration_t1"), context),
			"RE3 green duration eligible when green sinks exist",
		)
		_runner.assert_false(
			gen._upgrade_allowed(registry.get_definition("minor_tier_duration_t2"), context),
			"RE3 blue duration excluded when blue sinks cannot spawn",
		)
	)

	_runner.run_case("from_sim_excludes_duration_for_unspawnable_sinks", func() -> void:
		var director = RunDirector.new()
		var config = RunConfig.new()
		var phase = SpawnPhaseConfig.new()
		phase.tier_1_weight = 1.0
		config.phases.append(phase)
		director.config = config
		var sim := {
			"run_director": director,
			"sinks": null,
			"generators": null,
			"transformers": null,
			"graph": null,
			"upgrade_service": null,
		}
		var context = RewardContext.from_sim(sim, _registry(), UpgradeState.new(), null)
		var gen := _generator()
		var registry = _registry()
		_runner.assert_true(
			gen._upgrade_allowed(registry.get_definition("minor_tier_duration_t1"), context),
			"RE3b green duration from sim spawn weights",
		)
		_runner.assert_false(
			gen._upgrade_allowed(registry.get_definition("minor_tier_duration_t3"), context),
			"RE3b cyan duration excluded from sim spawn weights",
		)
	)

	_runner.run_case("infrastructure_speed_excluded_without_transformers_or_power_lines", func() -> void:
		var gen := _generator()
		var registry = _registry()
		var context := _base_context()
		context.infrastructure_available = false
		context.strict_reward_pool = true
		_runner.assert_false(
			gen._upgrade_allowed(registry.get_definition("minor_tier_packet_speed_t1"), context),
			"RE4 packet speed excluded when infrastructure cannot appear",
		)
		context.infrastructure_available = true
		_runner.assert_true(
			gen._upgrade_allowed(registry.get_definition("minor_tier_packet_speed_t1"), context),
			"RE4 packet speed eligible when infrastructure is available",
		)
	)

	_runner.run_case("from_sim_treats_reward_pool_transformers_as_available", func() -> void:
		var director = RunDirector.new()
		var config = RunConfig.new()
		config.starting_power_line_count = 0
		director.config = config
		var sim := {
			"run_director": director,
			"sinks": null,
			"generators": null,
			"transformers": null,
			"graph": null,
			"upgrade_service": null,
		}
		var inventory := UpgradeInventory.new()
		var context = RewardContext.from_sim(sim, _registry(), UpgradeState.new(), inventory)
		context.allowed_upgrade_ids = [&"minor_transformer_pair", &"minor_tier_packet_speed_t1"]
		context.strict_reward_pool = true
		context._fill_infrastructure_available(sim, inventory)
		_runner.assert_true(context.infrastructure_available, "RE4b transformer reward keeps infrastructure available")
		var gen := _generator()
		context.spawnable_tiers = [1]
		_runner.assert_true(
			gen._upgrade_allowed(_registry().get_definition("minor_tier_packet_speed_t1"), context),
			"RE4b packet speed stays eligible because transformers can be obtained",
		)
	)

	_runner.run_case("from_sim_excludes_infra_speed_when_level_cannot_use_it", func() -> void:
		var director = RunDirector.new()
		var config = RunConfig.new()
		config.starting_power_line_count = 0
		director.config = config
		var sim := {
			"run_director": director,
			"sinks": null,
			"generators": null,
			"transformers": null,
			"graph": null,
			"upgrade_service": null,
		}
		var inventory := UpgradeInventory.new()
		var context = RewardContext.from_sim(sim, _registry(), UpgradeState.new(), inventory)
		context.allowed_upgrade_ids = [&"minor_tier_production_t1", &"minor_tier_packet_speed_t1"]
		context.strict_reward_pool = true
		context._fill_infrastructure_available(sim, inventory)
		_runner.assert_false(context.infrastructure_available, "RE4c no transformers or power lines in the level")
		var gen := _generator()
		context.spawnable_tiers = [1]
		_runner.assert_false(
			gen._upgrade_allowed(_registry().get_definition("minor_tier_packet_speed_t1"), context),
			"RE4c packet speed excluded for a wire-only level",
		)
	)

	_runner.run_case("inventory_generator_tokens_count_as_producible", func() -> void:
		var director = RunDirector.new()
		director.config = RunConfig.new()
		var inventory := UpgradeInventory.new()
		inventory.grant_generator_token(2, 1)
		var sim := {
			"run_director": director,
			"sinks": null,
			"generators": null,
			"transformers": null,
			"graph": null,
			"upgrade_service": null,
		}
		var context = RewardContext.from_sim(sim, _registry(), UpgradeState.new(), inventory)
		_runner.assert_true(context.owned_producible_tiers.has(2), "RE1c unplaced blue token is producible")
	)


func _run_weight_tests() -> void:
	_runner.run_case("power_line_weight_drops_at_inventory_threshold", func() -> void:
		var context := _base_context()
		context.inventory_power_line_count = 4
		_runner.assert_eq(
			context.selection_weight_multiplier_for_id("minor_power_line_bundle"),
			1.0,
			"RE5 power lines stay normal below 5",
		)
		context.inventory_power_line_count = 5
		_runner.assert_eq(
			context.selection_weight_multiplier_for_id("minor_power_line_bundle"),
			0.25,
			"RE5 power lines discouraged at 5",
		)
		_runner.assert_true(
			_generator()._upgrade_allowed(
				_registry().get_definition("minor_power_line_bundle"),
				context,
			),
			"RE5 power line reward remains eligible",
		)
	)

	_runner.run_case("wire_weight_drops_at_inventory_threshold", func() -> void:
		var context := _base_context()
		context.inventory_wire_length = 29
		_runner.assert_eq(
			context.selection_weight_multiplier_for_id("minor_standard_wire_bundle"),
			1.0,
			"RE6 wires stay normal below 30",
		)
		context.inventory_wire_length = 30
		_runner.assert_eq(
			context.selection_weight_multiplier_for_id("minor_standard_wire_bundle"),
			0.25,
			"RE6 wires discouraged at 30",
		)
		_runner.assert_true(
			_generator()._upgrade_allowed(
				_registry().get_definition("minor_standard_wire_bundle"),
				context,
			),
			"RE6 wire reward remains eligible",
		)
	)

	_runner.run_case("thresholds_come_from_game_balance", func() -> void:
		var balance: GameBalance = GameBalance.load_default()
		_runner.assert_eq(balance.inventory_power_line_discourage_threshold, 5, "RE5b power line threshold")
		_runner.assert_eq(balance.inventory_wire_discourage_threshold, 30, "RE6b wire threshold")
		_runner.assert_eq(balance.inventory_surplus_weight_multiplier, 0.25, "RE5b surplus weight")
		var weights := RewardWeightConfig.new()
		balance.apply_to_reward_weights(weights)
		_runner.assert_eq(weights.inventory_power_line_discourage_threshold, 5, "RE5b weights copy threshold")
		_runner.assert_eq(weights.inventory_wire_discourage_threshold, 30, "RE6b weights copy wire threshold")
	)

	_runner.run_case("generation_still_succeeds_when_stat_categories_are_filtered", func() -> void:
		var gen := _generator()
		var registry = _registry()
		var context := RewardContext.new()
		context.spawnable_tiers = [1]
		context.owned_producible_tiers = []
		context.infrastructure_available = false
		context.relevant_tiers = [1]
		context.weighted_demand_by_tier = {1: 1.0}
		var set = gen.generate_candidates(
			"re:filtered",
			RewardType.Type.MINOR,
			registry,
			context,
			UpgradeState.new(),
			RewardWeightConfig.new(),
			0,
		)
		_runner.assert_eq(set.candidate_upgrade_ids.size(), 3, "RE7 still offers three choices")
		for upgrade_id in set.candidate_upgrade_ids:
			var def = registry.get_definition(String(upgrade_id))
			_runner.assert_not_null(def, "RE7 known upgrade %s" % upgrade_id)
			_runner.assert_false(
				def.effect_type == UpgradeType.EffectType.TIER_PRODUCTION_SPEED,
				"RE7 no production without a generator",
			)
			_runner.assert_false(
				def.effect_type == UpgradeType.EffectType.TIER_PACKET_SPEED,
				"RE7 no infrastructure speed without transformers or power lines",
			)
	)

	_runner.run_case("discouraged_inventory_rewards_can_still_be_selected", func() -> void:
		var gen := _generator()
		var registry = _registry()
		var context := _base_context()
		context.inventory_wire_length = 30
		context.inventory_power_line_count = 5
		var seen_wire := false
		var seen_line := false
		for generation in range(120):
			var set = gen.generate_candidates(
				"re:surplus-%d" % generation,
				RewardType.Type.MINOR,
				registry,
				context,
				UpgradeState.new(),
				RewardWeightConfig.new(),
				generation,
			)
			for upgrade_id in set.candidate_upgrade_ids:
				if String(upgrade_id) == "minor_standard_wire_bundle":
					seen_wire = true
				if String(upgrade_id) == "minor_power_line_bundle":
					seen_line = true
		_runner.assert_true(seen_wire, "RE7b wire reward still appears at surplus")
		_runner.assert_true(seen_line, "RE7b power line reward still appears at surplus")
	)
