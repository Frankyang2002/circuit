extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RewardGenerator = preload("res://scripts/upgrades/reward_generator.gd")
const RewardContext = preload("res://scripts/upgrades/reward_context.gd")
const RewardWeightConfig = preload("res://scripts/upgrades/reward_weight_config.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeState = preload("res://scripts/upgrades/upgrade_state.gd")
const UpgradeType = preload("res://scripts/upgrades/upgrade_type.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_rarity_tests()
	_runner.summary("Universal generator rarity tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _allowed_ids(level) -> Array[StringName]:
	var ids: Array[StringName] = []
	for upgrade_id in level.phases[0].allowed_upgrade_ids:
		ids.append(upgrade_id)
	return ids


func _context_for_level(level) -> RewardContext:
	var context := RewardContext.new()
	context.strict_reward_pool = true
	context.allowed_upgrade_ids = _allowed_ids(level)
	context.relevant_tiers = [1, 2]
	context.spawnable_tiers = [1, 2]
	return context


func _generate_all_minor(context: RewardContext) -> Array[String]:
	var gen := RewardGenerator.new()
	var registry = UpgradeDefaults.build_registry()
	var seen: Array[String] = []
	for index in range(12):
		var set = gen.generate_candidates(
			"minor_%d" % index,
			RewardType.Type.MINOR,
			registry,
			context,
			UpgradeState.new(),
			RewardWeightConfig.new(),
			index,
		)
		for upgrade_id in set.candidate_upgrade_ids:
			if not seen.has(String(upgrade_id)):
				seen.append(String(upgrade_id))
	return seen


func _generate_all_major(context: RewardContext) -> Array[String]:
	var gen := RewardGenerator.new()
	var registry = UpgradeDefaults.build_registry()
	var seen: Array[String] = []
	for index in range(12):
		var set = gen.generate_candidates(
			"major_%d" % index,
			RewardType.Type.MAJOR,
			registry,
			context,
			UpgradeState.new(),
			RewardWeightConfig.new(),
			index,
		)
		for upgrade_id in set.candidate_upgrade_ids:
			if not seen.has(String(upgrade_id)):
				seen.append(String(upgrade_id))
	return seen


func _generate_super(context: RewardContext) -> Array[String]:
	var gen := RewardGenerator.new()
	var registry = UpgradeDefaults.build_registry()
	var set = gen.generate_candidates(
		"super_1",
		RewardType.Type.SUPER,
		registry,
		context,
		UpgradeState.new(),
		RewardWeightConfig.new(),
		0,
	)
	var ids: Array[String] = []
	for upgrade_id in set.candidate_upgrade_ids:
		ids.append(String(upgrade_id))
	return ids


func _assert_no_universal(ids: Array[String], label: String) -> void:
	for upgrade_id in ids:
		_runner.assert_ne(String(upgrade_id), "major_universal_generator", "%s no major universal" % label)
		_runner.assert_ne(String(upgrade_id), "super_universal_generator", "%s no super universal" % label)


func _run_rarity_tests() -> void:
	_runner.run_case("level1_never_offers_universal_generator", func() -> void:
		var context := _context_for_level(LevelPresets.first_connection())
		_assert_no_universal(_generate_all_minor(context), "UGR1 minor")
		_assert_no_universal(_generate_all_major(context), "UGR1 major")
	)

	_runner.run_case("level2_never_offers_universal_generator", func() -> void:
		var context := _context_for_level(LevelPresets.separate_supplies())
		_assert_no_universal(_generate_all_minor(context), "UGR2 minor")
		_assert_no_universal(_generate_all_major(context), "UGR2 major")
	)

	_runner.run_case("level3_minor_major_never_offer_universal_generator", func() -> void:
		var context := _context_for_level(LevelPresets.growing_grid())
		_assert_no_universal(_generate_all_minor(context), "UGR3 minor")
		_assert_no_universal(_generate_all_major(context), "UGR3 major")
	)

	_runner.run_case("level3_super_can_offer_universal_generator", func() -> void:
		var context := _context_for_level(LevelPresets.growing_grid())
		var ids := _generate_super(context)
		_runner.assert_true(ids.has("super_universal_generator"), "UGR4 super universal allowed")
	)

	_runner.run_case("tier_generators_remain_major_rewards", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for upgrade_id in registry.get_all_ids():
			var def = registry.get_definition(upgrade_id)
			if def == null:
				continue
			if def.effect_type != UpgradeType.EffectType.GENERATOR_TOKEN:
				continue
			if String(upgrade_id).begins_with("major_generator_t"):
				_runner.assert_eq(int(def.reward_type), RewardType.Type.MAJOR, "UGR5 %s major" % upgrade_id)
			elif String(upgrade_id) == "super_universal_generator":
				_runner.assert_eq(int(def.reward_type), RewardType.Type.SUPER, "UGR5 super universal")
		_runner.assert_null(registry.get_definition("major_universal_generator"), "UGR5 major universal removed")
	)

	_runner.run_case("zoning_rewards_are_minor_not_major", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		for upgrade_id in registry.get_all_ids():
			var def = registry.get_definition(upgrade_id)
			if def == null or def.effect_type != UpgradeType.EffectType.ZONE_TOKEN:
				continue
			_runner.assert_eq(int(def.reward_type), RewardType.Type.MINOR, "UGR6 %s minor" % upgrade_id)
		_runner.assert_eq(
			int(registry.get_definition("major_zone_t1").reward_type),
			RewardType.Type.MINOR,
			"UGR6 legacy major_zone id aliases to minor",
		)
	)
