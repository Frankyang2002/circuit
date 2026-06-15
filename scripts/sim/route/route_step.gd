extends RefCounted
class_name RouteStep

enum StepKind {
	WIRE_NODE,
	TRANSFORMER,
}

var _node_id: int = -1
var _incoming_edge_id: int = -1
var _energy_tier: int = 1
var _step_kind: StepKind = StepKind.WIRE_NODE
var _transformer_node_id: int = -1
var _tier_before: int = 1
var _tier_after: int = 1


func _init(
	node_id: int,
	incoming_edge_id: int,
	energy_tier: int,
	step_kind: StepKind = StepKind.WIRE_NODE,
	transformer_node_id: int = -1,
	tier_before: int = -1,
	tier_after: int = -1,
) -> void:
	_node_id = node_id
	_incoming_edge_id = incoming_edge_id
	_energy_tier = energy_tier
	_step_kind = step_kind
	_transformer_node_id = transformer_node_id
	_tier_before = energy_tier if tier_before < 0 else tier_before
	_tier_after = energy_tier if tier_after < 0 else tier_after


func get_node_id() -> int:
	return _node_id


func get_incoming_edge_id() -> int:
	return _incoming_edge_id


func get_energy_tier() -> int:
	return _energy_tier


func get_step_kind() -> StepKind:
	return _step_kind


func get_transformer_node_id() -> int:
	return _transformer_node_id


func get_tier_before() -> int:
	return _tier_before


func get_tier_after() -> int:
	return _tier_after


func is_transformer() -> bool:
	return _step_kind == StepKind.TRANSFORMER


func set_incoming_edge_id(incoming_edge_id: int) -> void:
	_incoming_edge_id = incoming_edge_id


func duplicate_step():
	return get_script().new(
		_node_id,
		_incoming_edge_id,
		_energy_tier,
		_step_kind,
		_transformer_node_id,
		_tier_before,
		_tier_after,
	)
