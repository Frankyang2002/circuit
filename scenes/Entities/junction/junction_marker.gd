extends Entity
class_name JunctionMarker

## Graph junction occupancy marker. Cable continuity / centre fill is drawn by
## WireNetworkVisual — this node must not render floating decorative discs.

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")

@export var radius: float = 0.0
@export var points: int = 0

var polygon: Polygon2D
var ring: Line2D


func _ready() -> void:
	VisualLayers.apply_junction_root(self)
	entity_sprite = null
	polygon = Polygon2D.new()
	polygon.visible = false
	add_child(polygon)
	ring = Line2D.new()
	ring.visible = false
	add_child(ring)


func loop_indication() -> void:
	pass
