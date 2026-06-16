extends Node

# Spatial grid and entity parenting. Starting generator/sinks are placed by RunDirector only.

# ------ Object Scenes ------- #
var PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
var PowerScene = preload("res://scenes/Entities/power/power.tscn")
var PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
var WireScene = preload("res://scenes/Entities/wire/wire.tscn")
const JunctionMarkerScript = preload("res://scenes/Entities/junction/junction_marker.gd")
const VisualLayers = preload("../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../scripts/visual/tier_visuals.gd")

@export var cell_size := Vector2(64, 64)
@export var draw_range := Vector2i(11, 7)
var grid: Dictionary = {}
var effective_radius = 16
var _level_simulation = null

signal field_expanded(new_draw_range: Vector2i)

# ------- Ready --------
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


func get_half_extents() -> Vector2i:
	return Vector2i(draw_range.x / 2, draw_range.y / 2)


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

# ------- Position Conversions --------
# Converts global position into grid position
func world_to_grid(pos: Vector2, layer: int = 0) -> Vector3i:
	return Vector3i(
		floor(pos.x / cell_size.x + 0.5),
		floor(pos.y / cell_size.y + 0.5),
		layer
	)

# Converts grid to the world global position based on center of grid
func grid_to_world(cell: Vector3i) -> Vector2:
	return Vector2(cell.x * cell_size.x, cell.y * cell_size.y)


# ------- Grid Manipulation --------
# Adds entity to the grid and does initiation
func add_entity(grid_position: Vector3i, entity:Entity):
	if entity is Power:
		grid[grid_position]["Power"] = entity
	else:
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
	
	# Game State needs information on souces, sinks, power etc 
	# so that they can use signals instead of using inbuilt godot signals which are annoying to deal with
	GameState.id_map[entity.get_instance_id()] = entity
	
	if entity is PowerSource:
		GameState.sources.append(entity)
	elif entity is PowerSink:
		GameState.sinks.append(entity)
	elif entity is Power:
		GameState.powers.append(entity)
	elif entity is Transformer:
		GameState.transformers.append(entity)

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
		TierVisuals.apply_sink_sprite(entity.entity_sprite, entity.demand_tier)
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
	elif entity is Power:
		VisualLayers.apply_packet_root(entity)
	else:
		VisualLayers.apply_building_root(entity)


func register_level_simulation(simulation) -> void:
	_level_simulation = simulation


func get_level_simulation():
	return _level_simulation

# Adds intention to the grid, just a reference and does not need to be physically there
# Moves intention if intention already exists
func move_intention(target_position: Vector3i, power:Power, prev_position: Vector3i = Vector3i(1000,1000,1000)):
	var entities:Dictionary = grid[prev_position]
	if entities.has("Intention") and entities["Intention"] == power:
		entities.erase("Intention")
	grid[target_position]["Intention"] = power

# Moves an object from a position to another, only power can do this
func move_power(power:Power, end: Vector3i):
	var entities:Dictionary = grid[power.grid_position]
	entities.erase("Power")
	power.grid_position = end
	grid[end]["Power"] = power

# Removes object from grid
func remove_entity(object:Entity):
	if object is Power:
		grid[object.grid_position].erase("Power")
	else:
		grid[object.grid_position].erase("Infrastructure")


func clear_infrastructure(level_simulation = null) -> void:
	var removable: Array = []
	for cell in grid.keys():
		var entities: Dictionary = grid[cell]
		if entities.has("Infrastructure"):
			var entity = entities["Infrastructure"]
			if entity != null:
				removable.append(entity)
		if entities.has("Power"):
			var power = entities["Power"]
			if power != null:
				removable.append(power)
	for entity in removable:
		if level_simulation != null and entity is Entity:
			level_simulation.unregister_infrastructure(entity)
		if entity is PowerSource:
			GameState.sources.erase(entity)
		elif entity is PowerSink:
			GameState.sinks.erase(entity)
		elif entity is Transformer:
			GameState.transformers.erase(entity)
		elif entity is Power:
			GameState.powers.erase(entity)
		if entity != null:
			GameState.id_map.erase(entity.get_instance_id())
			remove_entity(entity)
			if is_instance_valid(entity):
				entity.queue_free()
	GameState.sources.clear()
	GameState.sinks.clear()
	GameState.transformers.clear()
	GameState.powers.clear()
	GameState.id_map.clear()
	
func remove_intention(object:Power):
	grid[object.grid_position].erase("Intention")

# ------- Grid Recieve --------
func get_grid() -> Dictionary:
	return grid

func get_intention(position:Vector3i) -> Power:
	if not grid.has(position):
		return null
	var entities:Dictionary = grid[position]
	if entities.has("Intention"):
		return grid[position]["Intention"]
	else:
		return null
		

func get_power(position:Vector3i) -> Power:
	if not grid.has(position):
		return null
	var entities:Dictionary = grid[position]
	if entities.has("Power"):
		return grid[position]["Power"]
	else:
		return null
		
	
func get_infrastructure(position:Vector3i) -> Entity:
	if not grid.has(position):
		return
	var entities:Dictionary = grid[position]
	if entities.has("Infrastructure"):
		return entities["Infrastructure"]
	else:
		return null
		


# ------- Grid Checks ------ 
# To check for potential loop, we must check if the end BDS to the start ever, if end can reach start with bds, then connecting start to end creates a loop
# if has loop return true
func loop_check(start:Entity,end:Entity) -> bool:
	var queue:Array[Entity] = [start]
	var previous_path:Array[Vector3i] = [] as Array[Vector3i]
	while queue.size() > 0:
		var curr_entity:Entity = queue.pop_front()
		var curr_position:Vector3i = curr_entity.grid_position
		
		# Do not add duplicate paths
		if previous_path.has(curr_position):
			continue
		else:
			previous_path.append(curr_position)
	
		# Keep going back
		var next_entities = []
		if curr_entity == end:
			for path in previous_path:
				var wire = GridManager.get_infrastructure(path)
				if wire is Wire:
					wire.loop_indication()
			return true
		elif curr_entity.input_entities:
			queue.append_array(curr_entity.input_entities)
		
	return false

# ------- Graphic --------
func fit_image_to_grid(sprite: Sprite2D) -> void:
	TierVisuals.fit_sprite_to_cell(sprite, TierVisuals.BUILDING_TARGET_PIXELS)

# Checks if the position is within the effective radius of the grid position
func grid_radius_check(position:Vector2, grid_position:Vector3i, radius:float = effective_radius) -> bool:
	var vector_displacement:Vector2 = grid_to_world(grid_position) - position
	return vector_displacement.length() <= radius
	
