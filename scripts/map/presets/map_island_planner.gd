extends RefCounted
## Map preset: island_planner
## Asymmetric 11-island archipelago for campaign level 9.

const MapDefinition = preload("../map_definition.gd")
const MapPresetHelpers = preload("../map_preset_helpers.gd")
const ExpansionGenerator = preload("../expansion_generator.gd")
const MapExpansionRegion = preload("../map_expansion_region.gd")
const TerrainType = preload("../terrain_type.gd")

const GRID_SIZE := 31
const PLAYABLE_WATER_HALO := 1


static func build() -> MapDefinition:
	var map := MapDefinition.new()
	map.map_id = &"island_planner"
	map.display_name = "Island Planner"
	map.grid_width = GRID_SIZE
	map.grid_height = GRID_SIZE
	var specs := _island_specs()
	var land_by_id: Dictionary = {}
	var all_land: Dictionary = {}
	var sink_spawn_zones: Array[SinkSpawnZoneDefinition] = []
	map.tier_zone_cells = []
	for spec in specs:
		var cells: Array[Vector2i] = _cells_from_spec(spec)
		land_by_id[spec["id"]] = cells
		MapPresetHelpers.add_land_zone(
			sink_spawn_zones,
			all_land,
			spec["id"],
			int(spec["tier"]),
			map.tier_zone_cells,
			cells,
		)
	map.ground_cells = []
	for key in all_land.keys():
		map.ground_cells.append(all_land[key])
	map.base_terrain = TerrainType.Type.RIVER
	map.river_cells = []
	map.sink_spawn_zones = sink_spawn_zones
	map.expansion_regions = _expansion_regions(specs, land_by_id)
	map.expansion_stage_cells = _expansion_stage_cells(specs, land_by_id, all_land)
	var stage0: Array = map.expansion_stage_cells[0]
	var bounds := _cells_bounds(stage0)
	var start_half := Vector2i(
		maxi(absi(bounds.position.x), absi(bounds.position.x + bounds.size.x - 1)),
		maxi(absi(bounds.position.y), absi(bounds.position.y + bounds.size.y - 1)),
	)
	map.starting_grid_half_extents = start_half
	map.grid_unlock_half_extent_steps = ExpansionGenerator.generate_rect_unlock_steps(
		start_half,
		map.get_maximum_half_extents(),
	)
	map.sync_starting_playable_bounds()
	return map


static func _island_specs() -> Array:
	return [
		{
			"id": &"hub", "origin": Vector2i(-2, -4),
			"tier": 1, "stage": 0, "neighbors": [&"grove", &"quay", &"spit", &"shoal", &"knoll", &"reef"],
		},
		{
			"id": &"grove", "origin": Vector2i(-9, -5),
			"tier": 1, "stage": 0, "neighbors": [&"hub", &"knoll", &"reef"],
		},
		{
			"id": &"quay", "origin": Vector2i(6, 1),
			"tier": 2, "stage": 0, "neighbors": [&"hub", &"spit", &"shoal", &"bar", &"hearth"],
		},
		{
			"id": &"spit", "origin": Vector2i(7, -5),
			"tier": 3, "stage": 0, "neighbors": [&"hub", &"quay"],
		},
		{
			"id": &"shoal", "origin": Vector2i(1, 4),
			"tier": 3, "stage": 0, "neighbors": [&"hub", &"quay", &"bar", &"span"],
		},
		{
			"id": &"knoll", "origin": Vector2i(-9, 2),
			"tier": 4, "stage": 0, "neighbors": [&"hub", &"grove", &"ember", &"span"],
		},
		{
			"id": &"reef", "origin": Vector2i(-6, -11),
			"tier": 3, "stage": 1, "neighbors": [&"hub", &"grove"],
		},
		{
			"id": &"bar", "origin": Vector2i(5, 8),
			"tier": 1, "stage": 2, "neighbors": [&"shoal", &"quay", &"span", &"hearth"],
		},
		{
			"id": &"ember", "origin": Vector2i(-11, 10),
			"tier": 4, "stage": 3, "neighbors": [&"knoll", &"span"],
		},
		{
			"id": &"span", "origin": Vector2i(-4, 8),
			"tier": 3, "stage": 4, "neighbors": [&"knoll", &"shoal", &"bar", &"ember"],
		},
		{
			"id": &"hearth", "origin": Vector2i(12, 6),
			"tier": 4, "stage": 5, "neighbors": [&"bar", &"quay"],
		},
	]


static func _island_offsets(island_id: StringName) -> Array[Vector2i]:
	match island_id:
		&"hub":
			return _offsets_from_rows([
				".###.",
				"#####",
				"##..#",
				"##..#",
				"#####",
				".####",
			])
		&"grove":
			return _offsets_from_rows([
				"#####",
				"#####",
				".####",
				".###.",
				".####",
			])
		&"quay":
			return _offsets_from_rows([
				".####",
				"#####",
				"#..##",
				"#.###",
				"####.",
			])
		&"spit":
			return _offsets_from_rows([
				"####",
				"####",
				"####",
				".###",
			])
		&"shoal":
			return _offsets_from_rows([
				"####",
				"####",
				"##..",
				"####",
			])
		&"knoll":
			return _offsets_from_rows([
				".###",
				"#####",
				"#####",
				"#####",
			])
		&"reef":
			return _offsets_from_rows([
				"#######",
				".######",
				"..#####",
				"...####",
			])
		&"bar":
			return _offsets_from_rows([
				"#####",
				"######",
				"..####",
				"..###.",
			])
		&"ember":
			return _offsets_from_rows([
				"..####",
				"######",
				"##.###",
				"######",
				".####.",
			])
		&"span":
			return _offsets_from_rows([
				"#####",
				"#####",
				"#.###",
			])
		&"hearth":
			return _offsets_from_rows([
				"####",
				"####",
				".###",
				".###",
				"####",
			])
		_:
			push_error("Unknown island mask: %s" % String(island_id))
			return []


static func _offsets_from_rows(rows: Array) -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	for y in range(rows.size()):
		var row: String = String(rows[y])
		for x in range(row.length()):
			if row.substr(x, 1) != "#":
				continue
			offsets.append(Vector2i(x, y))
	return offsets


static func _cells_from_spec(spec: Dictionary) -> Array[Vector2i]:
	var origin: Vector2i = spec["origin"]
	var cells: Array[Vector2i] = []
	for offset in _island_offsets(spec["id"]):
		cells.append(origin + offset)
	return cells


static func _expansion_regions(specs: Array, land_by_id: Dictionary) -> Array:
	var regions: Array = []
	for spec in specs:
		var region := MapExpansionRegion.new()
		region.region_id = spec["id"]
		region.cells = (land_by_id[spec["id"]] as Array).duplicate()
		for neighbor_id in spec["neighbors"]:
			region.neighbor_ids.append(neighbor_id)
		regions.append(region)
	return regions


static func _expansion_stage_cells(
	specs: Array,
	land_by_id: Dictionary,
	all_land: Dictionary,
) -> Array:
	var selected: Dictionary = {}
	var stages: Array = []
	for stage in range(ExpansionGenerator.STAGE_COUNT):
		for spec in specs:
			if int(spec["stage"]) <= stage:
				selected[spec["id"]] = true
		stages.append(_playable_cells_for(selected, land_by_id, all_land))
	return stages


static func _playable_cells_for(
	selected: Dictionary,
	land_by_id: Dictionary,
	all_land: Dictionary,
) -> Array[Vector2i]:
	var land: Array[Vector2i] = []
	for island_id in selected.keys():
		for cell in land_by_id[island_id]:
			land.append(cell)
	if land.is_empty():
		return []
	var bounds := _cells_bounds(land)
	var min_x: int = bounds.position.x - PLAYABLE_WATER_HALO
	var min_y: int = bounds.position.y - PLAYABLE_WATER_HALO
	var max_x: int = bounds.position.x + bounds.size.x - 1 + PLAYABLE_WATER_HALO
	var max_y: int = bounds.position.y + bounds.size.y - 1 + PLAYABLE_WATER_HALO
	var mask: Dictionary = {}
	for x in range(min_x, max_x + 1):
		for y in range(min_y, max_y + 1):
			var cell := Vector2i(x, y)
			var key := "%d,%d" % [cell.x, cell.y]
			if all_land.has(key) and not _selected_owns(selected, land_by_id, cell):
				continue
			mask[cell] = true
	var cells: Array[Vector2i] = []
	for cell in mask.keys():
		cells.append(cell)
	return cells


static func _selected_owns(selected: Dictionary, land_by_id: Dictionary, cell: Vector2i) -> bool:
	for island_id in selected.keys():
		if cell in land_by_id[island_id]:
			return true
	return false


static func _cells_bounds(cells: Array) -> Rect2i:
	var min_x := 9999
	var max_x := -9999
	var min_y := 9999
	var max_y := -9999
	for cell in cells:
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
