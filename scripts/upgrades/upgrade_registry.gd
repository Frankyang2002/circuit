extends RefCounted
class_name UpgradeRegistry

const UpgradeDefinition = preload("upgrade_definition.gd")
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
	return _definitions.get(upgrade_id)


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


func get_display(upgrade_id: String) -> Dictionary:
	var def = get_definition(upgrade_id)
	if def == null:
		return {}
	return {
		"upgrade_id": def.upgrade_id,
		"display_name": def.display_name,
		"description": def.description,
		"reward_type": def.reward_type,
		"tier": def.tier,
		"effect_type": def.effect_type,
		"target_scope": def.target_scope,
		"max_level": def.max_level,
		"repeatable": def.repeatable,
	}
