extends Control
class_name MapPreview

## Shared map geography preview used by Level Select and Free Play.

const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const TransformerRules = preload("../sim/transformer/transformer_rules.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")
const ExpansionGeneratorScript = preload("../map/expansion_generator.gd")
const TerritoryStateScript = preload("../map/territory_state.gd")
const TerritoryVisualsScript = preload("../map/territory_visuals.gd")
const TerrainTypeScript = preload("../map/terrain_type.gd")
const GeneratorFreeZoneStripesScript = preload("../visual/generator_free_zone_stripes.gd")

const _GROUND := Color(0.14, 0.13, 0.2, 1.0)
const _PLAYABLE := Color(0.2, 0.21, 0.28, 1.0)
const _BORDER := Color(0.32, 0.34, 0.42, 0.9)
const _RIVER := Color(0.22, 0.48, 0.62, 0.95)
const _UNIVERSAL := Color(0.92, 0.88, 0.55, 1.0)
## Muted preview purple — gameplay transformers keep their own sprites.
const TRANSFORMER_PREVIEW_COLOUR := Color("#6B4F86")
const _ZONE_ALPHA := 0.72

## Stage masks are expensive; reuse them across cards and redraws of the same map.
static var _stage_set_cache: Dictionary = {}
static var debug_stage_build_count: int = 0
static var debug_draw_count: int = 0
static var debug_configure_count: int = 0

var map_definition = null
var starting_entities: Array = []
var draw_border: bool = true
var draw_entities: bool = true
var draw_zones: bool = true
var padding: float = 10.0
var _bound_map = null
var _bound_entity_count: int = -1
var _cached_stage_set = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Parents/containers own sizing; keep min size unset so previews stay inset.
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func configure(map_def, entities: Array = []) -> void:
	debug_configure_count += 1
	var next_entities: Array = []
	for entity in entities:
		if entity != null:
			next_entities.append(entity)
	var same_map: bool = map_def == map_definition and map_def == _bound_map
	var same_entities: bool = next_entities.size() == _bound_entity_count
	if same_map and same_entities and map_def != null:
		return
	map_definition = map_def
	starting_entities = next_entities
	_bound_map = map_def
	_bound_entity_count = next_entities.size()
	_cached_stage_set = _stage_set_for(map_definition)
	queue_redraw()


func configure_from_level(level_def) -> void:
	if level_def == null:
		configure(null, [])
		return
	configure(level_def.map_definition, level_def.starting_entities)


static func reset_debug_counters() -> void:
	debug_stage_build_count = 0
	debug_draw_count = 0
	debug_configure_count = 0


static func warm_stage_set(map_def) -> void:
	_stage_set_for(map_def)


static func _stage_set_for(map_def):
	if map_def == null:
		return null
	var key: int = map_def.get_instance_id()
	if _stage_set_cache.has(key):
		return _stage_set_cache[key]
	debug_stage_build_count += 1
	var stage_set = ExpansionGeneratorScript.build_stage_set(map_def)
	_stage_set_cache[key] = stage_set
	return stage_set


func _draw() -> void:
	debug_draw_count += 1
	var rect := Rect2(Vector2.ZERO, size)
	var backdrop: Color = _GROUND
	if map_definition != null and map_definition.base_terrain == TerrainTypeScript.Type.RIVER:
		backdrop = _RIVER.darkened(0.35)
	draw_rect(rect, backdrop)
	if draw_border:
		draw_rect(rect, _BORDER, false, 1.0)
	if map_definition == null:
		_draw_placeholder(rect)
		return
	var half_w: int = map_definition.grid_width / 2
	var half_h: int = map_definition.grid_height / 2
	if half_w <= 0 or half_h <= 0:
		_draw_placeholder(rect)
		return
	var inner := Rect2(
		rect.position + Vector2(padding, padding),
		rect.size - Vector2(padding * 2.0, padding * 2.0),
	)
	var cell_w: float = inner.size.x / float(map_definition.grid_width)
	var cell_h: float = inner.size.y / float(map_definition.grid_height)
	var cell_size: float = minf(cell_w, cell_h)
	var map_px := Vector2(
		cell_size * float(map_definition.grid_width),
		cell_size * float(map_definition.grid_height),
	)
	var origin := inner.position + (inner.size - map_px) * 0.5
	if _cached_stage_set == null:
		_cached_stage_set = _stage_set_for(map_definition)
	var stage_set = _cached_stage_set
	if stage_set == null:
		_draw_placeholder(rect)
		return
	var playable: Dictionary = stage_set.get_mask(0)
	var next_mask: Dictionary = stage_set.next_delta(0)
	for y in range(-half_h, half_h + 1):
		for x in range(-half_w, half_w + 1):
			var cell := Vector2i(x, y)
			var cell_rect := Rect2(
				origin + Vector2(float(x + half_w) * cell_size, float(y + half_h) * cell_size),
				Vector2(cell_size, cell_size),
			)
			var state: int = TerritoryStateScript.State.LOCKED
			if playable.has(cell):
				state = TerritoryStateScript.State.PLAYABLE
			elif next_mask.has(cell):
				state = TerritoryStateScript.State.NEXT_EXPANSION
			var terrain: int = map_definition.get_cell_terrain(cell)
			var base: Color = _RIVER if terrain == TerrainTypeScript.Type.RIVER else _GROUND.lightened(0.04)
			draw_rect(cell_rect, TerritoryVisualsScript.apply(base, state))
	if draw_zones:
		_draw_zone_patches(origin, map_definition, cell_size, half_w, half_h, playable, next_mask)
	_draw_generator_free_zones(origin, map_definition, cell_size, half_w, half_h, playable, next_mask)
	if draw_entities:
		for entity in starting_entities:
			if entity == null:
				continue
			_draw_entity(entity, origin, half_w, half_h, cell_size)


func _draw_zone_patches(
	origin: Vector2,
	map,
	cell_size: float,
	half_w: int,
	half_h: int,
	playable: Dictionary = {},
	next_mask: Dictionary = {},
) -> void:
	if map.tier_zone_cells.is_empty():
		return
	for tier_zone in map.tier_zone_cells:
		if tier_zone == null:
			continue
		var cell := Vector2i(int(tier_zone.cell_x), int(tier_zone.cell_y))
		var state: int = TerritoryStateScript.State.LOCKED
		if playable.has(cell):
			state = TerritoryStateScript.State.PLAYABLE
		elif next_mask.has(cell):
			state = TerritoryStateScript.State.NEXT_EXPANSION
		var colour: Color = GlobalColoursScript.TIER_FILL.get(int(tier_zone.tier), GlobalColoursScript.TIER_FILL[1])
		colour = TerritoryVisualsScript.apply(colour, state)
		colour.a = _ZONE_ALPHA
		var cell_rect := Rect2(
			origin + Vector2(
				float(cell.x + half_w) * cell_size,
				float(cell.y + half_h) * cell_size,
			),
			Vector2(cell_size, cell_size),
		)
		draw_rect(cell_rect, colour)


func _draw_generator_free_zones(
	origin: Vector2,
	map,
	cell_size: float,
	half_w: int,
	half_h: int,
	playable: Dictionary = {},
	next_mask: Dictionary = {},
) -> void:
	if map.generator_free_zone_cells.is_empty():
		return
	for cell in map.generator_free_zone_cells:
		if map.is_water_cell(cell):
			continue
		var state: int = TerritoryStateScript.State.LOCKED
		if playable.has(cell):
			state = TerritoryStateScript.State.PLAYABLE
		elif next_mask.has(cell):
			state = TerritoryStateScript.State.NEXT_EXPANSION
		var cell_rect := Rect2(
			origin + Vector2(
				float(cell.x + half_w) * cell_size,
				float(cell.y + half_h) * cell_size,
			),
			Vector2(cell_size, cell_size),
		).grow(-0.5)
		var stripe_colour: Color = TerritoryVisualsScript.apply(
			MapTerrainColours.GENERATOR_FREE_STRIPE_COLOUR,
			state,
		)
		stripe_colour.a = MapTerrainColours.GENERATOR_FREE_STRIPE_COLOUR.a
		GeneratorFreeZoneStripesScript.draw_in_rect(self, cell_rect, stripe_colour)


func _draw_entity(entity, origin: Vector2, half_w: int, half_h: int, cell_size: float) -> void:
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
		StartingEntityPlacementScript.EntityType.TRANSFORMER:
			var up: bool = entity.transformer_direction == TransformerRules.Direction.STEP_UP
			var colour: Color = transformer_preview_colour()
			_draw_token(center, cell_size * 0.24, colour)
			var arrow_end := center + Vector2(0.0, -cell_size * 0.18 if up else cell_size * 0.18)
			draw_line(center, arrow_end, colour.darkened(0.25), 2.0)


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
		14,
		Color(0.55, 0.58, 0.66),
	)


func _tier_fill(tier: int) -> Color:
	return GlobalColoursScript.TIER_FILL.get(tier, GlobalColoursScript.TIER_FILL[1])


static func transformer_preview_colour(_direction: int = 0) -> Color:
	return TRANSFORMER_PREVIEW_COLOUR
