extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const ProgressionSystem = preload("res://scripts/progression/progression_system.gd")
const RewardProgressionConfig = preload("res://scripts/progression/reward_progression_config.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const RewardGenerator = preload("res://scripts/upgrades/reward_generator.gd")
const RewardContext = preload("res://scripts/upgrades/reward_context.gd")
const RewardWeightConfig = preload("res://scripts/upgrades/reward_weight_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeApplicationService = preload("res://scripts/upgrades/upgrade_application_service.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const UpgradeModifiers = preload("res://scripts/upgrades/upgrade_modifiers.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeType = preload("res://scripts/upgrades/upgrade_type.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const ProgressionSimStub = preload("res://tests/sim/stubs/progression_sim_stub.gd")
const SinkSystem = preload("res://scripts/sim/sink/sink_system.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_flow_tests()
	_runner.summary("Progression reward flow tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _make_system() -> ProgressionSystem:
	var sim = ProgressionSimStub.new()
	sim.sinks = SinkSystem.new()
	sim.dispatcher = SinkSystem.new()
	sim.generator_system = SinkSystem.new()
	sim.transformer_system = SinkSystem.new()
	sim.packet_system = SinkSystem.new()
	var system = ProgressionSystem.new()
	system.configure(sim, RewardProgressionConfig.build_library())
	return system


func _grant(system: ProgressionSystem, amount: int) -> void:
	var old_progress: int = system.total_progress
	system.total_progress = old_progress + amount
	system.call("_evaluate_progress_change", old_progress, system.total_progress)


func _queue_ids(system: ProgressionSystem) -> Array[String]:
	var ids: Array[String] = []
	var queue = system.get("_reward_queue")
	for entry in queue.duplicate_entries():
		ids.append(String(entry.milestone_id))
	return ids


func _queue_types(system: ProgressionSystem) -> Array[int]:
	var types: Array[int] = []
	var queue = system.get("_reward_queue")
	for entry in queue.duplicate_entries():
		types.append(int(entry.reward_type))
	return types


func _run_flow_tests() -> void:
	_runner.run_case("minor_cadence_matches_game_balance", func() -> void:
		var balance: GameBalance = GameBalance.load_default()
		_runner.assert_eq(RewardProgressionConfig.minors_per_cycle(), balance.minors_per_cycle, "RF1 minors per cycle")
		_runner.assert_eq(RewardProgressionConfig.minor_cost(0), balance.minor_reward_costs[0], "RF1 first minor cost")
		_runner.assert_eq(RewardProgressionConfig.cycle_width(0), 215, "RF1 first cycle width")
	)

	_runner.run_case("major_and_super_cadence", func() -> void:
		var balance: GameBalance = GameBalance.load_default()
		_runner.assert_eq(RewardProgressionConfig.majors_per_super(), balance.majors_per_super, "RF2 majors per super")
		_runner.assert_eq(RewardProgressionConfig.majors_per_super(), 3, "RF2 cadence is 3")
		_runner.assert_false(RewardProgressionConfig.cycle_would_be_super(0), "RF2 cycle 0 major")
		_runner.assert_false(RewardProgressionConfig.cycle_would_be_super(1), "RF2 cycle 1 major")
		_runner.assert_true(RewardProgressionConfig.cycle_would_be_super(2), "RF2 cycle 2 super")
		var system = _make_system()
		_grant(system, RewardProgressionConfig.cycle_end_score(0))
		var types: Array[int] = _queue_types(system)
		_runner.assert_eq(types[types.size() - 1], RewardType.Type.MAJOR, "RF2 first cycle ends in major")
		_runner.assert_eq(_queue_ids(system)[0], "minor_1", "RF2 queue starts with first minor")
	)

	_runner.run_case("reward_queue_is_fifo_by_threshold", func() -> void:
		var system = _make_system()
		_grant(system, 110)
		_runner.assert_eq(
			_queue_ids(system),
			["minor_1", "minor_2", "minor_3"] as Array[String],
			"RF3 threshold order",
		)
		for entry in system.get("_reward_queue").duplicate_entries():
			_runner.assert_eq(int(entry.reward_type), RewardType.Type.MINOR, "RF3 queued minors")
	)

	_runner.run_case("pause_stays_until_queue_empty", func() -> void:
		var system = _make_system()
		_grant(system, 50)
		_runner.assert_true(system.get("_reward_pause_active"), "RF4 paused on first reward")
		_runner.assert_eq(int(system.get_snapshot().get("pending_reward_count", 0)), 2, "RF4 two minors")
		system.resolve_current_reward(0)
		_runner.assert_true(system.get("_reward_pause_active"), "RF4 still paused with remaining")
		system.resolve_current_reward(0)
		_runner.assert_false(system.get("_reward_pause_active"), "RF4 resume when empty")
	)

	_runner.run_case("candidates_are_valid_unique_and_typed", func() -> void:
		var gen := RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var context := RewardContext.new()
		context.relevant_tiers = [1]
		context.spawnable_tiers = [1]
		var set = gen.generate_candidates(
			"rf:minor",
			RewardType.Type.MINOR,
			registry,
			context,
			UpgradeState.new(),
			RewardWeightConfig.new(),
			0,
		)
		_runner.assert_true(set.candidate_upgrade_ids.size() >= 1, "RF5 at least one")
		_runner.assert_true(set.candidate_upgrade_ids.size() <= 3, "RF5 at most three")
		var seen: Dictionary = {}
		for upgrade_id in set.candidate_upgrade_ids:
			_runner.assert_false(seen.has(upgrade_id), "RF5 unique %s" % upgrade_id)
			seen[upgrade_id] = true
			var def = registry.get_definition(upgrade_id)
			_runner.assert_not_null(def, "RF5 known upgrade %s" % upgrade_id)
			_runner.assert_eq(int(def.reward_type), RewardType.Type.MINOR, "RF5 minor type %s" % upgrade_id)
	)

	_runner.run_case("weights_copy_from_game_balance", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.critical_sink_weight = 99.0
		edited.minor_tier_baseline = 3.5
		GameBalance.replace_cached_for_tests(edited)
		var weights := RewardWeightConfig.new()
		GameBalance.load_default().apply_to_reward_weights(weights)
		_runner.assert_eq(weights.critical_sink_weight, 99.0, "RF6 critical weight")
		_runner.assert_eq(weights.minor_tier_baseline, 3.5, "RF6 minor baseline")
		GameBalance.replace_cached_for_tests(original)
	)

	_runner.run_case("level_pool_restricts_candidates", func() -> void:
		var gen := RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var context := RewardContext.new()
		context.strict_reward_pool = true
		var allowed: Array[StringName] = []
		for upgrade_id in LevelPresets.first_connection().phases[0].allowed_upgrade_ids:
			allowed.append(upgrade_id)
		context.allowed_upgrade_ids = allowed
		context.relevant_tiers = [1]
		context.spawnable_tiers = [1]
		var set = gen.generate_candidates(
			"rf:pool",
			RewardType.Type.MINOR,
			registry,
			context,
			UpgradeState.new(),
			RewardWeightConfig.new(),
			0,
		)
		for upgrade_id in set.candidate_upgrade_ids:
			var ok := false
			for pool_id in allowed:
				if String(pool_id) == String(upgrade_id):
					ok = true
					break
			_runner.assert_true(ok, "RF7 pool only %s" % upgrade_id)
	)

	_runner.run_case("game_balance_edits_cadence_and_grant", func() -> void:
		var original: GameBalance = GameBalance.load_default()
		var edited: GameBalance = original.duplicate(true) as GameBalance
		edited.minor_reward_costs = [11, 12, 13, 14, 15] as Array[int]
		edited.standard_wire_bundle_amount = 17
		GameBalance.replace_cached_for_tests(edited)
		_runner.assert_eq(RewardProgressionConfig.minor_cost(0), 11, "RF8 cadence from GameBalance")
		var balance := UpgradeBalanceConfig.new()
		edited.apply_to_upgrade_balance(balance)
		var app := UpgradeApplicationService.new()
		var inventory := UpgradeInventory.new()
		inventory.standard_wire_length = 0
		app.configure(
			UpgradeDefaults.build_registry(),
			UpgradeState.new(),
			inventory,
			balance,
			UpgradeModifiers.new(),
			null,
		)
		var result: Dictionary = app.apply("minor_standard_wire_bundle")
		_runner.assert_true(result.get("ok", false), "RF8 apply ok")
		_runner.assert_eq(inventory.standard_wire_length, 17, "RF8 grant from GameBalance")
		GameBalance.replace_cached_for_tests(original)
	)

	_runner.run_case("reward_type_names_are_canonical", func() -> void:
		_runner.assert_eq(RewardType.type_name(RewardType.Type.MINOR), "Minor", "RF9 minor")
		_runner.assert_eq(RewardType.type_name(RewardType.Type.MAJOR), "Major", "RF9 major")
		_runner.assert_eq(RewardType.type_name(RewardType.Type.SUPER), "Super", "RF9 super")
	)

	_runner.run_case("minor_slot1_is_connectivity_slots_2_3_use_full_pool", func() -> void:
		var gen := RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var context := RewardContext.new()
		context.relevant_tiers = [1, 2]
		context.spawnable_tiers = [1, 2]
		context.weighted_demand_by_tier = {1: 1.0, 2: 1.0}
		var connectivity := {
			"minor_standard_wire_bundle": true,
			"minor_power_line_bundle": true,
		}
		var infrastructure_only := {
			"minor_standard_wire_bundle": true,
			"minor_power_line_bundle": true,
			"minor_demolish_token": true,
		}
		var slot3_stat_count := 0
		var slot3_non_infrastructure_count := 0
		for generation in range(80):
			var set = gen.generate_candidates(
				"rf:minor-slots-%d" % generation,
				RewardType.Type.MINOR,
				registry,
				context,
				UpgradeState.new(),
				RewardWeightConfig.new(),
				generation,
			)
			_runner.assert_eq(set.candidate_upgrade_ids.size(), 3, "RF10 three slots")
			_runner.assert_true(
				connectivity.has(String(set.candidate_upgrade_ids[0])),
				"RF10 slot 1 is wires or power lines",
			)
			var slot3: String = String(set.candidate_upgrade_ids[2])
			if not infrastructure_only.has(slot3):
				slot3_non_infrastructure_count += 1
			var def = registry.get_definition(slot3)
			if def != null and UpgradeType.is_repeatable_stat_effect(def.effect_type):
				slot3_stat_count += 1
		_runner.assert_true(slot3_stat_count > 0, "RF10 slot 3 can contain stat upgrades")
		_runner.assert_true(
			slot3_non_infrastructure_count > 0,
			"RF10 slot 3 is not forced to wires/power lines/remover",
		)
	)
