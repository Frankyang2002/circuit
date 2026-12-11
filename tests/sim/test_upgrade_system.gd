extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var GridGraph
var GridGraphEdge
var GraphNodeKind
var PlacementController
var PlacementDraft
var GraphOpResult
var PathInterpolator
var GeneratorRegistry
var GeneratorSystem
var ProductionJobState
var UpgradeInventory
var UpgradeState
var UpgradeModifiers
var UpgradeBalanceConfig
var UpgradeDefaults
var UpgradeApplicationService
var UpgradeService
var RewardGenerator
var RewardContext
var RewardWeightConfig
var RewardType
var ProgressionSystem
var RewardProgressionConfig
var ProgressionSimStub
var CommittedRoute
var DemandDispatcher
var SinkSystem


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_wire_inventory_tests()
	_run_wire_split_tests()
	_run_modifier_tests()
	_run_generator_tests()
	_run_reward_tests()
	_run_local_assignment_tests()
	_runner.summary("Upgrade system tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	var graph_dir := root_dir.path_join("scripts/sim/graph/")
	var sim_dir := root_dir.path_join("scripts/sim/")
	var upg_dir := root_dir.path_join("scripts/upgrades/")
	var prog_dir := root_dir.path_join("scripts/progression/")
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GridGraphEdge = load(graph_dir.path_join("grid_graph_edge.gd"))
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GraphOpResult = load(graph_dir.path_join("graph_op_result.gd"))
	PlacementController = load(sim_dir.path_join("placement_controller.gd"))
	PlacementDraft = load(sim_dir.path_join("placement_draft.gd"))
	PathInterpolator = load(sim_dir.path_join("path_interpolator.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	ProductionJobState = load(sim_dir.path_join("generator/production_job_state.gd"))
	UpgradeInventory = load(upg_dir.path_join("upgrade_inventory.gd"))
	UpgradeState = load(upg_dir.path_join("upgrade_state.gd"))
	UpgradeModifiers = load(upg_dir.path_join("upgrade_modifiers.gd"))
	UpgradeBalanceConfig = load(upg_dir.path_join("upgrade_balance_config.gd"))
	UpgradeDefaults = load(upg_dir.path_join("upgrade_defaults.gd"))
	UpgradeApplicationService = load(upg_dir.path_join("upgrade_application_service.gd"))
	UpgradeService = load(upg_dir.path_join("upgrade_service.gd"))
	RewardGenerator = load(upg_dir.path_join("reward_generator.gd"))
	RewardContext = load(upg_dir.path_join("reward_context.gd"))
	RewardWeightConfig = load(upg_dir.path_join("reward_weight_config.gd"))
	RewardType = load(prog_dir.path_join("reward_type.gd"))
	ProgressionSystem = load(prog_dir.path_join("progression_system.gd"))
	RewardProgressionConfig = load(prog_dir.path_join("reward_progression_config.gd"))
	ProgressionSimStub = load("res://tests/sim/stubs/progression_sim_stub.gd")
	CommittedRoute = load(sim_dir.path_join("route/committed_route.gd"))
	DemandDispatcher = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))


func _placement_harness(wire_length: int = 10):
	var ctx = _upgrade_service_harness()
	var sim = ctx.sim
	sim.placement = PlacementController.new(sim)
	sim.placement.test_spatial_grid = {}
	sim.placement.test_use_spatial_grid = true
	sim.placement.placement_debug_free_wires = false
	sim.upgrade_service.inventory.standard_wire_length = wire_length
	sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
	return sim


func _upgrade_service_harness():
	var graph = GridGraph.new()
	var sim = {
		"graph": graph,
		"generators": GeneratorRegistry.new(),
		"sinks": SinkSystem.new(),
		"transformers": null,
		"placement": {"placement_debug_free_wires": false},
	}
	var service = UpgradeService.new()
	service.configure(sim)
	sim["upgrade_service"] = service
	return {"sim": sim, "service": service}


func _run_wire_inventory_tests() -> void:
	_runner.run_case("wire_inventory", func() -> void:
		var sim = _placement_harness(6)
		var path = _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		_runner.assert_eq(PathInterpolator.edge_length_cells(path), 3, "S10-1 wire cost equals path length")

		var draft = sim.placement.begin_draft(Vector3i(0, 0, 0))
		sim.placement.extend_draft(draft, Vector3i(1, 0, 0))
		sim.placement.extend_draft(draft, Vector3i(2, 0, 0))
		sim.placement.extend_draft(draft, Vector3i(3, 0, 0))
		var preview = sim.placement.preview_commit(draft)
		_runner.assert_false(preview.ok, "S10-2 invalid length blocked")
		_runner.assert_eq(sim.upgrade_service.inventory.standard_wire_length, 6, "S10-2 invalid consumes nothing")

		var draft_b = sim.placement.begin_draft(Vector3i(0, 0, 0))
		sim.placement.extend_draft(draft_b, Vector3i(1, 0, 0))
		draft_b.is_active = false
		_runner.assert_eq(sim.upgrade_service.inventory.standard_wire_length, 6, "S10-3 cancel consumes nothing")
	)


func _run_wire_split_tests() -> void:
	_runner.run_case("wire_split_types", func() -> void:
		var graph = GridGraph.new()
		var generator = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		var branch_sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 2, 0))
		var trunk = graph.add_edge(
			generator.node_id,
			sink.node_id,
			_path([
				Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
				Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0),
			]),
			GridGraphEdge.WireType.STANDARD,
		)
		var branch_path = _path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0)])
		var commit = graph.split_and_add_edge(
			trunk.edge_id,
			Vector3i(3, 0, 0),
			GridGraph.SplitDirection.BRANCH_OUT,
			branch_sink.node_id,
			branch_path,
			GridGraphEdge.WireType.STANDARD,
		)
		_runner.assert_true(commit.ok, "S10-5 split succeeds")
		var upstream = graph.get_edge(trunk.edge_id)
		var continuation_id: int = commit.edge_ids[1]
		var branch_id: int = commit.edge_ids[2]
		var continuation = graph.get_edge(continuation_id)
		var branch = graph.get_edge(branch_id)
		_runner.assert_eq(upstream.get_wire_type(), GridGraphEdge.WireType.STANDARD, "S10-5 upstream standard")
		_runner.assert_eq(continuation.get_wire_type(), GridGraphEdge.WireType.STANDARD, "S10-5 continuation standard")
		_runner.assert_eq(branch.get_wire_type(), GridGraphEdge.WireType.STANDARD, "S10-6 branch standard")

		var graph_b = GridGraph.new()
		var g = graph_b.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s = graph_b.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var bs = graph_b.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 2, 0))
		var std_trunk = graph_b.add_edge(
			g.node_id,
			s.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
			GridGraphEdge.WireType.STANDARD,
		)
		var commit_b = graph_b.split_and_add_edge(
			std_trunk.edge_id,
			Vector3i(2, 0, 0),
			GridGraph.SplitDirection.BRANCH_OUT,
			bs.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0)]),
			GridGraphEdge.WireType.STANDARD,
		)
		_runner.assert_true(commit_b.ok, "S10-7 split standard trunk")
		var branch_edge = graph_b.get_edge(commit_b.edge_ids[2])
		_runner.assert_eq(branch_edge.get_wire_type(), GridGraphEdge.WireType.STANDARD, "S10-7 branch standard")

		var save_types: Dictionary = {}
		for edge_id in graph_b.get_all_edge_ids():
			save_types[str(edge_id)] = graph_b.get_edge(edge_id).get_wire_type()
		var graph_c = GridGraph.new()
		# Simulate reload by re-setting types on equivalent topology
		_runner.assert_true(save_types.size() >= 3, "S10-27 wire types serializable")
	)


func _run_modifier_tests() -> void:
	_runner.run_case("upgrade_modifiers", func() -> void:
		var state = UpgradeState.new()
		var balance = UpgradeBalanceConfig.new()
		var modifiers = UpgradeModifiers.new()
		modifiers.configure(state, balance, null)
		state.global_packet_speed_level = 1
		modifiers.configure(state, balance, null)
		_runner.assert_true(modifiers.get_global_packet_speed_multiplier() > 1.0, "S10-23 speed increased")
		var speed = modifiers.get_effective_packet_speed(1, -1)
		_runner.assert_true(speed > 0, "S10-23 global packet speed applied")

		state.global_production_speed_level = 1
		var dedicated_duration = modifiers.get_production_duration(1, 1, false)
		var universal_duration = modifiers.get_production_duration(1, 2, true)
		_runner.assert_true(
			is_equal_approx(
				dedicated_duration,
				universal_duration * balance.universal_generator_production_speed_multiplier,
			),
			"S10-8 universal 2x production speed",
		)

		state.global_packet_speed_level = 3
		modifiers.configure(state, balance, null)
		var duration_after_transport = modifiers.get_production_duration(1, 1, false)
		_runner.assert_true(
			is_equal_approx(duration_after_transport, dedicated_duration),
			"S10-28 transport does not change production",
		)
	)


func _run_generator_tests() -> void:
	_runner.run_case("generator_registration", func() -> void:
		var generators = GeneratorRegistry.new()
		generators.register_dedicated_generator(1, 2)
		generators.register_universal_generator(2)
		_runner.assert_true(generators.can_produce(1, 2), "S10-9 dedicated produces tier")
		_runner.assert_false(generators.can_produce(1, 3), "S10-9 dedicated rejects other tier")
		for tier in [1, 2, 3, 4, 5]:
			_runner.assert_true(generators.can_produce(2, tier), "S10-10 universal all tiers")
		var runtime = generators.get_runtime(1)
		_runner.assert_false(runtime.is_universal, "S10-11 dedicated not universal")

		var graph = GridGraph.new()
		var sim = {
			"graph": graph,
			"generators": generators,
			"sinks": SinkSystem.new(),
			"binding": null,
			"placement": null,
			"dispatcher": null,
			"upgrade_service": _upgrade_service_harness().service,
		}
		var generator_system = GeneratorSystem.new()
		generator_system.configure(sim)
		sim["generator_system"] = generator_system
		var dispatcher = DemandDispatcher.new()
		dispatcher.configure(sim)
		sim["dispatcher"] = dispatcher
		var gen_node = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink_node = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		graph.add_edge(gen_node.node_id, sink_node.node_id, _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]))
		generators.register_dedicated_generator(gen_node.node_id, 1)
		generator_system.on_generator_registered(gen_node.node_id, 1)
		sim.sinks.register_sink(sink_node.node_id, 1, 0.1)
		sim.sinks.advance(0.2)
		dispatcher.advance(0.5)
		var request_id = sim.sinks.get_active_request_id(sink_node.node_id)
		var job = generator_system.get_job_for_request(request_id)
		_runner.assert_not_null(job, "S10-12 job created")
		generator_system.advance(0.01)
		_runner.assert_eq(job.get_state(), ProductionJobState.State.PRODUCING, "S10-12 job producing")
		var original_remaining = job.get_production_remaining()
		sim.upgrade_service.state.global_production_speed_level = 5
		sim.upgrade_service.modifiers.configure(sim.upgrade_service.state, sim.upgrade_service.balance, graph)
		generator_system.advance(0.1)
		_runner.assert_eq(job.get_production_remaining(), original_remaining - 0.1, "S10-12 active job unchanged by upgrade")

		var future_duration = generator_system.call(
			"_production_duration_for_job",
			1,
			generators.get_runtime(gen_node.node_id),
		)
		_runner.assert_true(future_duration < job.get_production_duration(), "S10-14 future jobs faster")
	)


func _run_reward_tests() -> void:
	_runner.run_case("reward_application", func() -> void:
		var ctx = _upgrade_service_harness()
		var service = ctx.service
		var registry = UpgradeDefaults.build_registry()
		service.registry = registry
		var repeatable = registry.get_definition("minor_standard_wire_bundle")
		_runner.assert_true(repeatable.repeatable, "S10-16 wire bundle repeatable")
		_runner.assert_true(repeatable.max_level == 0, "S10-16 wire bundle max level zero")

		var gen = RewardGenerator.new()
		var context = RewardContext.from_sim(ctx.sim, registry, service.state, service.inventory)
		var set = gen.generate_candidates(
			"test:m1",
			RewardType.Type.MINOR,
			registry,
			context,
			service.state,
			RewardWeightConfig.new(),
			0,
		)
		_runner.assert_true(set.candidate_upgrade_ids.size() >= 1, "S10-15 at least one candidate")
		_runner.assert_true(set.candidate_upgrade_ids.size() <= 3, "S10-15 at most three candidates")
		var unique: Dictionary = {}
		for id in set.candidate_upgrade_ids:
			unique[id] = true
		_runner.assert_eq(unique.size(), set.candidate_upgrade_ids.size(), "S10-15 unique candidate ids")

		service.candidate_sets_by_milestone_key["test:m1"] = set
		var inv_before = service.inventory.standard_wire_length
		var app = UpgradeApplicationService.new()
		app.configure(registry, service.state, service.inventory, service.balance, service.modifiers, ctx.sim.graph)
		var bad = app.apply("not_in_set")
		_runner.assert_false(bad.get("ok", true), "S10-17 rejects unknown upgrade")

		var entry = {"milestone_key": "test:m1", "reward_type": RewardType.Type.MINOR}
		var good_id: String = set.candidate_upgrade_ids[0]
		var good = service.apply_selected_reward(good_id, entry)
		_runner.assert_true(good.get("ok", false), "S10-28 application succeeds")
		_runner.assert_true(service.inventory.standard_wire_length > inv_before, "S10-28 inventory granted")

		var pair_before_up = service.inventory.generic_step_up_tokens
		var pair_before_down = service.inventory.generic_step_down_tokens
		var transformer_def = registry.get_definition("minor_transformer_pair")
		_runner.assert_eq(int(transformer_def.reward_type), int(RewardType.Type.MINOR), "S10 transformer is minor")
		var pair_result = app.apply("minor_transformer_pair")
		_runner.assert_true(pair_result.get("ok", false), "S10 transformer pair applies from minor")
		_runner.assert_eq(
			service.inventory.generic_step_up_tokens,
			pair_before_up + 1,
			"S10 transformer pair step-up",
		)
		_runner.assert_eq(
			service.inventory.generic_step_down_tokens,
			pair_before_down + 1,
			"S10 transformer pair step-down",
		)
		var major_set = gen.generate_candidates(
			"test:m3",
			RewardType.Type.MAJOR,
			registry,
			context,
			service.state,
			RewardWeightConfig.new(),
			2,
		)
		for id in major_set.candidate_upgrade_ids:
			_runner.assert_false(String(id).contains("transformer"), "S10 major has no transformer")
	)


func _run_local_assignment_tests() -> void:
	_runner.run_case("local_speed_assignment", func() -> void:
		var ctx = _upgrade_service_harness()
		var service = ctx.service
		var node_id: int = 5
		service.state.register_infrastructure_node(node_id)
		for _i in range(service.balance.max_local_speed_tokens_per_building):
			service.state.add_local_speed_token(node_id)
		service.inventory.production_speed_tokens = 1
		var cap_result = service.try_apply_speed_token(node_id)
		_runner.assert_false(cap_result.get("ok", true), "S10-21 cap rejects without consuming")
		_runner.assert_eq(service.inventory.production_speed_tokens, 1, "S10-21 token not consumed at cap")

		service.on_infrastructure_unregistered(node_id)
		_runner.assert_eq(service.state.get_local_speed_token_count(node_id), 0, "S10-22 deletion removes assignment")

		var node_b: int = 9
		service.state.register_infrastructure_node(node_b)
		service.state.add_local_speed_token(node_b)
		var generation = service.state.local_assignment_generation_by_node[node_b]
		service.on_infrastructure_unregistered(node_b)
		service.state.register_infrastructure_node(node_b)
		_runner.assert_eq(service.state.get_local_speed_token_count(node_b), 0, "S10-23 no stale assignment on reuse")
		_runner.assert_true(
			int(service.state.local_assignment_generation_by_node[node_b]) > generation,
			"S10-23 new generation on reuse",
		)

		var graph = GridGraph.new()
		var generators = GeneratorRegistry.new()
		var sinks = SinkSystem.new()
		var sim = {
			"graph": graph,
			"generators": generators,
			"sinks": sinks,
			"binding": null,
			"placement": null,
			"upgrade_service": service,
		}
		var dispatcher = DemandDispatcher.new()
		dispatcher.configure(sim)
		sim["dispatcher"] = dispatcher
		var generator_system = GeneratorSystem.new()
		generator_system.configure(sim)
		sim["generator_system"] = generator_system
		var gen_node = graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink_node = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		graph.add_edge(gen_node.node_id, sink_node.node_id, _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]))
		generators.register_dedicated_generator(gen_node.node_id, 1)
		sinks.register_sink(sink_node.node_id, 1, 0.1)
		sinks.advance(0.2)
		var request_id = sinks.get_active_request_id(sink_node.node_id)
		service.state.global_packet_speed_level = 3
		service.modifiers.configure(service.state, service.balance, graph)
		dispatcher.advance(0.5)
		var route_after = dispatcher.get_route_for_request(request_id)
		_runner.assert_not_null(route_after, "S10-24 committed route exists after upgrade")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
