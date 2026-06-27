extends RefCounted
class_name InventoryCatalog

const EnergyTier = preload("../../sim/energy/energy_tier.gd")
const UpgradeIcons = preload("../../visual/upgrade_icons.gd")

const SHAPE_NAMES: Dictionary = {
	1: "circle",
	2: "triangle",
	3: "diamond",
	4: "pentagon",
	5: "hexagon",
}


static func generator_description(tier: int) -> String:
	var color_name: String = _color_name(tier)
	var shape_name: String = SHAPE_NAMES.get(tier, "power")
	return "%s generator: creates %s %s power." % [color_name, color_name.to_lower(), shape_name]


static func wire_description() -> String:
	return "Wire: connect buildings with conductive paths."


static func transformer_description(is_up: bool) -> String:
	if is_up:
		return "Step-up transformer: raises packet tier by one level."
	return "Step-down transformer: lowers packet tier by one level."


static func universal_generator_description() -> String:
	return "Universal generator: produces any energy tier on demand."


static func speed_token_description() -> String:
	return "Speed token: click a generator or transformer to boost production 20%."


static func demolish_description() -> String:
	return "Demolish token: click a sink to remove it, including failed sinks."


static func zone_description(tier: int) -> String:
	var color_name: String = _color_name(tier)
	return "%s zone: drag a rectangle on the grid. Only %s sinks spawn on zoned tiles. Replace-only, no refund." % [
		color_name,
		color_name.to_lower(),
	]


static func display_name_for_slot(slot_id: String) -> String:
	match slot_id:
		"wire_standard":
			return "Wire"
		"universal_generator":
			return "Universal Generator"
		"transformer_up":
			return "Step-Up Transformer"
		"transformer_down":
			return "Step-Down Transformer"
		"speed_token":
			return "Speed Token"
		"demolish":
			return "Demolish Token"
		_:
			if slot_id.begins_with("generator_t"):
				var tier: int = int(slot_id.substr("generator_t".length()))
				return "%s Generator" % _color_name(tier)
			if slot_id.begins_with("zone_t"):
				var zone_tier: int = int(slot_id.substr("zone_t".length()))
				return "%s Zone" % _color_name(zone_tier)
	return slot_id


static func description_for_slot(slot_id: String) -> String:
	match slot_id:
		"wire_standard":
			return wire_description()
		"universal_generator":
			return universal_generator_description()
		"transformer_up":
			return transformer_description(true)
		"transformer_down":
			return transformer_description(false)
		"speed_token":
			return speed_token_description()
		"demolish":
			return demolish_description()
		_:
			if slot_id.begins_with("generator_t"):
				return generator_description(int(slot_id.substr("generator_t".length())))
			if slot_id.begins_with("zone_t"):
				return zone_description(int(slot_id.substr("zone_t".length())))
	return ""


static func icon_for_slot(slot_id: String) -> Texture2D:
	match slot_id:
		"wire_standard":
			return UpgradeIcons.wire_icon()
		"universal_generator":
			return UpgradeIcons.universal_generator_icon()
		"transformer_up":
			return UpgradeIcons.transformer_up_icon()
		"transformer_down":
			return UpgradeIcons.transformer_down_icon()
		"speed_token":
			return UpgradeIcons.token_icon()
		"demolish":
			return UpgradeIcons.demolish_icon()
		_:
			if slot_id.begins_with("generator_t"):
				return UpgradeIcons.generator_icon(int(slot_id.substr("generator_t".length())))
			if slot_id.begins_with("zone_t"):
				return UpgradeIcons.zone_icon(int(slot_id.substr("zone_t".length())))
	return null


static func _color_name(tier: int) -> String:
	var raw: String = EnergyTier.debug_name(tier)
	return raw.substr(0, 1) + raw.substr(1).to_lower()
