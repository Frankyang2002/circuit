extends RefCounted
class_name UpgradeRewardCatalog

const UpgradeIcons = preload("../../visual/upgrade_icons.gd")
const UpgradeType = preload("../../upgrades/upgrade_type.gd")


static func icon_for_upgrade(def) -> Texture2D:
	if def == null:
		return null
	match def.effect_type:
		UpgradeType.EffectType.WIRE_BUNDLE_STANDARD:
			return UpgradeIcons.wire_icon()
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
		UpgradeType.EffectType.TIER_POWERED_DURATION:
			return UpgradeIcons.tier_duration_icon(maxi(1, def.tier))
		UpgradeType.EffectType.TIER_PACKET_SPEED:
			return UpgradeIcons.tier_packet_speed_icon(maxi(1, def.tier))
		UpgradeType.EffectType.GLOBAL_PRODUCTION_SPEED:
			return UpgradeIcons.super_production_speed_icon()
		UpgradeType.EffectType.GLOBAL_PACKET_SPEED:
			return UpgradeIcons.super_packet_speed_icon()
		UpgradeType.EffectType.ZONE_TOKEN:
			return UpgradeIcons.zone_icon(maxi(1, def.tier))
	return null
