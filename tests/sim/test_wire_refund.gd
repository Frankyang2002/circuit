extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner
var GraphNodeKind
var GridGraph
var GraphOpResult
var PlacementController
var GridGraphBinding


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_refund_tests()
	_runner.summary("Wire refund tests")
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
	GraphNodeKind = load(graph_dir.path_join("graph_node_kind.gd"))
	GraphOpResult = load(graph_dir.path_join("graph_op_result.gd"))
	GridGraph = load(graph_dir.path_join("grid_graph.gd"))
	GridGraphBinding = load(sim_dir.path_join("grid_graph_binding.gd"))
	PlacementController = load(sim_dir.path_join("placement_controller.gd"))


func _harness(inventory: int = 20):
	var sim = {
		"graph": GridGraph.new(),
		"binding": GridGraphBinding.new(),
	}
	sim.placement = PlacementController.new(sim)
	sim.placement.test_wire_inventory = inventory
	sim.placement.test_spatial_grid = {}
	return sim


func _run_refund_tests() -> void:
	_runner.run_case("manual_delete_refunds_path_length", func() -> void:
		var sim = _harness(20)
		var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		var edge = sim.graph.add_edge(
			g.node_id,
			s.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
		)
		sim.binding.bind_edge_wires(edge.edge_id, [])
		var edge_id: int = sim.graph.find_interior_wire_cell_edge_id(Vector3i(1, 0, 0))
		var refund_map: Dictionary = sim.placement.calculate_wire_refund_for_edges([edge_id])
		var refund_total: int = 0
		for key in refund_map.keys():
			refund_total += int(refund_map[key])
		_runner.assert_eq(refund_total, 3, "WR1 refund equals edge length")
		var delete_result = sim.placement.delete_connection_at_cell(Vector3i(1, 0, 0))
		_runner.assert_true(delete_result.ok, "WR1 delete ok")
		_runner.assert_eq(sim.placement.test_wire_inventory, 23, "WR1 inventory increased")
	)

	_runner.run_case("dismantle_at_cell_matches_manual_delete", func() -> void:
		var sim_a = _harness(20)
		var sim_b = _harness(20)
		for sim in [sim_a, sim_b]:
			var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
			var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
			var edge = sim.graph.add_edge(
				g.node_id,
				s.node_id,
				_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
			)
			sim.binding.bind_edge_wires(edge.edge_id, [])
		var manual = sim_a.placement.delete_connection_at_cell(Vector3i(2, 0, 0))
		var dismantle = sim_b.placement.dismantle_wire_routes_at_cell(Vector3i(2, 0, 0), "sink_construction")
		_runner.assert_true(manual.ok and dismantle.ok, "WR2 both delete paths ok")
		_runner.assert_eq(sim_a.placement.test_wire_inventory, sim_b.placement.test_wire_inventory, "WR2 same inventory")
	)

	_runner.run_case("duplicate_edge_ids_not_double_refunded", func() -> void:
		var sim = _harness(20)
		var g = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var s = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var edge = sim.graph.add_edge(
			g.node_id,
			s.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
		)
		sim.binding.bind_edge_wires(edge.edge_id, [])
		var refund_once: Dictionary = sim.placement.calculate_wire_refund_for_edges([edge.edge_id, edge.edge_id])
		_runner.assert_eq(int(refund_once.get(0, 0)), 2, "WR3 deduped refund")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
