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


static func power_line_description() -> String:
	return "Connect two tiles with a long, straight power route. Crossings do not create junctions."


static func wire_description() -> String:
	return "Wire: connect buildings with conductive paths."


static func transformer_description(is_up: bool) -> String:
	if is_up:
		return "Step-up transformer: raises packet tier by one level."
	return "Step-down transformer: lowers packet tier by one level."


static func universal_generator_description() -> String:
	return "Universal generator: produces any energy tier at 2× production speed."


static func speed_token_description() -> String:
	return "Speed token: click a generator or transformer to boost production 20%."


static func demolish_description() -> String:
	return "Generic Remover: remove a sink (no refund), or pick up a placed generator or transformer."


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
		"power_line":
			return "Power Line"
		"universal_generator":
			return "Universal Generator"
		"transformer_up":
			return "Step-Up Transformer"
		"transformer_down":
			return "Step-Down Transformer"
		"speed_token":
			return "Speed Token"
		"demolish":
			return "Generic Remover"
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
		"power_line":
			return power_line_description()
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
		"power_line":
			return UpgradeIcons.power_line_icon()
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


static func is_building_slot(slot_id: String) -> bool:
	return (
		slot_id.begins_with("generator_t")
		or slot_id == "universal_generator"
		or slot_id.begins_with("transformer_")
	)


static func is_non_draggable_slot(slot_id: String) -> bool:
	return slot_id == "wire_standard" or slot_id == "power_line" or slot_id.begins_with("zone_t")


static func build_visible_slots(inventory) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	_append_slot(slots, inventory, "wire_standard")
	_append_slot(slots, inventory, "power_line")
	for tier in EnergyTier.all_tiers():
		_append_slot(slots, inventory, "generator_t%d" % tier)
	_append_slot(slots, inventory, "transformer_up")
	_append_slot(slots, inventory, "transformer_down")
	_append_slot(slots, inventory, "universal_generator")
	_append_slot(slots, inventory, "speed_token")
	_append_slot(slots, inventory, "demolish")
	for tier in EnergyTier.all_tiers():
		_append_slot(slots, inventory, "zone_t%d" % tier)
	return slots


static func _append_slot(slots: Array[Dictionary], inventory, slot_id: String) -> void:
	var count: int = inventory.count_for_slot(slot_id) if inventory != null else 0
	if count <= 0:
		return
	slots.append({
		"slot_id": slot_id,
		"count": count,
		"display_name": display_name_for_slot(slot_id),
		"description": description_for_slot(slot_id),
		"icon": icon_for_slot(slot_id),
		"is_building": is_building_slot(slot_id),
		"is_draggable": not is_non_draggable_slot(slot_id),
	})


static func _color_name(tier: int) -> String:
	var raw: String = EnergyTier.debug_name(tier)
	return raw.substr(0, 1) + raw.substr(1).to_lower()
