extends Control
class_name LevelPreview

const LevelDefinitionScript = preload("../../level/level_definition.gd")
const StartingEntityPlacementScript = preload("../../map/starting_entity_placement.gd")
const GlobalColoursScript = preload("../../../autoloader/GlobalColours.gd")

var level: LevelDefinition = null

const _GROUND := Color(0.14, 0.13, 0.2, 1.0)
const _BORDER := Color(0.32, 0.34, 0.42, 0.9)
const _RIVER := Color(0.22, 0.48, 0.62, 0.95)
const _UNIVERSAL := Color(0.92, 0.88, 0.55, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(320, 220)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func configure(level_def: LevelDefinition) -> void:
	level = level_def
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, _GROUND)
	draw_rect(rect, _BORDER, false, 1.0)
	if level == null or level.map_definition == null:
		_draw_placeholder(rect)
		return
	var map = level.map_definition
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	if half_w <= 0 or half_h <= 0:
		_draw_placeholder(rect)
		return
	var padding: float = 12.0
	var inner := Rect2(
		rect.position + Vector2(padding, padding),
		rect.size - Vector2(padding * 2.0, padding * 2.0),
	)
	var cell_w: float = inner.size.x / float(map.grid_width)
	var cell_h: float = inner.size.y / float(map.grid_height)
	var cell_size: float = minf(cell_w, cell_h)
	var map_px := Vector2(cell_size * float(map.grid_width), cell_size * float(map.grid_height))
	var origin := inner.position + (inner.size - map_px) * 0.5
	for y in range(-half_h, half_h + 1):
		for x in range(-half_w, half_w + 1):
			var cell := Vector2i(x, y)
			var cell_rect := Rect2(
				origin + Vector2(float(x + half_w) * cell_size, float(y + half_h) * cell_size),
				Vector2(cell_size, cell_size),
			)
			if cell in map.river_cells:
				draw_rect(cell_rect, _RIVER)
			else:
				draw_rect(cell_rect, _GROUND.lightened(0.04))
	for entity in level.starting_entities:
		if entity == null:
			continue
		_draw_entity(entity, origin, half_w, half_h, cell_size)
	if level.starting_power_line_count > 0 and map.river_cells.size() > 0:
		_draw_power_line_hint(origin, half_w, half_h, cell_size, map)


func _draw_entity(
	entity: StartingEntityPlacement,
	origin: Vector2,
	half_w: int,
	half_h: int,
	cell_size: float,
) -> void:
	var center := origin + Vector2(
		float(entity.cell_x + half_w) * cell_size + cell_size * 0.5,
		float(entity.cell_y + half_h) * cell_size + cell_size * 0.5,
	)
	match entity.entity_type:
		StartingEntityPlacementScript.EntityType.GENERATOR:
			if entity.is_universal:
				draw_circle(center, cell_size * 0.28, _UNIVERSAL)
				draw_arc(center, cell_size * 0.28, 0.0, TAU, 16, _UNIVERSAL.darkened(0.35), 1.5)
			else:
				_draw_token(center, cell_size * 0.26, _tier_fill(entity.tier))
		StartingEntityPlacementScript.EntityType.SINK:
			_draw_sink(center, cell_size * 0.22, _tier_fill(entity.tier))


func _draw_power_line_hint(
	origin: Vector2,
	half_w: int,
	half_h: int,
	cell_size: float,
	map,
) -> void:
	var west := Vector2(origin.x + cell_size * 1.5, origin.y + cell_size * float(half_h))
	var east := Vector2(
		origin.x + cell_size * float(map.grid_width - 1),
		origin.y + cell_size * float(half_h),
	)
	draw_line(west, east, Color(0.75, 0.78, 0.85, 0.55), 2.0)


func _draw_token(center: Vector2, radius: float, colour: Color) -> void:
	draw_circle(center, radius, colour)
	draw_arc(center, radius, 0.0, TAU, 16, colour.darkened(0.35), 1.2)


func _draw_sink(center: Vector2, radius: float, colour: Color) -> void:
	draw_circle(center, radius, colour.darkened(0.2))
	draw_arc(center, radius, 0.0, TAU, 14, colour, 1.5)


func _draw_placeholder(rect: Rect2) -> void:
	var center := rect.get_center()
	draw_rect(Rect2(center - Vector2(48, 32), Vector2(96, 64)), _GROUND.lightened(0.08))
	draw_string(
		ThemeDB.fallback_font,
		center + Vector2(-36, 6),
		"No preview",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		12,
		Color(0.55, 0.58, 0.66),
	)


func _tier_fill(tier: int) -> Color:
	return GlobalColoursScript.TIER_FILL.get(tier, GlobalColoursScript.TIER_FILL[1])
