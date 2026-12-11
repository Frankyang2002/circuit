extends RefCounted
class_name UpgradeRegistry

const UpgradeDefinition = preload("upgrade_definition.gd")
const UpgradeDisplayText = preload("upgrade_display_text.gd")
const RewardType = preload("../progression/reward_type.gd")
const UpgradeType = preload("upgrade_type.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")

var _definitions: Dictionary = {}


func load_definitions(definitions: Array) -> void:
	_definitions.clear()
	for raw in definitions:
		if raw is UpgradeDefinition:
			_definitions[raw.upgrade_id] = raw


func get_definition(upgrade_id: String):
	var def = _definitions.get(upgrade_id)
	if def != null:
		return def
	if upgrade_id.begins_with("major_zone_t"):
		return _definitions.get("minor_zone_t%s" % upgrade_id.trim_prefix("major_zone_t"))
	return null


func get_all_ids() -> Array:
	return _definitions.keys()


func get_ids_for_reward_type(reward_type: int) -> Array:
	var ids: Array = []
	for upgrade_id in _definitions.keys():
		var def = _definitions[upgrade_id]
		if def.reward_type == reward_type:
			ids.append(upgrade_id)
	ids.sort()
	return ids


func get_display(upgrade_id: String, display_context = null) -> Dictionary:
	var def = get_definition(upgrade_id)
	if def == null:
		return {}
	var balance = null
	var state = null
	var modifiers = null
	var inventory = null
	if display_context != null:
		if display_context is Dictionary:
			balance = display_context.get("balance")
			state = display_context.get("state")
			modifiers = display_context.get("modifiers")
			inventory = display_context.get("inventory")
		else:
			if "balance" in display_context:
				balance = display_context.balance
			if "state" in display_context:
				state = display_context.state
			if "modifiers" in display_context:
				modifiers = display_context.modifiers
			if "inventory" in display_context:
				inventory = display_context.inventory
	return UpgradeDisplayText.get_display(def, balance, state, modifiers, inventory)
