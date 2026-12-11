extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcherScript
var PacketSystemScript
var EnergyTier
var ProductionTimingConfig


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_campaign_structure_tests()
	_run_shared_load_congestion_fixture()
	_runner.summary("Shared load congestion tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var sim_dir := root_dir.path_join("scripts/sim/")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcherScript = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	PacketSystemScript = load(sim_dir.path_join("packet/packet_system.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))


func _run_campaign_structure_tests() -> void:
	_runner.run_case("campaign_level_order_and_maps", func() -> void:
		var levels := LevelPresets.get_all_levels()
		var by_id: Dictionary = {}
		for level in levels:
			by_id[level.level_id] = level
		_runner.assert_true(levels.size() >= 3, "SL1 campaign has at least 3 levels")
		_runner.assert_true(by_id.has(&"first_connection"), "SL2 level 1")
		_runner.assert_true(by_id.has(&"separate_supplies"), "SL3 separate supplies exists")
		_runner.assert_true(by_id.has(&"growing_grid"), "SL4 growing grid exists")
		_runner.assert_eq(by_id[&"separate_supplies"].map_definition.map_id, &"separate_supplies", "SL5 level 2 map")
		_runner.assert_eq(by_id[&"growing_grid"].map_definition.map_id, &"growing_grid", "SL6 level 3 map")
	)

	_runner.run_case("shared_load_has_no_obstacles", func() -> void:
		var map := MapPresets.shared_load()
		_runner.assert_eq(map.obstacle_cells.size(), 0, "SL7 no mountain cells")
		_runner.assert_eq(map.river_cells.size(), 0, "SL8 no river on level 2 map")
	)

	_runner.run_case("free_play_excludes_blocked_map", func() -> void:
		for entry in MapCatalog.get_free_play_entries():
			_runner.assert_ne(entry.map_id, &"medium_blocked", "SL9 no blocked map in catalog pool")
	)

	_runner.run_case("campaign_hints_configured", func() -> void:
		var l1 := LevelPresets.first_connection()
		var l2 := LevelPresets.separate_supplies()
		var l3 := LevelPresets.growing_grid()
		_runner.assert_false(l1.objective_hint.is_empty(), "SL10 level 1 hint")
		_runner.assert_false(l2.objective_hint.is_empty(), "SL11 level 2 hint")
		_runner.assert_false(l3.objective_hint.is_empty(), "SL12 level 3 hint")
		var config := LevelRunBuilder.build_run_config(l2)
		_runner.assert_eq(config.objective_hint, l2.objective_hint, "SL13 hint copied to run config")
		_runner.assert_eq(config.packet_speed_multiplier_override, 1.0, "SL14 shared load uses global packet speed")
	)

	_runner.run_case("free_play_has_empty_hint", func() -> void:
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var config := LevelRunBuilder.build_free_play_config(map_config)
		_runner.assert_true(config.objective_hint.is_empty(), "SL15 free play no hint")
	)

	_runner.run_case("shared_load_bootstrap_validates", func() -> void:
		var bootstrap := RunBootstrap.from_level(LevelPresets.separate_supplies())
		_runner.assert_true(bootstrap.validation_ok, "SL16 bootstrap ok")
	)


func _run_shared_load_congestion_fixture() -> void:
	_runner.run_case("shared_trunk_enters_and_clears_congestion", func() -> void:
		var fixture := _single_trunk_queue_fixture()
		var sim = fixture.sim
		var trunk_id: int = fixture.trunk
		var requests: Array[int] = []
		for sink_id in fixture.sink_ids:
			requests.append(_reserve(sim, sink_id, 1))
		for request_id in requests:
			_release(sim, request_id)
		var congested := false
		var peak_occupancy := 0.0
		for _step in range(120):
			_tick(sim)
			var live: Dictionary = sim.packet_system.get_edge_congestion(trunk_id)
			peak_occupancy = maxf(peak_occupancy, float(live.get("occupancy_ratio", 0.0)))
			if sim.packet_system.is_edge_congested(trunk_id):
				congested = true
				break
		_runner.assert_true(
			congested or peak_occupancy >= 0.75,
			"SL17 shared trunk becomes congested (peak=%.2f)" % peak_occupancy,
		)
		for request_id in requests:
			sim.packet_system.destroy_packet_for_request(request_id, "test_clear")
		for _step in range(90):
			_tick(sim)
		_runner.assert_false(sim.packet_system.is_edge_congested(trunk_id), "SL18 trunk clears when empty")
	)


func _single_trunk_queue_fixture() -> Dictionary:
	var sim = _harness()
	var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var split = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 2, 0))
	var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, -2, 0))
	var sink_c = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	var trunk = sim.graph.add_edge(gen.node_id, split.node_id, _path([
		Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
	])).edge_id
	sim.graph.add_edge(split.node_id, sink_a.node_id, _path([
		Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0), Vector3i(4, 2, 0),
	]))
	sim.graph.add_edge(split.node_id, sink_b.node_id, _path([
		Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(3, -1, 0), Vector3i(3, -2, 0), Vector3i(4, -2, 0),
	]))
	sim.graph.add_edge(split.node_id, sink_c.node_id, _path([
		Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0),
	]))
	sim.generators.register_generator(gen.node_id, [1] as Array[int], true, 3)
	sim.generator_system.on_generator_registered(gen.node_id, 3)
	return {
		"sim": sim,
		"trunk": trunk,
		"sink_ids": [sink_a.node_id, sink_b.node_id, sink_c.node_id],
	}


func _merge_trunk_fixture() -> Dictionary:
	var sim = _harness()
	var gen_a = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var gen_b = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 3, 0))
	var junction = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
	var trunk_mid = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
	var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
	var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 3, 0))
	sim.graph.add_edge(gen_a.node_id, junction.node_id, _path([
		Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
	]))
	sim.graph.add_edge(gen_b.node_id, junction.node_id, _path([
		Vector3i(0, 3, 0), Vector3i(1, 3, 0), Vector3i(2, 3, 0),
		Vector3i(2, 2, 0), Vector3i(2, 1, 0), Vector3i(2, 0, 0),
	]))
	var trunk = sim.graph.add_edge(junction.node_id, trunk_mid.node_id, _path([
		Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0),
	])).edge_id
	sim.graph.add_edge(trunk_mid.node_id, sink_a.node_id, _path([
		Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0),
	]))
	sim.graph.add_edge(trunk_mid.node_id, sink_b.node_id, _path([
		Vector3i(4, 0, 0), Vector3i(4, 1, 0), Vector3i(4, 2, 0), Vector3i(4, 3, 0),
		Vector3i(5, 3, 0), Vector3i(6, 3, 0),
	]))
	var all_tiers: Array[int] = [1, 2, 3, 4, 5]
	sim.generators.register_generator(gen_a.node_id, [1] as Array[int], true, 2)
	sim.generators.register_generator(gen_b.node_id, all_tiers, true, 2)
	sim.generator_system.on_generator_registered(gen_a.node_id, 2)
	sim.generator_system.on_generator_registered(gen_b.node_id, 2)
	return {"sim": sim, "trunk": trunk, "sink_a": sink_a.node_id, "sink_b": sink_b.node_id}


func _harness():
	var sim = SimTestFactory.make_packet_sim()
	var config := LevelRunBuilder.build_run_config(LevelPresets.separate_supplies())
	var run_director := MockRunDirector.new()
	run_director.config = config
	sim["run_director"] = run_director
	return sim


func _path(cells: Array) -> Array[Vector3i]:
	return SimTestFactory.typed_path(cells)


func _tick(sim) -> void:
	SimTestFactory.tick_packet_step(sim)


func _reserve(sim, sink_id: int, tier: int = 1) -> int:
	var request_id := _make_request(sim, sink_id, tier)
	_tick_no_packets(sim, 0.5)
	return request_id


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	sim.sinks.register_sink(sink_id, tier, 0.1)
	sim.sinks.advance(0.2)
	sim.dispatcher.advance(0.2)
	return sim.sinks.get_active_request_id(sink_id)


func _produce_ready(sim, request_id: int) -> void:
	var job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		sim.dispatcher.advance(1.0)
		job = sim.generator_system.get_job_for_request(request_id)
	if job == null:
		return
	_tick_no_packets(
		sim,
		ProductionTimingConfig.duration_for_tier(job.get_required_energy_tier()) + 0.1,
	)


func _tick_no_packets(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)


func _release(sim, request_id: int) -> void:
	_produce_ready(sim, request_id)
	_tick(sim)


class MockRunDirector:
	extends RefCounted

	var config = null
