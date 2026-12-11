extends Node
## Packet scene visuals: parent setup, binding, and position/tier sync from PacketSystem state.
class_name PacketVisualSync

const PacketBinding = preload("packet_binding.gd")
const PacketRecord = preload("packet_record.gd")
const PacketState = preload("packet_state.gd")
const PathInterpolator = preload("path_interpolator.gd")
const VisualLayers = preload("../../visual/visual_layers.gd")

var _packet_system: PacketSystem
var _binding: PacketBinding
var _packet_visual_parent: Node2D = null
var _pending_packet_visual_parent: Node2D = null


func configure(packet_system: PacketSystem) -> void:
	_packet_system = packet_system
	_binding = PacketBinding.new()
	_binding.name = "PacketBinding"
	add_child(_binding)
	_setup_packet_visual_parent()


func get_binding() -> PacketBinding:
	return _binding


func has_visual_parent() -> bool:
	return _packet_visual_parent != null


func create_visual_for_packet(packet_id: int) -> void:
	if _packet_visual_parent == null:
		return
	var packet: PacketRecord = _packet_system.get_packet(packet_id)
	if packet == null:
		return
	_binding.create_visual(
		packet_id,
		packet.request_id,
		packet.energy_tier,
		_packet_world_position(packet),
	)


func remove_visual(packet_id: int) -> void:
	if _binding != null:
		_binding.remove_visual(packet_id)


func clear_all_visuals() -> void:
	if _binding != null:
		for packet_id in _packet_system._packets.keys():
			_binding.remove_visual(int(packet_id))


func update_all_visuals() -> void:
	if _packet_visual_parent == null:
		_setup_packet_visual_parent()

	if _packet_visual_parent != null:
		_create_missing_packet_visuals()

	for packet_key in _packet_system._packets.keys():
		var packet_id := int(packet_key)
		var packet: PacketRecord = _packet_system._packets.get(packet_id)

		if packet == null or packet.state == PacketState.State.DESTROYED:
			continue

		if not _binding.has_visual(packet_id):
			continue

		if packet.state == PacketState.State.MOVING:
			_binding.update_visual_position(
				packet_id,
				_packet_world_position(packet),
			)
		elif packet.state == PacketState.State.ARRIVED:
			_binding.update_visual_position(
				packet_id,
				_sink_world_position(packet.sink_node_id),
			)
		elif packet.state in [
			PacketState.State.WAITING_AT_TRANSFORMER,
			PacketState.State.IN_TRANSFORMER,
			PacketState.State.WAITING_FOR_TRANSFORMER_OUTPUT,
		]:
			if packet.transformer_node_id > 0:
				_binding.update_visual_position(
					packet_id,
					_transformer_world_position(packet.transformer_node_id),
				)


func on_packet_admitted_to_transformer(packet_id: int, transformer_node_id: int) -> void:
	if _binding != null and _binding.has_visual(packet_id):
		_binding.update_visual_position(
			packet_id,
			_transformer_world_position(transformer_node_id),
		)


func sync_packet_energy_tier(packet_id: int, tier: int) -> void:
	if _binding != null:
		_binding.update_visual_tier(packet_id, tier)


func on_transformer_output_released(packet: PacketRecord) -> void:
	if packet == null or _binding == null:
		return
	_binding.update_visual_tier(packet.packet_id, packet.energy_tier)
	if _binding.has_visual(packet.packet_id):
		_binding.update_visual_position(
			packet.packet_id,
			_packet_world_position(packet),
		)


func _setup_packet_visual_parent() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return

	var main := tree.root.get_node_or_null("Main")
	if main == null:
		return

	var existing := main.get_node_or_null("PacketVisuals") as Node2D
	if existing != null:
		_finish_packet_visual_parent_setup(existing)
		return

	if _pending_packet_visual_parent != null:
		return

	var parent := Node2D.new()
	parent.name = "PacketVisuals"

	_pending_packet_visual_parent = parent

	main.add_child.call_deferred(parent)
	call_deferred("_finish_packet_visual_parent_setup", parent)


func _finish_packet_visual_parent_setup(parent: Node2D) -> void:
	if not is_instance_valid(parent):
		_pending_packet_visual_parent = null
		return

	if parent.get_parent() == null:
		await get_tree().process_frame

	if not is_instance_valid(parent) or parent.get_parent() == null:
		_pending_packet_visual_parent = null
		return

	_packet_visual_parent = parent
	_pending_packet_visual_parent = null

	_packet_visual_parent.z_index = VisualLayers.PACKETS
	_packet_visual_parent.z_as_relative = false

	if _binding != null:
		_binding.configure(_packet_visual_parent)

	_create_missing_packet_visuals()


func _create_missing_packet_visuals() -> void:
	if _binding == null or _packet_visual_parent == null or _packet_system == null:
		return

	for packet_key in _packet_system._packets.keys():
		var packet_id := int(packet_key)
		var packet: PacketRecord = _packet_system._packets.get(packet_id)

		if packet == null or packet.state != PacketState.State.MOVING:
			continue

		if _binding.has_visual(packet_id):
			continue

		_binding.create_visual(
			packet_id,
			packet.request_id,
			packet.energy_tier,
			_packet_world_position(packet),
		)


func _packet_world_position(packet: PacketRecord) -> Vector2:
	var sim = _packet_system._sim if _packet_system != null else null
	if sim == null or sim.graph == null:
		return Vector2.ZERO
	var edge = sim.graph.get_edge(packet.current_edge_id)
	if edge == null:
		return Vector2.ZERO
	var path: Array[Vector3i] = edge.get_grid_path()
	var wire_type: int = _edge_wire_type(edge)
	var edge_length: float = PathInterpolator.edge_length_cells(path, wire_type)
	var path_pos: Vector2 = PathInterpolator.position_along_path(
		path,
		packet.edge_progress,
		_grid_to_world_callable(),
		wire_type,
	)
	if edge_length <= 0.0:
		return path_pos
	if _is_packet_on_final_edge(packet) and packet.edge_progress >= edge_length - 0.35:
		var sink_pos: Vector2 = _sink_world_position(packet.sink_node_id)
		var blend: float = clampf(
			(packet.edge_progress - (edge_length - 0.35)) / 0.35,
			0.0,
			1.0,
		)
		return path_pos.lerp(sink_pos, blend)
	return path_pos


func _is_packet_on_final_edge(packet: PacketRecord) -> bool:
	var sim = _packet_system._sim if _packet_system != null else null
	if sim == null or sim.dispatcher == null:
		return false
	var route = sim.dispatcher.get_route(packet.route_id)
	if route == null:
		return false
	var edge_ids: Array[int] = route.get_edge_ids()
	if edge_ids.is_empty():
		return false
	return packet.route_edge_index >= edge_ids.size() - 1


func _sink_world_position(sink_node_id: int) -> Vector2:
	var sim = _packet_system._sim if _packet_system != null else null
	if sim == null or sim.graph == null or sink_node_id <= 0:
		return Vector2.ZERO
	var node = sim.graph.get_node(sink_node_id)
	if node == null:
		return Vector2.ZERO
	return _grid_to_world_callable().call(node.get_anchor_cell())


func _grid_to_world_callable() -> Callable:
	var sim = _packet_system._sim if _packet_system != null else null
	if sim != null and sim.binding != null and sim.binding.has_method("grid_to_world"):
		return Callable(sim.binding, "grid_to_world")
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var grid_manager: Node = tree.root.get_node_or_null("GridManager")
		if grid_manager != null and grid_manager.has_method("grid_to_world"):
			return Callable(grid_manager, "grid_to_world")
	return func(cell: Vector3i) -> Vector2:
		return Vector2(cell.x * 64.0, cell.y * 64.0)


func _transformer_world_position(transformer_node_id: int) -> Vector2:
	var sim = _packet_system._sim if _packet_system != null else null
	var node = sim.graph.get_node(transformer_node_id) if sim != null else null
	if node == null:
		return Vector2.ZERO
	return _grid_to_world_callable().call(node.get_anchor_cell())


func _edge_wire_type(edge) -> int:
	if edge != null and edge.has_method("get_wire_type"):
		return int(edge.get_wire_type())
	return 0
