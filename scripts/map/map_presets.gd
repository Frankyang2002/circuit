extends RefCounted
class_name MapPresets

const MapDefinitionScript = preload("map_definition.gd")
const MapCellRulesScript = preload("map_cell_rules.gd")
const MapObstacleCellScript = preload("map_obstacle_cell.gd")
const SinkSpawnZoneDefinitionScript = preload("sink_spawn_zone_definition.gd")
const MapTierZoneCellScript = preload("map_tier_zone_cell.gd")


static func small_open() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"small_open"
	map.display_name = "Small Open"
	map.grid_width = 11
	map.grid_height = 7
	map.sync_playable_bounds_from_grid()
	map.sink_spawn_zones = [_full_zone(&"all", 5, 3)]
	return map


static func separate_supplies() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"separate_supplies"
	map.display_name = "Separate Supplies"
	map.grid_width = 13
	map.grid_height = 7
	map.sync_playable_bounds_from_grid()
	map.sink_spawn_zones = [_full_zone(&"all", 6, 3)]
	return map


static func growing_grid() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"growing_grid"
	map.display_name = "Growing Grid"
	map.grid_width = 15
	map.grid_height = 9
	map.sync_playable_bounds_from_grid()
	map.sink_spawn_zones = [_full_zone(&"all", 7, 4)]
	return map


static func shared_load() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"shared_load"
	map.display_name = "Shared Load"
	map.grid_width = 15
	map.grid_height = 9
	map.sync_playable_bounds_from_grid()
	var east := SinkSpawnZoneDefinitionScript.new()
	east.zone_id = &"east"
	for x in range(1, 8):
		for y in range(-4, 5):
			east.cells.append(Vector2i(x, y))
	var north := SinkSpawnZoneDefinitionScript.new()
	north.zone_id = &"north"
	for x in range(-5, 6):
		for y in range(2, 5):
			north.cells.append(Vector2i(x, y))
	var south := SinkSpawnZoneDefinitionScript.new()
	south.zone_id = &"south"
	for x in range(-5, 6):
		for y in range(-4, -1):
			south.cells.append(Vector2i(x, y))
	map.sink_spawn_zones = [east, north, south]
	return map


## Deprecated: retained for obstacle-system tests; not used in campaign or free play.
static func medium_blocked() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"medium_blocked"
	map.display_name = "Medium Grid"
	map.grid_width = 13
	map.grid_height = 9
	map.sync_playable_bounds_from_grid()
	map.default_obstacle_rules = _mountain_rules()
	var obstacles: Array[MapObstacleCell] = []
	for x in range(1, 4):
		for y in range(-1, 2):
			obstacles.append(_obstacle(x, y, map.default_obstacle_rules))
	map.obstacle_cells = obstacles
	map.sink_spawn_zones = [_full_zone(&"all", 6, 4)]
	return map


static func river_divide() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"river_divide"
	map.display_name = "River Divide"
	map.grid_width = 15
	map.grid_height = 7
	map.sync_playable_bounds_from_grid()
	var river_cells: Array[Vector2i] = []
	for y in range(-3, 4):
		river_cells.append(Vector2i(0, y))
	map.river_cells = river_cells
	var west := SinkSpawnZoneDefinitionScript.new()
	west.zone_id = &"west"
	for x in range(-7, 0):
		for y in range(-3, 4):
			west.cells.append(Vector2i(x, y))
	var east := SinkSpawnZoneDefinitionScript.new()
	east.zone_id = &"east"
	for x in range(1, 8):
		for y in range(-3, 4):
			east.cells.append(Vector2i(x, y))
	map.sink_spawn_zones = [west, east]
	return map


static func two_banks() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"two_banks"
	map.display_name = "Two Banks"
	map.grid_width = 15
	map.grid_height = 9
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(0, y))
	map.river_cells = river_cells
	var west := SinkSpawnZoneDefinitionScript.new()
	west.zone_id = &"west"
	var east := SinkSpawnZoneDefinitionScript.new()
	east.zone_id = &"east"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if cell.x < 0:
				west.cells.append(cell)
			elif cell.x > 0:
				east.cells.append(cell)
	map.sink_spawn_zones = [west, east]
	return map


static func uneven_shores() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"uneven_shores"
	map.display_name = "Uneven Shores"
	map.grid_width = 17
	map.grid_height = 11
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = _uneven_shores_river_cells(half_h)
	map.river_cells = river_cells
	var small_shore := SinkSpawnZoneDefinitionScript.new()
	small_shore.zone_id = &"small_shore"
	var near_large := SinkSpawnZoneDefinitionScript.new()
	near_large.zone_id = &"near_large"
	var large_shore := SinkSpawnZoneDefinitionScript.new()
	large_shore.zone_id = &"large_shore"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			var boundary_x: int = _uneven_shores_river_column(y)
			if cell.x < boundary_x:
				small_shore.cells.append(cell)
			elif cell.x <= boundary_x + 3:
				near_large.cells.append(cell)
			else:
				large_shore.cells.append(cell)
	map.sink_spawn_zones = [small_shore, near_large, large_shore]
	return map


static func three_regions() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"three_regions"
	map.display_name = "Three Regions"
	map.grid_width = 17
	map.grid_height = 11
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(-3, y))
		river_cells.append(Vector2i(3, y))
	map.river_cells = river_cells
	var west_region := SinkSpawnZoneDefinitionScript.new()
	west_region.zone_id = &"west_region"
	var middle_region := SinkSpawnZoneDefinitionScript.new()
	middle_region.zone_id = &"middle_region"
	var east_region := SinkSpawnZoneDefinitionScript.new()
	east_region.zone_id = &"east_region"
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if cell.x <= -4:
				west_region.cells.append(cell)
			elif cell.x >= -2 and cell.x <= 2:
				middle_region.cells.append(cell)
			elif cell.x >= 4:
				east_region.cells.append(cell)
	map.sink_spawn_zones = [west_region, middle_region, east_region]
	return map


static func four_districts() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"four_districts"
	map.display_name = "Four Districts"
	map.grid_width = 17
	map.grid_height = 11
	map.sync_playable_bounds_from_grid()
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(0, y))
	for x in range(-half_w, half_w + 1):
		var cross_cell := Vector2i(x, 0)
		if cross_cell not in river_cells:
			river_cells.append(cross_cell)
	map.river_cells = river_cells
	var green_district := SinkSpawnZoneDefinitionScript.new()
	green_district.zone_id = &"green_district"
	var blue_district := SinkSpawnZoneDefinitionScript.new()
	blue_district.zone_id = &"blue_district"
	var cyan_district := SinkSpawnZoneDefinitionScript.new()
	cyan_district.zone_id = &"cyan_district"
	var orange_district := SinkSpawnZoneDefinitionScript.new()
	orange_district.zone_id = &"orange_district"
	map.tier_zone_cells = []
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if cell in river_cells:
				continue
			if x < 0 and y < 0:
				green_district.cells.append(cell)
				map.tier_zone_cells.append(_tier_cell(cell.x, cell.y, 1))
			elif x > 0 and y < 0:
				orange_district.cells.append(cell)
				map.tier_zone_cells.append(_tier_cell(cell.x, cell.y, 4))
			elif x < 0 and y > 0:
				cyan_district.cells.append(cell)
				map.tier_zone_cells.append(_tier_cell(cell.x, cell.y, 3))
			elif x > 0 and y > 0:
				blue_district.cells.append(cell)
				map.tier_zone_cells.append(_tier_cell(cell.x, cell.y, 2))
	map.sink_spawn_zones = [green_district, blue_district, cyan_district, orange_district]
	return map


static func patchwork() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"patchwork"
	map.display_name = "Patchwork"
	map.grid_width = 19
	map.grid_height = 11
	map.sync_playable_bounds_from_grid()
	map.sink_spawn_zones = [_full_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	map.tier_zone_cells = []
	var green_patches: Array[Array] = [
		[-8, -4, -6, -2],
		[2, -5, 4, -3],
		[6, 2, 8, 4],
	]
	var blue_patches: Array[Array] = [
		[-4, 1, -2, 3],
		[1, 4, 3, 5],
		[7, -2, 9, 0],
	]
	var cyan_patches: Array[Array] = [
		[-8, 2, -6, 4],
		[-1, -2, 1, 0],
		[4, -1, 6, 1],
	]
	var orange_patches: Array[Array] = [
		[-3, -5, -1, -3],
		[5, 3, 7, 5],
		[-2, 4, 0, 5],
	]
	for patch in green_patches:
		_fill_tier_rect(map.tier_zone_cells, 1, patch[0], patch[1], patch[2], patch[3], [])
	for patch in blue_patches:
		_fill_tier_rect(map.tier_zone_cells, 2, patch[0], patch[1], patch[2], patch[3], [])
	for patch in cyan_patches:
		_fill_tier_rect(map.tier_zone_cells, 3, patch[0], patch[1], patch[2], patch[3], [])
	for patch in orange_patches:
		_fill_tier_rect(map.tier_zone_cells, 4, patch[0], patch[1], patch[2], patch[3], [])
	return map


static func island_planner() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"island_planner"
	map.display_name = "Island Planner"
	map.grid_width = 19
	map.grid_height = 13
	map.sync_playable_bounds_from_grid()
	map.spawn_requires_placed_zone = true
	var half_w: int = map.grid_width / 2
	var half_h: int = map.grid_height / 2
	var land_cells: Dictionary = {}
	var sink_spawn_zones: Array[SinkSpawnZoneDefinition] = []
	_add_island_zone(sink_spawn_zones, land_cells, &"center", -1, -1, 1, 1)
	_add_island_zone(sink_spawn_zones, land_cells, &"north", -1, 5, 1, 6)
	_add_island_zone(sink_spawn_zones, land_cells, &"south", -1, -6, 0, -5)
	_add_island_zone(sink_spawn_zones, land_cells, &"east", 7, -1, 8, 1)
	_add_island_zone(sink_spawn_zones, land_cells, &"west", -8, -1, -7, 1)
	_add_island_zone(sink_spawn_zones, land_cells, &"ne", 6, 5, 7, 6)
	_add_island_zone(sink_spawn_zones, land_cells, &"nw", -7, 5, -6, 6)
	_add_island_zone(sink_spawn_zones, land_cells, &"se", 6, -6, 7, -5)
	var river_cells: Array[Vector2i] = []
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			var cell := Vector2i(x, y)
			if not land_cells.has("%d,%d" % [cell.x, cell.y]):
				river_cells.append(cell)
	map.river_cells = river_cells
	map.sink_spawn_zones = sink_spawn_zones
	return map


static func _add_island_zone(
	zones: Array[SinkSpawnZoneDefinition],
	land_cells: Dictionary,
	zone_id: StringName,
	x_min: int,
	y_min: int,
	x_max: int,
	y_max: int,
) -> void:
	var zone := SinkSpawnZoneDefinitionScript.new()
	zone.zone_id = zone_id
	for x in range(x_min, x_max + 1):
		for y in range(y_min, y_max + 1):
			var cell := Vector2i(x, y)
			zone.cells.append(cell)
			land_cells["%d,%d" % [cell.x, cell.y]] = cell
	zones.append(zone)


static func converter_ring() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"converter_ring"
	map.display_name = "Converter Ring"
	map.grid_width = 17
	map.grid_height = 17
	map.sync_playable_bounds_from_grid()
	var ring_radius: int = 4
	var gate_cells: Array[Vector2i] = [
		Vector2i(0, ring_radius),
		Vector2i(0, -ring_radius),
		Vector2i(ring_radius, 0),
		Vector2i(-ring_radius, 0),
	]
	var river_cells: Array[Vector2i] = []
	for x in range(-ring_radius, ring_radius + 1):
		for y in [-ring_radius, ring_radius]:
			var cell := Vector2i(x, y)
			if cell in gate_cells:
				continue
			river_cells.append(cell)
	for y in range(-ring_radius, ring_radius + 1):
		for x in [-ring_radius, ring_radius]:
			var cell := Vector2i(x, y)
			if cell in gate_cells:
				continue
			if cell not in river_cells:
				river_cells.append(cell)
	map.river_cells = river_cells
	map.sink_spawn_zones = [_full_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	return map


static func five_demands() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"five_demands"
	map.display_name = "Five Demands"
	map.grid_width = 21
	map.grid_height = 13
	map.sync_playable_bounds_from_grid()
	var half_h: int = map.grid_height / 2
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		if y >= -2 and y <= 1:
			continue
		river_cells.append(Vector2i(1, y))
		if y <= -3 or y >= 2:
			river_cells.append(Vector2i(2, y))
	for x in range(-2, 4):
		river_cells.append(Vector2i(x, 2))
		river_cells.append(Vector2i(x, -3))
	map.river_cells = _unique_cells(river_cells)
	map.sink_spawn_zones = [_full_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	return map


static func open_grid() -> MapDefinition:
	var map := MapDefinitionScript.new()
	map.map_id = &"open_grid"
	map.display_name = "Open Grid"
	map.grid_width = 21
	map.grid_height = 15
	map.sync_playable_bounds_from_grid()
	map.sink_spawn_zones = [_full_zone(&"all", map.grid_width / 2, map.grid_height / 2)]
	return map


static func marked_ground() -> MapDefinition:
	return four_districts()


static func split_demand() -> MapDefinition:
	return patchwork()


static func zoned_grid() -> MapDefinition:
	return island_planner()


static func first_steps() -> MapDefinition:
	return converter_ring()


static func tier_bridge() -> MapDefinition:
	return five_demands()


## Deprecated alias retained for save compatibility.
static func full_spectrum() -> MapDefinition:
	return open_grid()


static func get_by_id(map_id: StringName) -> MapDefinition:
	match map_id:
		&"small_open":
			return small_open()
		&"separate_supplies":
			return separate_supplies()
		&"growing_grid":
			return growing_grid()
		&"shared_load":
			return shared_load()
		&"medium_blocked":
			return medium_blocked()
		&"river_divide":
			return river_divide()
		&"two_banks":
			return two_banks()
		&"uneven_shores":
			return uneven_shores()
		&"three_regions":
			return three_regions()
		&"four_districts", &"marked_ground":
			return four_districts()
		&"patchwork", &"split_demand":
			return patchwork()
		&"island_planner", &"zoned_grid":
			return island_planner()
		&"converter_ring", &"first_steps":
			return converter_ring()
		&"five_demands", &"tier_bridge":
			return five_demands()
		&"open_grid", &"full_spectrum":
			return open_grid()
		_:
			return null


static func _uneven_shores_river_column(y: int) -> int:
	if y <= -2:
		return -3
	if y <= 2:
		return -2
	return -1


static func _uneven_shores_river_cells(half_h: int) -> Array[Vector2i]:
	var river_cells: Array[Vector2i] = []
	for y in range(-half_h, half_h + 1):
		river_cells.append(Vector2i(_uneven_shores_river_column(y), y))
	return river_cells


static func _full_zone(zone_id: StringName, half_w: int, half_h: int) -> SinkSpawnZoneDefinition:
	var zone := SinkSpawnZoneDefinitionScript.new()
	zone.zone_id = zone_id
	for x in range(-half_w, half_w + 1):
		for y in range(-half_h, half_h + 1):
			zone.cells.append(Vector2i(x, y))
	return zone


static func _tier_cell(x: int, y: int, tier: int):
	var cell := MapTierZoneCellScript.new()
	cell.cell_x = x
	cell.cell_y = y
	cell.tier = tier
	return cell


static func _fill_tier_rect(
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
			cells.append(_tier_cell(x, y, tier))


static func _rect_cells(x_min: int, y_min: int, x_max: int, y_max: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(x_min, x_max + 1):
		for y in range(y_min, y_max + 1):
			cells.append(Vector2i(x, y))
	return cells


static func _unique_cells(cells: Array[Vector2i]) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var result: Array[Vector2i] = []
	for cell in cells:
		var key := "%d,%d" % [cell.x, cell.y]
		if seen.has(key):
			continue
		seen[key] = true
		result.append(cell)
	return result


static func _obstacle(x: int, y: int, rules: MapCellRules) -> MapObstacleCell:
	var cell := MapObstacleCellScript.new()
	cell.cell_x = x
	cell.cell_y = y
	cell.rules = rules
	return cell


static func _mountain_rules() -> MapCellRules:
	var rules := MapCellRulesScript.new()
	rules.blocks_wires = true
	rules.blocks_entities = true
	rules.blocks_sink_spawn = true
	rules.blocks_power_line_endpoints = true
	rules.blocks_power_line_crossing = true
	return rules
