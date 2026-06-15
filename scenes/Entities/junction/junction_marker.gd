extends Entity
class_name JunctionMarker

const WirePathGeometry = preload("res://scripts/sim/wire_path_geometry.gd")

@export var radius: float = 8.0
@export var points: int = WirePathGeometry.JOINT_POINTS

var polygon: Polygon2D
var ring: Line2D


func _ready() -> void:
	z_index = 0
	entity_sprite = null
	polygon = Polygon2D.new()
	ring = Line2D.new()
	var circle_points: Array[Vector2] = WirePathGeometry.make_joint_points(radius, points)
	polygon.polygon = circle_points
	polygon.color = Color("#00B7C2")
	polygon.z_index = 0
	add_child(polygon)
	ring.width = WirePathGeometry.JOINT_STROKE_WIDTH
	ring.default_color = Color("#003C42")
	ring.closed = true
	ring.z_index = 1
	for p in circle_points:
		ring.add_point(p)
	add_child(ring)


func loop_indication() -> void:
	for node in [polygon, ring]:
		if node == null or not node.is_inside_tree():
			continue
		var tween := get_tree().create_tween()
		var original_color = node.color if node is Polygon2D else node.default_color
		var flash_color := Color("#FFD45A") if node is Polygon2D else Color("#7A5A00")
		tween.tween_property(node, "color" if node is Polygon2D else "default_color", flash_color, 0.1)
		tween.tween_property(
			node,
			"color" if node is Polygon2D else "default_color",
			original_color,
			0.3,
		).set_delay(0.05)
