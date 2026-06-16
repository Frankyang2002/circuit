extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const UNIVERSAL_TEXTURE_PATH := "res://assets/universal_generator/universal_generator.png"
const POWER_SOURCE_SCENE := preload("res://scenes/Entities/PowerSource/PowerSource.tscn")

var _runner: TestSuiteRunner

var UpgradeService
var UpgradeInventory
var UpgradeBalanceConfig
var GridGraph
var GeneratorRegistry
var GraphNodeKind
var PowerSourceScript
var TierVisuals


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_upgrade_configure_tests()
	_run_fresh_inventory_tests()
	_run_power_source_visual_tests()
	_run_starter_registration_tests()
	_runner.summary("Startup Stage 10 tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var upg_dir := root_dir.path_join("scripts/upgrades/")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	UpgradeService = load(upg_dir.path_join("upgrade_service.gd"))
	UpgradeInventory = load(upg_dir.path_join("upgrade_inventory.gd"))
	UpgradeBalanceConfig = load(upg_dir.path_join("upgrade_balance_config.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	PowerSourceScript = load(root_dir.path_join("scenes/Entities/PowerSource/power_source.gd"))
	TierVisuals = load(root_dir.path_join("scripts/visual/tier_visuals.gd"))


func _service_harness():
	var graph = GridGraph.new()
	var sim = {
		"graph": graph,
		"generators": GeneratorRegistry.new(),
		"sinks": null,
		"placement": {"placement_debug_free_wires": false, "draft_wire_type": 0},
	}
	var service = UpgradeService.new()
	service.configure(sim)
	return {"sim": sim, "service": service}


func _run_upgrade_configure_tests() -> void:
	_runner.run_case("configure_has_no_inventory_side_effects", func() -> void:
		var ctx = _service_harness()
		var service = ctx.service
		_runner.assert_eq(service.inventory.standard_wire_length, 0, "SU1 configure leaves wire at zero")
		_runner.assert_eq(service.inventory.fast_wire_length, 0, "SU2 configure leaves fast wire at zero")
		_runner.assert_false(service._fresh_inventory_initialized, "SU3 configure does not mark fresh init")
	)


func _run_fresh_inventory_tests() -> void:
	_runner.run_case("fresh_inventory_grants_once", func() -> void:
		var ctx = _service_harness()
		var service = ctx.service
		var summary_count: Array = [0]
		service.summary_changed.connect(func() -> void: summary_count[0] += 1)
		service.initialize_stage10_fresh_state()
		_runner.assert_eq(service.inventory.standard_wire_length, 20, "SU4 fresh run grants 20 wire")
		_runner.assert_eq(summary_count[0], 1, "SU5 one summary refresh on fresh init")
		service.initialize_stage10_fresh_state()
		_runner.assert_eq(service.inventory.standard_wire_length, 20, "SU6 fresh init is idempotent")
		_runner.assert_eq(summary_count[0], 1, "SU7 no duplicate summary on repeat")
	)

	_runner.run_case("load_skips_starting_grant", func() -> void:
		var ctx = _service_harness()
		var service = ctx.service
		var loaded: bool = service.load_from_dictionary({
			"save_version": 1,
			"inventory": {"standard_wire_length": 5, "fast_wire_length": 0},
			"state": {},
		})
		_runner.assert_true(loaded, "SU8a load succeeds")
		_runner.assert_eq(service.inventory.standard_wire_length, 5, "SU8b load restores saved wire")
		service.initialize_stage10_fresh_state()
		_runner.assert_eq(service.inventory.standard_wire_length, 5, "SU9 load blocks starting grant")
	)

	_runner.run_case("restart_grants_starting_inventory_once", func() -> void:
		var ctx = _service_harness()
		var service = ctx.service
		service.initialize_stage10_fresh_state()
		service.inventory.standard_wire_length = 3
		service.restart_fresh_inventory()
		_runner.assert_eq(service.inventory.standard_wire_length, 20, "SU10 restart restores configured start")
	)


func _run_power_source_visual_tests() -> void:
	_runner.run_case("universal_visual_before_ready_is_safe", func() -> void:
		var source = PowerSourceScript.new()
		source.configure_generator_visual(true, 0)
		_runner.assert_true(source.is_universal, "SU11 universal flag set before ready")
		_runner.assert_eq(source.supply_tier, 0, "SU12 universal tier is zero")
		source.update_sprite()
		_runner.assert_true(true, "SU13 update_sprite safe without sprite child")
	)

	_runner.run_case("universal_visual_after_ready", func() -> void:
		var source = _power_source_with_sprite()
		source.configure_generator_visual(true, 0)
		_runner.assert_true(source.sprite != null, "SU14 sprite exists after ready")
		_runner.assert_true(source.sprite.texture != null, "SU15 universal texture assigned")
		_runner.assert_eq(
			source.sprite.texture.resource_path,
			UNIVERSAL_TEXTURE_PATH,
			"SU16 universal asset path",
		)
		var first_texture = source.sprite.texture
		source.update_sprite()
		_runner.assert_eq(source.sprite.texture, first_texture, "SU17 update_sprite idempotent")
	)

	_runner.run_case("dedicated_visual_uses_tier_sprite", func() -> void:
		var source = _power_source_with_sprite()
		source.configure_generator_visual(false, 2)
		_runner.assert_false(source.is_universal, "SU18 dedicated flag")
		_runner.assert_eq(source.sprite.texture, TierVisuals.generator_texture(2), "SU19 dedicated tier sprite")
	)

	_runner.run_case("set_tier_ignored_for_universal", func() -> void:
		var source = _power_source_with_sprite()
		source.configure_generator_visual(true, 0)
		var universal_texture = source.sprite.texture
		source.set_tier(3)
		_runner.assert_eq(source.supply_tier, 0, "SU20 universal tier unchanged by set_tier")
		_runner.assert_eq(source.sprite.texture, universal_texture, "SU21 universal texture not overwritten")
	)


func _run_starter_registration_tests() -> void:
	_runner.run_case("starter_universal_registers", func() -> void:
		var graph = GridGraph.new()
		var generators = GeneratorRegistry.new()
		var source = PowerSourceScript.new()
		source.configure_generator_visual(true, 0)
		var node = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		generators.register_universal_generator(node.node_id, true, source.production_slot_count)
		var runtime = generators.get_runtime(node.node_id)
		_runner.assert_not_null(runtime, "SU22 starter runtime registered")
		_runner.assert_true(runtime.is_universal, "SU23 starter is universal")
		_runner.assert_eq(runtime.dedicated_tier, 0, "SU24 universal dedicated tier zero")
	)


func _power_source_with_sprite():
	var source = POWER_SOURCE_SCENE.instantiate()
	source.sprite = source.get_node_or_null("Sprite2D") as Sprite2D
	source.entity_sprite = source.sprite
	return source
