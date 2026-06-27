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
		"Standard Wire Bundle",
		"Gain standard wire length for new connections.",
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD,
		["connectivity"],
	))
	defs.append(_def(
		"minor_production_speed_token",
		"Production Speed Token",
		"Apply to a generator or transformer. Future production is 20% faster.",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0.0,
		0,
		0,
		true,
		["flexible_local"],
	))
	defs.append(_def(
		"minor_demolish_token",
		"Demolish Token",
		"Click a sink to remove it from the grid, including active and failed sinks.",
		RewardType.Type.MINOR,
		UpgradeType.EffectType.DEMOLISH_TOKEN,
		UpgradeType.TargetScope.INVENTORY,
		0,
		0.0,
		0,
		0,
		true,
		["flexible_local"],
	))
	for tier in EnergyTier.all_tiers():
		var name: String = EnergyTier.debug_name(tier)
		defs.append(_def(
			"minor_tier_duration_t%d" % tier,
			"%s Power Value" % name,
			"%s deliveries grant more progress and sinks stay powered longer per level." % name,
			RewardType.Type.MINOR,
			UpgradeType.EffectType.TIER_POWERED_DURATION,
			UpgradeType.TargetScope.TIER,
			tier,
			0.15,
			0,
			5,
			false,
			["tier_specific"],
		))
		defs.append(_def(
			"minor_tier_packet_speed_t%d" % tier,
			"%s Packet Speed" % name,
			"%s packets move 15%% faster and production is 15%% faster per level." % name,
			RewardType.Type.MINOR,
			UpgradeType.EffectType.TIER_PACKET_SPEED,
			UpgradeType.TargetScope.TIER,
			tier,
			0.15,
			0,
			5,
			false,
			["tier_specific"],
		))
	for tier in EnergyTier.all_tiers():
		var name: String = EnergyTier.debug_name(tier)
		defs.append(_def(
			"major_generator_t%d" % tier,
			"%s Generator" % name,
			"Gain a placement token for a dedicated %s generator." % name,
			RewardType.Type.MAJOR,
			UpgradeType.EffectType.GENERATOR_TOKEN,
			UpgradeType.TargetScope.PLACEMENT_TOKEN,
			tier,
			0.0,
			0,
			0,
			true,
		["generator"],
	))
	for tier in EnergyTier.all_tiers():
		var name: String = EnergyTier.debug_name(tier)
		defs.append(_def(
			"major_zone_t%d" % tier,
			"%s Zone Pack" % name,
			"Place zone tiles on the grid by dragging a rectangle. Only matching-tier sinks can spawn on zoned tiles. Zones can be replaced but not removed.",
			RewardType.Type.MAJOR,
			UpgradeType.EffectType.ZONE_TOKEN,
			UpgradeType.TargetScope.PLACEMENT_TOKEN,
			tier,
			0.0,
			0,
			0,
			true,
			["zone"],
		))
	defs.append(_def(
		"major_transformer_pair",
		"Transformer Pair",
		"Gain one generic step-up and one generic step-down transformer token.",
		RewardType.Type.MAJOR,
		UpgradeType.EffectType.TRANSFORMER_PAIR,
		UpgradeType.TargetScope.PLACEMENT_TOKEN,
		0,
		0.0,
		0,
		0,
		true,
		["transformer_pair"],
	))
	defs.append(_def(
		"super_global_production_speed",
		"Global Production Speed",
		"All generators and transformers produce 15% faster per level. Future jobs only.",
		RewardType.Type.SUPER,
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED,
		UpgradeType.TargetScope.GLOBAL,
		0,
		0.15,
		0,
		5,
		false,
		["super"],
	))
	defs.append(_def(
		"super_global_packet_speed",
		"Global Packet Speed",
		"All packet tiers move 15% faster per level.",
		RewardType.Type.SUPER,
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED,
		UpgradeType.TargetScope.GLOBAL,
		0,
		0.15,
		0,
		5,
		false,
		["super"],
	))
	defs.append(_def(
		"super_universal_generator",
		"Universal Generator",
		"Gain one generator that can produce any energy tier.",
		RewardType.Type.SUPER,
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN,
		UpgradeType.TargetScope.PLACEMENT_TOKEN,
		0,
		0.0,
		0,
		0,
		true,
		["super"],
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
		0.0,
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
	amount: float,
	inventory_amount: int,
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
	d.amount = amount
	d.inventory_amount = inventory_amount
	d.max_level = max_level
	d.repeatable = repeatable
	d.weight = 1.0
	var typed_tags: Array[String] = []
	for tag in tags:
		typed_tags.append(String(tag))
	d.tags = typed_tags
	return d
