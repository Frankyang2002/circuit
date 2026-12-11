extends Node

# Spatial grid and entity parenting. Starting generator/sinks are placed by RunDirector only.

var PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
var PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
var WireScene = preload("res://scenes/Entities/wire/wire.tscn")
const JunctionMarkerScript = preload("res://scenes/Entities/junction/junction_marker.gd")
const EdgeDirectConnectorScript = preload("res://scripts/sim/edge_direct_connector.gd")
const PowerLineVisualScript = preload("res://scripts/sim/power_line_visual.gd")
const VisualLayers = preload("../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../scripts/visual/tier_visuals.gd")
const BugReportLogger = preload("../scripts/debug/bug_report_logger.gd")
const MapRuntimeAccess = preload("../scripts/map/map_runtime_access.gd")

## Canonical field parameters. reset_to_default_state() restores these, and
## _ready() starts from them, so "clean grid" has exactly one definition.
const DEFAULT_CELL_SIZE := Vector2(64, 64)
const DEFAULT_DRAW_RANGE := Vector2i(11, 7)
const DEFAULT_EFFECTIVE_RADIUS := 32

@export var cell_size := DEFAULT_CELL_SIZE
@export var draw_range := DEFAULT_DRAW_RANGE
var grid: Dictionary = {}
var effective_radius = DEFAULT_EFFECTIVE_RADIUS
var _level_simulation = null

signal field_expanded(new_draw_range: Vector2i)


func _ready() -> void:
	print("GridManager: starting grid initialization")
	initialize_grid()
	print("GridManager: grid initialized")


func initialize_grid() -> void:
	grid.clear()

	var half_width: int = draw_range.x / 2
	var half_height: int = draw_range.y / 2

	for x in range(-half_width, half_width + 1):
		for y in range(-half_height, half_height + 1):
			grid[Vector3i(x, y, GameState.BELOW)] = {}
			grid[Vector3i(x, y, GameState.BASE)] = {}
			grid[Vector3i(x, y, GameState.ABOVE)] = {}


func has_cell(cell: Vector3i) -> bool:
	return grid.has(cell)


func get_half_extents() -> Vector2i:
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		return map_runtime.get_unlocked_half_extents()
	return Vector2i(draw_range.x / 2, draw_range.y / 2)


func get_playable_min_cell() -> Vector2i:
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		return map_runtime.get_playable_min_cell()
	var half := get_half_extents()
	return Vector2i(-half.x, -half.y)


func get_playable_max_cell() -> Vector2i:
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		return map_runtime.get_playable_max_cell()
	var half := get_half_extents()
	return Vector2i(half.x, half.y)


func get_maximum_half_extents() -> Vector2i:
	return Vector2i(draw_range.x / 2, draw_range.y / 2)


func is_cell_unlocked(cell: Vector3i) -> bool:
	if cell.z != GameState.BASE:
		return false
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		return map_runtime.is_cell_unlocked(Vector2i(cell.x, cell.y)) and grid.has(cell)
	var half := get_maximum_half_extents()
	return (
		cell.x >= -half.x
		and cell.x <= half.x
		and cell.y >= -half.y
		and cell.y <= half.y
		and grid.has(cell)
	)


func is_base_cell_in_bounds(cell: Vector3i) -> bool:
	if cell.z != GameState.BASE:
		return false
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		return map_runtime.is_cell_unlocked(Vector2i(cell.x, cell.y)) and grid.has(cell)
	var half := get_maximum_half_extents()
	if (
		cell.x < -half.x
		or cell.x > half.x
		or cell.y < -half.y
		or cell.y > half.y
	):
		return false
	return grid.has(cell)


func clamp_to_base_cell(cell: Vector3i) -> Vector3i:
	var min_cell := get_playable_min_cell()
	var max_cell := get_playable_max_cell()
	var layer: int = GameState.BASE
	var clamped := Vector3i(
		clampi(cell.x, min_cell.x, max_cell.x),
		clampi(cell.y, min_cell.y, max_cell.y),
		layer,
	)
	if grid.has(clamped):
		return clamped
	return clamped


func expand_field(width_add: int, height_add: int) -> void:
	if width_add <= 0 and height_add <= 0:
		return
	var map_runtime = MapRuntimeAccess.get_runtime()
	if map_runtime != null and map_runtime.active:
		var amount: int = maxi(width_add, height_add)
		if map_runtime.unlock_next_region(amount):
			field_expanded.emit(draw_range)
			if _level_simulation != null and _level_simulation.has_method("refresh_grid_bounds"):
				_level_simulation.refresh_grid_bounds()
		return
	var before_range: Vector2i = draw_range
	draw_range.x += maxi(0, width_add)
	draw_range.y += maxi(0, height_add)
	var half_width: int = draw_range.x / 2
	var half_height: int = draw_range.y / 2
	for x in range(-half_width, half_width + 1):
		for y in range(-half_height, half_height + 1):
			for layer in [GameState.BELOW, GameState.BASE, GameState.ABOVE]:
				var cell := Vector3i(x, y, layer)
				if not grid.has(cell):
					grid[cell] = {}
	field_expanded.emit(draw_range)
	if _level_simulation != null and _level_simulation.has_method("refresh_grid_bounds"):
		_level_simulation.refresh_grid_bounds()
	BugReportLogger.record_event(
		"GridExpanded",
		"%dx%d -> %dx%d" % [before_range.x, before_range.y, draw_range.x, draw_range.y],
	)


func world_to_grid(pos: Vector2, layer: int = 0) -> Vector3i:
	return Vector3i(
		floor(pos.x / cell_size.x + 0.5),
		floor(pos.y / cell_size.y + 0.5),
		layer
	)


func grid_to_world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * cell_size.x, cell.y * cell_size.y)


func add_entity(grid_position: Vector3i, entity: Entity) -> void:
	if not grid.has(grid_position):
		grid[grid_position] = {}
	var existing = get_infrastructure(grid_position)
	if existing != null and existing != entity:
		if _level_simulation != null and not (existing is Wire) and existing.get_script() != JunctionMarkerScript:
			_level_simulation.unregister_infrastructure(existing)
		remove_entity(existing)
		if is_instance_valid(existing):
			if existing.get_parent() == self:
				remove_child(existing)
			existing.queue_free()
	grid[grid_position]["Infrastructure"] = entity

	_apply_entity_layer(entity)

	if entity.get_parent():
		entity.reparent(self)
	else:
		add_child(entity)
	if not entity.visible:
		entity.show()
	entity.grid_position = grid_position
	entity.global_position = grid_to_world(grid_position)
	entity.is_placed = true

	_refresh_entity_visual(entity)

	if _level_simulation != null and not (entity is Wire) and entity.get_script() != JunctionMarkerScript:
		_level_simulation.register_infrastructure(entity)


func _refresh_entity_visual(entity: Entity) -> void:
	if entity is PowerSource:
		if entity.has_method("_refresh_sprite_when_ready"):
			entity._refresh_sprite_when_ready()
		elif entity.is_node_ready() and entity.has_method("update_sprite"):
			entity.update_sprite()
		return
	if entity.entity_sprite == null or entity.entity_sprite.texture == null:
		return
	if entity is PowerSink:
		var visual_tier: int = entity.visual_tier if "visual_tier" in entity else 1
		TierVisuals.apply_sink_sprite(entity.entity_sprite, entity.demand_tier, visual_tier)
	elif entity is Transformer:
		var is_up: bool = entity.output_tier > entity.input_tier
		TierVisuals.apply_transformer_sprite(entity.entity_sprite, is_up)


func _apply_entity_layer(entity: Entity) -> void:
	if entity is Wire:
		VisualLayers.apply_wire_root(entity)
	elif entity.get_script() == JunctionMarkerScript:
		VisualLayers.apply_junction_root(entity)
	elif entity is PowerSource or entity is PowerSink or entity is Transformer:
		VisualLayers.apply_building_root(entity)
	else:
		VisualLayers.apply_building_root(entity)


func register_level_simulation(simulation) -> void:
	_level_simulation = simulation


func clear_level_simulation_reference() -> void:
	_level_simulation = null


func get_level_simulation():
	if _level_simulation != null and not is_instance_valid(_level_simulation):
		_level_simulation = null
	return _level_simulation


func remove_entity(object: Entity) -> void:
	if object == null:
		return
	var cell: Vector3i = object.grid_position
	if not grid.has(cell):
		return
	if grid[cell].get("Infrastructure") == object:
		grid[cell].erase("Infrastructure")


func clear_wire_occupancy_at_cell(cell: Vector3i) -> void:
	var entity = get_infrastructure(cell)
	if entity == null:
		return
	var is_junction: bool = entity.get_script() == JunctionMarkerScript
	if not (entity is Wire) and not is_junction:
		return
	remove_entity(entity)
	if is_instance_valid(entity):
		if entity.get_parent() == self:
			remove_child(entity)
		entity.queue_free()


func apply_map_definition(map_def) -> void:
	if map_def == null:
		return
	draw_range = Vector2i(map_def.grid_width, map_def.grid_height)
	initialize_grid()
	field_expanded.emit(draw_range)


func clear_infrastructure(level_simulation = null) -> void:
	var removable: Array = []
	for cell in grid.keys():
		var entities: Dictionary = grid[cell]
		if entities.has("Infrastructure"):
			var entity = entities["Infrastructure"]
			if entity != null:
				removable.append(entity)
	for entity in removable:
		if level_simulation != null and entity is Entity:
			level_simulation.unregister_infrastructure(entity)
		if entity != null:
			remove_entity(entity)
			if is_instance_valid(entity):
				entity.queue_free()


func clear_all_runtime_objects(level_simulation = null) -> void:
	clear_infrastructure(level_simulation)
	clear_all_runtime_sinks(level_simulation)
	_sweep_orphan_runtime_nodes(level_simulation)
	_clear_sink_development_previews()


## Return every mutable field to the state the autoload has right after _ready():
## no runtime entities, canonical field parameters, and a freshly built grid.
##
## apply_map_definition() and expand_field() both widen draw_range permanently,
## so clearing entities alone leaves a grid that is still the wrong size. The
## node itself is preserved, which keeps live autoload references valid.
##
## field_expanded is deliberately not emitted: this is a teardown operation, and
## the next run announces its own dimensions through apply_map_definition().
func reset_to_default_state(level_simulation = null) -> void:
	clear_all_runtime_objects(level_simulation)
	clear_level_simulation_reference()
	cell_size = DEFAULT_CELL_SIZE
	draw_range = DEFAULT_DRAW_RANGE
	effective_radius = DEFAULT_EFFECTIVE_RADIUS
	initialize_grid()


func _sweep_orphan_runtime_nodes(level_simulation = null) -> void:
	var removable: Array = []
	for child in get_children():
		if child == null:
			continue
		if _is_runtime_entity(child) or _is_runtime_visual(child):
			if not removable.has(child):
				removable.append(child)
	for node in removable:
		if level_simulation != null and node is Entity and level_simulation.has_method("unregister_infrastructure"):
			level_simulation.unregister_infrastructure(node)
		if node is Entity:
			remove_entity(node)
		if node.get_parent() == self:
			remove_child(node)
		if is_instance_valid(node):
			node.queue_free()


func _is_runtime_entity(node: Node) -> bool:
	return (
		node is Wire
		or node is PowerSource
		or node is PowerSink
		or node is Transformer
		or node.get_script() == JunctionMarkerScript
	)


func _is_runtime_visual(node: Node) -> bool:
	if node.has_method("set_path_context"):
		return true
	if node.get_script() == EdgeDirectConnectorScript or node.get_script() == PowerLineVisualScript:
		return true
	return node.name.begins_with("DirectConnector_") or node.name.begins_with("PowerLine_")


func clear_all_runtime_sinks(level_simulation = null) -> void:
	_clear_sink_development_previews()
	var sinks_to_remove: Array = []
	for child in get_children():
		if child is PowerSink:
			sinks_to_remove.append(child)
	for cell in grid.keys():
		var entity := get_infrastructure(cell)
		if entity is PowerSink and not sinks_to_remove.has(entity):
			sinks_to_remove.append(entity)
	for sink in sinks_to_remove:
		if not is_instance_valid(sink):
			continue
		if level_simulation != null and sink is Entity:
			level_simulation.unregister_infrastructure(sink)
		elif sink is Entity:
			remove_entity(sink)
		if sink.has_method("prepare_for_removal"):
			sink.prepare_for_removal()
		if is_instance_valid(sink):
			sink.queue_free()


func _clear_sink_development_previews() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	for preview in tree.get_nodes_in_group("sink_development_preview"):
		if is_instance_valid(preview):
			preview.queue_free()


func get_grid() -> Dictionary:
	return grid


func get_infrastructure(position: Vector3i) -> Entity:
	if not grid.has(position):
		return null
	var entities: Dictionary = grid[position]
	if entities.has("Infrastructure"):
		return entities["Infrastructure"]
	return null


func fit_image_to_grid(sprite: Sprite2D) -> void:
	TierVisuals.fit_sprite_to_cell(sprite, TierVisuals.BUILDING_TARGET_PIXELS)


func grid_radius_check(position: Vector2, grid_position: Vector3i, radius: float = effective_radius) -> bool:
	var vector_displacement: Vector2 = grid_to_world(grid_position) - position
	return vector_displacement.length() <= radius
