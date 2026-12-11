extends RefCounted
## Maps graph node/edge IDs to scene Entity and Wire instances (weak refs).
## Prunes dead refs on access; cleared on run reset before graph.clear().
class_name GridGraphBinding

const GraphNodeKind = preload("graph/graph_node_kind.gd")

var _node_entities: Dictionary = {}
var _entity_node_ids: Dictionary = {}
var _edge_wire_refs: Dictionary = {}
var _edge_direct_connector_refs: Dictionary = {}
var _junction_entities: Dictionary = {}


func has_entity(entity: Node) -> bool:
	if entity == null:
		return false
	return _entity_node_ids.has(entity.get_instance_id())


func get_node_id(entity: Node) -> int:
	if entity == null:
		return -1
	return _entity_node_ids.get(entity.get_instance_id(), -1)


func bind_node(node_id: int, entity: Node) -> void:
	if entity == null:
		return
	_prune_dead_refs()
	_node_entities[node_id] = weakref(entity)
	_entity_node_ids[entity.get_instance_id()] = node_id


func get_entity(node_id: int) -> Node:
	_prune_dead_refs()
	var ref = _node_entities.get(node_id)
	if ref == null:
		return null
	var entity = ref.get_ref()
	if entity == null:
		_node_entities.erase(node_id)
		return null
	return entity


func bind_edge_wires(edge_id: int, wires: Array) -> void:
	var refs: Array = []
	for wire in wires:
		if wire != null:
			refs.append(weakref(wire))
	_edge_wire_refs[edge_id] = refs


func get_edge_wires(edge_id: int) -> Array:
	_prune_dead_refs()
	var refs = _edge_wire_refs.get(edge_id, [])
	var wires: Array = []
	for ref in refs:
		if ref == null:
			continue
		var wire = ref.get_ref()
		if wire != null:
			wires.append(wire)
	return wires


func bind_edge_direct_connector(edge_id: int, connector) -> void:
	if connector == null:
		_edge_direct_connector_refs.erase(edge_id)
		return
	if connector is Dictionary:
		_edge_direct_connector_refs[edge_id] = connector
	else:
		_edge_direct_connector_refs[edge_id] = weakref(connector)


func get_edge_direct_connector(edge_id: int):
	_prune_dead_refs()
	var entry = _edge_direct_connector_refs.get(edge_id)
	if entry == null:
		return null
	if entry is Dictionary:
		return entry
	if entry is WeakRef:
		return entry.get_ref()
	return entry


func has_edge_direct_connector(edge_id: int) -> bool:
	return get_edge_direct_connector(edge_id) != null


func unbind_edge(edge_id: int) -> void:
	_edge_wire_refs.erase(edge_id)
	_edge_direct_connector_refs.erase(edge_id)


func get_bound_edge_ids() -> Array[int]:
	var ids: Dictionary = {}
	for edge_id in _edge_wire_refs.keys():
		ids[int(edge_id)] = true
	for edge_id in _edge_direct_connector_refs.keys():
		ids[int(edge_id)] = true
	var result: Array[int] = []
	for edge_id in ids.keys():
		result.append(int(edge_id))
	result.sort()
	return result


func bind_junction(node_id: int, entity: Node) -> void:
	bind_node(node_id, entity)
	_junction_entities[node_id] = weakref(entity)


func get_junction(node_id: int) -> Node:
	return get_entity(node_id)


func unbind_node(node_id: int) -> void:
	var entity := get_entity(node_id)
	if entity != null:
		_entity_node_ids.erase(entity.get_instance_id())
	_node_entities.erase(node_id)
	_junction_entities.erase(node_id)


func clear_all() -> void:
	_node_entities.clear()
	_entity_node_ids.clear()
	_edge_wire_refs.clear()
	_edge_direct_connector_refs.clear()
	_junction_entities.clear()


func prune_dead_refs() -> void:
	_prune_dead_refs()


func _prune_dead_refs() -> void:
	for node_id in _node_entities.keys():
		var ref = _node_entities[node_id]
		if ref == null or ref.get_ref() == null:
			_node_entities.erase(node_id)
			_junction_entities.erase(node_id)

	for instance_id in _entity_node_ids.keys():
		var node_id: int = _entity_node_ids[instance_id]
		var ref = _node_entities.get(node_id)
		if ref == null or ref.get_ref() == null:
			_entity_node_ids.erase(instance_id)
			_node_entities.erase(node_id)
			_junction_entities.erase(node_id)

	for edge_id in _edge_wire_refs.keys():
		var refs: Array = _edge_wire_refs[edge_id]
		var live_refs: Array = []
		for ref in refs:
			if ref != null and ref.get_ref() != null:
				live_refs.append(ref)
		if live_refs.is_empty():
			_edge_wire_refs.erase(edge_id)
		else:
			_edge_wire_refs[edge_id] = live_refs

	for edge_id in _edge_direct_connector_refs.keys():
		var entry = _edge_direct_connector_refs[edge_id]
		if entry is WeakRef and entry.get_ref() == null:
			_edge_direct_connector_refs.erase(edge_id)
