extends Entity
class_name JunctionMarker

const WirePathGeometry = preload("../../../scripts/sim/wire_path_geometry.gd")
const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")

@export var radius: float = 8.0
@export var points: int = WirePathGeometry.JOINT_POINTS

var polygon: Polygon2D
var ring: Line2D


func _ready() -> void:
	VisualLayers.apply_junction_root(self)
	entity_sprite = null
	polygon = Polygon2D.new()
	ring = Line2D.new()
	var circle_points: Array[Vector2] = WirePathGeometry.make_joint_points(radius, points)
	polygon.polygon = circle_points
	polygon.color = GlobalColours.WIRE_CORE
	VisualLayers.apply_wire_child(polygon, VisualLayers.WIRE_JOINT_FILL)
	add_child(polygon)
	ring.width = WirePathGeometry.JOINT_STROKE_WIDTH
	ring.default_color = GlobalColours.WIRE_SHEATH
	ring.closed = true
	VisualLayers.apply_wire_child(ring, VisualLayers.WIRE_JOINT_RING)
	for p in circle_points:
		ring.add_point(p)
	add_child(ring)


func loop_indication() -> void:
	for node in [polygon, ring]:
		if node == null or not node.is_inside_tree():
			continue
		var tween := get_tree().create_tween()
		var original_color = node.color if node is Polygon2D else node.default_color
		var flash_color := GlobalColours.WIRE_FAST_CORE if node is Polygon2D else GlobalColours.WIRE_SHEATH
		tween.tween_property(node, "color" if node is Polygon2D else "default_color", flash_color, 0.1)
		tween.tween_property(
			node,
			"color" if node is Polygon2D else "default_color",
			original_color,
			0.3,
		).set_delay(0.05)
