extends Node


# ------ Object Scenes ------- #
var PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
var PowerScene = preload("res://scenes/Entities/power/power.tscn")
var PowerSinkScene = preload("res://scenes/Entities/PowerSink/PowerSink.tscn")
var WireScene = preload("res://scenes/Entities/wire/wire.tscn")
const JunctionMarkerScript = preload("res://scenes/Entities/junction/junction_marker.gd")

@export var cell_size := Vector2(64, 64)
@export var draw_range := Vector2i(19,10)
var grid: Dictionary = {}
var effective_radius = 16
var _level_simulation = null

# ------- Ready --------
func _ready() -> void:
	initialize_grid()
	var starter_generator:PowerSource = PowerSourceScene.instantiate()
	add_entity(Vector3i(0,0,GameState.BASE),starter_generator)
	starter_generator.set_tier(3)

func initialize_grid():
	var middle = draw_range/2.0
	for x in range(-middle.x, int(middle.x) + 1):
		for y in range(-middle.y, int(middle.y) + 1):
			grid[Vector3i(x,y,GameState.BELOW)] = {}
			grid[Vector3i(x,y,GameState.BASE)] = {}
			grid[Vector3i(x,y,GameState.ABOVE)] = {}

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
		entity.z_index = 10
	else:
		grid[grid_position]["Infrastructure"] = entity
		entity.z_index = 5
	
	if entity.get_parent():
		entity.reparent(self)
	else:
		add_child(entity)
	if not entity.visible:
		entity.show()
	entity.grid_position = grid_position
	entity.global_position = grid_to_world(grid_position)
	entity.is_placed = true
	
	#if entity is not Wire:
	#	fit_image_to_grid(entity.entity_sprite)
	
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
	
func remove_intention(object:Power):
	grid[object.grid_position].erase("Intention")

# ------- Grid Recieve --------
func get_grid() -> Dictionary:
	return grid

func get_intention(position:Vector3i) -> Power:
	var entities:Dictionary = grid[position]
	if entities.has("Intention"):
		return grid[position]["Intention"]
	else:
		return null
		

func get_power(position:Vector3i) -> Power:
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
func fit_image_to_grid(sprite:Sprite2D):
	if sprite and sprite.texture == null:
		return
	var tex_size = sprite.texture.get_size()
	var scale_x = 64.0/ tex_size.x
	var scale_y = 64.0/ tex_size.y
	sprite.scale = Vector2(scale_x,scale_y)

# Checks if the position is within the effective radius of the grid position
func grid_radius_check(position:Vector2, grid_position:Vector3i, radius:float = effective_radius) -> bool:
	var vector_displacement:Vector2 = grid_to_world(grid_position) - position
	return vector_displacement.length() <= radius
	
