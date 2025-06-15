extends Entity
class_name Wire

# Type will just be decided on where its on z = 1, z = -1
# Accepted tiers will also be that, so we dont care about this

var power_storage:Power = null
var path_buffer:Array[Power] = [] as Array[Power] # Path buffer makes it so that the path is only removed when the queued powers already pass through this wire
var lines:Array[Line2D] = [] as Array[Line2D]

@export var radius: float = 12.0
@export var points: int = 32  # smoothness
@export var stroke_colour: Color = Color("#003C42")
@export var width: float = 4.0

func _ready():
	z_index = 0
	entity_sprite = null
	var polygon = Polygon2D.new()
	var ring = Line2D.new()

	var circle_points: Array[Vector2] = []
	for i in points:
		var angle = TAU * i / points
		var p = Vector2(cos(angle), sin(angle)) * radius
		circle_points.append(p)
		

	# Fill
	polygon.polygon = circle_points
	polygon.color = Color("#00B7C2")
	polygon.z_index = 0
	add_child(polygon)

	# Stroke
	ring.width = width
	ring.default_color = stroke_colour
	ring.closed = true
	for p in circle_points:
		ring.add_point(p)
	add_child(ring)
	ring.z_index = 1
	
func update_visuals():
	for line in lines:
		# Note: Do not remove lines inside this loop because it would ruin the iteration
		self.remove_child(line)
		line.queue_free()
	lines = []
	
	for entity in input_entities:
		draw_sheathed_line(grid_position,entity.grid_position)
	
	for entity in output_entities:
		draw_sheathed_line(grid_position,entity.grid_position)
	
	


func draw_sheathed_line(from: Vector3i, to: Vector3i, core_color: Color = Color("#00B7C2"), sheath_color: Color = Color("#003C42")):
	var start = Vector2(0,0)
	var end = GridManager.grid_to_world(to) -  GridManager.grid_to_world(from)
	var sheath = Line2D.new()
	sheath.width = 28  # outer line (sheath)
	sheath.default_color = sheath_color
	sheath.add_point(start)
	sheath.add_point(end)
	sheath.z_index = 0
	lines.append(sheath)
	add_child(sheath)

	var core = Line2D.new()
	core.width = 20  # inner line (core)
	core.default_color = core_color
	core.add_point(start)
	core.add_point(end)
	core.z_index = 1
	lines.append(core)
	add_child(core)
	

func update_connected_visuals():
	update_visuals()

	for entity in output_entities:
		if entity is Wire:
			entity.update_visuals()

	for entity in input_entities:
		if entity is Wire:
			entity.update_visuals()


	
