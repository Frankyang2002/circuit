extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProductionTimingConfig = preload("res://scripts/sim/generator/production_timing_config.gd")
const PacketMovementConfig = preload("res://scripts/sim/packet/packet_movement_config.gd")
const SinkPoweredDurationConfig = preload("res://scripts/sim/sink/sink_powered_duration_config.gd")
const PowerScoreConfig = preload("res://scripts/balance/power_score_config.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeApplicationService = preload("res://scripts/upgrades/upgrade_application_service.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const UpgradeIcons = preload("res://scripts/visual/upgrade_icons.gd")
const UpgradeRewardCatalog = preload("res://scripts/ui/rewards/upgrade_reward_catalog.gd")
const ScoreThroughputTracker = preload("res://scripts/run/score_throughput_tracker.gd")
const EdgeOccupancy = preload("res://scripts/sim/packet/edge_occupancy.gd")
const RewardGenerator = preload("res://scripts/upgrades/reward_generator.gd")
const RewardContext = preload("res://scripts/upgrades/reward_context.gd")
const RewardWeightConfig = preload("res://scripts/upgrades/reward_weight_config.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const UpgradeType = preload("res://scripts/upgrades/upgrade_type.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const DailyChallengeGenerator = preload("res://scripts/run/daily_challenge_generator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_tier_balance_tests()
	_run_upgrade_isolation_tests()
	_run_stacking_tests()
	_run_overtake_tests()
	_run_wire_and_icon_tests()
	_run_throughput_tests()
	_run_major_reward_and_seed_tests()
	_runner.summary("Tier balance and global upgrades")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _approx(actual: float, expected: float, eps: float = 0.0001) -> bool:
	return absf(actual - expected) <= eps


func _modifiers_at(production: int = 0, duration: int = 0, transport: int = 0):
	var state = UpgradeState.new()
	state.global_production_speed_level = production
	state.global_duration_level = duration
	state.global_packet_speed_level = transport
	var balance = UpgradeBalanceConfig.new()
	var modifiers = UpgradeModifiers.new()
	modifiers.configure(state, balance, null)
	return modifiers


func _run_tier_balance_tests() -> void:
	_runner.run_case("production_time_multipliers", func() -> void:
		var expected: Array[float] = [1.0, 1.2, 1.4, 1.7, 2.0]
		var durations: Array[float] = [2.0, 2.4, 2.8, 3.4, 4.0]
		for tier in EnergyTier.all_tiers():
			_runner.assert_true(
				_approx(ProductionTimingConfig.production_time_multiplier(tier), expected[tier - 1]),
				"TB1 T%d production multiplier" % tier,
			)
			_runner.assert_true(
				_approx(ProductionTimingConfig.base_duration_for_tier(tier), durations[tier - 1]),
				"TB1 T%d production duration" % tier,
			)
	)

	_runner.run_case("packet_speed_multipliers", func() -> void:
		var expected: Array[float] = [1.0, 1.2, 1.5, 2.0, 2.5]
		var speeds: Array[float] = [3.0, 3.6, 4.5, 6.0, 7.5]
		for tier in EnergyTier.all_tiers():
			_runner.assert_true(
				_approx(PacketMovementConfig.packet_speed_multiplier(tier), expected[tier - 1]),
				"TB2 T%d packet speed multiplier" % tier,
			)
			_runner.assert_true(
				_approx(PacketMovementConfig.base_speed_cells_per_second(tier), speeds[tier - 1]),
				"TB2 T%d packet speed" % tier,
			)
	)

	_runner.run_case("sink_powered_durations", func() -> void:
		var expected: Array[float] = [10.0, 12.0, 14.0, 16.0, 18.0]
		for tier in EnergyTier.all_tiers():
			_runner.assert_true(
				_approx(SinkPoweredDurationConfig.base_duration_for_tier(tier), expected[tier - 1]),
				"TB3 T%d sink duration" % tier,
			)
	)

	_runner.run_case("score_per_packet", func() -> void:
		var config = PowerScoreConfig.new()
		var expected: Array[int] = [1, 2, 4, 7, 10]
		for tier in EnergyTier.all_tiers():
			_runner.assert_eq(
				config.get_score_value_for_tier(tier),
				expected[tier - 1],
				"TB4 T%d score" % tier,
			)
	)


func _run_upgrade_isolation_tests() -> void:
	_runner.run_case("production_upgrade_affects_production_and_duration_only", func() -> void:
		var base = _modifiers_at()
		var upgraded = _modifiers_at(1, 0, 0)
		_runner.assert_true(
			upgraded.get_production_duration(1, 1, false) < base.get_production_duration(1, 1, false),
			"TB5 production speeds generators",
		)
		_runner.assert_true(
			upgraded.get_powered_duration_for_tier(1) < base.get_powered_duration_for_tier(1),
			"TB5 production shortens sink duration",
		)
		_runner.assert_true(
			_approx(upgraded.get_effective_packet_speed(1), base.get_effective_packet_speed(1)),
			"TB5 production does not change packet speed",
		)
		_runner.assert_true(
			_approx(
				upgraded.get_transformer_processing_duration(1, 1),
				base.get_transformer_processing_duration(1, 1),
			),
			"TB5 production does not change transformer speed",
		)
		_runner.assert_true(
			_approx(upgraded.get_packet_score_multiplier(), 1.0),
			"TB5 production does not change score",
		)
	)

	_runner.run_case("duration_upgrade_affects_duration_and_score_only", func() -> void:
		var base = _modifiers_at()
		var upgraded = _modifiers_at(0, 1, 0)
		_runner.assert_true(
			upgraded.get_powered_duration_for_tier(3) > base.get_powered_duration_for_tier(3),
			"TB6 duration lengthens sink time",
		)
		_runner.assert_true(
			upgraded.get_packet_score_multiplier() > 1.0,
			"TB6 duration increases score",
		)
		_runner.assert_eq(upgraded.get_score_for_tier(5, 10), 12, "TB6 T5 score 10*1.15")
		_runner.assert_true(
			_approx(upgraded.get_production_duration(2, 1, false), base.get_production_duration(2, 1, false)),
			"TB6 duration does not change production",
		)
		_runner.assert_true(
			_approx(upgraded.get_effective_packet_speed(4), base.get_effective_packet_speed(4)),
			"TB6 duration does not change packet speed",
		)
		_runner.assert_true(
			_approx(
				upgraded.get_transformer_processing_duration(2, 1),
				base.get_transformer_processing_duration(2, 1),
			),
			"TB6 duration does not change transformer speed",
		)
	)

	_runner.run_case("transport_upgrade_affects_packet_transformer_and_duration", func() -> void:
		var base = _modifiers_at()
		var upgraded = _modifiers_at(0, 0, 1)
		_runner.assert_true(
			upgraded.get_effective_packet_speed(1) > base.get_effective_packet_speed(1),
			"TB7 transport speeds packets",
		)
		_runner.assert_true(
			upgraded.get_transformer_processing_duration(1, 1)
			< base.get_transformer_processing_duration(1, 1),
			"TB7 transport speeds transformers",
		)
		_runner.assert_true(
			upgraded.get_powered_duration_for_tier(1) < base.get_powered_duration_for_tier(1),
			"TB7 transport shortens sink duration",
		)
		_runner.assert_true(
			_approx(upgraded.get_production_duration(1, 1, false), base.get_production_duration(1, 1, false)),
			"TB7 transport does not change production",
		)
		_runner.assert_true(
			_approx(upgraded.get_packet_score_multiplier(), 1.0),
			"TB7 transport does not change score",
		)
	)

	_runner.run_case("green_production_upgrade_is_tier_specific", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		var modifiers = UpgradeModifiers.new()
		var balance := UpgradeBalanceConfig.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var result: Dictionary = app.apply("minor_tier_production_t1")
		_runner.assert_true(result.get("ok", false), "TB-TIER apply green production")
		var base = _modifiers_at()
		_runner.assert_true(
			modifiers.get_production_duration(1, 1, false) < base.get_production_duration(1, 1, false),
			"TB-TIER green production faster",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(
					modifiers.get_production_duration(other_tier, 1, false),
					base.get_production_duration(other_tier, 1, false),
				),
				"TB-TIER green production does not change T%d" % other_tier,
			)
		_runner.assert_true(
			_approx(
				modifiers.get_production_duration(1, 1, true),
				base.get_production_duration(1, 1, true) / (1.0 + balance.global_production_speed_bonus_per_level),
			),
			"TB-TIER universal green job is faster",
		)
		_runner.assert_true(
			_approx(
				modifiers.get_production_duration(1, 1, false),
				modifiers.get_production_duration(1, 1, true) * 2.0,
			),
			"TB-TIER universal green job is 2x colour generator speed",
		)
		_runner.assert_true(
			_approx(modifiers.get_production_duration(2, 1, true), base.get_production_duration(2, 1, true)),
			"TB-TIER universal blue job unchanged",
		)
		_runner.assert_true(
			modifiers.get_powered_duration_for_tier(1) < base.get_powered_duration_for_tier(1),
			"TB-TIER green production shortens green duration",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(
					modifiers.get_powered_duration_for_tier(other_tier),
					base.get_powered_duration_for_tier(other_tier),
				),
				"TB-TIER green production does not shorten T%d duration" % other_tier,
			)
	)

	_runner.run_case("blue_production_upgrade_does_not_modify_green", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		var modifiers = UpgradeModifiers.new()
		var balance := UpgradeBalanceConfig.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var result: Dictionary = app.apply("minor_tier_production_t2")
		_runner.assert_true(result.get("ok", false), "TB-TIER apply blue production")
		var base = _modifiers_at()
		_runner.assert_true(
			modifiers.get_production_duration(2, 1, false) < base.get_production_duration(2, 1, false),
			"TB-TIER blue production faster",
		)
		_runner.assert_true(
			_approx(modifiers.get_production_duration(1, 1, false), base.get_production_duration(1, 1, false)),
			"TB-TIER blue production does not change green",
		)
		_runner.assert_true(
			_approx(modifiers.get_effective_packet_speed(1), base.get_effective_packet_speed(1)),
			"TB-TIER blue production does not change green packets",
		)
		_runner.assert_true(
			_approx(modifiers.get_powered_duration_for_tier(1), base.get_powered_duration_for_tier(1)),
			"TB-TIER blue production does not change green duration",
		)
		_runner.assert_true(
			_approx(modifiers.get_production_duration(1, 1, true), base.get_production_duration(1, 1, true)),
			"TB-TIER universal green job unchanged by blue",
		)
	)

	_runner.run_case("green_and_blue_levels_offer_both_colour_minors", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var context = RewardContext.new()
		context.spawnable_tiers = [1, 2]
		context.owned_producible_tiers = [1, 2]
		context.relevant_tiers = [1, 2]
		context.weighted_demand_by_tier = {1: 1.0, 2: 1.0}
		var gen = RewardGenerator.new()
		var seen: Dictionary = {}
		for generation in range(72):
			var set = gen.generate_candidates(
				"tier-minors",
				RewardType.Type.MINOR,
				registry,
				context,
				UpgradeState.new(),
				RewardWeightConfig.new(),
				generation,
			)
			for upgrade_id in set.candidate_upgrade_ids:
				seen[String(upgrade_id)] = true
		_runner.assert_true(seen.has("minor_tier_production_t1") or seen.has("minor_tier_packet_speed_t1") or seen.has("minor_tier_duration_t1"), "TB-POOL green minor appears")
		_runner.assert_true(seen.has("minor_tier_production_t2") or seen.has("minor_tier_packet_speed_t2") or seen.has("minor_tier_duration_t2"), "TB-POOL blue minor appears")
		_runner.assert_false(seen.has("minor_global_production"), "TB-POOL no global production")
		_runner.assert_false(seen.has("minor_global_duration"), "TB-POOL no global duration")
		_runner.assert_false(seen.has("minor_global_transport"), "TB-POOL no global transport")
		_runner.assert_true(gen._upgrade_allowed(registry.get_definition("minor_tier_production_t1"), context), "TB-POOL green production eligible")
		_runner.assert_true(gen._upgrade_allowed(registry.get_definition("minor_tier_production_t2"), context), "TB-POOL blue production eligible")
	)

	_runner.run_case("green_duration_and_speed_stay_tier_specific", func() -> void:
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		var modifiers = UpgradeModifiers.new()
		app.configure(registry, state, inventory, UpgradeBalanceConfig.new(), modifiers, null)
		var base = _modifiers_at()
		_runner.assert_true(app.apply("minor_tier_duration_t1").get("ok", false), "TB-TIER apply green duration")
		_runner.assert_true(
			modifiers.get_powered_duration_for_tier(1) > base.get_powered_duration_for_tier(1),
			"TB-TIER green duration longer",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(
					modifiers.get_powered_duration_for_tier(other_tier),
					base.get_powered_duration_for_tier(other_tier),
				),
				"TB-TIER green duration does not change T%d" % other_tier,
			)
		_runner.assert_true(app.apply("minor_tier_packet_speed_t1").get("ok", false), "TB-TIER apply green speed")
		_runner.assert_true(
			modifiers.get_effective_packet_speed(1) > base.get_effective_packet_speed(1),
			"TB-TIER green packets faster",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(modifiers.get_effective_packet_speed(other_tier), base.get_effective_packet_speed(other_tier)),
				"TB-TIER green speed does not change T%d" % other_tier,
			)
		_runner.assert_true(
			modifiers.get_transformer_processing_duration(1, 1) < base.get_transformer_processing_duration(1, 1),
			"TB-TIER green transport speeds green transformers",
		)
		_runner.assert_true(
			_approx(
				modifiers.get_transformer_processing_duration(1, 1),
				base.get_transformer_processing_duration(1, 1) / 1.15,
			),
			"TB-TIER green infrastructure efficiency applies once to transformers",
		)
		_runner.assert_true(
			_approx(modifiers.get_infrastructure_efficiency(1), 1.15),
			"TB-TIER green infrastructure efficiency is 1.15",
		)
		_runner.assert_true(
			_approx(modifiers.get_power_line_load_duration(1), base.get_power_line_load_duration(1) / 1.15),
			"TB-TIER green power-line load is faster",
		)
		_runner.assert_true(
			_approx(modifiers.get_power_line_unload_duration(1), base.get_power_line_unload_duration(1) / 1.15),
			"TB-TIER green power-line unload is faster",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(
					modifiers.get_transformer_processing_duration(other_tier, 1),
					base.get_transformer_processing_duration(other_tier, 1),
				),
				"TB-TIER green transport does not change T%d transformers" % other_tier,
			)
			_runner.assert_true(
				_approx(modifiers.get_infrastructure_efficiency(other_tier), 1.0),
				"TB-TIER green infrastructure efficiency does not change T%d" % other_tier,
			)
			_runner.assert_true(
				_approx(
					modifiers.get_power_line_load_duration(other_tier),
					base.get_power_line_load_duration(other_tier),
				),
				"TB-TIER green power-line load does not change T%d" % other_tier,
			)
		_runner.assert_true(
			_approx(
				modifiers.get_powered_duration_for_tier(1),
				base.get_powered_duration_for_tier(1) * 1.15 * 0.90,
			),
			"TB-TIER green duration then infrastructure applies +15% and -10%",
		)
		for other_tier in [2, 3, 4, 5]:
			_runner.assert_true(
				_approx(
					modifiers.get_powered_duration_for_tier(other_tier),
					base.get_powered_duration_for_tier(other_tier),
				),
				"TB-TIER green transport does not change T%d duration" % other_tier,
			)
	)

	_runner.run_case("green_and_blue_run_exposes_both_sink_tier_rewards", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var director = load("res://scripts/run/run_director.gd").new()
		var config = load("res://scripts/run/run_config.gd").new()
		var phase = load("res://scripts/run/spawn_phase_config.gd").new()
		phase.tier_1_weight = 1.0
		phase.tier_2_weight = 1.0
		config.phases.append(phase)
		director.config = config
		var sim = {
			"run_director": director,
			"sinks": null,
			"generators": null,
			"transformers": null,
			"upgrade_service": null,
		}
		var context = RewardContext.from_sim(sim, registry, UpgradeState.new(), null)
		_runner.assert_true(context.spawnable_tiers.has(1), "TB-SINK green spawnable")
		_runner.assert_true(context.spawnable_tiers.has(2), "TB-SINK blue spawnable")
		_runner.assert_false(context.spawnable_tiers.has(3), "TB-SINK cyan not in run")
		var gen = RewardGenerator.new()
		var green_def = registry.get_definition("minor_tier_duration_t1")
		var blue_def = registry.get_definition("minor_tier_duration_t2")
		var cyan_def = registry.get_definition("minor_tier_duration_t3")
		_runner.assert_true(gen._upgrade_allowed(green_def, context), "TB-SINK green duration eligible")
		_runner.assert_true(gen._upgrade_allowed(blue_def, context), "TB-SINK blue duration eligible")
		_runner.assert_false(gen._upgrade_allowed(cyan_def, context), "TB-SINK cyan duration excluded")
		var maxed_state = UpgradeState.new()
		for _i in range(5):
			maxed_state.increment_tier_duration(1)
		context._fill_maxed(registry, maxed_state)
		_runner.assert_false(context.maxed_upgrade_ids.has("minor_tier_duration_t1"), "TB-SINK green duration stays eligible")
		_runner.assert_false(context.maxed_upgrade_ids.has("minor_tier_duration_t2"), "TB-SINK blue still open")
		_runner.assert_true(green_def.repeatable, "TB-SINK green duration repeatable")
		_runner.assert_eq(green_def.max_level, 0, "TB-SINK green duration unlimited")
	)

	_runner.run_case("repeatable_stat_upgrades_never_exhaust", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		var balance = UpgradeBalanceConfig.new()
		var modifiers = UpgradeModifiers.new()
		modifiers.configure(state, balance, null)
		var app = UpgradeApplicationService.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var production_def = registry.get_definition("minor_tier_production_t1")
		var duration_def = registry.get_definition("minor_tier_duration_t1")
		var speed_def = registry.get_definition("minor_tier_packet_speed_t1")
		_runner.assert_true(production_def.repeatable and production_def.max_level == 0, "TB-INF production unlimited")
		_runner.assert_true(duration_def.repeatable and duration_def.max_level == 0, "TB-INF duration unlimited")
		_runner.assert_true(speed_def.repeatable and speed_def.max_level == 0, "TB-INF infrastructure unlimited")
		for _i in range(100):
			_runner.assert_true(app.apply("minor_tier_production_t1").get("ok", false), "TB-INF apply production 100")
		for _i in range(80):
			_runner.assert_true(app.apply("minor_tier_duration_t1").get("ok", false), "TB-INF apply duration 80")
		for _i in range(50):
			_runner.assert_true(app.apply("minor_tier_packet_speed_t1").get("ok", false), "TB-INF apply infrastructure 50")
		_runner.assert_eq(state.get_tier_production_speed_level(1), 100, "TB-INF production stored at 100")
		_runner.assert_eq(state.get_tier_duration_level(1), 80, "TB-INF duration stored at 80")
		_runner.assert_eq(state.get_tier_packet_speed_level(1), 50, "TB-INF infrastructure stored at 50")
		_runner.assert_true(
			_approx(modifiers.get_tier_production_speed_multiplier(1), pow(1.15, 100)),
			"TB-INF production stacks to level 100",
		)
		_runner.assert_true(
			_approx(modifiers.get_tier_duration_bonus_multiplier(1), pow(1.15, 80)),
			"TB-INF duration stacks to level 80",
		)
		_runner.assert_true(
			_approx(modifiers.get_tier_infrastructure_efficiency(1), pow(1.15, 50)),
			"TB-INF infrastructure stacks to level 50",
		)
		var production_before: float = modifiers.get_tier_production_speed_multiplier(1)
		_runner.assert_true(app.apply("minor_tier_production_t1").get("ok", false), "TB-INF apply production 101")
		_runner.assert_eq(state.get_tier_production_speed_level(1), 101, "TB-INF production stored at 101")
		_runner.assert_true(
			modifiers.get_tier_production_speed_multiplier(1) > production_before,
			"TB-INF selecting again still changes stats",
		)
		var context = RewardContext.new()
		context.spawnable_tiers = [1]
		context.owned_producible_tiers = [1]
		context.relevant_tiers = [1]
		context.weighted_demand_by_tier = {1: 1.0}
		context._fill_maxed(registry, state)
		_runner.assert_false(context.maxed_upgrade_ids.has("minor_tier_production_t1"), "TB-INF production not maxed")
		_runner.assert_false(context.maxed_upgrade_ids.has("minor_tier_duration_t1"), "TB-INF duration not maxed")
		_runner.assert_false(context.maxed_upgrade_ids.has("minor_tier_packet_speed_t1"), "TB-INF infrastructure not maxed")
		var gen = RewardGenerator.new()
		for generation in range(12):
			var set = gen.generate_candidates(
				"late-run",
				RewardType.Type.MINOR,
				registry,
				context,
				state,
				RewardWeightConfig.new(),
				generation,
			)
			_runner.assert_eq(set.candidate_upgrade_ids.size(), 3, "TB-INF still offers three choices")
			var has_repeatable_stat := false
			for upgrade_id in set.candidate_upgrade_ids:
				var def = registry.get_definition(String(upgrade_id))
				if def != null and UpgradeType.is_repeatable_stat_effect(def.effect_type):
					has_repeatable_stat = true
					break
			_runner.assert_true(has_repeatable_stat, "TB-INF repeatable stats still offered")
		var display: Dictionary = registry.get_display(
			"minor_tier_production_t1",
			{"balance": balance, "state": state, "modifiers": modifiers},
		)
		var description := String(display.get("description"))
		_runner.assert_true(description.find("Level 101 → 102.") >= 0, "TB-INF description uses current level")
		_runner.assert_true(description.find("Green Circle Production Speed +15%") >= 0, "TB-INF description still valid")
		var fallback_context = RewardContext.new()
		fallback_context.spawnable_tiers = [1]
		fallback_context.owned_producible_tiers = [1]
		fallback_context.relevant_tiers = [1]
		fallback_context.weighted_demand_by_tier = {1: 1.0}
		fallback_context.allowed_upgrade_ids = [&"minor_tier_production_t1"]
		fallback_context.strict_reward_pool = true
		fallback_context._fill_maxed(registry, state)
		var fallback_set = gen.generate_candidates(
			"fallback",
			RewardType.Type.MINOR,
			registry,
			fallback_context,
			state,
			RewardWeightConfig.new(),
			0,
		)
		_runner.assert_eq(fallback_set.candidate_upgrade_ids.size(), 3, "TB-INF fallback still fills three slots")
		for upgrade_id in fallback_set.candidate_upgrade_ids:
			_runner.assert_eq(String(upgrade_id), "minor_tier_production_t1", "TB-INF fallback keeps production eligible")
	)


func _run_stacking_tests() -> void:
	_runner.run_case("repeated_upgrades_stack_multiplicatively", func() -> void:
		var once = _modifiers_at(1, 1, 1)
		var twice = _modifiers_at(2, 2, 2)
		_runner.assert_true(
			_approx(once.get_global_production_speed_multiplier(), 1.15),
			"TB8 one production stack",
		)
		_runner.assert_true(
			_approx(twice.get_global_production_speed_multiplier(), 1.15 * 1.15),
			"TB8 two production stacks",
		)
		_runner.assert_true(
			_approx(once.get_global_packet_speed_multiplier(), 1.15),
			"TB8 one transport stack",
		)
		_runner.assert_true(
			_approx(twice.get_global_packet_speed_multiplier(), 1.15 * 1.15),
			"TB8 two transport stacks",
		)
		_runner.assert_true(
			_approx(once.get_packet_score_multiplier(), 1.15),
			"TB8 one duration score stack",
		)
		_runner.assert_true(
			_approx(twice.get_packet_score_multiplier(), 1.15 * 1.15),
			"TB8 two duration score stacks",
		)
		var expected_duration: float = 1.15 * 0.95 * 0.95
		_runner.assert_true(
			_approx(once.get_global_powered_duration_multiplier(), expected_duration),
			"TB8 combined duration multiplier",
		)
		var expected_duration_two: float = pow(1.15, 2) * pow(0.95, 2) * pow(0.95, 2)
		_runner.assert_true(
			_approx(twice.get_global_powered_duration_multiplier(), expected_duration_two),
			"TB8 stacked combined duration",
		)
	)

	_runner.run_case("higher_tier_bases_use_upgrade_modifiers", func() -> void:
		var upgraded = _modifiers_at(1, 0, 1)
		_runner.assert_true(
			_approx(
				upgraded.get_production_duration(5, 1, false),
				ProductionTimingConfig.base_duration_for_tier(5) / 1.15,
			),
			"TB9 T5 production uses base * production upgrade",
		)
		_runner.assert_true(
			_approx(
				upgraded.get_effective_packet_speed(5),
				PacketMovementConfig.base_speed_cells_per_second(5) * 1.15,
			),
			"TB9 T5 packet speed uses base * transport",
		)
		_runner.assert_true(
			_approx(
				upgraded.get_powered_duration_for_tier(5),
				SinkPoweredDurationConfig.base_duration_for_tier(5) * 0.95 * 0.95,
			),
			"TB9 T5 duration uses base * penalties",
		)
	)


func _run_overtake_tests() -> void:
	_runner.run_case("faster_packets_cannot_overtake_ahead_packet", func() -> void:
		_runner.assert_true(
			PacketMovementConfig.base_speed_cells_per_second(5)
			> PacketMovementConfig.base_speed_cells_per_second(1),
			"TB10 T5 is faster than T1",
		)
		var occupancy = EdgeOccupancy.new(1)
		var progress := {1: 1.0, 2: 0.2}
		occupancy.insert_packet(1, progress)
		occupancy.insert_packet(2, progress)
		_runner.assert_eq(occupancy.get_packet_ahead(2), 1, "TB10 T5 has T1 ahead")
		var max_progress: float = float(progress[1]) - PacketMovementConfig.MINIMUM_PACKET_SPACING
		var t5_step: float = PacketMovementConfig.base_speed_cells_per_second(5) * PacketMovementConfig.FIXED_STEP_SECONDS
		var uncapped: float = 0.2 + t5_step * 40.0
		_runner.assert_true(uncapped > max_progress, "TB10 uncapped T5 would pass")
		_runner.assert_true(max_progress < float(progress[1]), "TB10 spacing blocks overtake")
	)


func _run_wire_and_icon_tests() -> void:
	_runner.run_case("normal_wire_reward_grants_ten", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		_runner.assert_eq(balance.standard_wire_bundle_amount, 10, "TB11 bundle amount")
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		inventory.standard_wire_length = 0
		var modifiers = UpgradeModifiers.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var result: Dictionary = app.apply("minor_standard_wire_bundle")
		_runner.assert_true(result.get("ok", false), "TB11 apply ok")
		_runner.assert_eq(inventory.standard_wire_length, 10, "TB11 grants 10 wires")
	)

	_runner.run_case("upgrade_icons_use_new_asset_families", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var production = registry.get_definition("minor_global_production")
		var duration = registry.get_definition("minor_global_duration")
		var transport = registry.get_definition("minor_global_transport")
		_runner.assert_not_null(UpgradeRewardCatalog.icon_for_upgrade(production), "TB12 production icon")
		_runner.assert_not_null(UpgradeRewardCatalog.icon_for_upgrade(duration), "TB12 duration icon")
		_runner.assert_not_null(UpgradeRewardCatalog.icon_for_upgrade(transport), "TB12 transport icon")
		_runner.assert_not_null(UpgradeIcons.production_upgrade_icon(), "TB12 production prefix")
		_runner.assert_not_null(UpgradeIcons.duration_upgrade_icon(), "TB12 duration prefix")
		_runner.assert_not_null(UpgradeIcons.transport_upgrade_icon(), "TB12 packet prefix")
		var display: Dictionary = registry.get_display("minor_global_transport", {"balance": UpgradeBalanceConfig.new()})
		_runner.assert_true(String(display.get("display_name")).find("Transport") >= 0, "TB12 transport name")
	)


func _run_throughput_tests() -> void:
	_runner.run_case("throughput_uses_rolling_twenty_second_window", func() -> void:
		var tracker = ScoreThroughputTracker.new()
		tracker.record_score(10)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 0.5), "TB13 10 points / 20s")
		tracker.advance_gameplay(5.0)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 0.5), "TB13 still in window")
		tracker.advance_gameplay(15.1)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 0.0), "TB13 expired after 20s")
		tracker.record_score(34)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 1.7), "TB13 34 points / 20 = 1.7")
		_runner.assert_eq(tracker.format_output(), "1.7/s", "TB13 format")
		tracker.reset()
		tracker.record_score(1)
		tracker.record_score(10)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 0.55), "TB13 points not packet count")
	)

	_runner.run_case("throughput_does_not_decay_while_paused", func() -> void:
		var tracker = ScoreThroughputTracker.new()
		tracker.record_score(20)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 1.0), "TB14 before pause")
		# Paused / reward-select time must not call advance_gameplay.
		_runner.assert_true(_approx(tracker.get_output_per_second(), 1.0), "TB14 frozen without advance")
		tracker.advance_gameplay(0.0)
		_runner.assert_true(_approx(tracker.get_output_per_second(), 1.0), "TB14 zero delta ignored")
	)


func _run_major_reward_and_seed_tests() -> void:
	_runner.run_case("zoning_major_grants_zone_wires_and_power_line", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		inventory.standard_wire_length = 0
		inventory.power_line_count = 0
		var modifiers = UpgradeModifiers.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var result: Dictionary = app.apply("minor_zone_t1")
		_runner.assert_true(result.get("ok", false), "TB15 apply ok")
		var zone_def = registry.get_definition("minor_zone_t1")
		_runner.assert_eq(int(zone_def.reward_type), int(RewardType.Type.MINOR), "TB15 zoning is minor")
		_runner.assert_eq(inventory.get_zone_token_count(1), 10, "TB15 zone tiles")
		_runner.assert_eq(inventory.standard_wire_length, 5, "TB15 zoning wires")
		_runner.assert_eq(inventory.power_line_count, 1, "TB15 zoning power line")
	)

	_runner.run_case("infrastructure_major_grants_wires_lines_and_removers", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var app := UpgradeApplicationService.new()
		var registry = UpgradeDefaults.build_registry()
		var state = UpgradeState.new()
		var inventory = UpgradeInventory.new()
		inventory.standard_wire_length = 0
		inventory.power_line_count = 0
		inventory.demolish_tokens = 0
		var modifiers = UpgradeModifiers.new()
		app.configure(registry, state, inventory, balance, modifiers, null)
		var result: Dictionary = app.apply("major_infrastructure")
		_runner.assert_true(result.get("ok", false), "TB16 apply ok")
		_runner.assert_eq(inventory.standard_wire_length, 10, "TB16 wires")
		_runner.assert_eq(inventory.power_line_count, 2, "TB16 power lines")
		_runner.assert_eq(inventory.demolish_tokens, 3, "TB16 removers")
	)

	_runner.run_case("major_pool_includes_infrastructure_not_generator_speed_token", func() -> void:
		var gen = RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var context = RewardContext.new()
		context.strict_reward_pool = false
		var tiers: Array[int] = [1, 2, 3, 4, 5]
		context.relevant_tiers = tiers
		context.spawnable_tiers = tiers
		var state = UpgradeState.new()
		var saw_infrastructure := false
		for index in range(80):
			var set = gen.generate_candidates(
				"major_pool_%d" % index,
				RewardType.Type.MAJOR,
				registry,
				context,
				state,
				RewardWeightConfig.new(),
				index,
			)
			for upgrade_id in set.candidate_upgrade_ids:
				_runner.assert_ne(
					String(upgrade_id),
					"minor_production_speed_token",
					"TB17 generator speed token not in major pool",
				)
				_runner.assert_false(
					String(upgrade_id).contains("zone"),
					"TB17 zoning is not a major reward %s" % upgrade_id,
				)
				if String(upgrade_id) == "major_infrastructure":
					saw_infrastructure = true
		_runner.assert_true(saw_infrastructure, "TB17 infrastructure can appear")
	)

	_runner.run_case("zoning_is_offered_as_minor_not_major", func() -> void:
		var gen = RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var saw_zone_in_catalog := false
		for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MINOR):
			if String(upgrade_id).begins_with("minor_zone_"):
				saw_zone_in_catalog = true
		_runner.assert_true(saw_zone_in_catalog, "TB17b zoning is in the minor catalog")
		for upgrade_id in registry.get_ids_for_reward_type(RewardType.Type.MAJOR):
			_runner.assert_false(
				String(upgrade_id).contains("zone"),
				"TB17b zoning is not in the major catalog %s" % upgrade_id,
			)
		var context = RewardContext.new()
		context.strict_reward_pool = true
		var allowed: Array[StringName] = [
			&"minor_zone_t1",
			&"minor_standard_wire_bundle",
			&"minor_demolish_token",
		]
		context.allowed_upgrade_ids = allowed
		var tiers: Array[int] = [1]
		context.relevant_tiers = tiers
		context.spawnable_tiers = tiers
		var saw_zone := false
		for index in range(12):
			var set = gen.generate_candidates(
				"minor_zone_%d" % index,
				RewardType.Type.MINOR,
				registry,
				context,
				UpgradeState.new(),
				RewardWeightConfig.new(),
				index,
			)
			for upgrade_id in set.candidate_upgrade_ids:
				_runner.assert_eq(
					int(registry.get_definition(upgrade_id).reward_type),
					int(RewardType.Type.MINOR),
					"TB17b minor type %s" % upgrade_id,
				)
				if String(upgrade_id).begins_with("minor_zone_"):
					saw_zone = true
		_runner.assert_true(saw_zone, "TB17b zoning appears in minor candidate sets")
	)

	_runner.run_case("ordinary_new_runs_get_fresh_seeds", func() -> void:
		var first = LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		var second = LevelRunBuilder.build_run_config(LevelPresets.first_connection())
		_runner.assert_true(first.run_seed > 0, "TB18 first seed positive")
		_runner.assert_true(second.run_seed > 0, "TB18 second seed positive")
		_runner.assert_ne(first.run_seed, second.run_seed, "TB18 campaign seeds differ")
		MapCatalog.ensure_built()
		var challenge = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 6, "day": 1})
		var daily_a = RunBootstrap.from_daily(challenge)
		var daily_b = RunBootstrap.from_daily(challenge)
		_runner.assert_eq(daily_a.authored_run_seed, challenge.seed, "TB18 daily seed locked")
		_runner.assert_eq(daily_b.authored_run_seed, challenge.seed, "TB18 daily seed stable")
	)

