extends RefCounted
class_name UpgradeDefaults

const UpgradeDefinition = preload("upgrade_definition.gd")
const UpgradeRegistry = preload("upgrade_registry.gd")
const RewardType = preload("../progression/reward_type.gd")
const UpgradeType = preload("upgrade_type.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")


static func build_registry() -> UpgradeRegistry:
	var registry := UpgradeRegistry.new()
	registry.load_definitions(_build_mvp_definitions())
	return registry


static func _build_mvp_definitions() -> Array:
	var defs: Array = []
	defs.append(_wire_def(
		"minor_standard_wire_bundle",
		"",
		"",
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD,
		["connectivity"],
	))
	defs.append(_def(
		"minor_power_line_bundle",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.POWER_LINE_BUNDLE,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0,
		true,
		["connectivity"],
	))
	defs.append(_def(
		"minor_production_speed_token",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0,
		true,
		["flexible_local"],
	))
	defs.append(_def(
		"minor_demolish_token",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.DEMOLISH_TOKEN,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0,
		true,
		["flexible_local"],
	))
	defs.append(_def(
		"minor_global_production",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED,
		UpgradeType.TargetScope.GLOBAL,
		0,
		0,
		true,
		["global_stat"],
	))
	defs.append(_def(
		"minor_global_duration",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.GLOBAL_DURATION,
		UpgradeType.TargetScope.GLOBAL,
		0,
		0,
		true,
		["global_stat"],
	))
	defs.append(_def(
		"minor_global_transport",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED,
		UpgradeType.TargetScope.GLOBAL,
		0,
		0,
		true,
		["global_stat"],
	))
	for tier in EnergyTier.all_tiers():
		defs.append(_def(
			"major_generator_t%d" % tier,
			"",
			"",
			RewardType.Type.MAJOR,
			UpgradeType.EffectType.GENERATOR_TOKEN,
			UpgradeType.TargetScope.PLACEMENT_TOKEN,
			tier,
			0,
			true,
		["generator"],
	))
	for tier in EnergyTier.all_tiers():
		defs.append(_def(
			"minor_zone_t%d" % tier,
			"",
			"",
			RewardType.Type.MINOR,
			UpgradeType.EffectType.ZONE_TOKEN,
			UpgradeType.TargetScope.PLACEMENT_TOKEN,
			tier,
			0,
			true,
			["zone"],
		))
	defs.append(_def(
		"minor_transformer_pair",
		"",
		"",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.TRANSFORMER_PAIR,
		UpgradeType.TargetScope.PLACEMENT_TOKEN,
		0,
		0,
		true,
		["transformer_pair"],
	))
	defs.append(_def(
		"major_infrastructure",
		"",
		"",
		RewardType.Type.MAJOR,
		UpgradeType.EffectType.INFRASTRUCTURE_BUNDLE,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0,
		true,
		["infrastructure"],
	))
	defs.append(_def(
		"super_universal_generator",
		"",
		"",
		RewardType.Type.SUPER,
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN,
		UpgradeType.TargetScope.PLACEMENT_TOKEN,
		0,
		0,
		true,
		["super"],
	))
	for tier in EnergyTier.all_tiers():
		defs.append(_def(
			"minor_tier_duration_t%d" % tier,
			"",
			"",
			RewardType.Type.MINOR,
			UpgradeType.EffectType.TIER_POWERED_DURATION,
			UpgradeType.TargetScope.TIER,
			tier,
			0,
			true,
			["sink_tier"],
		))
		defs.append(_def(
			"minor_tier_production_t%d" % tier,
			"",
			"",
			RewardType.Type.MINOR,
			UpgradeType.EffectType.TIER_PRODUCTION_SPEED,
			UpgradeType.TargetScope.TIER,
			tier,
			0,
			true,
			["tier_power"],
		))
		defs.append(_def(
			"minor_tier_packet_speed_t%d" % tier,
			"",
			"",
			RewardType.Type.MINOR,
			UpgradeType.EffectType.TIER_PACKET_SPEED,
			UpgradeType.TargetScope.TIER,
			tier,
			0,
			true,
			["tier_power"],
		))
	return defs


static func _wire_def(
	upgrade_id: String,
	display_name: String,
	description: String,
	effect_type: int,
	tags: Array,
) -> UpgradeDefinition:
	return _def(
		upgrade_id,
		display_name,
		description,
		RewardType.Type.MINOR,
		effect_type,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0,
		true,
		tags,
	)


static func _def(
	upgrade_id: String,
	display_name: String,
	description: String,
	reward_type: int,
	effect_type: int,
	target_scope: int,
	tier: int,
	max_level: int,
	repeatable: bool,
	tags: Array = []
) -> UpgradeDefinition:
	var d := UpgradeDefinition.new()
	d.upgrade_id = upgrade_id
	d.display_name = display_name
	d.description = description
	d.reward_type = reward_type
	d.effect_type = effect_type
	d.target_scope = target_scope
	d.tier = tier
	d.max_level = max_level
	d.repeatable = repeatable
	var typed_tags: Array[String] = []
	for tag in tags:
		typed_tags.append(String(tag))
	d.tags = typed_tags
	return d
