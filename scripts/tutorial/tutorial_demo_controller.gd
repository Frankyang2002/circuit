extends Control
class_name TutorialDemoController

## Isolated live demo for TutorialPopup. Uses real entity/wire visuals with
## LOCAL accelerated timings only — never mutates gameplay balance resources.

const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
const PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
const PacketVisualScene = preload("res://scenes/Entities/packet/PacketVisual.tscn")
const TransformerScene = preload("res://scenes/Entities/transformer/transformer.tscn")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const ProgressionBarScene = preload("res://scenes/ui/progression/progression_bar.tscn")
const LifeDisplayScene = preload("res://scenes/ui/run/life_display.tscn")
const WireFlowVisualScript = preload("res://scripts/visual/wire_flow_visual.gd")
const PowerLineVisualScript = preload("res://scripts/sim/power_line_visual.gd")
const PowerLineTowerMarkerScript = preload("res://scenes/Entities/power_line/power_line_tower_marker.gd")
const GeneratorFreeZoneStripesScript = preload("res://scripts/visual/generator_free_zone_stripes.gd")
const MenuDemoWireBuilder = preload("res://scripts/menu/menu_demo_wire_builder.gd")
const PathInterpolator = preload("res://scripts/sim/packet/path_interpolator.gd")
const TutorialDefinitionScript = preload("tutorial_definition.gd")
const TutorialSinkSimProxy = preload("res://scripts/tutorial/tutorial_sink_sim_proxy.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")
const SinkState = preload("res://scripts/sim/sink/sink_state.gd")

## Tutorial-local timings (seconds). Not GameBalance / SinkTimingConfig.
const WIRE_DISCONNECTED_HOLD := 0.55
const WIRE_CONNECT_HOLD := 0.35
const WIRE_PRODUCTION_DURATION := 0.7
const WIRE_PACKET_SPEED_CELLS := 4.5
const WIRE_DELIVERED_HOLD := 0.65
const WIRE_RESET_HOLD := 0.45

const SINK_PATIENCE_DURATION := 4.0
const SINK_CRITICAL_FRACTION := 0.33
const SINK_FAILED_HOLD := 0.7
const SINK_RESET_HOLD := 0.45

const SHORT_HOLD := 0.4
const PRODUCTION_DURATION := 0.55
const PACKET_SPEED_CELLS := 5.0
const DELIVERED_HOLD := 0.55
const RESET_HOLD := 0.4
const ZONE_PHASE_HOLD := 0.85
const SINK_LEVEL_NODE_ID := 9001
const SINK_LEVEL_LIFE_LOSS_STAGGER := 0.18
const SINK_LEVEL_LIFE_LOSS_HOLD := 0.45
const GENERATOR_LOAD_STAGE_HOLDS := [1.35, 1.35, 1.35, 1.5]
const GENERATOR_LOAD_STAGE_RAMP := 0.55
const GENERATOR_LOAD_STAGE_LOADS := [0.0, 0.40, 0.70, 1.0]
const PL_REVEAL_HOLD := 0.5
const PL_TRAVEL_DURATION := 1.1
const DEV_FILL_DURATION := 3.0
const DEV_MILESTONE_RATIO := 0.55
const DEV_UNLOCK_HOLD := 1.0
const DEV_RESET_HOLD := 0.45
const TRAFFIC_SLOW_SPEED := 2.2
const TRAFFIC_FAST_SPEED := 6.5
const TRAFFIC_SPACING := 0.55
const TRAFFIC_FAST_DELAY := 0.55
const TRAFFIC_HOLD := 0.7
const TRAFFIC_RESET := 0.4

const CELL_SIZE := 56.0

enum GeneratorFreePhase {
	SHOW_STRIPES,
	REJECT_GEN,
	WIRE_CROSS,
	HOLD,
	RESET_HOLD,
}

enum SinkLevelPhase {
	DEMO,
	FAILURE_HOLD,
	LIFE_LOSS,
	RESET_HOLD,
}

enum GeneratorLoadPhase {
	STAGE_HOLD,
	STAGE_RAMP,
	RESET_HOLD,
}

enum WirePhase {
	DISCONNECTED,
	CONNECTED,
	PRODUCING,
	PACKET,
	DELIVERED,
	RESET_HOLD,
}

enum SinkPhase {
	COUNTING,
	CRITICAL,
	FAILED,
	RESET_HOLD,
}

enum DeliveryPhase {
	PRODUCING,
	PACKET,
	DELIVERED,
	RESET_HOLD,
}

enum ZonePhase {
	SHOW_MATCH,
	REJECT_MISMATCH,
	SHOW_OTHER_ZONE,
	RESET_HOLD,
}

enum PowerLinePhase {
	POLES_ONLY,
	LINE_VISIBLE,
	PACKET,
	HOLD,
	RESET_HOLD,
}

enum DevPhase {
	FILLING,
	UNLOCKED,
	RESET_HOLD,
}

enum TransformerPhase {
	INVALID_PRODUCING,
	INVALID_PACKET,
	INVALID_HOLD,
	VALID_PRODUCING,
	VALID_PACKET,
	VALID_HOLD,
	RESET_HOLD,
}

enum TrafficPhase {
	SPAWN_SLOW,
	SPAWN_FAST,
	TRAVEL,
	HOLD,
	RESET_HOLD,
}

var _demo_type: int = TutorialDefinitionScript.DemoType.WIRE_BASICS
var _clip: Control
var _grid_draw: Control
var _ui_layer: Control
var _root: Node2D
var _wire_container: Node2D
var _entity_container: Node2D
var _packet_container: Node2D
var _flow_visual: Node2D
var _generator: PowerSource
var _sink: PowerSink
var _sink_b: PowerSink
var _transformer = null
var _transformer_b = null
var _packet = null
var _power_line = null
var _progression_bar = null
var _phase: int = 0
var _timer: float = 0.0
var _elapsed: float = 0.0
var _wire_path: Array[Vector3i] = []
var _path_before_tx: Array[Vector3i] = []
var _path_after_tx: Array[Vector3i] = []
var _active_path: Array[Vector3i] = []
var _invalid_chain_path: Array[Vector3i] = []
var _valid_branch_path: Array[Vector3i] = []
var _packet_tier: int = 1
var _output_tier: int = 1
var _cycle_index: int = 0
var _zone_cells_by_tier: Dictionary = {}
var _river_cells: Array[Vector2i] = []
var _highlight_tier: int = 1
var _grid_cols: int = 5
var _grid_rows: int = 3
var _unlock_cols: int = 4
var _unlock_rows: int = 3
var _pl_from: Vector3i = Vector3i.ZERO
var _pl_to: Vector3i = Vector3i.ZERO
var _dev_milestone_claimed: bool = false
var _dev_expanded: bool = false
var _dev_last_ratio: float = 0.0
var _mismatch_sink: PowerSink = null
var _tx_leg: int = 0
var _gfz_cells: Dictionary = {}
var _gfz_reject_marker: Label = null
var _sink_level_life_display: LifeDisplay = null
var _sink_level_sim: TutorialSinkSimProxy = null
var _sink_level_required_power: int = 2
var _sink_level_lives_remaining: int = 5
var _sink_level_life_loss_pending: int = 0
var _sink_level_demo_elapsed: float = 0.0
var _generator_load_elapsed: float = 0.0
var _generator_load_stage_index: int = 0
var _generator_load_ramp_start: float = 0.0
var _generator_load_ramp_target: float = 0.0
var _chain_block_marker: Label = null
var _running: bool = false
var _traffic_convoy: Array[Dictionary] = []
var _traffic_was_blocked: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_build_tree()
	resized.connect(_layout)


func setup_demo(demo_type: int) -> void:
	_demo_type = demo_type
	_running = false
	_clear_entities()
	_cycle_index = 0
	match _demo_type:
		TutorialDefinitionScript.DemoType.SINK_PATIENCE:
			_grid_cols = 5
			_grid_rows = 3
			_setup_sink_patience()
		TutorialDefinitionScript.DemoType.ZONES:
			_grid_cols = 6
			_grid_rows = 3
			_setup_zones()
		TutorialDefinitionScript.DemoType.GENERATOR_COLOURS:
			_grid_cols = 6
			_grid_rows = 3
			_setup_generator_colours()
		TutorialDefinitionScript.DemoType.UNIVERSAL_GENERATOR:
			_grid_cols = 6
			_grid_rows = 3
			_setup_universal_generator()
		TutorialDefinitionScript.DemoType.STEP_UP_TRANSFORMER:
			_grid_cols = 5
			_grid_rows = 3
			_setup_transformer_simple(true)
		TutorialDefinitionScript.DemoType.STEP_DOWN_TRANSFORMER:
			_grid_cols = 5
			_grid_rows = 3
			_setup_transformer_simple(false)
		TutorialDefinitionScript.DemoType.TRANSFORMER_NO_CHAIN:
			_grid_cols = 7
			_grid_rows = 3
			_setup_transformer_chain_contrast()
		TutorialDefinitionScript.DemoType.POWER_LINE:
			_grid_cols = 7
			_grid_rows = 3
			_setup_power_line()
		TutorialDefinitionScript.DemoType.GRID_DEVELOPMENT:
			_grid_cols = 7
			_grid_rows = 4
			_setup_grid_development()
		TutorialDefinitionScript.DemoType.GENERATOR_FREE_ZONE:
			_grid_cols = 6
			_grid_rows = 3
			_setup_generator_free_zone()
		TutorialDefinitionScript.DemoType.GENERATOR_LOAD:
			_grid_cols = 5
			_grid_rows = 3
			_setup_generator_load()
		TutorialDefinitionScript.DemoType.SINK_LEVEL_UP:
			_grid_cols = 5
			_grid_rows = 3
			_setup_sink_level_up()
		TutorialDefinitionScript.DemoType.POWER_TRAFFIC:
			_grid_cols = 7
			_grid_rows = 3
			_setup_power_traffic()
		_:
			_grid_cols = 5
			_grid_rows = 3
			_setup_wire_basics()
	_layout()
	_running = true
	set_process(true)


func reset_demo() -> void:
	_running = false
	set_process(false)
	_clear_entities()
	_phase = 0
	_timer = 0.0
	_elapsed = 0.0
	_cycle_index = 0


func start_loop() -> void:
	if _demo_type < 0:
		return
	setup_demo(_demo_type)


func _process(delta: float) -> void:
	if not _running:
		return
	## Demo ignores Engine.time_scale so 2x gameplay speed does not accelerate it.
	var step: float = delta
	if Engine.time_scale > 0.0001:
		step = delta / Engine.time_scale
	match _demo_type:
		TutorialDefinitionScript.DemoType.SINK_PATIENCE:
			_tick_sink_patience(step)
		TutorialDefinitionScript.DemoType.ZONES:
			_tick_zones(step)
		TutorialDefinitionScript.DemoType.GENERATOR_COLOURS:
			_tick_generator_colours(step)
		TutorialDefinitionScript.DemoType.UNIVERSAL_GENERATOR:
			_tick_universal_generator(step)
		TutorialDefinitionScript.DemoType.STEP_UP_TRANSFORMER, TutorialDefinitionScript.DemoType.STEP_DOWN_TRANSFORMER:
			_tick_transformer_simple(step)
		TutorialDefinitionScript.DemoType.TRANSFORMER_NO_CHAIN:
			_tick_transformer_chain_contrast(step)
		TutorialDefinitionScript.DemoType.POWER_LINE:
			_tick_power_line(step)
		TutorialDefinitionScript.DemoType.GRID_DEVELOPMENT:
			_tick_grid_development(step)
		TutorialDefinitionScript.DemoType.GENERATOR_FREE_ZONE:
			_tick_generator_free_zone(step)
		TutorialDefinitionScript.DemoType.GENERATOR_LOAD:
			_tick_generator_load(step)
		TutorialDefinitionScript.DemoType.SINK_LEVEL_UP:
			_tick_sink_level_up(step)
		TutorialDefinitionScript.DemoType.POWER_TRAFFIC:
			_tick_power_traffic(step)
		_:
			_tick_wire_basics(step)


func _build_tree() -> void:
	_clip = Control.new()
	_clip.name = "DemoClip"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_clip)

	_grid_draw = Control.new()
	_grid_draw.name = "DemoGrid"
	_grid_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid_draw.draw.connect(_draw_demo_backdrop)
	_clip.add_child(_grid_draw)

	_root = Node2D.new()
	_root.name = "DemoRoot"
	_clip.add_child(_root)

	_wire_container = Node2D.new()
	_wire_container.name = "WireContainer"
	_root.add_child(_wire_container)

	_entity_container = Node2D.new()
	_entity_container.name = "EntityContainer"
	_root.add_child(_entity_container)

	_flow_visual = WireFlowVisualScript.new()
	_flow_visual.name = "TutorialWireFlow"
	_root.add_child(_flow_visual)

	_packet_container = Node2D.new()
	_packet_container.name = "PacketContainer"
	_root.add_child(_packet_container)

	_ui_layer = Control.new()
	_ui_layer.name = "DemoUI"
	_ui_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip.add_child(_ui_layer)


func _layout() -> void:
	if _clip == null or size.x < 8.0 or size.y < 8.0:
		return
	_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _grid_draw != null:
		_grid_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_grid_draw.queue_redraw()
	if _ui_layer != null:
		_ui_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grid_w: float = float(_grid_cols) * CELL_SIZE
	var grid_h: float = float(_grid_rows) * CELL_SIZE
	var top_pad: float = 0.0
	if _demo_type == TutorialDefinitionScript.DemoType.GRID_DEVELOPMENT:
		top_pad = 52.0
	_root.position = Vector2((size.x - grid_w) * 0.5, top_pad + (size.y - top_pad - grid_h) * 0.5)
	if _demo_type == TutorialDefinitionScript.DemoType.SINK_LEVEL_UP:
		_layout_sink_level_life_display()
	if _progression_bar != null:
		_progression_bar.position = Vector2((size.x - 420.0) * 0.5, 8.0)
		_progression_bar.size = Vector2(420.0, 44.0)


func _draw_demo_backdrop() -> void:
	if _grid_draw == null or _root == null:
		return
	var origin: Vector2 = _root.position
	_draw_zones(origin)
	_draw_generator_free_zones(origin)
	_draw_river(origin)
	_draw_unlock_mask(origin)
	## Grid lines sit on cell edges; entity positions are cell centres (GridManager style).
	var line_colour := Color(1, 1, 1, 0.08)
	var left: float = origin.x - CELL_SIZE * 0.5
	var top: float = origin.y - CELL_SIZE * 0.5
	for x in range(_grid_cols + 1):
		var px: float = left + float(x) * CELL_SIZE
		_grid_draw.draw_line(
			Vector2(px, top),
			Vector2(px, top + float(_grid_rows) * CELL_SIZE),
			line_colour,
			1.0,
		)
	for y in range(_grid_rows + 1):
		var py: float = top + float(y) * CELL_SIZE
		_grid_draw.draw_line(
			Vector2(left, py),
			Vector2(left + float(_grid_cols) * CELL_SIZE, py),
			line_colour,
			1.0,
		)


func _cell_rect(origin: Vector2, cell: Vector2i) -> Rect2:
	var center: Vector2 = origin + Vector2(float(cell.x) * CELL_SIZE, float(cell.y) * CELL_SIZE)
	return Rect2(center - Vector2(CELL_SIZE, CELL_SIZE) * 0.5, Vector2(CELL_SIZE, CELL_SIZE))


func _draw_zones(origin: Vector2) -> void:
	if _zone_cells_by_tier.is_empty():
		return
	for tier_key in _zone_cells_by_tier.keys():
		var tier: int = int(tier_key)
		var cells: Dictionary = _zone_cells_by_tier[tier_key]
		var fill: Color = GlobalColoursScript.tier_fill(tier)
		var outline: Color = GlobalColoursScript.tier_outline(tier)
		fill.a = GlobalColoursScript.ZONE_FILL_ALPHA
		outline.a = GlobalColoursScript.ZONE_OUTLINE_ALPHA
		if _demo_type == TutorialDefinitionScript.DemoType.ZONES and tier != _highlight_tier:
			fill.a *= 0.55
			outline.a *= 0.65
		for key in cells.keys():
			var coord: Vector2i = key as Vector2i
			var rect: Rect2 = _cell_rect(origin, coord).grow(-2.0)
			_grid_draw.draw_rect(rect, fill, true)
			_grid_draw.draw_rect(rect, outline, false, 2.0)


func _draw_generator_free_zones(origin: Vector2) -> void:
	if _gfz_cells.is_empty():
		return
	for key in _gfz_cells.keys():
		var coord: Vector2i = key as Vector2i
		var rect: Rect2 = _cell_rect(origin, coord).grow(-2.0)
		GeneratorFreeZoneStripesScript.draw_in_rect(_grid_draw, rect)


func _draw_river(origin: Vector2) -> void:
	for cell in _river_cells:
		var rect: Rect2 = _cell_rect(origin, cell)
		_grid_draw.draw_rect(rect, MapTerrainColours.RIVER_COLOUR, true)
		_grid_draw.draw_rect(rect, MapTerrainColours.RIVER_OUTLINE_COLOUR, false, 1.5)


func _draw_unlock_mask(origin: Vector2) -> void:
	if _demo_type != TutorialDefinitionScript.DemoType.GRID_DEVELOPMENT:
		return
	var locked := MapTerrainColours.LOCKED_GROUND_COLOUR
	locked.a = 0.72
	for x in range(_grid_cols):
		for y in range(_grid_rows):
			if x < _unlock_cols and y < _unlock_rows:
				continue
			_grid_draw.draw_rect(_cell_rect(origin, Vector2i(x, y)), locked, true)


func _demo_grid_to_world(cell: Vector3i) -> Vector2:
	## Matches GridManager.grid_to_world: cell coordinate is the entity centre.
	return Vector2(float(cell.x) * CELL_SIZE, float(cell.y) * CELL_SIZE)


func _demo_grid_to_global(cell: Vector3i) -> Vector2:
	if _root == null:
		return _demo_grid_to_world(cell)
	return _root.to_global(_demo_grid_to_world(cell))


func _clear_entities() -> void:
	_clear_traffic_packets(true)
	_free_packet()
	_free_children_immediate(_wire_container)
	_free_children_immediate(_entity_container)
	if _ui_layer != null:
		_free_children_immediate(_ui_layer)
	if _flow_visual != null and _flow_visual.has_method("reset_for_run"):
		_flow_visual.reset_for_run()
	_generator = null
	_sink = null
	_sink_b = null
	_mismatch_sink = null
	_transformer = null
	_transformer_b = null
	_power_line = null
	_progression_bar = null
	_clear_chain_block_marker()
	_wire_path.clear()
	_path_before_tx.clear()
	_path_after_tx.clear()
	_active_path.clear()
	_invalid_chain_path.clear()
	_valid_branch_path.clear()
	_zone_cells_by_tier.clear()
	_river_cells.clear()
	_gfz_cells.clear()
	_clear_gfz_reject_marker()
	_sink_level_life_display = null
	_sink_level_sim = null
	_sink_level_lives_remaining = 5
	_sink_level_life_loss_pending = 0
	_sink_level_demo_elapsed = 0.0
	_generator_load_elapsed = 0.0
	_generator_load_stage_index = 0
	_generator_load_ramp_start = 0.0
	_generator_load_ramp_target = 0.0
	_dev_milestone_claimed = false
	_dev_expanded = false
	_dev_last_ratio = 0.0
	_unlock_cols = _grid_cols
	_unlock_rows = _grid_rows
	if _grid_draw != null:
		_grid_draw.queue_redraw()


func _free_children_immediate(parent: Node) -> void:
	if parent == null:
		return
	while parent.get_child_count() > 0:
		var child: Node = parent.get_child(0)
		parent.remove_child(child)
		child.free()


func _spawn_generator(cell: Vector3i, universal: bool, tier: int) -> PowerSource:
	var gen: PowerSource = PowerSourceScene.instantiate() as PowerSource
	gen.configure_generator_visual(universal, tier)
	gen.position = _demo_grid_to_world(cell)
	_entity_container.add_child(gen)
	return gen


func _spawn_sink(cell: Vector3i, tier: int) -> PowerSink:
	var sink: PowerSink = PowerSinkScene.instantiate() as PowerSink
	sink.set_tier(tier)
	sink.position = _demo_grid_to_world(cell)
	_entity_container.add_child(sink)
	sink.show_menu_demand_unpowered()
	return sink


func _spawn_transformer(cell: Vector3i, step_up: bool):
	var transformer = TransformerScene.instantiate()
	if step_up:
		transformer.configure_generic_step_up()
	else:
		transformer.configure_generic_step_down()
	transformer.position = _demo_grid_to_world(cell)
	_entity_container.add_child(transformer)
	return transformer


func _spawn_wire_visuals_for(paths: Array) -> void:
	_clear_wire_visuals()
	var typed_paths: Array = []
	for path_variant in paths:
		typed_paths.append(_as_typed_path(path_variant))
	var grid_to_world := Callable(self, "_demo_grid_to_world")
	MenuDemoWireBuilder.spawn_wires(_wire_container, typed_paths, grid_to_world)
	if _flow_visual != null and _flow_visual.has_method("bind_visual_paths"):
		_flow_visual.bind_visual_paths(typed_paths, grid_to_world)


func _as_typed_path(path_variant) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	if typeof(path_variant) != TYPE_ARRAY:
		return path
	for cell in path_variant:
		path.append(cell as Vector3i)
	return path


func _clear_wire_visuals() -> void:
	_free_children_immediate(_wire_container)
	_power_line = null
	if _flow_visual != null and _flow_visual.has_method("reset_for_run"):
		_flow_visual.reset_for_run()


func _spawn_packet_at(cell: Vector3i, tier: int) -> void:
	_free_packet()
	_packet = PacketVisualScene.instantiate()
	_packet_container.add_child(_packet)
	_packet.configure(-1, -1, tier)
	_packet.position = _demo_grid_to_world(cell)
	_packet_tier = tier
	_elapsed = 0.0


func _free_packet() -> void:
	if _packet != null and is_instance_valid(_packet):
		var packet_node: Node = _packet
		_packet = null
		if packet_node.get_parent() != null:
			packet_node.get_parent().remove_child(packet_node)
		packet_node.free()
	_packet = null


## --- Generator-free zone ---------------------------------------------------

func _setup_generator_free_zone() -> void:
	## Striped corridor in the middle; generator left, sink right, wire crosses stripes.
	_gfz_cells = _cell_set([
		Vector2i(2, 0),
		Vector2i(2, 1),
		Vector2i(2, 2),
		Vector2i(3, 0),
		Vector2i(3, 1),
		Vector2i(3, 2),
	])
	_generator = _spawn_generator(Vector3i(0, 1, 0), false, 1)
	_sink = _spawn_sink(Vector3i(5, 1, 0), 1)
	_wire_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
		Vector3i(5, 1, 0),
	]
	_phase = GeneratorFreePhase.SHOW_STRIPES
	_timer = ZONE_PHASE_HOLD
	if _grid_draw != null:
		_grid_draw.queue_redraw()


func _tick_generator_free_zone(delta: float) -> void:
	match _phase:
		GeneratorFreePhase.SHOW_STRIPES:
			_timer -= delta
			if _timer <= 0.0:
				_show_gfz_reject_marker()
				_phase = GeneratorFreePhase.REJECT_GEN
				_timer = ZONE_PHASE_HOLD
		GeneratorFreePhase.REJECT_GEN:
			_timer -= delta
			if _gfz_reject_marker != null:
				var pulse: float = 0.35 + 0.35 * absf(sin(_timer * 10.0))
				_gfz_reject_marker.modulate = Color(1.0, 0.35, 0.35, pulse)
			if _timer <= 0.0:
				_clear_gfz_reject_marker()
				_spawn_wire_visuals_for([_wire_path])
				_phase = GeneratorFreePhase.WIRE_CROSS
				_timer = SHORT_HOLD
		GeneratorFreePhase.WIRE_CROSS:
			_timer -= delta
			if _timer <= 0.0:
				_phase = GeneratorFreePhase.HOLD
				_timer = DELIVERED_HOLD
				if _sink != null:
					_sink.show_menu_demand_powered()
		GeneratorFreePhase.HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_clear_wire_visuals()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
				_phase = GeneratorFreePhase.RESET_HOLD
				_timer = RESET_HOLD
		GeneratorFreePhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_setup_generator_free_zone()


func _show_gfz_reject_marker() -> void:
	_clear_gfz_reject_marker()
	_gfz_reject_marker = Label.new()
	_gfz_reject_marker.text = "✕"
	_gfz_reject_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gfz_reject_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gfz_reject_marker.add_theme_font_size_override("font_size", 28)
	_gfz_reject_marker.add_theme_color_override("font_color", Color(0.85, 0.3, 0.3, 1.0))
	_gfz_reject_marker.size = Vector2(36, 36)
	var mid: Vector2 = (
		_demo_grid_to_world(Vector3i(2, 1, 0)) + _demo_grid_to_world(Vector3i(3, 1, 0))
	) * 0.5
	_gfz_reject_marker.position = mid - _gfz_reject_marker.size * 0.5
	_packet_container.add_child(_gfz_reject_marker)


func _clear_gfz_reject_marker() -> void:
	if _gfz_reject_marker != null and is_instance_valid(_gfz_reject_marker):
		var marker: Node = _gfz_reject_marker
		_gfz_reject_marker = null
		if marker.get_parent() != null:
			marker.get_parent().remove_child(marker)
		marker.free()
	_gfz_reject_marker = null


## --- Generator load --------------------------------------------------------

func _setup_generator_load() -> void:
	_wire_path = [
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
	]
	_generator = _spawn_generator(Vector3i(2, 1, 0), false, 1)
	_spawn_wire_visuals_for([_wire_path])
	_generator.show_menu_production(1, 0.0)
	_generator_load_elapsed = 0.0
	_generator_load_stage_index = 0
	_generator_load_ramp_start = 0.0
	_generator_load_ramp_target = 0.0
	_apply_generator_load_visual(GENERATOR_LOAD_STAGE_LOADS[0])
	_phase = GeneratorLoadPhase.STAGE_HOLD
	_timer = GENERATOR_LOAD_STAGE_HOLDS[0]


func _tick_generator_load(delta: float) -> void:
	match _phase:
		GeneratorLoadPhase.STAGE_HOLD:
			_generator_load_elapsed += delta
			_apply_generator_load_visual(GENERATOR_LOAD_STAGE_LOADS[_generator_load_stage_index])
			_timer -= delta
			if _timer <= 0.0:
				if _generator_load_stage_index >= GENERATOR_LOAD_STAGE_LOADS.size() - 1:
					_phase = GeneratorLoadPhase.RESET_HOLD
					_timer = RESET_HOLD
				else:
					_generator_load_ramp_start = GENERATOR_LOAD_STAGE_LOADS[_generator_load_stage_index]
					_generator_load_stage_index += 1
					_generator_load_ramp_target = GENERATOR_LOAD_STAGE_LOADS[_generator_load_stage_index]
					_phase = GeneratorLoadPhase.STAGE_RAMP
					_timer = GENERATOR_LOAD_STAGE_RAMP
		GeneratorLoadPhase.STAGE_RAMP:
			_generator_load_elapsed += delta
			var blend: float = 1.0 - clampf(_timer / GENERATOR_LOAD_STAGE_RAMP, 0.0, 1.0)
			var load: float = lerpf(_generator_load_ramp_start, _generator_load_ramp_target, blend)
			_apply_generator_load_visual(load)
			_timer -= delta
			if _timer <= 0.0:
				_apply_generator_load_visual(_generator_load_ramp_target)
				_phase = GeneratorLoadPhase.STAGE_HOLD
				_timer = GENERATOR_LOAD_STAGE_HOLDS[_generator_load_stage_index]
		GeneratorLoadPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				if _generator != null:
					_generator.clear_tutorial_load_override()
				_setup_generator_load()


func _apply_generator_load_visual(load: float) -> void:
	if _generator == null:
		return
	_generator.set_tutorial_load_override(load)
	_generator.show_menu_production(1, fmod(_generator_load_elapsed * 0.45, 1.0))


## --- Sink level-up ---------------------------------------------------------

func _setup_sink_level_up() -> void:
	_teardown_sink_level_demo_sink()
	_sink_level_required_power = 2
	_sink_level_demo_elapsed = 0.0
	_sink_level_lives_remaining = 5
	_sink_level_life_loss_pending = 0
	_ensure_sink_level_life_display()
	_sink_level_life_display.update_hearts(_sink_level_lives_remaining)
	_layout_sink_level_life_display()
	_begin_sink_level_demo()
	_phase = SinkLevelPhase.DEMO
	_timer = 0.0


func _tick_sink_level_up(delta: float) -> void:
	match _phase:
		SinkLevelPhase.DEMO:
			_sink_level_demo_elapsed += delta
			if _sink_level_sim != null:
				_sink_level_sim.sinks.advance(delta)
			var runtime = _sink_level_sim.sinks.get_runtime_state(SINK_LEVEL_NODE_ID)
			if runtime != null and runtime.state == SinkState.State.FAILED:
				_phase = SinkLevelPhase.FAILURE_HOLD
				_timer = SINK_FAILED_HOLD
		SinkLevelPhase.FAILURE_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_sink_level_life_loss_pending = _sink_level_required_power
				_phase = SinkLevelPhase.LIFE_LOSS
				_timer = 0.0
		SinkLevelPhase.LIFE_LOSS:
			_timer -= delta
			if _timer > 0.0:
				return
			if _sink_level_life_loss_pending > 0:
				_sink_level_lives_remaining = _lose_sink_level_life()
				_sink_level_life_loss_pending -= 1
				if _sink_level_life_loss_pending > 0:
					_timer = SINK_LEVEL_LIFE_LOSS_STAGGER
				else:
					_timer = SINK_LEVEL_LIFE_LOSS_HOLD
			else:
				_teardown_sink_level_demo_sink()
				_phase = SinkLevelPhase.RESET_HOLD
				_timer = RESET_HOLD
		SinkLevelPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_setup_sink_level_up()


func _begin_sink_level_demo() -> void:
	_sink_level_sim = TutorialSinkSimProxy.new(SINK_PATIENCE_DURATION)
	_sink = _spawn_sim_sink(Vector3i(2, 1, 0))
	_register_level2_sink_demand(SINK_LEVEL_NODE_ID)
	_sink.bind_simulation_proxy(_sink_level_sim, SINK_LEVEL_NODE_ID)


func _register_level2_sink_demand(sink_node_id: int) -> void:
	var sinks = _sink_level_sim.sinks
	sinks.register_sink(
		sink_node_id,
		1,
		0.0,
		{"start_state": SinkState.State.UNPOWERED},
	)
	var runtime = sinks.get_runtime_state(sink_node_id)
	runtime.visual_tier = _sink_level_required_power
	sinks._begin_demand_cycle(runtime)


func _spawn_sim_sink(cell: Vector3i) -> PowerSink:
	var sink: PowerSink = PowerSinkScene.instantiate() as PowerSink
	sink.set_tier(1)
	sink.position = _demo_grid_to_world(cell)
	_entity_container.add_child(sink)
	return sink


func _teardown_sink_level_demo_sink() -> void:
	if _sink != null and is_instance_valid(_sink):
		_sink.set_process(false)
		_sink.queue_free()
	_sink = null
	_sink_level_sim = null


func _ensure_sink_level_life_display() -> void:
	if _sink_level_life_display != null and is_instance_valid(_sink_level_life_display):
		return
	_sink_level_life_display = LifeDisplayScene.instantiate() as LifeDisplay
	_sink_level_life_display.scale = Vector2(0.82, 0.82)
	_ui_layer.add_child(_sink_level_life_display)


func _layout_sink_level_life_display() -> void:
	if _sink_level_life_display == null or _root == null:
		return
	var anchor: Vector2 = _root.position + _demo_grid_to_world(Vector3i(2, 1, 0))
	var display_size: Vector2 = (
		_sink_level_life_display.custom_minimum_size * _sink_level_life_display.scale
	)
	_sink_level_life_display.position = Vector2(
		anchor.x - display_size.x * 0.5,
		anchor.y - display_size.y - 52.0,
	)


func _lose_sink_level_life() -> int:
	if _sink_level_life_display == null:
		return maxi(_sink_level_lives_remaining - 1, 0)
	return _sink_level_life_display.animate_lose_life(_sink_level_lives_remaining)


## --- Wire basics -----------------------------------------------------------

func _setup_wire_basics() -> void:
	_wire_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
	]
	_generator = _spawn_generator(_wire_path[0], false, 1)
	_sink = _spawn_sink(_wire_path[_wire_path.size() - 1], 1)
	_phase = WirePhase.DISCONNECTED
	_timer = WIRE_DISCONNECTED_HOLD
	_elapsed = 0.0


func _tick_wire_basics(delta: float) -> void:
	match _phase:
		WirePhase.DISCONNECTED:
			_timer -= delta
			if _timer <= 0.0:
				_spawn_wire_visuals_for([_wire_path])
				_phase = WirePhase.CONNECTED
				_timer = WIRE_CONNECT_HOLD
		WirePhase.CONNECTED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = WirePhase.PRODUCING
				_elapsed = 0.0
				if _generator != null:
					_generator.show_menu_production(1, 0.0)
		WirePhase.PRODUCING:
			_elapsed += delta
			var ratio: float = clampf(_elapsed / WIRE_PRODUCTION_DURATION, 0.0, 1.0)
			if _generator != null:
				_generator.show_menu_production(1, ratio)
			if _elapsed >= WIRE_PRODUCTION_DURATION:
				if _generator != null:
					_generator.hide_menu_production()
				_spawn_packet_at(_wire_path[0], 1)
				_active_path = _wire_path.duplicate()
				_phase = WirePhase.PACKET
		WirePhase.PACKET:
			if _advance_packet_along(_active_path, delta, WIRE_PACKET_SPEED_CELLS):
				if _sink != null:
					_sink.show_menu_demand_powered()
				_phase = WirePhase.DELIVERED
				_timer = WIRE_DELIVERED_HOLD
		WirePhase.DELIVERED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = WirePhase.RESET_HOLD
				_timer = WIRE_RESET_HOLD
				_clear_wire_visuals()
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
		WirePhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = WirePhase.DISCONNECTED
				_timer = WIRE_DISCONNECTED_HOLD
				_elapsed = 0.0


## --- Power traffic ---------------------------------------------------------

func _setup_power_traffic() -> void:
	_wire_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
		Vector3i(5, 1, 0),
		Vector3i(6, 1, 0),
	]
	_generator = _spawn_generator(_wire_path[0], false, 1)
	_sink = _spawn_sink(_wire_path[_wire_path.size() - 1], 1)
	_spawn_wire_visuals_for([_wire_path])
	_clear_traffic_packets(true)
	_phase = TrafficPhase.SPAWN_SLOW
	_timer = 0.0
	_elapsed = 0.0
	if _sink != null:
		_sink.show_menu_demand_unpowered()


func _tick_power_traffic(delta: float) -> void:
	match _phase:
		TrafficPhase.SPAWN_SLOW:
			_spawn_traffic_packet(0.0, TRAFFIC_SLOW_SPEED, 1)
			_phase = TrafficPhase.SPAWN_FAST
			_timer = TRAFFIC_FAST_DELAY
		TrafficPhase.SPAWN_FAST:
			_advance_traffic_convoy(delta)
			_timer -= delta
			if _timer <= 0.0:
				_spawn_traffic_packet(0.0, TRAFFIC_FAST_SPEED, 3)
				_phase = TrafficPhase.TRAVEL
		TrafficPhase.TRAVEL:
			if _advance_traffic_convoy(delta):
				if _sink != null:
					_sink.show_menu_demand_powered()
				_phase = TrafficPhase.HOLD
				_timer = TRAFFIC_HOLD
		TrafficPhase.HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = TrafficPhase.RESET_HOLD
				_timer = TRAFFIC_RESET
				_clear_traffic_packets()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
		TrafficPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = TrafficPhase.SPAWN_SLOW
				_timer = 0.0


func _spawn_traffic_packet(distance: float, speed: float, tier: int) -> void:
	var node = PacketVisualScene.instantiate()
	_packet_container.add_child(node)
	node.configure(-1, -1, tier)
	var car := {
		"node": node,
		"distance": distance,
		"speed": speed,
		"tier": tier,
	}
	_place_traffic_packet(car)
	_traffic_convoy.append(car)


func _place_traffic_packet(car: Dictionary) -> void:
	var node = car.get("node")
	if node == null or not is_instance_valid(node):
		return
	node.position = PathInterpolator.position_along_path(
		_wire_path,
		float(car.get("distance", 0.0)),
		Callable(self, "_demo_grid_to_world"),
	)


func _advance_traffic_convoy(delta: float) -> bool:
	if _traffic_convoy.is_empty():
		return true
	var total: float = PathInterpolator.edge_length_cells(_wire_path)
	## Front-to-back: farthest packet first so rear packets cannot overtake.
	var cars: Array[Dictionary] = []
	for car in _traffic_convoy:
		cars.append(car)
	for i in range(cars.size()):
		var farthest: int = i
		for j in range(i + 1, cars.size()):
			if float(cars[j].get("distance", 0.0)) > float(cars[farthest].get("distance", 0.0)):
				farthest = j
		if farthest != i:
			var swap: Dictionary = cars[i]
			cars[i] = cars[farthest]
			cars[farthest] = swap
	var previous_distance := INF
	var remaining: Array[Dictionary] = []
	for car in cars:
		var desired: float = float(car.get("distance", 0.0)) + float(car.get("speed", 0.0)) * delta
		var next_distance: float = desired
		if previous_distance < INF:
			var cap: float = previous_distance - TRAFFIC_SPACING
			if desired > cap + 0.0001:
				_traffic_was_blocked = true
			next_distance = minf(desired, cap)
		car["distance"] = next_distance
		_place_traffic_packet(car)
		previous_distance = next_distance
		if next_distance >= total:
			_free_traffic_node(car.get("node"))
		else:
			remaining.append(car)
	_traffic_convoy = remaining
	return _traffic_convoy.is_empty()


func _free_traffic_node(node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _free_traffic_packet_at(index: int) -> void:
	if index < 0 or index >= _traffic_convoy.size():
		return
	var car: Dictionary = _traffic_convoy[index]
	_traffic_convoy.remove_at(index)
	_free_traffic_node(car.get("node"))


func _clear_traffic_packets(reset_blocked: bool = false) -> void:
	for i in range(_traffic_convoy.size() - 1, -1, -1):
		_free_traffic_packet_at(i)
	_traffic_convoy.clear()
	if reset_blocked:
		_traffic_was_blocked = false


## --- Sink patience ---------------------------------------------------------

func _setup_sink_patience() -> void:
	_sink = _spawn_sink(Vector3i(2, 1, 0), 1)
	_sink.show_tutorial_patience(1.0, false)
	_phase = SinkPhase.COUNTING
	_elapsed = 0.0
	_timer = 0.0


func _tick_sink_patience(delta: float) -> void:
	match _phase:
		SinkPhase.COUNTING, SinkPhase.CRITICAL:
			_elapsed += delta
			var remaining: float = clampf(1.0 - (_elapsed / SINK_PATIENCE_DURATION), 0.0, 1.0)
			var is_critical: bool = remaining <= SINK_CRITICAL_FRACTION and remaining > 0.0
			if _sink != null:
				_sink.show_tutorial_patience(remaining, is_critical)
			if remaining <= 0.0:
				if _sink != null:
					_sink.show_tutorial_patience(0.0, false)
				_phase = SinkPhase.FAILED
				_timer = SINK_FAILED_HOLD
			elif is_critical:
				_phase = SinkPhase.CRITICAL
			else:
				_phase = SinkPhase.COUNTING
		SinkPhase.FAILED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = SinkPhase.RESET_HOLD
				_timer = SINK_RESET_HOLD
		SinkPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_elapsed = 0.0
				if _sink != null:
					_sink.exit_defeated_state()
					_sink.show_tutorial_patience(1.0, false)
				_phase = SinkPhase.COUNTING


## --- Zones -----------------------------------------------------------------

func _setup_zones() -> void:
	## Green zone left, blue zone right, open cells in the middle.
	_zone_cells_by_tier = {
		1: _cell_set([Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2), Vector2i(1, 2)]),
		2: _cell_set([Vector2i(4, 0), Vector2i(5, 0), Vector2i(4, 1), Vector2i(5, 1), Vector2i(4, 2), Vector2i(5, 2)]),
	}
	_highlight_tier = 1
	_sink = null
	_sink_b = null
	_mismatch_sink = null
	_phase = ZonePhase.SHOW_MATCH
	_timer = ZONE_PHASE_HOLD
	_spawn_zone_match_sink()
	if _grid_draw != null:
		_grid_draw.queue_redraw()


func _tick_zones(delta: float) -> void:
	match _phase:
		ZonePhase.SHOW_MATCH:
			_timer -= delta
			if _timer <= 0.0:
				_spawn_zone_mismatch_attempt()
				_phase = ZonePhase.REJECT_MISMATCH
				_timer = ZONE_PHASE_HOLD
		ZonePhase.REJECT_MISMATCH:
			_timer -= delta
			if _mismatch_sink != null:
				var pulse: float = 0.35 + 0.35 * absf(sin(_timer * 10.0))
				_mismatch_sink.modulate = Color(1.0, 0.35, 0.35, pulse)
			if _timer <= 0.0:
				_free_mismatch_sink()
				_highlight_tier = 2
				_spawn_zone_other_sink()
				_phase = ZonePhase.SHOW_OTHER_ZONE
				_timer = ZONE_PHASE_HOLD
				if _grid_draw != null:
					_grid_draw.queue_redraw()
		ZonePhase.SHOW_OTHER_ZONE:
			_timer -= delta
			if _timer <= 0.0:
				_phase = ZonePhase.RESET_HOLD
				_timer = RESET_HOLD
		ZonePhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_clear_zone_sinks()
				_highlight_tier = 1
				_spawn_zone_match_sink()
				_phase = ZonePhase.SHOW_MATCH
				_timer = ZONE_PHASE_HOLD
				if _grid_draw != null:
					_grid_draw.queue_redraw()


func _spawn_zone_match_sink() -> void:
	if _sink != null and is_instance_valid(_sink):
		return
	_sink = _spawn_sink(Vector3i(0, 1, 0), 1)
	_sink.show_menu_demand_powered()
	_sink.modulate = Color.WHITE


func _spawn_zone_mismatch_attempt() -> void:
	_free_mismatch_sink()
	## Blue sink attempting a green-zoned cell — restricted / rejected.
	_mismatch_sink = _spawn_sink(Vector3i(1, 1, 0), 2)
	_mismatch_sink.show_menu_demand_unpowered()
	_mismatch_sink.modulate = Color(1.0, 0.4, 0.4, 0.85)


func _spawn_zone_other_sink() -> void:
	if _sink_b != null and is_instance_valid(_sink_b):
		return
	_sink_b = _spawn_sink(Vector3i(5, 1, 0), 2)
	_sink_b.show_menu_demand_powered()
	_sink_b.modulate = Color.WHITE


func _free_mismatch_sink() -> void:
	if _mismatch_sink != null and is_instance_valid(_mismatch_sink):
		var node: Node = _mismatch_sink
		_mismatch_sink = null
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()
	_mismatch_sink = null


func _clear_zone_sinks() -> void:
	_free_mismatch_sink()
	for sink_node in [_sink, _sink_b]:
		if sink_node != null and is_instance_valid(sink_node):
			if sink_node.get_parent() != null:
				sink_node.get_parent().remove_child(sink_node)
			sink_node.free()
	_sink = null
	_sink_b = null


func _cell_set(cells: Array) -> Dictionary:
	var result: Dictionary = {}
	for cell in cells:
		result[cell as Vector2i] = true
	return result


## --- Generator colours -----------------------------------------------------

func _setup_generator_colours() -> void:
	_generator = _spawn_generator(Vector3i(0, 1, 0), false, 1)
	_sink = _spawn_sink(Vector3i(4, 1, 0), 1)
	_sink_b = _spawn_sink(Vector3i(4, 0, 0), 2)
	_sink_b.modulate = Color(1, 1, 1, 0.45)
	_wire_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
	]
	_spawn_wire_visuals_for([_wire_path])
	_packet_tier = 1
	_phase = DeliveryPhase.PRODUCING
	_elapsed = 0.0
	if _generator != null:
		_generator.show_menu_production(1, 0.0)


func _tick_generator_colours(delta: float) -> void:
	_tick_simple_delivery(delta, 1, _sink, true)


## --- Universal generator ---------------------------------------------------

func _setup_universal_generator() -> void:
	_generator = _spawn_generator(Vector3i(0, 1, 0), true, 0)
	_sink = _spawn_sink(Vector3i(4, 0, 0), 1)
	_sink_b = _spawn_sink(Vector3i(4, 2, 0), 2)
	_wire_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
	]
	_spawn_wire_visuals_for([
		_wire_path,
		[Vector3i(4, 1, 0), Vector3i(4, 0, 0)],
		[Vector3i(4, 1, 0), Vector3i(4, 2, 0)],
	])
	_cycle_index = 0
	_begin_universal_cycle()


func _begin_universal_cycle() -> void:
	_packet_tier = 1 if (_cycle_index % 2) == 0 else 2
	if _sink != null:
		_sink.show_menu_demand_unpowered()
		_sink.modulate = Color(1, 1, 1, 1.0 if _packet_tier == 1 else 0.4)
	if _sink_b != null:
		_sink_b.show_menu_demand_unpowered()
		_sink_b.modulate = Color(1, 1, 1, 1.0 if _packet_tier == 2 else 0.4)
	_phase = DeliveryPhase.PRODUCING
	_elapsed = 0.0
	if _generator != null:
		_generator.show_menu_production(_packet_tier, 0.0)


func _tick_universal_generator(delta: float) -> void:
	var target_sink: PowerSink = _sink if _packet_tier == 1 else _sink_b
	var delivery_path: Array[Vector3i] = _wire_path.duplicate()
	if _packet_tier == 1:
		delivery_path.append(Vector3i(4, 0, 0))
	else:
		delivery_path.append(Vector3i(4, 2, 0))
	match _phase:
		DeliveryPhase.PRODUCING:
			_elapsed += delta
			var ratio: float = clampf(_elapsed / PRODUCTION_DURATION, 0.0, 1.0)
			if _generator != null:
				_generator.show_menu_production(_packet_tier, ratio)
			if _elapsed >= PRODUCTION_DURATION:
				if _generator != null:
					_generator.hide_menu_production()
				_spawn_packet_at(_wire_path[0], _packet_tier)
				_active_path = delivery_path
				_phase = DeliveryPhase.PACKET
		DeliveryPhase.PACKET:
			if _advance_packet_along(_active_path, delta, PACKET_SPEED_CELLS):
				if target_sink != null:
					target_sink.show_menu_demand_powered()
				_phase = DeliveryPhase.DELIVERED
				_timer = DELIVERED_HOLD
		DeliveryPhase.DELIVERED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = DeliveryPhase.RESET_HOLD
				_timer = RESET_HOLD
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
				if _sink_b != null:
					_sink_b.show_menu_demand_unpowered()
		DeliveryPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_cycle_index += 1
				_begin_universal_cycle()


## --- Transformers ----------------------------------------------------------

func _setup_transformer_simple(step_up: bool) -> void:
	if step_up:
		_packet_tier = 1
		_output_tier = 2
		_generator = _spawn_generator(Vector3i(0, 1, 0), false, 1)
		_transformer = _spawn_transformer(Vector3i(2, 1, 0), true)
		_sink = _spawn_sink(Vector3i(4, 1, 0), 2)
	else:
		_packet_tier = 2
		_output_tier = 1
		_generator = _spawn_generator(Vector3i(0, 1, 0), false, 2)
		_transformer = _spawn_transformer(Vector3i(2, 1, 0), false)
		_sink = _spawn_sink(Vector3i(4, 1, 0), 1)
	_path_before_tx = [Vector3i(0, 1, 0), Vector3i(1, 1, 0), Vector3i(2, 1, 0)]
	_path_after_tx = [Vector3i(2, 1, 0), Vector3i(3, 1, 0), Vector3i(4, 1, 0)]
	_wire_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
	]
	_spawn_wire_visuals_for([_wire_path])
	_phase = DeliveryPhase.PRODUCING
	_elapsed = 0.0
	if _generator != null:
		_generator.show_menu_production(_packet_tier, 0.0)


func _setup_transformer_chain_contrast() -> void:
	## INVALID: GEN → UP → DOWN → SINK — power does NOT pass the second transformer.
	## VALID: GEN → UP → branch around DOWN → SINK.
	_grid_cols = 7
	_grid_rows = 3
	_packet_tier = 1
	_output_tier = 2
	_generator = _spawn_generator(Vector3i(0, 1, 0), false, 1)
	_transformer = _spawn_transformer(Vector3i(2, 1, 0), true)
	_transformer_b = _spawn_transformer(Vector3i(4, 1, 0), false)
	_sink = _spawn_sink(Vector3i(5, 0, 0), 2) ## valid branch target (around DOWN)
	_sink_b = _spawn_sink(Vector3i(6, 1, 0), 2) ## chained-path sink (never powered)
	_sink.modulate = Color(1, 1, 1, 0.35)
	_sink_b.modulate = Color(1, 1, 1, 0.85)
	_invalid_chain_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(3, 1, 0),
		Vector3i(4, 1, 0),
		Vector3i(5, 1, 0),
		Vector3i(6, 1, 0),
	]
	## Branch from UP output, route around DOWN to the matching sink.
	_valid_branch_path = [
		Vector3i(0, 1, 0),
		Vector3i(1, 1, 0),
		Vector3i(2, 1, 0),
		Vector3i(2, 0, 0),
		Vector3i(3, 0, 0),
		Vector3i(4, 0, 0),
		Vector3i(5, 0, 0),
	]
	_begin_transformer_invalid_route()


func _begin_transformer_invalid_route() -> void:
	_clear_chain_block_marker()
	_spawn_wire_visuals_for([_invalid_chain_path])
	if _sink != null:
		_sink.show_menu_demand_unpowered()
		_sink.modulate = Color(1, 1, 1, 0.35)
	if _sink_b != null:
		_sink_b.show_menu_demand_unpowered()
		_sink_b.modulate = Color(1, 1, 1, 0.9)
	if _transformer_b != null:
		_transformer_b.modulate = Color.WHITE
	_tx_leg = 0
	_phase = TransformerPhase.INVALID_PRODUCING
	_elapsed = 0.0
	if _generator != null:
		_generator.show_menu_production(1, 0.0)


func _begin_transformer_valid_route() -> void:
	_clear_chain_block_marker()
	## Keep DOWN visible but dimmed; wire path goes around it.
	_spawn_wire_visuals_for([_valid_branch_path])
	if _sink != null:
		_sink.show_menu_demand_unpowered()
		_sink.modulate = Color.WHITE
	if _sink_b != null:
		_sink_b.show_menu_demand_unpowered()
		_sink_b.modulate = Color(1, 1, 1, 0.25)
	if _transformer_b != null:
		_transformer_b.modulate = Color(1, 1, 1, 0.35)
	_tx_leg = 0
	_phase = TransformerPhase.VALID_PRODUCING
	_elapsed = 0.0
	if _generator != null:
		_generator.show_menu_production(1, 0.0)


func _show_chain_block_marker() -> void:
	_clear_chain_block_marker()
	_chain_block_marker = Label.new()
	_chain_block_marker.text = "✕"
	_chain_block_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chain_block_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_chain_block_marker.add_theme_font_size_override("font_size", 28)
	_chain_block_marker.add_theme_color_override("font_color", Color(0.85, 0.3, 0.3, 1.0))
	_chain_block_marker.size = Vector2(36, 36)
	## Midpoint between UP and DOWN — where chaining is blocked.
	var mid: Vector2 = (
		_demo_grid_to_world(Vector3i(2, 1, 0)) + _demo_grid_to_world(Vector3i(4, 1, 0))
	) * 0.5
	_chain_block_marker.position = mid - _chain_block_marker.size * 0.5
	_packet_container.add_child(_chain_block_marker)


func _clear_chain_block_marker() -> void:
	if _chain_block_marker != null and is_instance_valid(_chain_block_marker):
		var marker: Node = _chain_block_marker
		_chain_block_marker = null
		if marker.get_parent() != null:
			marker.get_parent().remove_child(marker)
		marker.free()
	_chain_block_marker = null


func _tick_transformer_simple(delta: float) -> void:
	match _phase:
		DeliveryPhase.PRODUCING:
			_elapsed += delta
			var ratio: float = clampf(_elapsed / PRODUCTION_DURATION, 0.0, 1.0)
			if _generator != null:
				_generator.show_menu_production(_packet_tier, ratio)
			if _elapsed >= PRODUCTION_DURATION:
				if _generator != null:
					_generator.hide_menu_production()
				_spawn_packet_at(_path_before_tx[0], _packet_tier)
				_active_path = _path_before_tx.duplicate()
				_phase = DeliveryPhase.PACKET
		DeliveryPhase.PACKET:
			if _packet == null or not is_instance_valid(_packet):
				_phase = DeliveryPhase.DELIVERED
				_timer = DELIVERED_HOLD
				return
			_elapsed += delta
			var distance: float = _elapsed * PACKET_SPEED_CELLS
			_packet.position = PathInterpolator.position_along_path(
				_active_path,
				distance,
				Callable(self, "_demo_grid_to_world"),
			)
			var total: float = PathInterpolator.edge_length_cells(_active_path)
			if distance < total:
				return
			if int(_packet.energy_tier) == _packet_tier:
				_packet.set_energy_tier(_output_tier)
				_packet.position = _demo_grid_to_world(_path_after_tx[0])
				_active_path = _path_after_tx.duplicate()
				_elapsed = 0.0
			else:
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_powered()
				_phase = DeliveryPhase.DELIVERED
				_timer = DELIVERED_HOLD
		DeliveryPhase.DELIVERED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = DeliveryPhase.RESET_HOLD
				_timer = RESET_HOLD
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
		DeliveryPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = DeliveryPhase.PRODUCING
				_elapsed = 0.0
				if _generator != null:
					_generator.show_menu_production(_packet_tier, 0.0)


func _tick_transformer_chain_contrast(delta: float) -> void:
	match _phase:
		TransformerPhase.INVALID_PRODUCING:
			_elapsed += delta
			var ratio: float = clampf(_elapsed / PRODUCTION_DURATION, 0.0, 1.0)
			if _generator != null:
				_generator.show_menu_production(1, ratio)
			if _elapsed >= PRODUCTION_DURATION:
				if _generator != null:
					_generator.hide_menu_production()
				_spawn_packet_at(Vector3i(0, 1, 0), 1)
				## Packet may reach the first transformer only.
				_active_path = [
					Vector3i(0, 1, 0),
					Vector3i(1, 1, 0),
					Vector3i(2, 1, 0),
				]
				_phase = TransformerPhase.INVALID_PACKET
				_elapsed = 0.0
				_tx_leg = 0
		TransformerPhase.INVALID_PACKET:
			if _packet == null or not is_instance_valid(_packet):
				_phase = TransformerPhase.INVALID_HOLD
				_timer = DELIVERED_HOLD
				return
			_elapsed += delta
			var distance: float = _elapsed * PACKET_SPEED_CELLS
			_packet.position = PathInterpolator.position_along_path(
				_active_path,
				distance,
				Callable(self, "_demo_grid_to_world"),
			)
			var total: float = PathInterpolator.edge_length_cells(_active_path)
			if distance < total:
				return
			if _tx_leg == 0:
				## Convert at UP, then approach DOWN — but never enter/pass through it.
				_packet.set_energy_tier(2)
				_packet.position = _demo_grid_to_world(Vector3i(2, 1, 0))
				_active_path = [Vector3i(2, 1, 0), Vector3i(3, 1, 0)]
				_elapsed = 0.0
				_tx_leg = 1
			else:
				## Chain blocked before the second transformer. No further travel.
				_free_packet()
				_show_chain_block_marker()
				if _transformer_b != null:
					_transformer_b.modulate = Color(1.0, 0.4, 0.4, 1.0)
				if _sink_b != null:
					_sink_b.show_menu_demand_unpowered()
					_sink_b.modulate = Color(1.0, 0.45, 0.45, 1.0)
				_phase = TransformerPhase.INVALID_HOLD
				_timer = DELIVERED_HOLD + 0.25
		TransformerPhase.INVALID_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_begin_transformer_valid_route()
		TransformerPhase.VALID_PRODUCING:
			_elapsed += delta
			var valid_ratio: float = clampf(_elapsed / PRODUCTION_DURATION, 0.0, 1.0)
			if _generator != null:
				_generator.show_menu_production(1, valid_ratio)
			if _elapsed >= PRODUCTION_DURATION:
				if _generator != null:
					_generator.hide_menu_production()
				_spawn_packet_at(Vector3i(0, 1, 0), 1)
				_active_path = [
					Vector3i(0, 1, 0),
					Vector3i(1, 1, 0),
					Vector3i(2, 1, 0),
				]
				_phase = TransformerPhase.VALID_PACKET
				_elapsed = 0.0
				_tx_leg = 0
		TransformerPhase.VALID_PACKET:
			if _packet == null or not is_instance_valid(_packet):
				_phase = TransformerPhase.VALID_HOLD
				_timer = DELIVERED_HOLD
				return
			_elapsed += delta
			var valid_distance: float = _elapsed * PACKET_SPEED_CELLS
			_packet.position = PathInterpolator.position_along_path(
				_active_path,
				valid_distance,
				Callable(self, "_demo_grid_to_world"),
			)
			var valid_total: float = PathInterpolator.edge_length_cells(_active_path)
			if valid_distance < valid_total:
				return
			if _tx_leg == 0:
				## Branch from UP output around DOWN.
				_packet.set_energy_tier(2)
				_packet.position = _demo_grid_to_world(Vector3i(2, 1, 0))
				_active_path = [
					Vector3i(2, 1, 0),
					Vector3i(2, 0, 0),
					Vector3i(3, 0, 0),
					Vector3i(4, 0, 0),
					Vector3i(5, 0, 0),
				]
				_elapsed = 0.0
				_tx_leg = 1
			else:
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_powered()
					_sink.modulate = Color.WHITE
				_phase = TransformerPhase.VALID_HOLD
				_timer = DELIVERED_HOLD
		TransformerPhase.VALID_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = TransformerPhase.RESET_HOLD
				_timer = RESET_HOLD
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
		TransformerPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_begin_transformer_invalid_route()


## --- Power line ------------------------------------------------------------

func _setup_power_line() -> void:
	_pl_from = Vector3i(1, 1, 0)
	_pl_to = Vector3i(5, 1, 0)
	_river_cells = [Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2)]
	var left_pole = PowerLineTowerMarkerScript.new()
	left_pole.position = _demo_grid_to_world(_pl_from)
	_entity_container.add_child(left_pole)
	var right_pole = PowerLineTowerMarkerScript.new()
	right_pole.position = _demo_grid_to_world(_pl_to)
	_entity_container.add_child(right_pole)
	_generator = _spawn_generator(Vector3i(0, 1, 0), false, 1)
	_sink = _spawn_sink(Vector3i(6, 1, 0), 1)
	_spawn_wire_visuals_for([
		[Vector3i(0, 1, 0), Vector3i(1, 1, 0)],
		[Vector3i(5, 1, 0), Vector3i(6, 1, 0)],
	])
	_phase = PowerLinePhase.POLES_ONLY
	_timer = SHORT_HOLD
	if _grid_draw != null:
		_grid_draw.queue_redraw()


func _tick_power_line(delta: float) -> void:
	match _phase:
		PowerLinePhase.POLES_ONLY:
			_timer -= delta
			if _timer <= 0.0:
				_spawn_power_line_span()
				_phase = PowerLinePhase.LINE_VISIBLE
				_timer = PL_REVEAL_HOLD
		PowerLinePhase.LINE_VISIBLE:
			_timer -= delta
			if _timer <= 0.0:
				_spawn_packet_at(_pl_from, 1)
				_phase = PowerLinePhase.PACKET
				_elapsed = 0.0
		PowerLinePhase.PACKET:
			_elapsed += delta
			var t: float = clampf(_elapsed / PL_TRAVEL_DURATION, 0.0, 1.0)
			if _packet != null and is_instance_valid(_packet):
				_packet.position = _demo_grid_to_world(_pl_from).lerp(_demo_grid_to_world(_pl_to), t)
			if t >= 1.0:
				_free_packet()
				if _sink != null:
					_sink.show_menu_demand_powered()
				_phase = PowerLinePhase.HOLD
				_timer = DELIVERED_HOLD
		PowerLinePhase.HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = PowerLinePhase.RESET_HOLD
				_timer = RESET_HOLD
				_clear_power_line_span()
				if _sink != null:
					_sink.show_menu_demand_unpowered()
		PowerLinePhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = PowerLinePhase.POLES_ONLY
				_timer = SHORT_HOLD


func _spawn_power_line_span() -> void:
	_clear_power_line_span()
	_power_line = PowerLineVisualScript.new()
	_wire_container.add_child(_power_line)
	_power_line.configure(-1, _pl_from, _pl_to, Callable(self, "_demo_grid_to_global"))
	_bind_power_line_demo_flow(true)


func _clear_power_line_span() -> void:
	if _power_line != null and is_instance_valid(_power_line):
		var line_node: Node = _power_line
		_power_line = null
		if line_node.get_parent() != null:
			line_node.get_parent().remove_child(line_node)
		line_node.free()
	_power_line = null
	_bind_power_line_demo_flow(false)


func _bind_power_line_demo_flow(include_span: bool) -> void:
	if _flow_visual == null or not _flow_visual.has_method("bind_visual_paths"):
		return
	var paths: Array = []
	var types: Array = []
	paths.append(_as_typed_path([Vector3i(0, 1, 0), Vector3i(1, 1, 0)]))
	types.append(GridGraphEdge.WireType.STANDARD)
	if include_span:
		paths.append(_as_typed_path([_pl_from, _pl_to]))
		types.append(GridGraphEdge.WireType.POWER_LINE)
	paths.append(_as_typed_path([Vector3i(5, 1, 0), Vector3i(6, 1, 0)]))
	types.append(GridGraphEdge.WireType.STANDARD)
	_flow_visual.bind_visual_paths(paths, Callable(self, "_demo_grid_to_world"), types)


## --- Grid development ------------------------------------------------------

func _setup_grid_development() -> void:
	_unlock_cols = 4
	_unlock_rows = 3
	_dev_milestone_claimed = false
	_dev_expanded = false
	_dev_last_ratio = 0.0
	_generator = _spawn_generator(Vector3i(1, 1, 0), false, 1)
	_sink = _spawn_sink(Vector3i(2, 1, 0), 1)
	_sink.show_menu_demand_powered()
	_progression_bar = ProgressionBarScene.instantiate()
	_progression_bar.configure_embedded()
	_ui_layer.add_child(_progression_bar)
	## Fixed milestone positions once; only fill value animates afterward.
	_configure_dev_bar_markers(false)
	_set_dev_progress(0.0)
	_phase = DevPhase.FILLING
	_elapsed = 0.0
	if _grid_draw != null:
		_grid_draw.queue_redraw()


func _tick_grid_development(delta: float) -> void:
	match _phase:
		DevPhase.FILLING:
			_elapsed += delta
			var ratio: float = clampf(_elapsed / DEV_FILL_DURATION, 0.0, 1.0)
			## Monotonic fill — never jump backward during the active demo.
			if ratio < _dev_last_ratio:
				ratio = _dev_last_ratio
			_set_dev_progress(ratio)
			if ratio >= DEV_MILESTONE_RATIO and not _dev_milestone_claimed:
				_dev_milestone_claimed = true
				_configure_dev_bar_markers(true)
				_set_dev_progress(ratio)
			if ratio >= 1.0 and not _dev_expanded:
				_dev_expanded = true
				_unlock_cols = _grid_cols
				_unlock_rows = _grid_rows
				if _grid_draw != null:
					_grid_draw.queue_redraw()
				_phase = DevPhase.UNLOCKED
				_timer = DEV_UNLOCK_HOLD
		DevPhase.UNLOCKED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = DevPhase.RESET_HOLD
				_timer = DEV_RESET_HOLD
		DevPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_unlock_cols = 4
				_unlock_rows = 3
				_elapsed = 0.0
				_dev_milestone_claimed = false
				_dev_expanded = false
				_dev_last_ratio = 0.0
				_configure_dev_bar_markers(false)
				_set_dev_progress(0.0)
				if _grid_draw != null:
					_grid_draw.queue_redraw()
				_phase = DevPhase.FILLING


func _configure_dev_bar_markers(milestone_claimed: bool) -> void:
	if _progression_bar == null or not _progression_bar.has_method("apply_snapshot"):
		return
	## Kill any internal tween so marker rebuilds don't animate the fill around.
	if _progression_bar.has_method("_kill_tween"):
		_progression_bar._kill_tween()
	_progression_bar.apply_snapshot({
		"total_progress": int(round(_dev_last_ratio * 100.0)),
		"current_super_target": 100,
		"display_start": 0,
		"display_ratio": _dev_last_ratio,
		"bar_mode": "cycle",
		"campaign_stars_earned": 0,
		"milestones": [
			{
				"reward_type": 0,
				"state": "CLAIMED" if milestone_claimed else "UPCOMING",
				"marker_kind": "reward",
				"bar_normalized_position": DEV_MILESTONE_RATIO,
			},
			{
				"reward_type": 2,
				"state": "UPCOMING",
				"marker_kind": "star",
				"bar_normalized_position": 1.0,
			},
		],
	})
	if _progression_bar.has_method("_kill_tween"):
		_progression_bar._kill_tween()


func _set_dev_progress(ratio: float) -> void:
	var clamped: float = clampf(ratio, 0.0, 1.0)
	_dev_last_ratio = clamped
	if _progression_bar == null:
		return
	if _progression_bar.has_method("_kill_tween"):
		_progression_bar._kill_tween()
	if _progression_bar.get("progress_bar") != null:
		_progression_bar.progress_bar.value = clamped
	if _progression_bar.get("progress_text") != null:
		_progression_bar.progress_text.text = "%d / 100" % int(round(clamped * 100.0))
	_progression_bar.set("_displayed_ratio", clamped)


## --- Shared delivery helpers ----------------------------------------------

func _tick_simple_delivery(delta: float, tier: int, target_sink: PowerSink, dim_mismatch: bool) -> void:
	match _phase:
		DeliveryPhase.PRODUCING:
			_elapsed += delta
			var ratio: float = clampf(_elapsed / PRODUCTION_DURATION, 0.0, 1.0)
			if _generator != null:
				_generator.show_menu_production(tier, ratio)
			if _elapsed >= PRODUCTION_DURATION:
				if _generator != null:
					_generator.hide_menu_production()
				_spawn_packet_at(_wire_path[0], tier)
				_active_path = _wire_path.duplicate()
				_phase = DeliveryPhase.PACKET
		DeliveryPhase.PACKET:
			if _advance_packet_along(_active_path, delta, PACKET_SPEED_CELLS):
				if target_sink != null:
					target_sink.show_menu_demand_powered()
				if dim_mismatch and _sink_b != null:
					_sink_b.show_menu_demand_unpowered()
				_phase = DeliveryPhase.DELIVERED
				_timer = DELIVERED_HOLD
		DeliveryPhase.DELIVERED:
			_timer -= delta
			if _timer <= 0.0:
				_phase = DeliveryPhase.RESET_HOLD
				_timer = RESET_HOLD
				_free_packet()
				if target_sink != null:
					target_sink.show_menu_demand_unpowered()
		DeliveryPhase.RESET_HOLD:
			_timer -= delta
			if _timer <= 0.0:
				_phase = DeliveryPhase.PRODUCING
				_elapsed = 0.0
				if _generator != null:
					_generator.show_menu_production(tier, 0.0)


func _advance_packet_along(path: Array[Vector3i], delta: float, speed: float) -> bool:
	if _packet == null or not is_instance_valid(_packet) or path.is_empty():
		_free_packet()
		return true
	_elapsed += delta
	var distance: float = _elapsed * speed
	_packet.position = PathInterpolator.position_along_path(
		path,
		distance,
		Callable(self, "_demo_grid_to_world"),
	)
	var total: float = PathInterpolator.edge_length_cells(path)
	if distance >= total:
		_free_packet()
		return true
	return false


func get_demo_type_for_tests() -> int:
	return _demo_type


func is_running_for_tests() -> bool:
	return _running


func get_entity_count_for_tests() -> int:
	if _entity_container == null:
		return 0
	return _entity_container.get_child_count()


func get_cell_center_for_tests(cell: Vector3i) -> Vector2:
	return _demo_grid_to_world(cell)


func get_entity_local_positions_for_tests() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	if _entity_container == null:
		return positions
	for child in _entity_container.get_children():
		if child is Node2D:
			positions.append((child as Node2D).position)
	return positions


func get_dev_progress_for_tests() -> float:
	return _dev_last_ratio


func was_dev_expanded_for_tests() -> bool:
	return _dev_expanded


func get_dev_milestone_ratio_for_tests() -> float:
	return DEV_MILESTONE_RATIO


func get_transformer_phase_for_tests() -> int:
	return _phase


func is_transformer_invalid_hold_for_tests() -> bool:
	return _phase == TransformerPhase.INVALID_HOLD


func is_transformer_valid_hold_for_tests() -> bool:
	return _phase == TransformerPhase.VALID_HOLD


func has_chain_block_marker_for_tests() -> bool:
	return _chain_block_marker != null and is_instance_valid(_chain_block_marker)


func get_traffic_packet_count_for_tests() -> int:
	return _traffic_convoy.size()


func get_traffic_distances_for_tests() -> Array[float]:
	var distances: Array[float] = []
	for car in _traffic_convoy:
		distances.append(float(car.get("distance", 0.0)))
	distances.sort()
	return distances


func traffic_was_blocked_for_tests() -> bool:
	return _traffic_was_blocked


func sink_b_modulate_for_tests() -> Color:
	if _sink_b == null or not is_instance_valid(_sink_b):
		return Color(0, 0, 0, 0)
	return _sink_b.modulate


func sink_modulate_for_tests() -> Color:
	if _sink == null or not is_instance_valid(_sink):
		return Color(0, 0, 0, 0)
	return _sink.modulate


func get_sink_level_patience_for_tests() -> float:
	if _sink_level_sim == null:
		return 1.0
	return _sink_level_sim.sinks.get_failure_remaining_ratio(SINK_LEVEL_NODE_ID)


func get_sink_level_lives_for_tests() -> int:
	return _sink_level_lives_remaining


func get_sink_level_phase_for_tests() -> int:
	return _phase


func get_sink_level_received_power_for_tests() -> int:
	if _sink_level_sim == null:
		return 0
	return _sink_level_sim.sinks.get_received_power(SINK_LEVEL_NODE_ID)


func get_sink_level_required_power_for_tests() -> int:
	if _sink_level_sim == null:
		return _sink_level_required_power
	return _sink_level_sim.sinks.get_required_power(SINK_LEVEL_NODE_ID)


func has_sink_level_life_display_for_tests() -> bool:
	return _sink_level_life_display != null and is_instance_valid(_sink_level_life_display)


func get_generator_load_override_for_tests() -> float:
	if _generator == null or not is_instance_valid(_generator):
		return -1.0
	return _generator.get_tutorial_load_override_for_tests()


func get_generator_load_stage_for_tests() -> int:
	if _demo_type != TutorialDefinitionScript.DemoType.GENERATOR_LOAD:
		return -1
	return _generator_load_stage_index


func get_generator_pulse_params_for_tests() -> Dictionary:
	if _generator == null or not is_instance_valid(_generator):
		return {}
	return _generator.get_load_pulse_params_for_tests()


func get_generator_pulse_colour_for_tests() -> Color:
	if _generator == null or not is_instance_valid(_generator):
		return Color(0, 0, 0, 0)
	return _generator.get_load_pulse_colour_for_tests()
