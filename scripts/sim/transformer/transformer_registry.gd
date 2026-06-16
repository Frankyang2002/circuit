extends RefCounted
class_name TransformerRegistry

const EnergyTier = preload("../energy/energy_tier.gd")
const TransformerRuntimeState = preload("transformer_runtime_state.gd")

var _transformers: Dictionary = {}
var _revision: int = 0


func get_revision() -> int:
	return _revision


func register_transformer(
	node_id: int,
	input_tier: int,
	output_tier: int,
	enabled: bool = true,
	input_queue_capacity: int = 3,
	processing_slot_count: int = 1,
	output_buffer_capacity: int = 1,
) -> void:
	if not _is_valid_configuration(input_tier, output_tier):
		enabled = false
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime != null:
		if (
			runtime.input_tier == input_tier
			and runtime.output_tier == output_tier
			and runtime.enabled == enabled
			and runtime.input_queue_capacity == input_queue_capacity
			and runtime.processing_slot_count == processing_slot_count
			and runtime.output_buffer_capacity == output_buffer_capacity
		):
			return
		runtime.input_tier = input_tier
		runtime.output_tier = output_tier
		runtime.enabled = enabled and _is_valid_configuration(input_tier, output_tier)
		runtime.input_queue_capacity = maxi(1, input_queue_capacity)
		runtime.processing_slot_count = maxi(1, processing_slot_count)
		runtime.output_buffer_capacity = maxi(1, output_buffer_capacity)
		_bump_revision()
		return
	var created := TransformerRuntimeState.new()
	created.transformer_node_id = node_id
	created.input_tier = input_tier
	created.output_tier = output_tier
	created.enabled = enabled and _is_valid_configuration(input_tier, output_tier)
	created.input_queue_capacity = maxi(1, input_queue_capacity)
	created.processing_slot_count = maxi(1, processing_slot_count)
	created.output_buffer_capacity = maxi(1, output_buffer_capacity)
	_transformers[node_id] = created
	_bump_revision()


func unregister_transformer(node_id: int) -> void:
	if not _transformers.has(node_id):
		return
	_transformers.erase(node_id)
	_bump_revision()


func set_enabled(node_id: int, enabled: bool) -> void:
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime == null or runtime.enabled == enabled:
		return
	runtime.enabled = enabled and _is_valid_configuration(runtime.input_tier, runtime.output_tier)
	_bump_revision()


func set_configuration(node_id: int, input_tier: int, output_tier: int) -> void:
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime == null:
		return
	var valid: bool = _is_valid_configuration(input_tier, output_tier)
	if (
		runtime.input_tier == input_tier
		and runtime.output_tier == output_tier
		and runtime.enabled == valid
	):
		return
	runtime.input_tier = input_tier
	runtime.output_tier = output_tier
	runtime.enabled = valid
	_bump_revision()


func get_transformer_node_ids() -> Array[int]:
	var ids: Array[int] = []
	for node_id in _transformers.keys():
		ids.append(int(node_id))
	ids.sort()
	return ids


func get_runtime(node_id: int) -> TransformerRuntimeState:
	return _transformers.get(node_id)


func is_valid_for_routing(node_id: int, required_output_tier: int) -> bool:
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime == null or not runtime.enabled:
		return false
	return runtime.output_tier == required_output_tier


func get_input_tier_for_output(node_id: int, required_output_tier: int) -> int:
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime == null or not runtime.enabled or runtime.output_tier != required_output_tier:
		return -1
	return runtime.input_tier


static func _is_valid_configuration(input_tier: int, output_tier: int) -> bool:
	if not EnergyTier.is_valid(input_tier) or not EnergyTier.is_valid(output_tier):
		return false
	return absi(output_tier - input_tier) == 1


func clear() -> void:
	_transformers.clear()
	_bump_revision()


func _bump_revision() -> void:
	_revision += 1
