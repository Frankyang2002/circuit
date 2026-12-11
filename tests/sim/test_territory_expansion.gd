extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const ExpansionGenerator = preload("res://scripts/map/expansion_generator.gd")
const TerritoryState = preload("res://scripts/map/territory_state.gd")
const TerrainType = preload("res://scripts/map/terrain_type.gd")
const CameraReadability = preload("res://scripts/camera/camera_readability.gd")
const PlacementFailureReason = preload("res://scripts/map/placement_failure_reason.gd")
const MapTerrainColoursScript = preload("res://autoloader/MapTerrainColours.gd")
const TerritoryVisuals = preload("res://scripts/map/territory_visuals.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_default_expansion_tests()
	_run_runtime_query_tests()
	_run_gameplay_bound_tests()
	_run_rendering_data_tests()
	_run_camera_tests()
	_run_island_tests()
	_run_starting_entity_tests()
	_runner.summary("Territory expansion tests")
	var map_runtime = _map_runtime()
	if map_runtime != null:
		map_runtime.clear()
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _map_runtime():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/MapRuntime")


func _grid_manager():
	var tree := Engine.get_main_loop()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("/root/GridManager")


func _load(map_def) -> Dictionary:
	var map_runtime = _map_runtime()
	var grid = _grid_manager()
	if map_runtime == null or grid == null or map_def == null:
		return {}
	grid.apply_map_definition(map_def)
	map_runtime.load_map(map_def)
	return {"map_runtime": map_runtime, "grid": grid, "map_def": map_def}


func _run_default_expansion_tests() -> void:
	_runner.run_case("default_rect_11x7_through_21x17", func() -> void:
		var map = MapPresets.small_open()
		var stages = ExpansionGenerator.build_stage_set(map)
		var expected: Array[Vector2i] = [
			Vector2i(11, 7),
			Vector2i(13, 9),
			Vector2i(15, 11),
			Vector2i(17, 13),
			Vector2i(19, 15),
			Vector2i(21, 17),
		]
		for stage in range(6):
			var bounds: Rect2i = stages.bounding_rect(stage)
			_runner.assert_eq(bounds.size, expected[stage], "TE default stage %d size" % stage)
		_runner.assert_true(stages.is_monotonic(), "TE default monotonic")
	)

	_runner.run_case("stage_five_does_not_expand_further", func() -> void:
		var ctx = _load(MapPresets.small_open())
		if ctx.is_empty():
			_runner.assert_true(false, "TE max expand unavailable")
			return
		var map_runtime = ctx.map_runtime
		for _i in range(8):
			map_runtime.unlock_next_region(1)
		_runner.assert_eq(map_runtime.get_expansion_stage(), 5, "TE stage caps at 5")
		_runner.assert_false(map_runtime.unlock_next_region(1), "TE no expand past 5")
		_runner.assert_eq(map_runtime.get_playable_size(), Vector2i(21, 17), "TE final 21x17")
	)


func _run_runtime_query_tests() -> void:
	_runner.run_case("playable_next_locked_queries", func() -> void:
		var ctx = _load(MapPresets.small_open())
		if ctx.is_empty():
			_runner.assert_true(false, "TE query map unavailable")
			return
		var map_runtime = ctx.map_runtime
		_runner.assert_true(map_runtime.is_cell_playable(Vector2i(0, 0)), "TE center playable")
		_runner.assert_true(map_runtime.is_cell_next_expansion(Vector2i(6, 0)), "TE next ring")
		_runner.assert_false(map_runtime.is_cell_playable(Vector2i(6, 0)), "TE next not playable")
		_runner.assert_true(map_runtime.is_cell_locked(Vector2i(6, 0)), "TE next is gameplay-locked")
		_runner.assert_eq(
			map_runtime.get_territory_state(Vector2i(6, 0)),
			TerritoryState.State.NEXT_EXPANSION,
			"TE next state",
		)
		_runner.assert_eq(
			map_runtime.get_territory_state(Vector2i(10, 0)),
			TerritoryState.State.LOCKED,
			"TE far locked",
		)
		_runner.assert_false(map_runtime.is_cell_next_expansion(Vector2i(10, 0)), "TE far not next")
	)

	_runner.run_case("next_expansion_matches_stage_delta", func() -> void:
		var ctx = _load(MapPresets.small_open())
		if ctx.is_empty():
			_runner.assert_true(false, "TE delta map unavailable")
			return
		var map_runtime = ctx.map_runtime
		var stages = map_runtime.get_stage_set()
		for stage in range(5):
			while map_runtime.get_expansion_stage() < stage:
				map_runtime.unlock_next_region(1)
			var delta: Dictionary = stages.next_delta(stage)
			for cell in delta.keys():
				_runner.assert_true(
					map_runtime.is_cell_next_expansion(cell),
					"TE delta cell %s at stage %d" % [str(cell), stage],
				)
				_runner.assert_false(map_runtime.is_cell_playable(cell), "TE delta not playable")
			map_runtime.unlock_next_region(1)
			for cell in delta.keys():
				_runner.assert_true(
					map_runtime.is_cell_playable(cell),
					"TE unlocked delta %s" % str(cell),
				)
	)

	_runner.run_case("playable_never_relocks", func() -> void:
		var ctx = _load(MapPresets.small_open())
		if ctx.is_empty():
			_runner.assert_true(false, "TE relock map unavailable")
			return
		var map_runtime = ctx.map_runtime
		var seen: Dictionary = {}
		for cell in map_runtime.get_unlocked_cells():
			seen[cell] = true
		for _i in range(5):
			map_runtime.unlock_next_region(1)
			for cell in seen.keys():
				_runner.assert_true(map_runtime.is_cell_playable(cell), "TE never relock %s" % str(cell))
			for cell in map_runtime.get_unlocked_cells():
				seen[cell] = true
	)


func _run_gameplay_bound_tests() -> void:
	_runner.run_case("placement_only_in_playable", func() -> void:
		var ctx = _load(MapPresets.small_open())
		if ctx.is_empty():
			_runner.assert_true(false, "TE place map unavailable")
			return
		var map_runtime = ctx.map_runtime
		_runner.assert_false(map_runtime.blocks_entity(Vector2i(0, 0)), "TE playable placeable")
		_runner.assert_eq(
			map_runtime.placement_failure_for_cell(Vector2i(6, 0)),
			PlacementFailureReason.Reason.LOCKED_REGION,
			"TE next rejects placement",
		)
		_runner.assert_eq(
			map_runtime.placement_failure_for_cell(Vector2i(10, 0)),
			PlacementFailureReason.Reason.LOCKED_REGION,
			"TE locked rejects placement",
		)
		_runner.assert_true(map_runtime.blocks_sink_spawn(Vector2i(6, 0)), "TE next no spawn")
		_runner.assert_true(map_runtime.blocks_power_line_endpoint(Vector2i(10, 0)), "TE locked no endpoint")
	)


func _run_rendering_data_tests() -> void:
	_runner.run_case("territory_does_not_mutate_terrain", func() -> void:
		var map = MapPresets.two_banks().duplicate_map()
		var ctx = _load(map)
		if ctx.is_empty():
			_runner.assert_true(false, "TE river map unavailable")
			return
		var map_runtime = ctx.map_runtime
		var river := Vector2i(0, 0)
		_runner.assert_eq(map_runtime.get_terrain_type(river), TerrainType.Type.RIVER, "TE river type")
		_runner.assert_true(map_runtime.is_cell_playable(river), "TE river playable at origin")
		var locked_river := Vector2i(0, 8)
		_runner.assert_true(map_runtime.is_river(locked_river), "TE locked river remains river")
		_runner.assert_eq(map_runtime.get_terrain_type(locked_river), TerrainType.Type.RIVER, "TE locked river type")
		_runner.assert_false(map_runtime.is_cell_playable(locked_river), "TE locked river not playable")
		var next_river := Vector2i(0, 5)
		_runner.assert_true(map_runtime.is_river(next_river), "TE next river remains river")
		_runner.assert_eq(
			map_runtime.get_territory_state(next_river),
			TerritoryState.State.NEXT_EXPANSION,
			"TE next river state",
		)
	)

	_runner.run_case("visual_rivers_extend_beyond_gameplay_max", func() -> void:
		var ctx = _load(MapPresets.two_banks())
		if ctx.is_empty():
			_runner.assert_true(false, "TE visual river unavailable")
			return
		var map_runtime = ctx.map_runtime
		var max_half: Vector2i = map_runtime.get_maximum_half_extents()
		var beyond := Vector2i(0, max_half.y + 1)
		_runner.assert_false(map_runtime.is_cell_in_maximum_map(beyond), "TE beyond not gameplay")
		_runner.assert_true(map_runtime.is_river(beyond), "TE river continues visually")
		_runner.assert_true(map_runtime.blocks_entity(beyond), "TE visual river not placeable")
	)

	_runner.run_case("colour_cycle_locked_and_padding_keep_terrain", func() -> void:
		var ctx = _load(MapPresets.colour_cycle())
		if ctx.is_empty():
			_runner.assert_true(false, "TE colour cycle unavailable")
			return
		var map_runtime = ctx.map_runtime
		var locked := Vector2i(4, 10)
		_runner.assert_true(map_runtime.is_cell_locked(locked), "TE L7 outer wedge locked")
		_runner.assert_true(
			map_runtime.get_terrain_type(locked) != TerrainType.Type.OUTSIDE,
			"TE L7 locked cell still has terrain",
		)
		var pad := Vector2i(0, 13)
		_runner.assert_false(map_runtime.is_cell_in_maximum_map(pad), "TE L7 padding outside max")
		_runner.assert_true(map_runtime.is_river(pad), "TE L7 river continues through padding")
		_runner.assert_eq(
			map_runtime.get_territory_state(pad),
			TerritoryState.State.LOCKED,
			"TE L7 padding uses locked overlay",
		)
	)

	_runner.run_case("darkening_constants", func() -> void:
		_runner.assert_eq(MapTerrainColoursScript.NEXT_EXPANSION_DARKEN, 0.20, "TE next 20%")
		_runner.assert_eq(MapTerrainColoursScript.LOCKED_DARKEN, 0.50, "TE locked 50%")
		var base := Color(1, 1, 1)
		_runner.assert_eq(
			TerritoryVisuals.apply(base, TerritoryState.State.NEXT_EXPANSION),
			base.darkened(0.20),
			"TE next darken apply",
		)
		_runner.assert_eq(
			TerritoryVisuals.apply(base, TerritoryState.State.LOCKED),
			base.darkened(0.50),
			"TE locked darken apply",
		)
	)


func _run_camera_tests() -> void:
	_runner.run_case("camera_bounds_use_playable_not_full_map", func() -> void:
		var ctx = _load(MapPresets.small_open())
		if ctx.is_empty():
			_runner.assert_true(false, "TE camera map unavailable")
			return
		var map_runtime = ctx.map_runtime
		_runner.assert_eq(map_runtime.get_playable_size(), Vector2i(11, 7), "TE camera start size")
		_runner.assert_eq(map_runtime.get_maximum_half_extents(), Vector2i(10, 8), "TE full map larger")
		var frame: Rect2i = map_runtime.get_playable_frame_rect()
		_runner.assert_eq(frame.size, Vector2i(13, 9), "TE frame is playable +1 cell")
		map_runtime.unlock_next_region(1)
		_runner.assert_eq(map_runtime.get_playable_size(), Vector2i(13, 9), "TE camera grows with stage")
		_runner.assert_eq(map_runtime.get_playable_frame_rect().size, Vector2i(15, 11), "TE frame grows")
	)

	_runner.run_case("min_gameplay_zoom_constant", func() -> void:
		_runner.assert_eq(CameraReadability.MIN_GAMEPLAY_ZOOM, 0.35, "TE min zoom 0.35")
		_runner.assert_eq(CameraReadability.PLAYABLE_FRAME_MARGIN_CELLS, 1, "TE margin one cell")
		_runner.assert_true(
			CameraReadability.fits_min_zoom(Vector2i(11, 7)),
			"TE 11x7 readable",
		)
		var zoom_margin_one: float = CameraReadability.required_zoom(Vector2i(15, 15), CameraReadability.DEFAULT_CELL_SIZE, Vector2.ZERO, 1.0)
		var zoom_margin_two: float = CameraReadability.required_zoom(Vector2i(15, 15), CameraReadability.DEFAULT_CELL_SIZE, Vector2.ZERO, 2.0)
		_runner.assert_true(zoom_margin_one > zoom_margin_two, "TE prefer zoomed in")
		var full_safe: Vector2 = CameraReadability.reference_safe_size()
		var hud_blocked := Vector2(full_safe.x, full_safe.y * 0.5)
		_runner.assert_true(
			CameraReadability.required_zoom(Vector2i(15, 15), CameraReadability.DEFAULT_CELL_SIZE, hud_blocked)
			< CameraReadability.required_zoom(Vector2i(15, 15), CameraReadability.DEFAULT_CELL_SIZE, full_safe),
			"TE HUD-safe viewport reduces zoom",
		)
		_runner.assert_true(
			not CameraReadability.fits_min_zoom(Vector2i(80, 80)),
			"TE huge map still hits min zoom floor",
		)
	)

	_runner.run_case("camera_frame_ignores_locked_and_next", func() -> void:
		var ctx = _load(MapPresets.island_planner())
		if ctx.is_empty():
			_runner.assert_true(false, "TE island camera unavailable")
			return
		var map_runtime = ctx.map_runtime
		_runner.assert_eq(map_runtime.get_playable_size(), Vector2i(22, 15), "TE island playable not full visual")
		var frame: Rect2i = map_runtime.get_playable_frame_rect()
		_runner.assert_eq(frame.size, Vector2i(24, 17), "TE island frame from playable +1")
		_runner.assert_false(frame.has_point(Vector2i(0, -10)), "TE locked north island not in frame")
		_runner.assert_true(map_runtime.is_cell_next_expansion(Vector2i(0, -10)), "TE north is next")
		var zoom_playable: float = CameraReadability.required_zoom(Vector2i(22, 15))
		var zoom_full: float = CameraReadability.required_zoom(Vector2i(31, 31))
		_runner.assert_true(zoom_playable > zoom_full, "TE playable zoom closer than full map")
	)

	_runner.run_case("asymmetric_playable_recenters_camera", func() -> void:
		var origin := Vector2i(-7, -7)
		var start_center: Vector2 = CameraReadability.playable_center_cells(origin, Vector2i(15, 15))
		_runner.assert_eq(start_center, Vector2.ZERO, "TE start centered")
		var east_origin := Vector2i(-7, -7)
		var east_center: Vector2 = CameraReadability.playable_center_cells(east_origin, Vector2i(21, 15))
		_runner.assert_true(east_center.x > start_center.x, "TE east unlock shifts center east")
		var north_origin := Vector2i(-7, -13)
		var north_center: Vector2 = CameraReadability.playable_center_cells(north_origin, Vector2i(15, 21))
		_runner.assert_true(north_center.y < start_center.y, "TE north unlock shifts center north")
	)

	_runner.run_case("campaign_stages_fit_reference_camera", func() -> void:
		for map_id in [
			&"small_open", &"separate_supplies", &"growing_grid", &"two_banks",
			&"uneven_shores", &"three_regions", &"colour_cycle", &"four_districts",
			&"island_planner", &"converter_ring", &"five_demands", &"river_delta",
			&"twin_rivers", &"concentric_moats", &"river_labyrinth",
		]:
			var map = MapPresets.get_by_id(map_id)
			var result: Dictionary = CameraReadability.validate_map_definition(map)
			_runner.assert_true(
				result.get("ok", false),
				"TE readable %s failing=%s zooms=%s" % [
					String(map_id),
					str(result.get("failing_stages", [])),
					str(result.get("zooms", [])),
				],
			)
	)

	_runner.run_case("default_base_terrain_is_land", func() -> void:
		var map = MapPresets.small_open()
		_runner.assert_eq(map.base_terrain, TerrainType.Type.GROUND, "TE default land base")
		var ctx = _load(map)
		if ctx.is_empty():
			_runner.assert_true(false, "TE default terrain unavailable")
			return
		var map_runtime = ctx.map_runtime
		_runner.assert_eq(map_runtime.get_terrain_type(Vector2i(0, 0)), TerrainType.Type.GROUND, "TE default ground")
		_runner.assert_eq(map_runtime.get_base_terrain(), TerrainType.Type.GROUND, "TE runtime land base")
	)

	_runner.run_case("island_base_terrain_independent_of_territory", func() -> void:
		var ctx = _load(MapPresets.island_planner())
		if ctx.is_empty():
			_runner.assert_true(false, "TE island terrain unavailable")
			return
		var map_runtime = ctx.map_runtime
		var land := Vector2i(0, -10)
		_runner.assert_eq(map_runtime.get_terrain_type(land), TerrainType.Type.GROUND, "TE locked island still land")
		_runner.assert_false(map_runtime.is_cell_playable(land), "TE locked island not playable")
		var water := Vector2i(3, 0)
		_runner.assert_eq(map_runtime.get_terrain_type(water), TerrainType.Type.RIVER, "TE playable channel still river")
		_runner.assert_true(map_runtime.is_cell_playable(water), "TE channel in playable mask")
		var outer_water := Vector2i(13, 0)
		_runner.assert_eq(map_runtime.get_terrain_type(outer_water), TerrainType.Type.RIVER, "TE outer water")
		var pad := Vector2i(18, 0)
		_runner.assert_eq(map_runtime.get_terrain_type(pad), TerrainType.Type.RIVER, "TE visual padding water")
	)


func _run_island_tests() -> void:
	_runner.run_case("island_planner_archipelago_geometry", func() -> void:
		var map = MapPresets.island_planner()
		_runner.assert_eq(map.grid_width, 31, "TE island width")
		_runner.assert_eq(map.grid_height, 31, "TE island height")
		_runner.assert_eq(map.sink_spawn_zones.size(), 11, "TE 11 islands")
		_runner.assert_eq(map.expansion_stage_cells.size(), 6, "TE six authored stages")
		var stages = ExpansionGenerator.build_stage_set(map)
		_runner.assert_true(stages.is_monotonic(), "TE island monotonic")
		_runner.assert_eq(stages.bounding_rect(0).size, Vector2i(22, 15), "TE stage0 22x15")
		var ctx = _load(map)
		if ctx.is_empty():
			_runner.assert_true(false, "TE island runtime unavailable")
			return
		var map_runtime = ctx.map_runtime
		_runner.assert_true(map_runtime.is_cell_playable(Vector2i(0, 0)), "TE hub island playable")
		_runner.assert_false(map_runtime.is_cell_playable(Vector2i(0, -10)), "TE outer north locked")
		_runner.assert_true(map_runtime.is_cell_next_expansion(Vector2i(0, -10)), "TE outer north is next")
		_runner.assert_true(map_runtime.is_river(Vector2i(3, 0)), "TE channel is river")
		_runner.assert_true(map_runtime.get_stage_set().uses_custom_regions, "TE uses custom regions")
		var eligible: Array = map_runtime.get_eligible_expansion_region_ids()
		_runner.assert_true(eligible.size() > 0, "TE eligible adjacent regions exist")
	)


func _run_starting_entity_tests() -> void:
	_runner.run_case("starting_entities_inside_stage0", func() -> void:
		for level_id in [&"colour_cycle", &"river_delta", &"concentric_moats", &"river_labyrinth", &"island_planner", &"five_demands"]:
			var level = LevelPresets.get_by_id(level_id)
			var stages = ExpansionGenerator.build_stage_set(level.map_definition)
			for entity in level.starting_entities:
				if entity == null:
					continue
				var cell := Vector2i(entity.cell_x, entity.cell_y)
				_runner.assert_true(
					stages.has_cell(0, cell),
					"TE %s entity %s in stage 0" % [String(level_id), str(cell)],
				)
	)
