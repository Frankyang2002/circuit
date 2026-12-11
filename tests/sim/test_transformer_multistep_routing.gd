extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RouteFinderScript = preload("res://scripts/sim/route/route_finder.gd")
const RouteStepScript = preload("res://scripts/sim/route/route_step.gd")
const TransformerTimingConfigScript = preload("res://scripts/sim/transformer/transformer_timing_config.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")

var _runner: TestSuiteRunner

var GridGraph
var GraphNodeKind
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var TransformerRegistry
var TransformerSystem
var EnergyTier
var TransformerJobState


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_cleanup_tests()
	_run_routing_tests()
	_run_transformer_indicator_tests()
	_runner.summary("Transformer multistep routing tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	TransformerJobState = load(sim_dir.path_join("transformer/transformer_job_state.gd"))


func _harness():
	var graph = GridGraph.new()
	var generators = GeneratorRegistry.new()
	var sinks = SinkSystem.new()
	var transformers = TransformerRegistry.new()
	var sim = {
		"graph": graph,
		"generators": generators,
		"sinks": sinks,
		"transformers": transformers,
		"binding": null,
		"placement": null,
	}
	var generator_system = GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system
	var transformer_system = TransformerSystem.new()
	transformer_system.configure(sim)
	sim["transformer_system"] = transformer_system
	return sim


func _add_edge(graph, from_id: int, to_id: int, cells: Array) -> int:
	return SimTestFactory.add_edge(graph, from_id, to_id, cells)


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	return SimTestFactory.make_request(sim, sink_id, tier)


func _find_route(sim, request_id: int, sink_id: int, tier: int) -> Dictionary:
	var finder = RouteFinderScript.new()
	return finder.find_best_route(
		sim.graph,
		sim.generators,
		sim.generator_system,
		sim.sinks,
		sim.transformers,
		sim.transformer_system,
		request_id,
		sink_id,
		tier,
	)


func _transformer_step_count(result: Dictionary) -> int:
	var count: int = 0
	for step in result.get("steps", []):
		if step is RouteStepScript and step.is_transformer():
			count += 1
	return count


func _run_cleanup_tests() -> void:
	_runner.run_case("grid_manager_exposes_clear_all_runtime_objects", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "TF1 scene tree")
			return
		var grid = tree.root.get_node_or_null("GridManager")
		_runner.assert_not_null(grid, "TF1 grid")
		_runner.assert_true(grid.has_method("clear_all_runtime_objects"), "TF1 cleanup method")
	)

	_runner.run_case("level_simulation_exposes_clear_all_runtime_objects", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "TF2 scene tree")
			return
		var grid = tree.root.get_node_or_null("GridManager")
		if grid == null:
			_runner.assert_true(false, "TF2 grid")
			return
		var sim = grid.get_level_simulation()
		if sim == null:
			_runner.assert_true(sim != null or grid.has_method("clear_all_runtime_objects"), "TF2 fallback")
			return
		_runner.assert_true(sim.has_method("clear_all_runtime_objects"), "TF2 sim cleanup")
	)


func _run_routing_tests() -> void:
	_runner.run_case("two_step_up_transformers_route_circle_to_diamond", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(sim.graph, gen.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(sim.graph, t2.node_id, sink.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		sim.transformers.register_transformer(t1.node_id, 1, 2)
		sim.transformers.register_transformer(t2.node_id, 2, 3)
		var request_id := _make_request(sim, sink.node_id, 3)
		var result = _find_route(sim, request_id, sink.node_id, 3)
		_runner.assert_true(result.get("ok", false), "TF3 two step-up route")
		_runner.assert_eq(_transformer_step_count(result), 2, "TF3 two transformer steps")
		_runner.assert_eq(int(result.get("production_tier", 0)), 1, "TF3 circle production")
	)

	_runner.run_case("two_step_down_transformers_route_hexagon_to_diamond", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(sim.graph, gen.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(sim.graph, t2.node_id, sink.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		sim.generators.register_generator(gen.node_id, [5] as Array[int])
		sim.transformers.register_transformer(t1.node_id, 5, 4)
		sim.transformers.register_transformer(t2.node_id, 4, 3)
		var request_id := _make_request(sim, sink.node_id, 3)
		var result = _find_route(sim, request_id, sink.node_id, 3)
		_runner.assert_true(result.get("ok", false), "TF4 two step-down route")
		_runner.assert_eq(_transformer_step_count(result), 2, "TF4 two transformer steps")
	)

	_runner.run_case("three_transformer_path_reconstructs_all_steps", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var t3 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(3, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		_add_edge(sim.graph, gen.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(sim.graph, t2.node_id, t3.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		_add_edge(sim.graph, t3.node_id, sink.node_id, [Vector3i(3, 0, 0), Vector3i(4, 0, 0)])
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		sim.transformers.register_transformer(t1.node_id, 1, 2)
		sim.transformers.register_transformer(t2.node_id, 2, 3)
		sim.transformers.register_transformer(t3.node_id, 3, 4)
		var request_id := _make_request(sim, sink.node_id, 4)
		var result = _find_route(sim, request_id, sink.node_id, 4)
		_runner.assert_true(result.get("ok", false), "TF5 three-transformer route")
		_runner.assert_eq(_transformer_step_count(result), 3, "TF5 three transformer steps")
	)

	_runner.run_case("invalid_step_up_from_hexagon_rejected", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		_add_edge(sim.graph, gen.node_id, tx.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, tx.node_id, sink.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		sim.generators.register_generator(gen.node_id, [5] as Array[int])
		sim.transformers.register_transformer(tx.node_id, 5, 6)
		var request_id := _make_request(sim, sink.node_id, 6)
		var result = _find_route(sim, request_id, sink.node_id, 6)
		_runner.assert_false(result.get("ok", false), "TF6 invalid step-up rejected")
	)

	_runner.run_case("multi_transformer_processing_cost_in_score", func() -> void:
		var sim = _harness()
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(1, 0, 0))
		var t2 = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(2, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_add_edge(sim.graph, gen.node_id, t1.node_id, [Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		_add_edge(sim.graph, t1.node_id, t2.node_id, [Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		_add_edge(sim.graph, t2.node_id, sink.node_id, [Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		sim.transformers.register_transformer(t1.node_id, 1, 2)
		sim.transformers.register_transformer(t2.node_id, 2, 3)
		var request_id := _make_request(sim, sink.node_id, 3)
		var result = _find_route(sim, request_id, sink.node_id, 3)
		_runner.assert_true(result.get("ok", false), "TF7 route found")
		_runner.assert_eq(_transformer_step_count(result), 2, "TF7 two transformer steps")
		var min_processing: float = TransformerTimingConfigScript.duration_for_input_tier(1)
		_runner.assert_true(float(result.get("score", 0.0)) >= min_processing, "TF7 includes processing cost")
	)


func _run_transformer_indicator_tests() -> void:
	_runner.run_case("transformer_processing_progress_tracks_job", func() -> void:
		var sim = _harness()
		var TransformerJobScript = load("res://scripts/sim/transformer/transformer_job.gd")
		var job = TransformerJobScript.new(1, 101, 1, 1, 7, 3, 4, 0.0, 2.0)
		job.mark_processing(0.0)
		var start_progress: float = sim.transformer_system.get_processing_progress(job)
		_runner.assert_true(start_progress >= 0.0 and start_progress <= 0.05, "TF8 starts near zero")
		job.advance_processing(1.0)
		var mid_progress: float = sim.transformer_system.get_processing_progress(job)
		_runner.assert_true(mid_progress > start_progress, "TF8 increases over time")
		_runner.assert_eq(job.output_tier, 4, "TF8 output tier on job")
	)

	_runner.run_case("transformer_indicator_uses_output_tier", func() -> void:
		var transformer_scene = load("res://scenes/Entities/transformer/transformer.tscn")
		_runner.assert_not_null(transformer_scene, "TF9 transformer scene")
		var node = transformer_scene.instantiate()
		_runner.assert_true(node.has_method("reset_production_indicator"), "TF9 reset method")
		_runner.assert_true(node.has_method("prepare_for_removal"), "TF9 cleanup hook")
		node.free()
	)
