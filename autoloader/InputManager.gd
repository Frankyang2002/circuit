extends Node2D

const ABOVE = GameState.ABOVE
const BASE = GameState.BASE
const BELOW = GameState.BELOW


# NOTE: Preview should have z index below actual wires

# Find the difference between prev grid position and current mouse position, and then 
# Mini motorways uses a radius around the center of the grid to snap to
var lines:Array[Line2D] = [] as Array[Line2D]
var CARDINAL_DIRECTIONS = [
	Vector2.RIGHT,
	Vector2.UP,
	Vector2.LEFT,
	Vector2.DOWN,
	Vector2(1, -1).normalized(),
	Vector2(-1, -1).normalized(),
	Vector2(-1, 1).normalized(),
	Vector2(1, 1).normalized()
]

var curr_position:Vector3i
var prev_position:Vector3i
var is_dragging = false
var is_deleting = false
var prev_entity:Entity= null
var layer_view = BASE # We will have layer view based on what we are doing 
var wire_path:Array[Wire] = [] # Used to remove wires that dragged onto non-available space
var preview_circle: Polygon2D = null
var preview_ring: Line2D = null


func _ready() -> void:
	position = Vector2(0, 0)
	create_preview_circle()

func create_preview_circle():
	preview_circle = Polygon2D.new()
	preview_ring = Line2D.new()
	var radius = 12.0
	var points = 32
	var circle_points: Array[Vector2] = []
	for i in points:
		var angle = TAU * i / points
		var p = Vector2(cos(angle), sin(angle)) * radius
		circle_points.append(p)

	preview_circle.polygon = circle_points
	preview_circle.color = Color("#00B7C2")
	preview_circle.z_index = 0
	add_child(preview_circle)

	preview_ring.width = 4.0
	preview_ring.default_color = Color("#003C42")
	preview_ring.closed = true
	for p in circle_points:
		preview_ring.add_point(p)
	preview_ring.z_index = 1
	add_child(preview_ring)
	
func _process(delta: float) -> void:
	if is_dragging:
		preview_circle.show()
		preview_ring.show()
		var entity:Entity = GridManager.get_infrastructure(GridManager.world_to_grid(get_global_mouse_position(),0))
		create_wire_path(entity)
		if GameState.wire_inventory[layer_view] > 0 and not GridManager.grid_radius_check(get_global_mouse_position(),curr_position,16):
			draw_sheathed_line(curr_position)
		if GameState.wire_inventory[layer_view] == 0:
			clear_preview_lines()		
	elif is_deleting:
		manage_wire_deletion()
	
func draw_sheathed_line(from: Vector3i, radius := 40.0, core_color := Color("#00B7C2"), sheath_color := Color("#003C42")):
	# Get direction from start to mouse and clamp to 8-way
	clear_preview_lines()
	var world_from = GridManager.grid_to_world(from)
	var world_to = get_global_mouse_position()
	var direction = get_closest_direction(world_from, world_to)
	
	# Vector from origin to mouse
	var delta = world_to - world_from
	# Project delta onto direction (dot product for length)
	var projected_length = direction.dot(delta)
	projected_length = clamp(projected_length, 0, 100)


	var end = world_from + direction * projected_length
	preview_circle.global_position = end
	preview_circle.z_index = 0
	preview_ring.global_position = end
	preview_ring.z_index = 1
	# Sheath
	var sheath = Line2D.new()
	sheath.width = 28
	sheath.default_color = sheath_color
	sheath.add_point(world_from)
	sheath.add_point(end)
	sheath.z_index = 0
	lines.append(sheath)
	add_child(sheath)

	# Core
	var core = Line2D.new()
	core.width = 20
	core.default_color = core_color
	core.add_point(world_from)
	core.add_point(end)
	core.z_index = 1
	lines.append(core)
	add_child(core)
	
func clear_preview_lines():
	for line in lines:
		if line: line.queue_free()
	lines.clear()
	
func get_closest_direction(from: Vector2, to: Vector2) -> Vector2:
	var direction = (to - from).normalized()
	var best_dir = Vector2.ZERO
	var best_dot = -INF

	for dir in CARDINAL_DIRECTIONS:
		var dot = dir.dot(direction)
		if dot > best_dot:
			best_dot = dot
			best_dir = dir

	return best_dir

# Holding down only creates wire paths, that is the goal of the game which is logistics
# NOTE: Only when dragging wire will this function continue to occur, this function only starts the draggin for transformers etc
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if GameState.game_state == GameState.NORMAL:
			# Return if not in grid
			if not GridManager.grid.has(GridManager.world_to_grid(get_global_mouse_position(),layer_view)):
				return
		
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				var entity:Entity = GridManager.get_infrastructure(GridManager.world_to_grid(get_global_mouse_position(),layer_view))
				create_wire_path(entity, layer_view)
			
			elif event.button_index == MOUSE_BUTTON_LEFT and event.is_released():
				release_drag()
				path_reassign_all()


			elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				is_deleting = true
				manage_wire_deletion()
				
	
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.is_released():
				is_deleting = false
				path_reassign_all()
				
		elif GameState.game_state == GameState.CHOOSING:
			clear_preview_lines()
			# Places the object on the grid chose
			if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and GameState.chosen_entity:
				# When choosin where to put a reward transformer or substation, directly adds if nothing, replaces wire if click over wire.
				var entity:Entity = GridManager.get_infrastructure(GridManager.world_to_grid(get_global_mouse_position(),0))
				if entity == null:
					GridManager.add_entity(GridManager.world_to_grid(get_global_mouse_position(),0),GameState.chosen_entity)
					GameManager.transition_state_normal()
				elif entity is Wire:
					var new_entity = GameState.chosen_entity
					new_entity.input_entities = entity.input_entities
					new_entity.output_entities = entity.output_entities
					GameState.wire_inventory[BASE] += 1
					GridManager.remove_entity(entity)
					GridManager.add_entity(GridManager.world_to_grid(get_global_mouse_position(),0),new_entity)
					GameManager.transition_state_normal()
				
		else:
			return

func path_reassign_all():
	GameState.distance_calculation()
	for power in GameState.powers:
		power.assign_path()

func release_drag():
	clear_preview_lines()
	if preview_circle:
		preview_circle.hide()
	if preview_ring:
		preview_ring.hide()
	if is_dragging:
		# This is for rail placing
		is_dragging = false
		# If we are using alternate wires we remove them if we do not have an output
		if layer_view != BASE:
			var base_entity:Entity = GridManager.get_entity(GridManager.world_to_grid(get_global_mouse_position(),BASE))
			if not base_entity or base_entity is PowerSource:
				remove_wire_path()
			else:
				wire_path = []
					
func manage_wire_deletion():
	var entity:Entity = GridManager.get_infrastructure(GridManager.world_to_grid(get_global_mouse_position(),layer_view))
	if layer_view != BASE and entity is Wire:
		add_wire_section_to_path(entity)
		remove_wire_path()
	elif entity is Wire:
		wire_path = []
		wire_path.append(entity)
		remove_wire_path()

# NOTE: Make sure that we indicate that underground wires cannot have multiple outputs or inputs, only one input and output
func create_wire_path(entity:Entity = null, layer_view:int = BASE):
	if GameState.game_state != GameState.NORMAL:
		return
	
	var mouse_position = GridManager.world_to_grid(get_global_mouse_position())
	# New position is in grid view
	var new_position:Vector3i = Vector3i(mouse_position.x,mouse_position.y,layer_view)
	
	# For the start of drag:
	if not is_dragging:
		if GameState.wire_inventory[layer_view] <= 0:
			print("no more wires")
			return
		is_dragging = true
		if entity and layer_view != BASE:
			# We cannot connect and cross things in non base view
			return
		elif layer_view != BASE:
			# Need requirement we have a thing below, for non base wires they  must connect a start to an end
			var base_entity = GridManager.get_infrastructure(Vector3i(mouse_position.x,mouse_position.y,0))
			if entity:
				# Creates a wire and put at position
				var curr_wire = initiate_wire_placement(new_position)
				base_entity.output_entities = curr_wire
				curr_wire.input_entities = base_entity
				if base_entity is Wire:
					base_entity.update_visuals()
				curr_wire.update_visuals()
				
				wire_path.append(curr_wire)
				prev_entity = curr_wire
		elif entity:
			prev_entity = entity
		else:
			# Creates a wire and put at position
			prev_entity = initiate_wire_placement(new_position)
	# Activated if drag outside of current grid radius
	elif curr_position != new_position and is_dragging and not GridManager.grid_radius_check(get_global_mouse_position(),curr_position,64):
		# When we move to a new grid position
		prev_position = curr_position
		var grid_direction = cardinal_to_grid(get_closest_direction(GridManager.grid_to_world(curr_position),get_global_mouse_position()))
		curr_position = prev_position + Vector3i(grid_direction.x,grid_direction.y,layer_view)
		
		# If drag to entity we connect them
		entity = GridManager.get_infrastructure(curr_position)
		if entity:
			if GridManager.loop_check(prev_entity, entity):
				is_dragging = false
				return
			elif layer_view != BASE:
				# fail if loop is created or if we cross in other view, fail the pathmaking
				remove_wire_path()
			else:
				entity.input_entities.append(prev_entity)
				prev_entity.output_entities.append(entity)
				if prev_entity is Wire:
					prev_entity.update_visuals()
				prev_entity = entity 
		else:
			if GameState.wire_inventory[layer_view] <= 0:
				print("no more wires")
				return
			# Create wire, put wire in 
			var curr_wire = get_wire(layer_view)
			GridManager.add_entity(curr_position,curr_wire)
			curr_wire.input_entities.append(prev_entity)
			prev_entity.output_entities.append(curr_wire)
			if prev_entity is Wire:
				prev_entity.update_visuals()
			curr_wire.update_visuals()
				
			wire_path.append(curr_wire)
			prev_entity = curr_wire

func initiate_wire_placement(new_position: Vector3i) -> Wire:
	curr_position = new_position
	prev_position = new_position
	var curr_wire = get_wire(layer_view)
	GridManager.add_entity(curr_position,curr_wire)
	prev_entity = curr_wire
	return curr_wire

# To be more efficient we only create wires when needed, and reuse when not
func get_wire(type:int) -> Wire:
	GameState.wire_inventory[type] -= 1
	return GridManager.WireScene.instantiate()

# Loops 
func remove_wire_path():
	for wire in wire_path:
		for entity in wire.input_entities:
			entity.output_entities.erase(wire)
			if entity is Wire:
				entity.update_visuals()
				print("deleting")
		for entity in wire.output_entities:
			entity.input_entities.erase(wire)
			if entity is Wire:
				entity.update_visuals()
				print("deleting")
		wire.input_entities = []
		wire.output_entities = []
		wire.update_visuals()
		GridManager.remove_entity(wire)
		GridManager.remove_child(wire)
		for child in wire.get_children():
			child.queue_free()
		wire.queue_free()
		GameState.wire_inventory[wire.grid_position.z] += 1
	wire_path = []

func add_wire_section_to_path(wire:Wire):
	wire_path.append(wire)
	for wire_input in wire.input_entities:
		if wire_input not in wire_path and wire_input.grid_position.z == layer_view:
			add_wire_section_to_path(wire_input)

	for wire_output in wire.output_entities:
		if wire_output not in wire_path and wire_output.grid_position.z == layer_view:
			add_wire_section_to_path(wire_output)


func cardinal_to_grid(dir: Vector2) -> Vector2i:
	var x = 0
	var y = 0

	if dir.x > 0.382:  # cos(67.5°), to distinguish between diagonal and horizontal
		x = 1
	elif dir.x < -0.382:
		x = -1

	if dir.y > 0.382:
		y = 1
	elif dir.y < -0.382:
		y = -1

	return Vector2i(x, y)
