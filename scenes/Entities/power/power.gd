extends Entity
class_name Power

# Entities for assignment, source to sink
var source:PowerSource
var sink:PowerSink
var is_assigned = false

# tier textures
var tier_textures = {
	1: preload("res://assets/circle/circle_power.png"),
	2: preload("res://assets/triangle/triangle_power.png"),
	3: preload("res://assets/diamond/diamond_power.png"),
	4: preload("res://assets/pentagon/pentagon_power.png"),
	5: preload("res://assets/hexagon/hexagon_power.png"),
}

# Things that are used during movement
var power_tier:int
var path:Array[Vector3i] = [] as Array[Vector3i]
var base_grid_speed = 64.0
var power_speed = 4

# Target position is the global coordinates of the target grid position that the power goes
var target_position = global_position
var target_grid_position = grid_position

# States
var is_moving:bool = false

@onready var sprite:Sprite2D = $Sprite2D
# Power gains supply power tier,
# NOTE: Source is allocated before it was added to tree so it works
func _ready() -> void:
	entity_sprite = $Sprite2D
	set_tier(source.supply_tier)
	assign_path()
	target_grid_position = source.grid_position
	target_position = GridManager.grid_to_world(target_grid_position)
	is_moving = false

# NOTE: Godot does not compute in parallel, so the empty allocations work
# When activated, moves tile to tile based on path generated from assign path.
# Stops when detecting power congested ahead
func _process(delta: float) -> void:
	# If reached next grid space, move it on the grid space, make new target grid position
	# If there is no more path, that means it should be the sink and we give power to sink and remove self
	if GameState.game_state == GameState.NORMAL:
		if target_position == global_position and is_moving:
			GridManager.move_power(self,target_grid_position)
			if sink and GridManager.get_infrastructure(grid_position) == sink:
				is_moving = false
				sink.recieve_power(self)
				GameState.powers.erase(self)
				GridManager.remove_intention(self)
				GridManager.remove_entity(self)
				self.queue_free()
				return
			elif not path.is_empty():
				target_grid_position = path.pop_front()
				target_position = GridManager.grid_to_world(target_grid_position)
			#else:
				#print("Sink not detected at end of journey")
			is_moving = false
		
		# Try to occupy intention space if no one is occupying it, 
		# NOTE: it is ok if there is a power on the slot because we are only putting intention, it only moves when that power moves
		if not GridManager.get_intention(target_grid_position):
			GridManager.move_intention(target_grid_position,self,grid_position)
		
		# If we are not moving, if we occupied intention grid, and either there is no power there or the power there intends to move, we can move
		if not is_moving and GridManager.get_intention(target_grid_position) == self:
			#(not GridManager.get_power(target_grid_position) or (GridManager.get_power(target_grid_position).is_moving)) 
			is_moving = true
		
		if is_moving:
			if power_tier != 3:
				print(target_position)
			global_position = global_position.move_toward(target_position, power_speed * base_grid_speed * delta)


# Triggered on creation, path creation or demand creation, only triggered when no path
func assign_path() -> void:
	if path.is_empty() and not is_assigned:
		var distance_map:Dictionary = GameState.distance_map.duplicate()
		var target_sink:PowerSink = null
		var curr_path:Array[Vector3i] = []
		var curr_dist:int = 999
		
		# Find the sink that the source will lead to that is shortest distance that has demand and assign
		var sink_keys:Dictionary = distance_map[source.get_instance_id()]
		for sink_key in sink_keys.keys():
			var curr_sink:PowerSink = GameState.get_entity_from_id(sink_key)
			var path_data = sink_keys[sink_key]
			if path_data["distance"] < curr_dist and curr_sink.curr_demand > curr_sink.power_assigned.size() and curr_sink.demand_tier == power_tier:
				curr_dist = path_data["distance"]
				curr_path = path_data["path"]
				target_sink = curr_sink
		
		if target_sink:
			path = curr_path.duplicate()
			sink = target_sink
			target_sink.power_assigned.assign({self:target_sink.patience_limit})
			is_assigned = true
		else:
			print("did not find sink")
			return

func set_tier(value:int):
	power_tier = value
	update_sprite()

func update_sprite():
	if tier_textures.has(power_tier):
		sprite.texture = tier_textures[power_tier]
	else:
		print("No sprite defined for tier:", power_tier)
		sprite.texture = null  # or a default fallback
