extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SupplyTierReachability = preload("res://scripts/sim/transformer/supply_tier_reachability.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const GeneratorRegistry = preload("res://scripts/sim/generator/generator_registry.gd")
const TransformerRegistry = preload("res://scripts/sim/transformer/transformer_registry.gd")
const TransformerRules = preload("res://scripts/sim/transformer/transformer_rules.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const SinkSpawnSystem = preload("res://scripts/run/sink_spawn_system.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_reachability_tests()
	_runner.summary("Supply tier reachability tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _sources(
	tokens: Array = [0, 0, 0, 0, 0],
	universal: int = 0,
	step_up: int = 0,
	step_down: int = 0,
	placed: Array = [],
) -> Dictionary:
	return {
		"tokens": tokens,
		"universal": universal,
		"step_up": step_up,
		"step_down": step_down,
		"placed": placed,
	}


func _run_reachability_tests() -> void:
	_runner.run_case("direct_matching_generator_supplies_tier", func() -> void:
		var sources: Dictionary = _sources([1, 0, 0, 0, 0])
		_runner.assert_true(SupplyTierReachability.can_supply_tier(1, sources), "STR1 t1 direct")
		_runner.assert_false(SupplyTierReachability.can_supply_tier(2, sources), "STR1 t2 blocked")
		_runner.assert_eq(SupplyTierReachability.min_conversion_steps(1, sources), 0, "STR1 zero hops")
	)

	_runner.run_case("one_hop_step_up_permits_next_tier", func() -> void:
		var sources: Dictionary = _sources([1, 0, 0, 0, 0], 0, 1, 0)
		_runner.assert_true(SupplyTierReachability.can_supply_tier(2, sources), "STR2 t2 one hop")
		_runner.assert_eq(SupplyTierReachability.min_conversion_steps(2, sources), 1, "STR2 one hop")
		_runner.assert_false(SupplyTierReachability.can_supply_tier(3, sources), "STR2 t3 needs two hops")
	)

	_runner.run_case("multi_hop_step_up_requires_enough_capacity", func() -> void:
		var one: Dictionary = _sources([1, 0, 0, 0, 0], 0, 1, 0)
		var two: Dictionary = _sources([1, 0, 0, 0, 0], 0, 2, 0)
		_runner.assert_false(SupplyTierReachability.can_supply_tier(3, one), "STR3 insufficient")
		_runner.assert_true(SupplyTierReachability.can_supply_tier(3, two), "STR3 two hops")
		_runner.assert_eq(SupplyTierReachability.min_conversion_steps(3, two), 2, "STR3 hop count")
	)

	_runner.run_case("down_conversion_uses_step_down_capacity", func() -> void:
		var sources: Dictionary = _sources([0, 0, 1, 0, 0], 0, 0, 2)
		_runner.assert_true(SupplyTierReachability.can_supply_tier(1, sources), "STR4 down to t1")
		_runner.assert_eq(SupplyTierReachability.min_conversion_steps(1, sources), 2, "STR4 two down hops")
		var short: Dictionary = _sources([0, 0, 1, 0, 0], 0, 0, 1)
		_runner.assert_false(SupplyTierReachability.can_supply_tier(1, short), "STR4 one down is not enough")
	)

	_runner.run_case("universal_generator_supplies_every_tier", func() -> void:
		var sources: Dictionary = _sources([0, 0, 0, 0, 0], 1, 0, 0)
		for tier in EnergyTier.all_tiers():
			_runner.assert_true(
				SupplyTierReachability.can_supply_tier(tier, sources),
				"STR5 universal t%d" % tier,
			)
			_runner.assert_eq(SupplyTierReachability.min_conversion_steps(tier, sources), 0, "STR5 hops t%d" % tier)
	)

	_runner.run_case("no_conversion_without_transformers", func() -> void:
		var sources: Dictionary = _sources([0, 1, 0, 0, 0])
		_runner.assert_true(SupplyTierReachability.can_supply_tier(2, sources), "STR6 direct t2")
		_runner.assert_false(SupplyTierReachability.can_supply_tier(1, sources), "STR6 no down")
		_runner.assert_false(SupplyTierReachability.can_supply_tier(3, sources), "STR6 no up")
	)

	_runner.run_case("collect_from_sim_counts_inventory_and_placed", func() -> void:
		var generators := GeneratorRegistry.new()
		generators.register_generator(1, [1] as Array[int], true, 1, false, 1)
		var transformers := TransformerRegistry.new()
		transformers.register_generic_transformer(2, TransformerRules.Direction.STEP_UP)
		var inventory := UpgradeInventory.new()
		inventory.generic_step_up_tokens = 1
		var upgrade_service := {"inventory": inventory}
		var sim := {
			"generators": generators,
			"transformers": transformers,
			"upgrade_service": upgrade_service,
		}
		var sources: Dictionary = SupplyTierReachability.collect_from_sim(sim)
		_runner.assert_true(SupplyTierReachability.has_any_supply(sources), "STR7 has supply")
		_runner.assert_true(SupplyTierReachability.can_supply_tier(3, sources), "STR7 placed plus token is two hops")
	)

	_runner.run_case("spawn_select_tier_uses_conversion_reach", func() -> void:
		var generators := GeneratorRegistry.new()
		generators.register_generator(1, [1] as Array[int], true, 1, false, 1)
		var spawn := SinkSpawnSystem.new()
		spawn.configure({"generators": generators, "sinks": _SinkStub.new()}, RunDefaults.mvp_config())
		var phase := SpawnPhaseConfig.new()
		phase.tier_1_weight = 0.0
		phase.tier_3_weight = 1.0
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		_runner.assert_eq(spawn.select_tier(phase, rng), 1, "STR8 falls back to reachable t1")
		var inventory := UpgradeInventory.new()
		inventory.generic_step_up_tokens = 2
		spawn.configure(
			{
				"generators": generators,
				"sinks": _SinkStub.new(),
				"upgrade_service": {"inventory": inventory},
			},
			RunDefaults.mvp_config(),
		)
		_runner.assert_eq(spawn.select_tier(phase, rng), 3, "STR8 t3 spawnable with two step-ups")
	)


class _SinkStub:
	func get_all_sink_node_ids() -> Array[int]:
		return []
