extends Node
class_name PacketBinding

const PacketVisualScene = preload("../../../scenes/Entities/packet/PacketVisual.tscn")
const PacketVisualScript = preload("../../../scenes/Entities/packet/packet_visual.gd")
const VisualLayers = preload("../../visual/visual_layers.gd")

var _visuals: Dictionary = {}
var _world_parent: Node2D = null


func configure(world_parent: Node2D = null) -> void:
	_world_parent = world_parent


func create_visual(
	packet_id: int,
	request_id: int,
	tier: int,
	world_position: Vector2,
) -> Node2D:
	remove_visual(packet_id)
	var visual: Node2D = null
	if PacketVisualScene != null:
		visual = PacketVisualScene.instantiate()
	if visual == null and PacketVisualScript != null:
		visual = PacketVisualScript.new()
	if visual == null:
		return null
	if visual.has_method("configure"):
		visual.configure(packet_id, request_id, tier)
	visual.global_position = world_position
	VisualLayers.apply_packet_root(visual)
	var parent: Node = _resolve_parent()
	if parent != null:
		parent.add_child(visual)
	_visuals[packet_id] = weakref(visual)
	return visual


func update_visual_position(packet_id: int, world_position: Vector2) -> void:
	var visual = get_visual(packet_id)
	if visual != null:
		visual.global_position = world_position


func update_visual_tier(packet_id: int, tier: int) -> void:
	var visual = get_visual(packet_id)
	if visual != null and visual.has_method("set_energy_tier"):
		visual.set_energy_tier(tier)

func has_visual(packet_id: int) -> bool:
	if not _visuals.has(packet_id):
		return false

	var visual_ref = _visuals[packet_id]
	if visual_ref is WeakRef:
		return visual_ref.get_ref() != null

	return is_instance_valid(visual_ref)

func get_visual(packet_id: int) -> Node2D:
	var ref: WeakRef = _visuals.get(packet_id)
	if ref == null:
		return null
	var visual = ref.get_ref()
	if visual == null or not is_instance_valid(visual):
		_visuals.erase(packet_id)
		return null
	return visual


func remove_visual(packet_id: int) -> void:
	var visual = get_visual(packet_id)
	if visual != null and is_instance_valid(visual):
		visual.queue_free()
	_visuals.erase(packet_id)


func clear_all() -> void:
	for packet_id in _visuals.keys():
		remove_visual(int(packet_id))
	_visuals.clear()


func _resolve_parent() -> Node:
	if _world_parent != null:
		return _world_parent
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var main: Node = tree.root.get_node_or_null("Main")
	if main != null:
		var packet_parent: Node = main.get_node_or_null("PacketVisuals")
		if packet_parent != null:
			return packet_parent
		return main
	return tree.current_scene
