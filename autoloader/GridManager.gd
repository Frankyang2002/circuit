extends Node

# Spatial grid and entity parenting. Starting generator/sinks are placed by RunDirector only.

var PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
var PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
var WireScene = preload("res://scenes/Entities/wire/wire.tscn")
const JunctionMarkerScript = preload("res://scenes/Entities/junction/junction_marker.gd")
const VisualLayers = preload("../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../scripts/visual/tier_visuals.gd")

@export var cell_size := Vector2(64, 64)
@export var draw_range := Vector2i(11, 7)
var grid: Dictionary = {}
var effective_radius = 32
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
	return Vector2i(draw_range.x / 2, draw_range.y / 2)


func is_base_cell_in_bounds(cell: Vector3i) -> bool:
	if cell.z != GameState.BASE:
		return false
	if MapRuntime.active:
		return MapRuntime.is_inside_playable_grid(Vector2i(cell.x, cell.y))
	var half := get_half_extents()
	if (
		cell.x < -half.x
		or cell.x > half.x
		or cell.y < -half.y
		or cell.y > half.y
	):
		return false
	return grid.has(cell)


func clamp_to_base_cell(cell: Vector3i) -> Vector3i:
	var half := get_half_extents()
	var layer: int = GameState.BASE
	var clamped := Vector3i(
		clampi(cell.x, -half.x, half.x),
		clampi(cell.y, -half.y, half.y),
		layer,
	)
	if grid.has(clamped):
		return clamped
	return clamped


func expand_field(width_add: int, height_add: int) -> void:
	if width_add <= 0 and height_add <= 0:
		return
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


func world_to_grid(pos: Vector2, layer: int = 0) -> Vector3i:
	return Vector3i(
		floor(pos.x / cell_size.x + 0.5),
		floor(pos.y / cell_size.y + 0.5),
		layer
	)


func grid_to_world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * cell_size.x, cell.y * cell_size.y)


func add_entity(grid_position: Vector3i, entity: Entity) -> void:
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


func get_level_simulation():
	return _level_simulation


func remove_entity(object: Entity) -> void:
	grid[object.grid_position].erase("Infrastructure")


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
