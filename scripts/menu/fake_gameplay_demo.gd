extends Control
class_name FakeGameplayDemo

const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
const PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
const WireFlowVisualScript = preload("res://scripts/visual/wire_flow_visual.gd")
const MenuDemoWireBuilder = preload("res://scripts/menu/menu_demo_wire_builder.gd")
const MenuDemoNetwork = preload("res://scripts/menu/menu_demo_network.gd")
const MenuDemoControllerScript = preload("res://scripts/menu/menu_demo_controller.gd")

const DEMO_ALPHA := 0.50
const LEFT_COLUMN_FRACTION := 0.52
const DEMO_WIDTH_FRACTION := 0.88
const DEMO_HEIGHT_FRACTION := 0.70

var _demo_clip: Control
var _demo_root: Node2D
var _wire_container: Node2D
var _entity_container: Node2D
var _packet_container: Node2D
var _flow_visual: Node2D
var _controller: MenuDemoController
var _cell_size: float = 64.0
var _generators: Dictionary = {}
var _sinks_by_route: Dictionary = {}
var _edge_paths: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	modulate = Color(1.0, 1.0, 1.0, DEMO_ALPHA)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_on_resized)
	_build_scene_tree()
	_edge_paths = MenuDemoNetwork.all_edge_paths()
	_layout_world()


func _on_resized() -> void:
	_layout_world()


func _build_scene_tree() -> void:
	_demo_clip = Control.new()
	_demo_clip.name = "DemoClip"
	_demo_clip.clip_contents = true
	_demo_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_demo_clip)

	_demo_root = Node2D.new()
	_demo_root.name = "DemoRoot"
	_demo_clip.add_child(_demo_root)

	_wire_container = Node2D.new()
	_wire_container.name = "DemoWireContainer"
	_demo_root.add_child(_wire_container)

	_entity_container = Node2D.new()
	_entity_container.name = "EntityContainer"
	_demo_root.add_child(_entity_container)

	_flow_visual = WireFlowVisualScript.new()
	_flow_visual.name = "DemoWireFlowVisual"
	_demo_root.add_child(_flow_visual)

	_packet_container = Node2D.new()
	_packet_container.name = "PacketContainer"
	_demo_root.add_child(_packet_container)

	_controller = MenuDemoControllerScript.new()
	_controller.name = "MenuDemoController"
	_demo_root.add_child(_controller)


func _layout_world() -> void:
	if _demo_clip == null or size.x <= 1.0 or size.y <= 1.0:
		return
	var left_width: float = size.x * LEFT_COLUMN_FRACTION
	var demo_width: float = left_width * DEMO_WIDTH_FRACTION
	var demo_height: float = size.y * DEMO_HEIGHT_FRACTION
	var grid_cells: Vector2i = MenuDemoNetwork.grid_size_cells()
	_cell_size = minf(demo_width / float(grid_cells.x), demo_height / float(grid_cells.y))
	var network_pixels := Vector2(float(grid_cells.x) * _cell_size, float(grid_cells.y) * _cell_size)
	_demo_clip.position = Vector2.ZERO
	_demo_clip.size = Vector2(left_width, size.y)
	_demo_root.position = Vector2(
		(left_width - network_pixels.x) * 0.5,
		(size.y - network_pixels.y) * 0.5,
	)
	_demo_root.scale = Vector2.ONE
	_rebuild_network()


func _demo_grid_to_world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * _cell_size, cell.y * _cell_size)


func _rebuild_network() -> void:
	if _wire_container == null or _entity_container == null or _flow_visual == null:
		return
	for child in _wire_container.get_children():
		child.queue_free()
	for child in _entity_container.get_children():
		child.queue_free()
	for child in _packet_container.get_children():
		child.queue_free()
	_generators.clear()
	_sinks_by_route.clear()

	var grid_to_world := Callable(self, "_demo_grid_to_world")
	MenuDemoWireBuilder.spawn_wires(_wire_container, _edge_paths, grid_to_world)
	_flow_visual.bind_visual_paths(_edge_paths, grid_to_world)

	var generator_cells: Dictionary = MenuDemoNetwork.generator_cells()
	var uni_generator: PowerSource = PowerSourceScene.instantiate() as PowerSource
	uni_generator.position = _demo_grid_to_world(generator_cells.get("uni", Vector3i.ZERO))
	_entity_container.add_child(uni_generator)
	uni_generator.configure_generator_visual(true)
	_generators["uni"] = uni_generator

	var green_generator: PowerSource = PowerSourceScene.instantiate() as PowerSource
	green_generator.position = _demo_grid_to_world(generator_cells.get("green", Vector3i.ZERO))
	_entity_container.add_child(green_generator)
	green_generator.configure_generator_visual(false, 1)
	_generators["green"] = green_generator

	var blue_generator: PowerSource = PowerSourceScene.instantiate() as PowerSource
	blue_generator.position = _demo_grid_to_world(generator_cells.get("blue", Vector3i.ZERO))
	_entity_container.add_child(blue_generator)
	blue_generator.configure_generator_visual(false, 2)
	_generators["blue"] = blue_generator

	for spec in MenuDemoNetwork.sink_specs():
		var sink: PowerSink = PowerSinkScene.instantiate() as PowerSink
		var cell: Vector3i = spec.get("cell", Vector3i.ZERO)
		sink.position = _demo_grid_to_world(cell)
		_entity_container.add_child(sink)
		sink.set_tier(int(spec.get("tier", 1)))
		sink.show_menu_demand_unpowered()
		var route_key: String = String(spec.get("route", ""))
		_sinks_by_route[route_key] = sink

	if _controller != null:
		_controller.setup(_packet_container, _generators, _sinks_by_route, grid_to_world)


func get_demo_clip() -> Control:
	return _demo_clip


func get_draw_order_index() -> int:
	return get_index()
