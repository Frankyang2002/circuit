extends RefCounted
## Serializes UpgradeState levels and inventory; modifiers are rebuilt on load.
class_name UpgradeSerialization

const SAVE_VERSION: int = 1


static func to_dictionary(service) -> Dictionary:
	if service == null:
		return {}
	return {
		"save_version": SAVE_VERSION,
		"state": service.state.to_dictionary() if service.state != null else {},
		"inventory": service.inventory.to_dictionary() if service.inventory != null else {},
		"candidate_sets": _candidate_sets_to_array(service.candidate_sets_by_milestone_key),
		"selected_upgrade_log": service.selected_upgrade_log.duplicate(true),
		"playfield_expanded_milestone_keys": service._playfield_expanded_milestone_keys.duplicate(),
	}


static func load_into(service, data: Dictionary) -> bool:
	if data.is_empty() or int(data.get("save_version", 0)) != SAVE_VERSION:
		return false
	if service.state != null:
		service.state.load_from_dictionary(data.get("state", {}))
	if service.inventory != null:
		service.inventory.load_from_dictionary(data.get("inventory", {}))
	service.candidate_sets_by_milestone_key.clear()
	for raw in data.get("candidate_sets", []):
		if raw is Dictionary:
			var set = service.RewardCandidateSet.from_dictionary(raw)
			service.candidate_sets_by_milestone_key[set.milestone_key] = set
	service.selected_upgrade_log = data.get("selected_upgrade_log", []).duplicate(true)
	service._playfield_expanded_milestone_keys = data.get(
		"playfield_expanded_milestone_keys",
		{},
	).duplicate()
	if service.modifiers != null:
		service.modifiers.configure(service.state, service.balance, service._sim.graph if service._sim != null else null)
	return true


static func _candidate_sets_to_array(candidate_sets: Dictionary) -> Array:
	var out: Array = []
	for key in candidate_sets.keys():
		var set = candidate_sets[key]
		if set != null and set.has_method("to_dictionary"):
			out.append(set.to_dictionary())
	return out
