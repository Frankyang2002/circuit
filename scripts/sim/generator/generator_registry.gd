extends RefCounted
## Per-node generator capability. Universal nodes produce all tiers; dedicated nodes one tier.
class_name GeneratorRegistry

const EnergyTier = preload("../energy/energy_tier.gd")
const GeneratorRuntimeState = preload("generator_runtime_state.gd")

var _generators: Dictionary = {}
var _revision: int = 0


func get_revision() -> int:
	return _revision


func register_generator(
	node_id: int,
	producible_tiers: Array[int],
	enabled: bool = true,
	production_slot_count: int = 1,
	is_universal: bool = false,
	dedicated_tier: int = 0,
) -> void:
	var normalized: Array[int] = _normalize_tiers(producible_tiers)
	var slot_count: int = maxi(1, production_slot_count)
	if _generators.has(node_id):
		var existing: GeneratorRuntimeState = _generators[node_id]
		if (
			existing.enabled == enabled
			and existing.production_slot_count == slot_count
			and existing.is_universal == is_universal
			and existing.dedicated_tier == dedicated_tier
			and _tiers_equal(existing.producible_tiers, normalized)
		):
			return
		existing.producible_tiers = normalized
		existing.enabled = enabled
		existing.production_slot_count = slot_count
		existing.is_universal = is_universal
		existing.dedicated_tier = dedicated_tier
		_bump_revision()
		return
	var runtime := GeneratorRuntimeState.new()
	runtime.generator_node_id = node_id
	runtime.producible_tiers = normalized
	runtime.enabled = enabled
	runtime.production_slot_count = slot_count
	runtime.is_universal = is_universal
	runtime.dedicated_tier = dedicated_tier
	_generators[node_id] = runtime
	_bump_revision()


func register_dedicated_generator(
	node_id: int,
	tier: int,
	enabled: bool = true,
	production_slot_count: int = 1,
) -> void:
	register_generator(
		node_id,
		[tier] as Array[int],
		enabled,
		production_slot_count,
		false,
		tier,
	)


func register_universal_generator(
	node_id: int,
	enabled: bool = true,
	production_slot_count: int = 1,
) -> void:
	register_generator(
		node_id,
		EnergyTier.all_tiers(),
		enabled,
		production_slot_count,
		true,
		0,
	)


func unregister_generator(node_id: int) -> void:
	if not _generators.has(node_id):
		return
	_generators.erase(node_id)
	_bump_revision()


func set_enabled(node_id: int, enabled: bool) -> void:
	var runtime: GeneratorRuntimeState = _generators.get(node_id)
	if runtime == null or runtime.enabled == enabled:
		return
	runtime.enabled = enabled
	_bump_revision()


func set_producible_tiers(node_id: int, tiers: Array[int]) -> void:
	var runtime: GeneratorRuntimeState = _generators.get(node_id)
	if runtime == null:
		return
	var normalized: Array[int] = _normalize_tiers(tiers)
	if _tiers_equal(runtime.producible_tiers, normalized):
		return
	runtime.producible_tiers = normalized
	_bump_revision()


func set_production_slot_count(node_id: int, slot_count: int) -> void:
	var runtime: GeneratorRuntimeState = _generators.get(node_id)
	if runtime == null:
		return
	var normalized_count: int = maxi(1, slot_count)
	if runtime.production_slot_count == normalized_count:
		return
	runtime.production_slot_count = normalized_count
	_bump_revision()


func can_produce(node_id: int, tier: int) -> bool:
	var runtime: GeneratorRuntimeState = _generators.get(node_id)
	if runtime == null or not runtime.enabled:
		return false
	return tier in runtime.producible_tiers


func get_static_queue_cost(node_id: int) -> float:
	var runtime: GeneratorRuntimeState = _generators.get(node_id)
	if runtime == null:
		return 0.0
	return runtime.static_queue_cost


func get_generator_node_ids() -> Array[int]:
	var ids: Array[int] = []
	for node_id in _generators.keys():
		ids.append(int(node_id))
	ids.sort()
	return ids


func get_runtime(node_id: int) -> GeneratorRuntimeState:
	return _generators.get(node_id)


func _normalize_tiers(tiers: Array[int]) -> Array[int]:
	var normalized: Array[int] = []
	for tier in tiers:
		if EnergyTier.is_valid(tier) and tier not in normalized:
			normalized.append(tier)
	normalized.sort()
	return normalized


func _tiers_equal(a: Array[int], b: Array[int]) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i] != b[i]:
			return false
	return true


func clear() -> void:
	_generators.clear()
	_bump_revision()


func _bump_revision() -> void:
	_revision += 1
