class_name VisualLayers

const WIRES: int = 0
const WIRE_PREVIEW: int = 1
const JUNCTIONS: int = 2

const BUILDINGS: int = 10
const PACKETS: int = 20
const DEBUG_LABELS: int = 30
const OVERLAYS: int = 40
const INDICATORS: int = 60

const WIRE_JOINT_FILL: int = 0
const WIRE_JOINT_RING: int = 1
const WIRE_LINE_SHEATH: int = 2
const WIRE_LINE_CORE: int = 3


static func apply_wire_root(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = WIRES
	node.z_as_relative = false


static func apply_wire_preview_root(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = WIRE_PREVIEW
	node.z_as_relative = false


static func apply_junction_root(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = JUNCTIONS
	node.z_as_relative = false


static func apply_building_root(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = BUILDINGS
	node.z_as_relative = false


static func apply_packet_root(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = PACKETS
	node.z_as_relative = false


static func apply_debug_label(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = DEBUG_LABELS
	node.z_as_relative = false


static func apply_indicator_overlay(node: CanvasItem) -> void:
	if node == null:
		return
	node.z_index = INDICATORS
	node.z_as_relative = false


static func apply_wire_child(node: CanvasItem, layer_offset: int) -> void:
	if node == null:
		return
	node.z_index = WIRES + layer_offset
	node.z_as_relative = false
