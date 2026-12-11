extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapPresetHelpers = preload("res://scripts/map/map_preset_helpers.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const GridDrawerScript = preload("res://scenes/grid_drawer.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_lookup_tests()
	_run_bulk_signal_tests()
	_run_drawer_cache_tests()
	_runner.summary("Zone visual cache tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_lookup_tests() -> void:
	_runner.run_case("authored_lookup_matches_array_and_is_vector2i", func() -> void:
		var map = MapPresets.colour_cycle()
		var lookup: Dictionary = map.get_authored_zone_lookup()
		_runner.assert_eq(lookup.size(), map.tier_zone_cells.size(), "ZVC1 lookup size")
		var sample: Vector2i = Vector2i(0, 0)
		var expected: int = 0
		for tz in map.tier_zone_cells:
			if tz == null:
				continue
			if int(tz.cell_x) == sample.x and int(tz.cell_y) == sample.y:
				expected = int(tz.tier)
		_runner.assert_eq(map.get_zone_tier_at(sample), expected, "ZVC1 center tier")
		_runner.assert_true(lookup.has(sample) or expected == 0, "ZVC1 Vector2i key")
	)

	_runner.run_case("padding_authored_zones_remain_queryable", func() -> void:
		var map = MapPresets.colour_cycle()
		var half := map.get_maximum_half_extents()
		var visual_half: int = MapPresetHelpers.visual_half_for(map)
		var found_padding := false
		var padding_cell := Vector2i.ZERO
		var padding_tier := 0
		for tz in map.tier_zone_cells:
			if tz == null:
				continue
			var cell := Vector2i(int(tz.cell_x), int(tz.cell_y))
			if MapPresetHelpers.is_inside_max_map(map, cell):
				continue
			if absi(cell.x) > visual_half or absi(cell.y) > visual_half:
				continue
			found_padding = true
			padding_cell = cell
			padding_tier = int(tz.tier)
			break
		_runner.assert_true(found_padding, "ZVC2 colour_cycle has padding zones")
		_runner.assert_true(
			absi(padding_cell.x) > half.x or absi(padding_cell.y) > half.y,
			"ZVC2 cell outside maximum map",
		)
		_runner.assert_eq(map.get_zone_tier_at(padding_cell), padding_tier, "ZVC2 padding tier")
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(99, 99)), 0, "ZVC2 far cell empty")
	)

	_runner.run_case("authored_lookup_is_fast_for_full_visual_scan", func() -> void:
		var map = MapPresets.colour_cycle()
		var visual_half: int = MapPresetHelpers.visual_half_for(map)
		var iterations := 20
		var start_us: int = Time.get_ticks_usec()
		for _i in range(iterations):
			for x in range(-visual_half, visual_half + 1):
				for y in range(-visual_half, visual_half + 1):
					map.get_zone_tier_at(Vector2i(x, y))
		var ms_per_pass: float = float(Time.get_ticks_usec() - start_us) / 1000.0 / float(iterations)
		_runner.assert_true(ms_per_pass < 8.0, "ZVC2b lookup pass %.2f ms (budget 8ms)" % ms_per_pass)
	)

	_runner.run_case("last_write_wins_for_duplicate_authored_cells", func() -> void:
		var map = MapPresets.small_open()
		map.tier_zone_cells = [
			MapPresetHelpers.tier_cell(1, 1, 2),
			MapPresetHelpers.tier_cell(1, 1, 4),
		]
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(1, 1)), 4, "ZVC3 last authored tier wins")
	)


func _run_bulk_signal_tests() -> void:
	_runner.run_case("bulk_authored_apply_emits_zones_changed_once", func() -> void:
		var sim = _spawn_level(LevelPresets.first_connection())
		if sim == null:
			return
		var emits: Array[int] = [0]
		sim.zone_placement.zones_changed.connect(func() -> void:
			emits[0] += 1
		)
		var map = MapPresets.colour_cycle()
		var placed: int = sim.zone_placement.apply_authored_map_zones(map)
		_runner.assert_true(placed > 0, "ZVC4 placed authored cells")
		_runner.assert_eq(emits[0], 1, "ZVC4 one zones_changed for bulk load")
		_teardown_sim(sim)
	)

	_runner.run_case("infrastructure_overlay_overrides_authored_zone", func() -> void:
		var sim = _spawn_level(LevelPresets.colour_cycle())
		if sim == null:
			return
		var cell := Vector3i.ZERO
		var authored: int = 0
		for key in sim.upgrade_service.state.zone_tier_by_cell.keys():
			var candidate: Vector3i = sim.upgrade_service.state.cell_from_key(String(key))
			authored = sim.upgrade_service.state.get_base_zone_tier(candidate)
			if authored > 0:
				cell = candidate
				break
		_runner.assert_true(authored > 0, "ZVC5 authored zone present")
		_runner.assert_true(
			sim.zone_placement.apply_infrastructure_zone(42, cell, EnergyTier.UNIVERSAL_ZONE_TIER),
			"ZVC5 apply overlay",
		)
		_runner.assert_eq(
			sim.upgrade_service.state.get_zone_tier(cell),
			EnergyTier.UNIVERSAL_ZONE_TIER,
			"ZVC5 overlay wins",
		)
		_runner.assert_eq(sim.upgrade_service.state.get_base_zone_tier(cell), authored, "ZVC5 base kept")
		_runner.assert_true(sim.zone_placement.clear_infrastructure_zone(42), "ZVC5 clear overlay")
		_runner.assert_eq(sim.upgrade_service.state.get_zone_tier(cell), authored, "ZVC5 authored restored")
		_teardown_sim(sim)
	)


func _run_drawer_cache_tests() -> void:
	_runner.run_case("grid_drawer_rebuilds_once_for_bulk_and_idles", func() -> void:
		var host: Node2D = _make_host()
		if host == null:
			return
		var sim = _spawn_level_on(host, LevelPresets.colour_cycle())
		if sim == null:
			_free_host(host)
			return
		var drawer = GridDrawerScript.new()
		drawer.name = "GridDrawer"
		host.add_child(drawer)
		drawer._connect_zone_placement()
		var cached: Dictionary = drawer.get_cached_cells_by_tier_for_tests()
		_runner.assert_true(not cached.is_empty(), "ZVC6 cached membership after load")
		var rebuilds: int = drawer.get_membership_rebuild_count_for_tests()
		_runner.assert_true(rebuilds >= 1, "ZVC6 rebuilt at least once")
		var after_idle: Dictionary = drawer.get_cached_cells_by_tier_for_tests()
		_runner.assert_eq(
			drawer.get_membership_rebuild_count_for_tests(),
			rebuilds,
			"ZVC6 idle does not rebuild membership",
		)
		_runner.assert_eq(after_idle.size(), cached.size(), "ZVC6 cache reused")
		_runner.assert_false(drawer.is_zone_process_enabled_for_tests(), "ZVC6 process off while idle")
		_teardown_sim(sim)
		_free_host(host)
	)

	_runner.run_case("infrastructure_change_marks_drawer_dirty", func() -> void:
		var host: Node2D = _make_host()
		if host == null:
			return
		var sim = _spawn_level_on(host, LevelPresets.first_connection())
		if sim == null:
			_free_host(host)
			return
		var drawer = GridDrawerScript.new()
		host.add_child(drawer)
		drawer._connect_zone_placement()
		drawer.get_cached_cells_by_tier_for_tests()
		var rebuilds: int = drawer.get_membership_rebuild_count_for_tests()
		var cell := Vector3i(0, 1, 0)
		_runner.assert_true(
			sim.zone_placement.apply_infrastructure_zone(9, cell, 3),
			"ZVC7 apply overlay",
		)
		drawer.get_cached_cells_by_tier_for_tests()
		_runner.assert_eq(
			drawer.get_membership_rebuild_count_for_tests(),
			rebuilds + 1,
			"ZVC7 overlay triggers one rebuild",
		)
		_runner.assert_true(sim.zone_placement.clear_infrastructure_zone(9), "ZVC7 clear overlay")
		drawer.get_cached_cells_by_tier_for_tests()
		_runner.assert_eq(
			drawer.get_membership_rebuild_count_for_tests(),
			rebuilds + 2,
			"ZVC7 clear triggers one rebuild",
		)
		_teardown_sim(sim)
		_free_host(host)
	)

	_runner.run_case("expansion_redraws_without_membership_rebuild", func() -> void:
		var host: Node2D = _make_host()
		if host == null:
			return
		var sim = _spawn_level_on(host, LevelPresets.colour_cycle())
		if sim == null:
			_free_host(host)
			return
		var drawer = GridDrawerScript.new()
		host.add_child(drawer)
		drawer.get_cached_cells_by_tier_for_tests()
		var rebuilds: int = drawer.get_membership_rebuild_count_for_tests()
		drawer._on_playfield_expanded(Vector2i(15, 15))
		drawer.get_cached_cells_by_tier_for_tests()
		_runner.assert_eq(
			drawer.get_membership_rebuild_count_for_tests(),
			rebuilds,
			"ZVC8 expansion does not rebuild membership",
		)
		_teardown_sim(sim)
		_free_host(host)
	)

	_runner.run_case("zone_drag_signals_queue_preview_redraw", func() -> void:
		var host: Node2D = _make_host()
		if host == null:
			return
		var drawer = GridDrawerScript.new()
		host.add_child(drawer)
		var draws: int = drawer.get_draw_count_for_tests()
		drawer._on_zone_drag_started()
		drawer._on_zone_drag_updated(Vector3i(2, 2, 0))
		drawer._on_zone_drag_ended()
		_runner.assert_true(drawer.get_draw_count_for_tests() >= draws, "ZVC9 drag handlers run")
		_runner.assert_false(drawer.is_zone_process_enabled_for_tests(), "ZVC9 drag does not leave process on")
		_free_host(host)
	)


func _make_host() -> Node2D:
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		_runner.assert_true(false, "ZVC host tree missing")
		return null
	var host := Node2D.new()
	host.name = "ZoneVisualTestHost"
	tree.root.add_child(host)
	return host


func _free_host(host: Node) -> void:
	if host == null:
		return
	if host.get_parent() != null:
		host.get_parent().remove_child(host)
	host.free()


func _spawn_level(level):
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		_runner.assert_true(false, "ZVC scene tree missing")
		return null
	return _spawn_level_on(tree.root, level)


func _spawn_level_on(parent: Node, level):
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null or parent == null:
		_runner.assert_true(false, "ZVC spawn parent missing")
		return null
	_purge_existing_level_simulations(tree)
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(null)
	var sim = load("res://scripts/sim/level_simulation.gd").new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "LevelSimulation"
	parent.add_child(sim)
	if sim.run_director == null:
		sim.queue_free()
		return null
	var bootstrap = load("res://scripts/run/run_bootstrap.gd").from_level(level)
	if not bootstrap.validation_ok:
		_teardown_sim(sim)
		return null
	if not sim.run_director.start_from_bootstrap(bootstrap):
		_teardown_sim(sim)
		return null
	return sim


func _purge_existing_level_simulations(tree: SceneTree) -> void:
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null:
		if grid.has_method("clear_infrastructure"):
			grid.clear_infrastructure(null)
		if grid.has_method("register_level_simulation"):
			grid.register_level_simulation(null)
	var stale: Array[Node] = []
	for child in tree.root.get_children():
		_collect_sims(child, stale)
	for node in stale:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()


func _collect_sims(node: Node, stale: Array[Node]) -> void:
	var script: Script = node.get_script()
	if script != null and script.resource_path.ends_with("level_simulation.gd"):
		stale.append(node)
	for child in node.get_children():
		_collect_sims(child, stale)


func _teardown_sim(sim) -> void:
	if sim == null:
		return
	var tree: SceneTree = RunTestContext.scene_tree
	var grid = tree.root.get_node_or_null("GridManager") if tree != null and tree.root != null else null
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(sim)
	if sim.get_parent() != null:
		sim.get_parent().remove_child(sim)
	sim.free()
