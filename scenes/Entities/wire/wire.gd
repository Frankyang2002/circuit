extends Entity
class_name Wire

var power_storage: Power = null
var path_buffer: Array[Power] = [] as Array[Power]
var lines: Array[Line2D] = [] as Array[Line2D]
var polygon: Polygon2D
var ring: Line2D
var _path_prev: Vector3i = Vector3i.ZERO
var _path_next: Vector3i = Vector3i.ZERO
var _has_path_context: bool = false
var wire_style: int = 0

const WirePathGeometry = preload("../../../scripts/sim/wire_path_geometry.gd")
const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")

@export var radius: float = 12.0
@export var points: int = 32
@export var stroke_colour: Color = Color("#003C42")
@export var width: float = 4.0


func _ready() -> void:
	VisualLayers.apply_wire_root(self)
	entity_sprite = null
	radius = WirePathGeometry.JOINT_RADIUS
	points = WirePathGeometry.JOINT_POINTS
	width = WirePathGeometry.JOINT_STROKE_WIDTH
	polygon = Polygon2D.new()
	ring = Line2D.new()

	var circle_points: Array[Vector2] = []
	for i in points:
		var angle = TAU * i / points
		var p = Vector2(cos(angle), sin(angle)) * radius
		circle_points.append(p)

	polygon.polygon = circle_points
	polygon.color = Color("#00B7C2")
	VisualLayers.apply_wire_child(polygon, VisualLayers.WIRE_JOINT_FILL)
	add_child(polygon)

	ring.width = width
	ring.default_color = stroke_colour
	ring.closed = true
	for p in circle_points:
		ring.add_point(p)
	VisualLayers.apply_wire_child(ring, VisualLayers.WIRE_JOINT_RING)
	add_child(ring)


func update_visuals() -> void:
	for line in lines:
		self.remove_child(line)
		line.queue_free()
	lines = []

	if _has_path_context:
		if _path_prev != grid_position:
			_draw_local_segment_toward(_path_prev)
		if _path_next != grid_position:
			draw_sheathed_line(grid_position, _path_next)
		return

	for entity in input_entities:
		draw_sheathed_line(grid_position, entity.grid_position)

	for entity in output_entities:
		draw_sheathed_line(grid_position, entity.grid_position)


func set_wire_style(style: int) -> void:
	wire_style = style
	update_visuals()


func set_path_context(prev_cell: Vector3i, next_cell: Vector3i) -> void:
	_path_prev = prev_cell
	_path_next = next_cell
	_has_path_context = true


func _draw_local_segment_toward(
	toward: Vector3i,
	core_color: Color = Color("#00B7C2"),
	sheath_color: Color = Color("#003C42"),
) -> void:
	var style := _style_colors()
	var end := GridManager.grid_to_world(toward) - GridManager.grid_to_world(grid_position)
	var sheath = Line2D.new()
	sheath.width = WirePathGeometry.SHEATH_WIDTH * style["width_mult"]
	sheath.default_color = style["sheath"]
	sheath.add_point(Vector2.ZERO)
	sheath.add_point(end)
	VisualLayers.apply_wire_child(sheath, VisualLayers.WIRE_LINE_SHEATH)
	lines.append(sheath)
	add_child(sheath)

	var core = Line2D.new()
	core.width = WirePathGeometry.CORE_WIDTH * style["width_mult"]
	core.default_color = style["core"]
	core.add_point(Vector2.ZERO)
	core.add_point(end)
	VisualLayers.apply_wire_child(core, VisualLayers.WIRE_LINE_CORE)
	lines.append(core)
	add_child(core)


func draw_sheathed_line(
	from: Vector3i,
	to: Vector3i,
	core_color: Color = Color("#00B7C2"),
	sheath_color: Color = Color("#003C42"),
) -> void:
	var style := _style_colors()
	var start = Vector2(0, 0)
	var end = GridManager.grid_to_world(to) - GridManager.grid_to_world(from)
	var sheath = Line2D.new()
	sheath.width = WirePathGeometry.SHEATH_WIDTH * style["width_mult"]
	sheath.default_color = style["sheath"]
	sheath.add_point(start)
	sheath.add_point(end)
	VisualLayers.apply_wire_child(sheath, VisualLayers.WIRE_LINE_SHEATH)
	lines.append(sheath)
	add_child(sheath)

	var core = Line2D.new()
	core.width = WirePathGeometry.CORE_WIDTH * style["width_mult"]
	core.default_color = style["core"]
	core.add_point(start)
	core.add_point(end)
	VisualLayers.apply_wire_child(core, VisualLayers.WIRE_LINE_CORE)
	lines.append(core)
	add_child(core)


func _style_colors() -> Dictionary:
	if wire_style == 1:
		return {
			"core": Color("#FFB347"),
			"sheath": Color("#5C3D1E"),
			"width_mult": 1.25,
		}
	return {
		"core": Color("#00B7C2"),
		"sheath": Color("#003C42"),
		"width_mult": 1.0,
	}


func update_connected_visuals() -> void:
	update_visuals()

	for entity in output_entities:
		if entity is Wire:
			entity.update_visuals()

	for entity in input_entities:
		if entity is Wire:
			entity.update_visuals()


func loop_indication() -> void:
	for line in lines:
		if not line or not line.is_inside_tree():
			continue

		var tween := get_tree().create_tween()
		var original_color = line.default_color

		var flash_color = Color(
			lerp(original_color.r, 1.0, 0.7),
			lerp(original_color.g, 0.0, 0.7),
			lerp(original_color.b, 0.0, 0.7),
			original_color.a
		)

		tween.tween_property(line, "default_color", flash_color, 0.1)
		tween.tween_property(line, "default_color", original_color, 0.3).set_delay(0.05)

	if polygon and polygon.is_inside_tree():
		var p_tween := get_tree().create_tween()
		var orig = polygon.color
		var p_flash = Color(
			lerp(orig.r, 1.0, 0.7),
			lerp(orig.g, 0.0, 0.7),
			lerp(orig.b, 0.0, 0.7),
			orig.a
		)
		p_tween.tween_property(polygon, "color", p_flash, 0.1)
		p_tween.tween_property(polygon, "color", orig, 0.3).set_delay(0.05)

	if ring and ring.is_inside_tree():
		var tween := get_tree().create_tween()
		var original_color = ring.default_color

		var flash_color = Color(
			lerp(original_color.r, 1.0, 0.7),
			lerp(original_color.g, 0.0, 0.7),
			lerp(original_color.b, 0.0, 0.7),
			original_color.a
		)

		tween.tween_property(ring, "default_color", flash_color, 0.1)
		tween.tween_property(ring, "default_color", original_color, 0.3).set_delay(0.05)
