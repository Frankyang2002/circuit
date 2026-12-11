extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapTerrainValidator = preload("res://scripts/map/map_terrain_validator.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")
const CameraReadability = preload("res://scripts/camera/camera_readability.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const PathInterpolator = preload("res://scripts/sim/packet/path_interpolator.gd")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const ExpansionGenerator = preload("res://scripts/map/expansion_generator.gd")
const StartingEntityPlacement = preload("res://scripts/map/starting_entity_placement.gd")

const _PL_RANGE := 5.0

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_layout_tests()
	_run_gameplay_constraint_tests()
	_runner.summary("Island planner map tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_layout_tests() -> void:
	_runner.run_case("eleven_asymmetric_islands", func() -> void:
		var map = MapPresets.island_planner()
		var components := _playable_land_components(map)
		_runner.assert_eq(components.size(), 11, "IP1 eleven islands")
		_runner.assert_eq(map.sink_spawn_zones.size(), 11, "IP1 eleven zones")
		var sizes: Dictionary = {}
		for component in components:
			sizes[component.size()] = true
		_runner.assert_true(sizes.size() >= 4, "IP1 several different island sizes")
	)

	_runner.run_case("named_island_footprints", func() -> void:
		var map = MapPresets.island_planner()
		_runner.assert_eq(_zone_cells(map, &"hub").size(), 23, "IP2 hub crescent")
		_runner.assert_eq(_zone_cells(map, &"grove").size(), 21, "IP2 grove stepped")
		_runner.assert_eq(_zone_cells(map, &"quay").size(), 20, "IP2 quay hook")
		_runner.assert_eq(_zone_cells(map, &"spit").size(), 15, "IP2 spit thick-end")
		_runner.assert_eq(_zone_cells(map, &"shoal").size(), 14, "IP2 shoal L")
		_runner.assert_eq(_zone_cells(map, &"knoll").size(), 18, "IP2 knoll plateau")
		_runner.assert_eq(_zone_cells(map, &"reef").size(), 22, "IP2 reef stepped")
		_runner.assert_eq(_zone_cells(map, &"bar").size(), 18, "IP2 bar notched")
		_runner.assert_eq(_zone_cells(map, &"ember").size(), 25, "IP2 ember hook")
		_runner.assert_eq(_zone_cells(map, &"span").size(), 14, "IP2 span hook")
		_runner.assert_eq(_zone_cells(map, &"hearth").size(), 18, "IP2 hearth stepped")
		_runner.assert_true(map.is_land_cell(Vector2i(0, 0)), "IP2 hub core")
		_runner.assert_true(map.is_water_cell(Vector2i(-2, -4)), "IP2 hub NW cut")
		_runner.assert_true(map.is_water_cell(Vector2i(0, -1)), "IP2 hub east cove")
		_runner.assert_true(map.is_water_cell(Vector2i(8, 3)), "IP2 quay inlet")
		_runner.assert_true(map.is_land_cell(Vector2i(7, -5)), "IP2 spit thick north")
		_runner.assert_true(map.is_water_cell(Vector2i(7, -2)), "IP2 spit thin south")
	)

	_runner.run_case("islands_have_unique_authored_silhouettes", func() -> void:
		var map = MapPresets.island_planner()
		var signatures: Dictionary = {}
		for zone in map.sink_spawn_zones:
			var bounds := _component_bounds(zone.cells)
			var occupied: Dictionary = {}
			for cell in zone.cells:
				occupied[_cell_key(cell)] = true
			var width: int = int(bounds["max_x"]) - int(bounds["min_x"]) + 1
			var height: int = int(bounds["max_y"]) - int(bounds["min_y"]) + 1
			_runner.assert_true(
				not _is_filled_or_cut_corner_rect(occupied, bounds),
				"IP2b %s is a square or cut-corner blob" % String(zone.zone_id),
			)
			var bits: Array[String] = []
			for y in range(int(bounds["min_y"]), int(bounds["max_y"]) + 1):
				var row := ""
				for x in range(int(bounds["min_x"]), int(bounds["max_x"]) + 1):
					row += "#" if occupied.has(_cell_key(Vector2i(x, y))) else "."
				bits.append(row)
			var signature := "|".join(bits)
			_runner.assert_false(signatures.has(signature), "IP2b duplicate silhouette %s" % String(zone.zone_id))
			signatures[signature] = true
			_runner.assert_true(width >= 4 and height >= 3, "IP2b %s readable" % String(zone.zone_id))
		_runner.assert_eq(signatures.size(), 11, "IP2b eleven unique masks")
	)

	_runner.run_case("islands_not_on_a_lattice", func() -> void:
		var map = MapPresets.island_planner()
		var origins: Array[Vector2i] = []
		for zone in map.sink_spawn_zones:
			var bounds := _component_bounds(zone.cells)
			origins.append(Vector2i(bounds["min_x"], bounds["min_y"]))
		var xs: Dictionary = {}
		var ys: Dictionary = {}
		for origin in origins:
			xs[origin.x] = int(xs.get(origin.x, 0)) + 1
			ys[origin.y] = int(ys.get(origin.y, 0)) + 1
		_runner.assert_true(xs.size() >= 6, "IP3 many distinct island x origins")
		_runner.assert_true(ys.size() >= 6, "IP3 many distinct island y origins")
	)

	_runner.run_case("islands_separated_by_water", func() -> void:
		var map = MapPresets.island_planner()
		var land := _land_cell_set(map)
		for zone in map.sink_spawn_zones:
			for cell in zone.cells:
				for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var neighbor: Vector2i = cell + offset
					if not land.has(_cell_key(neighbor)):
						continue
					if neighbor in zone.cells:
						continue
					_runner.assert_true(
						false,
						"IP4 land-adjacent islands %s %s" % [String(zone.zone_id), str(neighbor)],
					)
	)

	_runner.run_case("zone_colours_green_blue_cyan_orange_only", func() -> void:
		var map = MapPresets.island_planner()
		var seen: Dictionary = {}
		for tz in map.tier_zone_cells:
			var tier: int = int(tz.tier)
			seen[tier] = true
			_runner.assert_true(tier >= 1 and tier <= 4, "IP4b no red/universal tier %d" % tier)
			_runner.assert_true(tier != EnergyTier.UNIVERSAL_ZONE_TIER, "IP4b no yellow")
			_runner.assert_true(tier != 5, "IP4b no red")
		_runner.assert_true(seen.has(1) and seen.has(2) and seen.has(3) and seen.has(4), "IP4b all four colours")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, 0)), 1, "IP4b hub green")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-7, -3)), 1, "IP4b grove green")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(9, 4)), 2, "IP4b quay blue")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(8, -3)), 3, "IP4b spit cyan")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-7, 4)), 4, "IP4b knoll orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(-8, 12)), 4, "IP4b ember orange")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(13, 7)), 4, "IP4b hearth orange")
	)


func _run_gameplay_constraint_tests() -> void:
	_runner.run_case("each_island_has_endpoint_land", func() -> void:
		var map = MapPresets.island_planner()
		for zone in map.sink_spawn_zones:
			_runner.assert_true(zone.cells.size() >= 12, "IP5 %s has room" % String(zone.zone_id))
	)

	_runner.run_case("starting_entities_on_authored_land", func() -> void:
		var level = LevelPresets.island_planner()
		_runner.assert_eq(level.starting_entities.size(), 6, "IP7 six starting entities")
		var gens: Dictionary = {}
		for entity in level.starting_entities:
			var cell := Vector2i(entity.cell_x, entity.cell_y)
			var validation := MapTerrainValidator.validate_starting_entity(level.map_definition, cell)
			_runner.assert_true(validation.get("ok", false), "IP7 entity %s" % str(cell))
			if entity.entity_type != StartingEntityPlacement.EntityType.GENERATOR:
				if entity.entity_type == StartingEntityPlacement.EntityType.SINK:
					if entity.tier == 1:
						_runner.assert_eq(cell, Vector2i(-8, -4), "IP7 green sink grove")
					elif entity.tier == 2:
						_runner.assert_eq(cell, Vector2i(9, 4), "IP7 blue sink quay")
					_runner.assert_eq(level.map_definition.get_zone_tier_at(cell), entity.tier, "IP7 sink matches zone")
				continue
			gens[entity.tier] = cell
		_runner.assert_eq(gens.get(1, Vector2i.ZERO), Vector2i(0, 0), "IP7 green gen hub")
		_runner.assert_eq(gens.get(2, Vector2i.ZERO), Vector2i(2, 5), "IP7 blue gen shoal")
		_runner.assert_eq(gens.get(3, Vector2i.ZERO), Vector2i(-7, -3), "IP7 cyan gen grove")
		_runner.assert_eq(gens.get(4, Vector2i.ZERO), Vector2i(9, 2), "IP7 orange gen quay")
		_runner.assert_eq(level.map_definition.get_zone_tier_at(gens[1]), 1, "IP7 green on hub green")
		_runner.assert_eq(level.map_definition.get_zone_tier_at(gens[2]), 3, "IP7 blue on shoal cyan")
		_runner.assert_eq(level.map_definition.get_zone_tier_at(gens[3]), 1, "IP7 cyan on grove green")
		_runner.assert_eq(level.map_definition.get_zone_tier_at(gens[4]), 2, "IP7 orange on quay blue")
		var mismatch := 0
		for tier in gens.keys():
			if int(level.map_definition.get_zone_tier_at(gens[tier])) != int(tier):
				mismatch += 1
		_runner.assert_true(mismatch >= 2, "IP7 some generators off-colour")
	)

	_runner.run_case("runtime_terrain_matches_preset", func() -> void:
		var map_runtime = _map_runtime()
		if map_runtime == null:
			_runner.assert_true(false, "IP8 MapRuntime unavailable")
			return
		var map = MapPresets.island_planner()
		map_runtime.load_map(map)
		_runner.assert_eq(map_runtime.get_base_terrain(), TerrainTypeScript.Type.RIVER, "IP8 base river")
		var half := map.get_maximum_half_extents()
		for x in range(-half.x, half.x + 1):
			for y in range(-half.y, half.y + 1):
				var cell := Vector2i(x, y)
				if map.is_land_cell(cell):
					_runner.assert_false(map_runtime.is_river(cell), "IP8 land %s" % str(cell))
				else:
					_runner.assert_true(map_runtime.is_river(cell), "IP8 water %s" % str(cell))
		map_runtime.clear()
	)

	_runner.run_case("water_never_buildable", func() -> void:
		var map_runtime = _map_runtime()
		if map_runtime == null:
			_runner.assert_true(false, "IP9 MapRuntime unavailable")
			return
		var map = MapPresets.island_planner()
		map_runtime.load_map(map)
		map_runtime.unlock_to_maximum()
		var half := map.get_maximum_half_extents()
		for x in range(-half.x, half.x + 1):
			for y in range(-half.y, half.y + 1):
				var cell := Vector2i(x, y)
				if map.is_water_cell(cell):
					_runner.assert_true(map_runtime.blocks_entity(cell), "IP9 water blocks build")
					_runner.assert_true(map_runtime.blocks_sink_spawn(cell), "IP9 water blocks spawn")
		map_runtime.clear()
	)

	_runner.run_case("start_six_islands_later_locked", func() -> void:
		var map = MapPresets.island_planner()
		var stages = ExpansionGenerator.build_stage_set(map)
		for zone_id in [&"hub", &"grove", &"quay", &"spit", &"shoal", &"knoll"]:
			var cell: Vector2i = _zone_cells(map, zone_id)[0]
			_runner.assert_true(stages.has_cell(0, cell), "IP10 start %s" % String(zone_id))
		_runner.assert_false(stages.has_cell(0, Vector2i(0, -10)), "IP10 reef locked")
		_runner.assert_true(stages.has_cell(1, Vector2i(0, -10)), "IP10 reef at E1")
		_runner.assert_false(stages.has_cell(1, Vector2i(6, 9)), "IP10 bar locked at E1")
		_runner.assert_true(stages.has_cell(2, Vector2i(6, 9)), "IP10 bar at E2")
		_runner.assert_false(stages.has_cell(2, Vector2i(-8, 12)), "IP10 ember locked at E2")
		_runner.assert_true(stages.has_cell(3, Vector2i(-8, 12)), "IP10 ember at E3")
		_runner.assert_false(stages.has_cell(3, Vector2i(-2, 9)), "IP10 span locked at E3")
		_runner.assert_true(stages.has_cell(4, Vector2i(-2, 9)), "IP10 span at E4")
		_runner.assert_false(stages.has_cell(4, Vector2i(13, 7)), "IP10 hearth locked at E4")
		_runner.assert_true(stages.has_cell(5, Vector2i(13, 7)), "IP10 hearth at E5")
	)

	_runner.run_case("power_line_gaps", func() -> void:
		var map = MapPresets.island_planner()
		_assert_pl_at_most(map, &"hub", &"grove", _PL_RANGE, "IP11 hub-grove easy")
		_assert_pl_at_most(map, &"hub", &"shoal", _PL_RANGE, "IP11 hub-shoal easy")
		_assert_pl_near(map, &"hub", &"spit", 4.9, _PL_RANGE, "IP11 hub-spit long")
		_assert_pl_near(map, &"knoll", &"ember", 4.9, _PL_RANGE, "IP11 knoll-ember long")
		_assert_pl_beyond(map, &"knoll", &"shoal", _PL_RANGE, "IP11 knoll-shoal needs hub")
		_assert_pl_beyond(map, &"hub", &"ember", _PL_RANGE, "IP11 hub-ember needs knoll")
		_assert_pl_at_most(map, &"span", &"ember", _PL_RANGE, "IP11 span-ember second route")
		_assert_pl_at_most(map, &"bar", &"hearth", _PL_RANGE, "IP11 bar-hearth")
	)

	_runner.run_case("start_camera_ignores_outer_islands", func() -> void:
		var map_runtime = _map_runtime()
		if map_runtime == null:
			_runner.assert_true(false, "IP12 MapRuntime unavailable")
			return
		map_runtime.load_map(MapPresets.island_planner())
		_runner.assert_eq(map_runtime.get_playable_size(), Vector2i(22, 15), "IP12 stage0 22x15")
		var frame: Rect2i = map_runtime.get_playable_frame_rect()
		_runner.assert_eq(frame.size, Vector2i(24, 17), "IP12 frame +1")
		_runner.assert_false(frame.has_point(Vector2i(0, -10)), "IP12 reef outside frame")
		_runner.assert_false(frame.has_point(Vector2i(13, 7)), "IP12 hearth outside frame")
		_runner.assert_true(map_runtime.is_cell_next_expansion(Vector2i(0, -10)), "IP12 reef is next")
		map_runtime.unlock_next_region(1)
		var grown: Rect2i = map_runtime.get_playable_frame_rect()
		_runner.assert_true(grown.size.y > frame.size.y, "IP12 north unlock grows frame")
		map_runtime.clear()
	)

	_runner.run_case("outer_water_never_gameplay", func() -> void:
		var map_runtime = _map_runtime()
		if map_runtime == null:
			_runner.assert_true(false, "IP14 MapRuntime unavailable")
			return
		var map = MapPresets.island_planner()
		map_runtime.load_map(map)
		var stages = map_runtime.get_stage_set()
		var border := Vector2i(15, -14)
		for stage in range(stages.stage_count()):
			_runner.assert_false(stages.has_cell(stage, border), "IP14 border not in stage %d" % stage)
		map_runtime.unlock_to_maximum()
		_runner.assert_false(map_runtime.is_cell_playable(border), "IP14 border never playable")
		_runner.assert_true(map_runtime.blocks_entity(border), "IP14 border cannot build")
		_runner.assert_eq(map.grid_width, 31, "IP14 31 wide")
		_runner.assert_eq(map.ground_cells.size(), 208, "IP14 208 land cells")
		map_runtime.clear()
	)

	_runner.run_case("cycle_distances_exist_in_start_cluster", func() -> void:
		var map = MapPresets.island_planner()
		_assert_pl_at_most(map, &"hub", &"shoal", _PL_RANGE, "IP16 hub-shoal")
		_assert_pl_at_most(map, &"shoal", &"quay", _PL_RANGE, "IP16 shoal-quay")
		_assert_pl_at_most(map, &"quay", &"spit", _PL_RANGE, "IP16 quay-spit")
		_assert_pl_at_most(map, &"spit", &"hub", _PL_RANGE, "IP16 spit-hub")
	)


func _assert_pl_at_most(map, a: StringName, b: StringName, limit: float, label: String) -> void:
	var distance := _min_pl_distance(map, a, b)
	_runner.assert_true(distance <= limit + 0.001, "%s dist %f" % [label, distance])


func _assert_pl_near(map, a: StringName, b: StringName, lo: float, hi: float, label: String) -> void:
	var distance := _min_pl_distance(map, a, b)
	_runner.assert_true(distance >= lo - 0.05, "%s too short %f" % [label, distance])
	_runner.assert_true(distance <= hi + 0.001, "%s too long %f" % [label, distance])


func _assert_pl_beyond(map, a: StringName, b: StringName, limit: float, label: String) -> void:
	var distance := _min_pl_distance(map, a, b)
	_runner.assert_true(distance > limit + 0.001, "%s still in range %f" % [label, distance])


func _min_pl_distance(map, a: StringName, b: StringName) -> float:
	var best := 999.0
	for from_cell in _zone_cells(map, a):
		for to_cell in _zone_cells(map, b):
			var distance: float = PathInterpolator.edge_length_cells(
				[Vector3i(from_cell.x, from_cell.y, 0), Vector3i(to_cell.x, to_cell.y, 0)],
				GridGraphEdge.WireType.POWER_LINE,
			)
			best = minf(best, distance)
	return best


func _map_runtime():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")


func _land_cell_set(map: MapDefinition) -> Dictionary:
	var land: Dictionary = {}
	var half := map.get_maximum_half_extents()
	for x in range(-half.x, half.x + 1):
		for y in range(-half.y, half.y + 1):
			var cell := Vector2i(x, y)
			if map.is_water_cell(cell):
				continue
			land[_cell_key(cell)] = cell
	return land


func _playable_land_components(map: MapDefinition) -> Array:
	var land := _land_cell_set(map)
	var unvisited: Dictionary = land.duplicate()
	var components: Array = []
	while not unvisited.is_empty():
		var start_key: String = unvisited.keys()[0]
		var start: Vector2i = unvisited[start_key]
		unvisited.erase(start_key)
		var component: Array[Vector2i] = [start]
		var queue: Array[Vector2i] = [start]
		while not queue.is_empty():
			var current: Vector2i = queue.pop_front()
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbor: Vector2i = current + offset
				var key := _cell_key(neighbor)
				if not unvisited.has(key):
					continue
				unvisited.erase(key)
				component.append(neighbor)
				queue.append(neighbor)
		components.append(component)
	return components


func _component_bounds(cells: Array) -> Dictionary:
	var min_x := 999
	var max_x := -999
	var min_y := 999
	var max_y := -999
	for cell in cells:
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)
	return {"min_x": min_x, "max_x": max_x, "min_y": min_y, "max_y": max_y}


func _zone_cells(map: MapDefinition, zone_id: StringName) -> Array[Vector2i]:
	for zone in map.sink_spawn_zones:
		if zone.zone_id == zone_id:
			return zone.cells.duplicate()
	return []


func _is_filled_or_cut_corner_rect(occupied: Dictionary, bounds: Dictionary) -> bool:
	var min_x: int = int(bounds["min_x"])
	var max_x: int = int(bounds["max_x"])
	var min_y: int = int(bounds["min_y"])
	var max_y: int = int(bounds["max_y"])
	var missing: Array[Vector2i] = []
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if occupied.has(_cell_key(Vector2i(x, y))):
				continue
			missing.append(Vector2i(x, y))
	if missing.is_empty():
		return true
	if missing.size() != 4:
		return false
	var corners: Dictionary = {
		_cell_key(Vector2i(min_x, min_y)): true,
		_cell_key(Vector2i(max_x, min_y)): true,
		_cell_key(Vector2i(min_x, max_y)): true,
		_cell_key(Vector2i(max_x, max_y)): true,
	}
	for cell in missing:
		if not corners.has(_cell_key(cell)):
			return false
	return true


func _cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]
