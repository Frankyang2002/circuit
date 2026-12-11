extends RefCounted
class_name TransformerRegistry

const EnergyTier = preload("../energy/energy_tier.gd")
const TransformerRules = preload("transformer_rules.gd")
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
	_apply_registration(
		node_id,
		input_tier,
		output_tier,
		false,
		TransformerRules.direction_from_tiers(input_tier, output_tier),
		enabled,
		input_queue_capacity,
		processing_slot_count,
		output_buffer_capacity,
	)


func register_generic_transformer(
	node_id: int,
	direction: int,
	enabled: bool = true,
	input_queue_capacity: int = 3,
	processing_slot_count: int = 1,
	output_buffer_capacity: int = 1,
) -> void:
	var placeholder_input: int = 1 if direction == TransformerRules.Direction.STEP_UP else 2
	var placeholder_output: int = (
		2 if direction == TransformerRules.Direction.STEP_UP else 1
	)
	_apply_registration(
		node_id,
		placeholder_input,
		placeholder_output,
		true,
		direction,
		enabled,
		input_queue_capacity,
		processing_slot_count,
		output_buffer_capacity,
	)


func _apply_registration(
	node_id: int,
	input_tier: int,
	output_tier: int,
	is_generic: bool,
	direction: int,
	enabled: bool,
	input_queue_capacity: int,
	processing_slot_count: int,
	output_buffer_capacity: int,
) -> void:
	var valid_enabled: bool = enabled
	if not is_generic and not _is_valid_configuration(input_tier, output_tier):
		valid_enabled = false
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime != null:
		if (
			runtime.input_tier == input_tier
			and runtime.output_tier == output_tier
			and runtime.is_generic == is_generic
			and runtime.direction == direction
			and runtime.enabled == valid_enabled
			and runtime.input_queue_capacity == input_queue_capacity
			and runtime.processing_slot_count == processing_slot_count
			and runtime.output_buffer_capacity == output_buffer_capacity
		):
			return
		runtime.input_tier = input_tier
		runtime.output_tier = output_tier
		runtime.is_generic = is_generic
		runtime.direction = direction
		runtime.enabled = valid_enabled
		runtime.input_queue_capacity = maxi(1, input_queue_capacity)
		runtime.processing_slot_count = maxi(1, processing_slot_count)
		runtime.output_buffer_capacity = maxi(1, output_buffer_capacity)
		_bump_revision()
		return
	var created := TransformerRuntimeState.new()
	created.transformer_node_id = node_id
	created.input_tier = input_tier
	created.output_tier = output_tier
	created.is_generic = is_generic
	created.direction = direction
	created.enabled = valid_enabled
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
	if runtime.is_generic:
		runtime.enabled = enabled
	else:
		runtime.enabled = enabled and _is_valid_configuration(runtime.input_tier, runtime.output_tier)
	_bump_revision()


func set_configuration(node_id: int, input_tier: int, output_tier: int) -> void:
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime == null or runtime.is_generic:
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
	runtime.direction = TransformerRules.direction_from_tiers(input_tier, output_tier)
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
	return runtime.accepts_output_side_tier(required_output_tier)


func get_input_tier_for_output(node_id: int, required_output_tier: int) -> int:
	var runtime: TransformerRuntimeState = _transformers.get(node_id)
	if runtime == null or not runtime.enabled:
		return TransformerRules.INVALID_TIER
	return runtime.get_input_tier_for_output_tier(required_output_tier)


static func _is_valid_configuration(input_tier: int, output_tier: int) -> bool:
	if not EnergyTier.is_valid(input_tier) or not EnergyTier.is_valid(output_tier):
		return false
	return absi(output_tier - input_tier) == 1


func clear() -> void:
	_transformers.clear()
	_bump_revision()


func _bump_revision() -> void:
	_revision += 1
