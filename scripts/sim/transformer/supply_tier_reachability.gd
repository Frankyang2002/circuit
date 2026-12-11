extends RefCounted
class_name SupplyTierReachability

## Reachable sink tiers from current generators + transformer conversion capacity.
## One inventory token or placed transformer of a direction covers one hop.

const EnergyTier = preload("../energy/energy_tier.gd")
const TransformerRules = preload("transformer_rules.gd")


static func empty_sources() -> Dictionary:
	return {
		"tokens": [0, 0, 0, 0, 0],
		"universal": 0,
		"step_up": 0,
		"step_down": 0,
		"placed": [],
	}


static func collect_from_sim(sim) -> Dictionary:
	var sources: Dictionary = empty_sources()
	if sim == null:
		return sources
	_collect_placed_generators(sim, sources)
	_collect_inventory(sim, sources)
	_collect_transformers(sim, sources)
	return sources


static func has_any_supply(sources: Dictionary) -> bool:
	if int(sources.get("universal", 0)) > 0:
		return true
	var tokens: Array = sources.get("tokens", [])
	for amount in tokens:
		if int(amount) > 0:
			return true
	return not (sources.get("placed", []) as Array).is_empty()


static func can_supply_tier(sink_tier: int, sources: Dictionary) -> bool:
	return min_conversion_steps(sink_tier, sources) >= 0


static func reachable_sink_tiers(sources: Dictionary) -> Array[int]:
	var tiers: Array[int] = []
	for tier in EnergyTier.all_tiers():
		if can_supply_tier(tier, sources):
			tiers.append(tier)
	return tiers


static func min_conversion_steps(sink_tier: int, sources: Dictionary) -> int:
	if not EnergyTier.is_valid(sink_tier):
		return -1
	if int(sources.get("universal", 0)) > 0:
		return 0
	if _available_count_for_tier(sink_tier, sources) > 0:
		return 0
	var best: int = -1
	for gen_tier in range(EnergyTier.MIN_TIER, EnergyTier.MAX_TIER + 1):
		if _available_count_for_tier(gen_tier, sources) <= 0:
			continue
		var hops: int = TransformerRules.hop_count(gen_tier, sink_tier)
		if hops <= 0:
			return 0
		var tokens: int = (
			int(sources.get("step_up", 0))
			if sink_tier > gen_tier
			else int(sources.get("step_down", 0))
		)
		if tokens < hops:
			continue
		if best < 0 or hops < best:
			best = hops
	return best


static func _available_count_for_tier(tier: int, sources: Dictionary) -> int:
	if not EnergyTier.is_valid(tier):
		return 0
	var count: int = 0
	var tokens: Array = sources.get("tokens", [])
	var index: int = tier - 1
	if index >= 0 and index < tokens.size():
		count += maxi(0, int(tokens[index]))
	for placed in sources.get("placed", []):
		if bool(placed.get("universal", false)):
			continue
		if int(placed.get("tier", 0)) == tier:
			count += 1
	return count


static func _collect_placed_generators(sim, sources: Dictionary) -> void:
	var generators = _sim_get(sim, "generators")
	if generators == null or not generators.has_method("get_generator_node_ids"):
		return
	var placed: Array = sources["placed"]
	for node_id in generators.get_generator_node_ids():
		var runtime = generators.get_runtime(node_id) if generators.has_method("get_runtime") else null
		if runtime == null or not bool(runtime.enabled):
			continue
		if bool(runtime.is_universal):
			sources["universal"] = int(sources.get("universal", 0)) + 1
			placed.append({"tier": 0, "universal": true})
			continue
		var dedicated: int = int(runtime.dedicated_tier)
		if not EnergyTier.is_valid(dedicated) and runtime.producible_tiers is Array:
			for tier in runtime.producible_tiers:
				if EnergyTier.is_valid(int(tier)):
					dedicated = int(tier)
					break
		if EnergyTier.is_valid(dedicated):
			placed.append({"tier": dedicated, "universal": false})


static func _collect_inventory(sim, sources: Dictionary) -> void:
	var inventory = _inventory_from_sim(sim)
	if inventory == null:
		return
	var tokens: Array = sources["tokens"]
	for tier in EnergyTier.all_tiers():
		var index: int = tier - 1
		if index >= 0 and index < tokens.size() and inventory.has_method("get_generator_token_count"):
			tokens[index] = int(tokens[index]) + maxi(0, int(inventory.get_generator_token_count(tier)))
	if int(inventory.universal_generator_tokens) > 0:
		sources["universal"] = int(sources.get("universal", 0)) + int(inventory.universal_generator_tokens)
	sources["step_up"] = int(sources.get("step_up", 0)) + maxi(0, int(inventory.generic_step_up_tokens))
	sources["step_down"] = int(sources.get("step_down", 0)) + maxi(0, int(inventory.generic_step_down_tokens))


static func _collect_transformers(sim, sources: Dictionary) -> void:
	var transformers = _sim_get(sim, "transformers")
	if transformers == null or not transformers.has_method("get_transformer_node_ids"):
		return
	for node_id in transformers.get_transformer_node_ids():
		var runtime = transformers.get_runtime(node_id) if transformers.has_method("get_runtime") else null
		if runtime == null or not bool(runtime.enabled):
			continue
		var direction: int = int(runtime.direction)
		if direction == TransformerRules.Direction.STEP_DOWN:
			sources["step_down"] = int(sources.get("step_down", 0)) + 1
		else:
			sources["step_up"] = int(sources.get("step_up", 0)) + 1


static func _inventory_from_sim(sim):
	var upgrade_service = _sim_get(sim, "upgrade_service")
	if upgrade_service == null:
		return null
	return upgrade_service.inventory


static func _sim_get(sim, property_name: String):
	if sim == null:
		return null
	if sim is Dictionary:
		return sim.get(property_name, null)
	if property_name in sim:
		return sim.get(property_name)
	return null
