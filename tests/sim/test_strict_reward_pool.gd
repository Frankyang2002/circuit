extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RewardGenerator = preload("res://scripts/upgrades/reward_generator.gd")
const RewardContext = preload("res://scripts/upgrades/reward_context.gd")
const RewardWeightConfig = preload("res://scripts/upgrades/reward_weight_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_strict_pool_tests()
	_runner.summary("Strict reward pool tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _allowed_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for upgrade_id in LevelPresets.first_connection().phases[0].allowed_upgrade_ids:
		ids.append(upgrade_id)
	return ids


func _run_strict_pool_tests() -> void:
	_runner.run_case("campaign_rewards_only_from_allowed_pool", func() -> void:
		var gen = RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var context = RewardContext.new()
		context.strict_reward_pool = true
		context.allowed_upgrade_ids = _allowed_ids()
		context.relevant_tiers = [1]
		context.spawnable_tiers = [1]
		var state = UpgradeState.new()
		var set = gen.generate_candidates(
			"m1",
			RewardType.Type.MINOR,
			registry,
			context,
			state,
			RewardWeightConfig.new(),
			0,
		)
		for upgrade_id in set.candidate_upgrade_ids:
			var allowed: bool = false
			for pool_id in context.allowed_upgrade_ids:
				if String(pool_id) == String(upgrade_id):
					allowed = true
					break
			_runner.assert_true(allowed, "SRP1 allowed only %s" % upgrade_id)
	)

	_runner.run_case("strict_pool_skips_transformer_fallback", func() -> void:
		var gen = RewardGenerator.new()
		var registry = UpgradeDefaults.build_registry()
		var context = RewardContext.new()
		context.strict_reward_pool = true
		var pool: Array[StringName] = [&"major_generator_t1"]
		context.allowed_upgrade_ids = pool
		context.relevant_tiers = [1]
		context.spawnable_tiers = [1]
		var state = UpgradeState.new()
		var set = gen.generate_candidates(
			"m2",
			RewardType.Type.MAJOR,
			registry,
			context,
			state,
			RewardWeightConfig.new(),
			0,
		)
		for upgrade_id in set.candidate_upgrade_ids:
			_runner.assert_eq(String(upgrade_id), "major_generator_t1", "SRP2 only generator major")
	)
