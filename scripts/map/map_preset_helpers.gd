extends RefCounted
class_name MapPresetHelpers

const MapDefinition = preload("map_definition.gd")
const MapCellRules = preload("map_cell_rules.gd")
const MapObstacleCell = preload("map_obstacle_cell.gd")
const SinkSpawnZoneDefinition = preload("sink_spawn_zone_definition.gd")
const MapTierZoneCell = preload("map_tier_zone_cell.gd")
const ExpansionGenerator = preload("expansion_generator.gd")
const TerrainType = preload("terrain_type.gd")

static func _uneven_shores_river_column(y: int) -> int:
	if y <= -2:
		return -3
	if y <= 2:
		return -2
	return -1

static func _uneven_shores_river_cells(half_h: int) -> Array[Vector2i]:
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(_uneven_shores_river_column(y)-2, y))
		river_cells.append(Vector2i(_uneven_shores_river_column(y)-1, y))
		river_cells.append(Vector2i(_uneven_shores_river_column(y), y))
	return river_cells

static func full_playable_zone(zone_id: StringName, half_w: int, half_h: int) -> SinkSpawnZoneDefinition:
	var zone := SinkSpawnZoneDefinition.new()
	zone.zone_id = zone_id
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			zone.cells.append(Vector2i(x, y))
	return zone

static func default_five_stage_expansion(
	map: MapDefinition,
	start_half: Vector2i,
	grow: bool = false,
) -> void:
	if grow:
		var target := Vector2i(start_half.x + 5, start_half.y + 5)
		map.grid_width = maxi(map.grid_width, target.x * 2 + 1)
		map.grid_height = maxi(map.grid_height, target.y * 2 + 1)
	var max_half: Vector2i = map.get_maximum_half_extents()
	map.starting_grid_half_extents = start_half
	map.grid_unlock_half_extent_steps = ExpansionGenerator.generate_rect_unlock_steps(
		start_half,
		max_half,
	)
	map.sync_starting_playable_bounds()

static func add_land_zone(
	zones: Array[SinkSpawnZoneDefinition],
	land_cells: Dictionary,
	zone_id: StringName,
	tier: int,
	tier_cells: Array,
	cells: Array[Vector2i],
) -> void:
	var zone := SinkSpawnZoneDefinition.new()
	zone.zone_id = zone_id
	for cell in cells:
		zone.cells.append(cell)
		land_cells["%d,%d" % [cell.x, cell.y]] = cell
		tier_cells.append(tier_cell(cell.x, cell.y, tier))
	zones.append(zone)


static func patch_tier(col: int, row: int) -> int:
	return (col + row) % 4 + 1

static func fill_3x3_patch(
	cells: Array,
	tier: int,
	origin_x: int,
	origin_y: int,
	blocked: Array[Vector2i],
) -> void:
	fill_tier_rect(cells, tier, origin_x, origin_y, origin_x + 2, origin_y + 2, blocked)

static func tier_cells_excluding(cells: Array, excluded: Array[Vector2i]) -> Array:
	var result: Array = []
	for tier_cell in cells:
		if tier_cell == null:
			continue
		var cell := Vector2i(int(tier_cell.cell_x), int(tier_cell.cell_y))
		if cell in excluded:
			continue
		result.append(tier_cell)
	return result

static func tier_cell(x: int, y: int, tier: int):
	var cell := MapTierZoneCell.new()
	cell.cell_x = x
	cell.cell_y = y
	cell.tier = tier
	return cell

static func fill_tier_rect(
	cells: Array,
	tier: int,
	x_min: int,
	y_min: int,
	x_max: int,
	y_max: int,
	blocked: Array[Vector2i],
) -> void:
	for x in range(x_min, x_max + 1):
		for y in range(y_min, y_max + 1):
			var cell := Vector2i(x, y)
			if cell in blocked:
				continue
			cells.append(tier_cell(x, y, tier))

static func unique_cells(cells: Array[Vector2i]) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var result: Array[Vector2i] = []
	for cell in cells:
		var key := "%d,%d" % [cell.x, cell.y]
		if seen.has(key):
			continue
		seen[key] = true
		result.append(cell)
	return result


static func visual_half_for(map: MapDefinition) -> int:
	var half := map.get_maximum_half_extents()
	return maxi(half.x, half.y) + maxi(0, map.visual_padding_cells)


static func is_inside_max_map(map: MapDefinition, cell: Vector2i) -> bool:
	var half := map.get_maximum_half_extents()
	return (
		cell.x >= -half.x
		and cell.x <= half.x
		and cell.y >= -half.y
		and cell.y <= half.y
	)


static func apply_visual_river_split(map: MapDefinition, all_rivers: Array[Vector2i]) -> void:
	var gameplay: Array[Vector2i] = []
	var visual: Array[Vector2i] = []
	for cell in all_rivers:
		if is_inside_max_map(map, cell):
			gameplay.append(cell)
		else:
			visual.append(cell)
	map.river_cells = unique_cells(gameplay)
	map.visual_river_cells = unique_cells(visual)


const SPIRAL_INNER := 1.2
const SPIRAL_PITCH := 8.2
const SPIRAL_RIVER_HALF := 1.85
const SPIRAL_WIDE_EXTRA := 0.3
const SPIRAL_PINCH_THETAS: Array[float] = [2.15, 4.90, 7.55, 10.15]


static func spiral_radius_for_theta(theta: float) -> float:
	return SPIRAL_INNER + (SPIRAL_PITCH / TAU) * theta


static func spiral_theta_max(visual_half: int) -> float:
	return maxf(0.0, (float(visual_half) + 1.5 - SPIRAL_INNER) * TAU / SPIRAL_PITCH)


static func spiral_distance_and_theta(cell: Vector2i, theta_max: float) -> Vector2:
	var radius := cell_radius(cell)
	var angle := fposmod(atan2(float(cell.y), float(cell.x)), TAU)
	var best_dist := 999.0
	var best_theta := -1.0
	for turn in range(0, 6):
		var theta: float = angle + TAU * float(turn)
		if theta > theta_max + 0.5:
			continue
		var dist := absf(radius - spiral_radius_for_theta(theta))
		if dist < best_dist:
			best_dist = dist
			best_theta = theta
	return Vector2(best_dist, best_theta)


static func spiral_river_half_width(theta: float) -> float:
	var width := SPIRAL_RIVER_HALF + SPIRAL_WIDE_EXTRA
	for pinch in SPIRAL_PINCH_THETAS:
		var delta := absf(theta - pinch)
		if delta > 0.32:
			continue
		var t: float = delta / 0.32
		width = minf(width, lerpf(SPIRAL_RIVER_HALF, SPIRAL_RIVER_HALF + SPIRAL_WIDE_EXTRA, t))
	return width


static func spiral_rivers(half_w: int, half_h: int) -> Array[Vector2i]:
	var theta_max := spiral_theta_max(maxi(half_w, half_h))
	var river_cells: Array[Vector2i] = []
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell_radius(cell) < SPIRAL_INNER - 0.35:
				continue
			var sample := spiral_distance_and_theta(cell, theta_max)
			if sample.y < 0.0:
				continue
			if sample.x <= spiral_river_half_width(sample.y):
				river_cells.append(cell)
	return unique_cells(river_cells)


static func add_land_zone_blob(
	tier_cells: Array,
	spawn_zone: SinkSpawnZoneDefinition,
	rivers: Dictionary,
	center: Vector2i,
	radius: int,
	tier: int,
	half_w: int,
	half_h: int,
) -> void:
	for x in range(center.x - radius, center.x + radius + 1):
		for y in range(center.y - radius, center.y + radius + 1):
			if x < -half_w or x > half_w or y < -half_h or y > half_h:
				continue
			if maxi(absi(x - center.x), absi(y - center.y)) > radius:
				continue
			var cell := Vector2i(x, y)
			if rivers.has(cell):
				continue
			tier_cells.append(tier_cell(x, y, tier))
			if spawn_zone != null:
				spawn_zone.cells.append(cell)

static func obstacle_cell(x: int, y: int, rules: MapCellRules) -> MapObstacleCell:
	var cell := MapObstacleCell.new()
	cell.cell_x = x
	cell.cell_y = y
	cell.rules = rules
	return cell

static func mountain_rules() -> MapCellRules:
	var rules := MapCellRules.new()
	rules.blocks_wires = true
	rules.blocks_entities = true
	rules.blocks_infrastructure = true
	rules.blocks_sink_spawn = true
	rules.blocks_power_line_endpoints = true
	rules.blocks_power_line_crossing = true
	return rules

static func _uneven_shores_generator_free_cells(half_h: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(-half_h-1, half_h):
		if y < -half_h or y > half_h:
			continue
		var boundary_x: int = _uneven_shores_river_column(y)
		for x in range(boundary_x+1,boundary_x+10 ):
			cells.append(Vector2i(x, y))
	return cells


## Three 120-degree wedges. Axes at 90/210/330 degrees (screen +Y is down).
## Wedge 0 green, 1 blue, 2 cyan — clockwise Green → Blue → Cyan.
const WEDGE_AXIS_RADIANS: Array[float] = [PI * 0.5, PI * 7.0 / 6.0, PI * 11.0 / 6.0]
const WEDGE_ZONE_TIERS: Array[int] = [1, 2, 3]


static func cell_lookup(cells: Array[Vector2i]) -> Dictionary:
	var lookup: Dictionary = {}
	for cell in cells:
		lookup[cell] = true
	return lookup


static func axis_perp_distance(cell: Vector2i, axis_radians: float) -> float:
	return absf(float(cell.x) * sin(axis_radians) - float(cell.y) * cos(axis_radians))


static func cell_radius(cell: Vector2i) -> float:
	return sqrt(float(cell.x * cell.x + cell.y * cell.y))


## 3-cell rivers near the centre (land-to-land 4, power-line range 5); 5+ cells farther out.
static func radial_river_half_width(radius: float) -> float:
	return 1.45 + 0.05 * radius + 0.006 * radius * radius


static func radiating_widening_rivers(
	half_w: int,
	half_h: int,
	axis_radians: Array = WEDGE_AXIS_RADIANS,
) -> Array[Vector2i]:
	var river_cells: Array[Vector2i] = []
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			var radius := cell_radius(cell)
			var half_width := radial_river_half_width(radius)
			for axis in axis_radians:
				if _on_widening_ray(cell, float(axis), half_width):
					river_cells.append(cell)
					break
	return unique_cells(river_cells)


static func _on_widening_ray(cell: Vector2i, axis_radians: float, half_width: float) -> bool:
	var along := float(cell.x) * cos(axis_radians) + float(cell.y) * sin(axis_radians)
	if along < -0.25:
		return false
	return axis_perp_distance(cell, axis_radians) <= half_width


static func wedge_index(cell: Vector2i, axis_radians: Array = WEDGE_AXIS_RADIANS) -> int:
	if cell == Vector2i.ZERO:
		return 0
	var angle := fposmod(atan2(float(cell.y), float(cell.x)), TAU)
	var axis_count: int = axis_radians.size()
	if axis_count <= 0:
		return 0
	var first: float = fposmod(float(axis_radians[0]), TAU)
	var last: float = fposmod(float(axis_radians[axis_count - 1]), TAU)
	if angle >= last or angle < first:
		return axis_count - 1
	for index in range(axis_count - 1):
		var start_angle: float = fposmod(float(axis_radians[index]), TAU)
		var end_angle: float = fposmod(float(axis_radians[index + 1]), TAU)
		if angle >= start_angle and angle < end_angle:
			return index
	return axis_count - 1


static func east_west_corridor_rivers(
	half_w: int,
	half_h: int,
	west_x: int,
	east_x: int,
	corridor_half_y: int,
) -> Array[Vector2i]:
	## Playable rivers are the north/south corridor walls only:
	## x in (west_x, east_x), y in [-half_h, half_h], excluding the spine |y| <= corridor_half_y.
	## Do not paint y=0 across the map — that would flood the origin, banks, and spine.
	var river_cells: Array[Vector2i] = []
	for x in range(west_x + 1, east_x):
		if x < -half_w or x > half_w:
			continue
		for y in range(-half_h, half_h + 1):
			if absi(y) <= corridor_half_y:
				continue
			river_cells.append(Vector2i(x, y))
	return unique_cells(river_cells)


static func plus_river_half_width(along_axis: int) -> float:
	var radius := float(absi(along_axis))
	return 1.45 + 0.05 * radius + 0.006 * radius * radius


static func widening_plus_rivers(half_w: int, half_h: int) -> Array[Vector2i]:
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		var half_width := plus_river_half_width(y)
		for x in range(-half_w, half_w + 1):
			if absf(float(x)) <= half_width:
				river_cells.append(Vector2i(x, y))
	for x in range(-half_w, half_w + 1):
		var half_width := plus_river_half_width(x)
		for y in range(-half_h, half_h + 1):
			if absf(float(y)) <= half_width:
				river_cells.append(Vector2i(x, y))
	return unique_cells(river_cells)


## True when both axes reach `corner_inner` — the four corner squares of a Chebyshev ring.
static func is_chebyshev_corner(cell: Vector2i, corner_inner: int) -> bool:
	return absi(cell.x) >= corner_inner and absi(cell.y) >= corner_inner


static func chebyshev_ring_rivers(
	radius: int,
	gate_cells: Array[Vector2i],
) -> Array[Vector2i]:
	var river_cells: Array[Vector2i] = []
	var gates := cell_lookup(gate_cells)
	for x in range(-radius, radius + 1):
		for y in [-radius, radius]:
			var cell := Vector2i(x, y)
			if gates.has(cell):
				continue
			river_cells.append(cell)
	for y in range(-radius + 1, radius):
		for x in [-radius, radius]:
			var cell := Vector2i(x, y)
			if gates.has(cell):
				continue
			river_cells.append(cell)
	return unique_cells(river_cells)
