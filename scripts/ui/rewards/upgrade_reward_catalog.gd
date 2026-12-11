extends RefCounted
class_name UpgradeRewardCatalog

const UpgradeIcons = preload("../../visual/upgrade_icons.gd")
const UpgradeType = preload("../../upgrades/upgrade_type.gd")
const RewardType = preload("../../progression/reward_type.gd")


## `reward_type` is the reward-screen rarity (Minor/Major/Super). Super screens
## keep the previous supericon family even when the candidate is a global stat.
static func icon_for_upgrade(def, reward_type: int = -1) -> Texture2D:
	if def == null:
		return null
	var resolved_type: int = reward_type if reward_type >= 0 else int(def.reward_type)
	if resolved_type == RewardType.Type.SUPER:
		var super_icon: Texture2D = _super_icon_for_effect(def.effect_type)
		if super_icon != null:
			return super_icon
	match def.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			return UpgradeIcons.wire_icon()
		UpgradeType.EffectType.POWER_LINE_BUNDLE:
			return UpgradeIcons.power_line_icon()
		UpgradeType.EffectType.PRODUCTION_SPEED_TOKEN:
			return UpgradeIcons.token_icon()
		UpgradeType.EffectType.DEMOLISH_TOKEN:
			return UpgradeIcons.demolish_icon()
		UpgradeType.EffectType.GENERATOR_TOKEN:
			return UpgradeIcons.generator_icon(maxi(1, def.tier))
		UpgradeType.EffectType.TRANSFORMER_PAIR:
			return UpgradeIcons.transformer_up_icon()
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			return UpgradeIcons.universal_generator_icon()
		UpgradeType.EffectType.GLOBAL_DURATION:
			return UpgradeIcons.duration_upgrade_icon()
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return UpgradeIcons.production_upgrade_icon()
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return UpgradeIcons.transport_upgrade_icon()
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return UpgradeIcons.duration_upgrade_icon(maxi(1, def.tier))
		UpgradeType.EffectType.TIER_PRODUCTION_SPEED:
			return UpgradeIcons.production_upgrade_icon(maxi(1, def.tier))
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return UpgradeIcons.transport_upgrade_icon(maxi(1, def.tier))
		UpgradeType.EffectType.ZONE_TOKEN:
			return UpgradeIcons.zone_icon(maxi(1, def.tier))
		UpgradeType.EffectType.INFRASTRUCTURE_BUNDLE:
			return UpgradeIcons.wire_icon()
	return null


static func _super_icon_for_effect(effect_type: int) -> Texture2D:
	match effect_type:
		UpgradeType.EffectType.GLOBAL_DURATION:
			return UpgradeIcons.super_power_duration_icon()
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return UpgradeIcons.super_production_speed_icon()
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return UpgradeIcons.super_packet_speed_icon()
		UpgradeType.EffectType.UNIVERSAL_GENERATOR_TOKEN:
			return UpgradeIcons.universal_generator_icon()
	return null
