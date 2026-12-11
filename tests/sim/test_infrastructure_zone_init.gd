extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const StartingEntityPlacementScript = preload("res://scripts/map/starting_entity_placement.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_identity_tests()
	_runner.summary("Infrastructure zone init identity")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_identity_tests() -> void:
	_runner.run_case("placed_and_starting_dedicated_zones_match", func() -> void:
		var placed_sim = _spawn_level(LevelPresets.first_connection())
		_runner.assert_not_null(placed_sim, "IZ1 place sim")
		if placed_sim == null:
			return
		var place_cell := Vector3i(0, 0, 0)
		_runner.assert_true(placed_sim.upgrade_service.begin_inventory_slot("generator_t1"), "IZ1 select T1")
		var placed: Dictionary = placed_sim.upgrade_service.try_apply_inventory_to_cell("generator_t1", place_cell)
		_runner.assert_true(placed.get("ok", false), "IZ1 place T1")
		var placed_tier: int = placed_sim.upgrade_service.state.get_zone_tier(place_cell)
		_runner.assert_eq(placed_tier, 1, "IZ1 placed green overlay")
		_teardown_sim(placed_sim)

		var load_sim = _spawn_level(LevelPresets.colour_cycle())
		_runner.assert_not_null(load_sim, "IZ1 load sim")
		if load_sim == null:
			return
		var load_cell := _starting_generator_cell(LevelPresets.colour_cycle(), false, 1)
		_runner.assert_true(load_cell != Vector3i(999, 999, 0), "IZ1 found starting T1")
		var load_tier: int = load_sim.upgrade_service.state.get_zone_tier(load_cell)
		_runner.assert_eq(load_tier, placed_tier, "IZ1 load overlay matches place overlay")
		_runner.assert_eq(load_tier, 1, "IZ1 starting T1 is green")
		_teardown_sim(load_sim)
	)

	_runner.run_case("placed_and_starting_universal_zones_match", func() -> void:
		var placed_sim = _spawn_level(LevelPresets.first_connection())
		_runner.assert_not_null(placed_sim, "IZ2 place sim")
		if placed_sim == null:
			return
		placed_sim.upgrade_service.inventory.grant_universal_generator_tokens(1)
		var place_cell := Vector3i(0, 0, 0)
		_runner.assert_true(
			placed_sim.upgrade_service.begin_inventory_slot("universal_generator"),
			"IZ2 select universal",
		)
		var placed: Dictionary = placed_sim.upgrade_service.try_apply_inventory_to_cell(
			"universal_generator",
			place_cell,
		)
		_runner.assert_true(placed.get("ok", false), "IZ2 place universal")
		var placed_tier: int = placed_sim.upgrade_service.state.get_zone_tier(place_cell)
		_runner.assert_eq(placed_tier, EnergyTier.UNIVERSAL_ZONE_TIER, "IZ2 placed yellow overlay")
		_teardown_sim(placed_sim)

		var load_sim = _spawn_level(LevelPresets.growing_grid())
		_runner.assert_not_null(load_sim, "IZ2 load sim")
		if load_sim == null:
			return
		var load_cell := Vector3i(0, 0, 0)
		var load_tier: int = load_sim.upgrade_service.state.get_zone_tier(load_cell)
		_runner.assert_eq(load_tier, placed_tier, "IZ2 load overlay matches place overlay")
		_runner.assert_eq(load_tier, EnergyTier.UNIVERSAL_ZONE_TIER, "IZ2 starting universal is yellow")
		_teardown_sim(load_sim)
	)

	_runner.run_case("placed_and_starting_transformer_zones_match", func() -> void:
		var placed_sim = _spawn_level(LevelPresets.first_connection())
		_runner.assert_not_null(placed_sim, "IZ3 place sim")
		if placed_sim == null:
			return
		placed_sim.upgrade_service.inventory.generic_step_up_tokens += 1
		var place_cell := Vector3i(0, 0, 0)
		_runner.assert_true(
			placed_sim.upgrade_service.begin_inventory_slot("transformer_up"),
			"IZ3 select step-up",
		)
		var placed: Dictionary = placed_sim.upgrade_service.try_apply_inventory_to_cell(
			"transformer_up",
			place_cell,
		)
		_runner.assert_true(placed.get("ok", false), "IZ3 place transformer")
		var placed_tier: int = placed_sim.upgrade_service.state.get_zone_tier(place_cell)
		_runner.assert_eq(placed_tier, EnergyTier.TRANSFORMER_ZONE_TIER, "IZ3 placed purple overlay")
		_teardown_sim(placed_sim)

		var load_sim = _spawn_level(LevelPresets.river_labyrinth())
		_runner.assert_not_null(load_sim, "IZ3 load sim")
		if load_sim == null:
			return
		var load_cell := Vector3i(999, 999, 0)
		for entity in LevelPresets.river_labyrinth().starting_entities:
			if entity == null:
				continue
			if entity.entity_type != StartingEntityPlacementScript.EntityType.TRANSFORMER:
				continue
			load_cell = Vector3i(entity.cell_x, entity.cell_y, 0)
			break
		_runner.assert_true(load_cell.x < 900, "IZ3 found starting transformer")
		var load_tier: int = load_sim.upgrade_service.state.get_zone_tier(load_cell)
		_runner.assert_eq(load_tier, placed_tier, "IZ3 load overlay matches place overlay")
		_runner.assert_eq(load_tier, EnergyTier.TRANSFORMER_ZONE_TIER, "IZ3 starting transformer is purple")
		_teardown_sim(load_sim)
	)

	_runner.run_case("level15_transformers_overlay_purple_on_authored_orange", func() -> void:
		var level = LevelPresets.river_labyrinth()
		var tx_cell := Vector3i(999, 999, 0)
		for entity in level.starting_entities:
			if entity == null:
				continue
			if entity.entity_type != StartingEntityPlacementScript.EntityType.TRANSFORMER:
				continue
			tx_cell = Vector3i(entity.cell_x, entity.cell_y, 0)
			break
		_runner.assert_true(tx_cell.x < 900, "IZ4 found starting transformer")
		var authored: int = level.map_definition.get_zone_tier_at(Vector2i(tx_cell.x, tx_cell.y))
		_runner.assert_ne(authored, EnergyTier.TRANSFORMER_ZONE_TIER, "IZ4 map is not baked purple")
		_runner.assert_true(
			authored == 0 or EnergyTier.is_valid(authored),
			"IZ4 authored zone is a normal colour",
		)
		var load_sim = _spawn_level(level)
		_runner.assert_not_null(load_sim, "IZ4 load sim")
		if load_sim == null:
			return
		var overlay: int = load_sim.upgrade_service.state.get_zone_tier(tx_cell)
		_runner.assert_eq(overlay, EnergyTier.TRANSFORMER_ZONE_TIER, "IZ4 placed transformer paints purple")
		var base_tier: int = load_sim.upgrade_service.state.get_base_zone_tier(tx_cell)
		_runner.assert_eq(base_tier, authored, "IZ4 authored zone remains under overlay")
		for entity in level.starting_entities:
			if entity == null:
				continue
			if entity.entity_type != StartingEntityPlacementScript.EntityType.GENERATOR:
				continue
			var gen_cell := Vector3i(entity.cell_x, entity.cell_y, 0)
			var gen_overlay: int = load_sim.upgrade_service.state.get_zone_tier(gen_cell)
			_runner.assert_eq(gen_overlay, int(entity.tier), "IZ4 T%d generator paints colour" % int(entity.tier))
		_teardown_sim(load_sim)
	)


func _starting_generator_cell(level, want_universal: bool, dedicated_tier: int) -> Vector3i:
	for entity in level.starting_entities:
		if entity == null:
			continue
		if entity.entity_type != StartingEntityPlacementScript.EntityType.GENERATOR:
			continue
		if bool(entity.is_universal) != want_universal:
			continue
		if not want_universal and int(entity.tier) != dedicated_tier:
			continue
		return Vector3i(entity.cell_x, entity.cell_y, 0)
	return Vector3i(999, 999, 0)


func _spawn_level(level):
	var tree: SceneTree = RunTestContext.scene_tree
	if tree == null or tree.root == null:
		return null
	_purge_existing_level_simulations(tree)
	var grid = tree.root.get_node_or_null("GridManager")
	if grid != null and grid.has_method("clear_infrastructure"):
		grid.clear_infrastructure(null)
	var sim = load("res://scripts/sim/level_simulation.gd").new()
	sim.autostart_run = false
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	sim.name = "TestZoneInitSimulation"
	tree.root.add_child(sim)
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
		var script: Script = child.get_script()
		if script != null and script.resource_path.ends_with("level_simulation.gd"):
			stale.append(child)
	for node in stale:
		node.get_parent().remove_child(node)
		node.free()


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
