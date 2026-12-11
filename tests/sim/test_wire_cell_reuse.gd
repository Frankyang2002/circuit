extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkDevelopmentSystem = preload("res://scripts/run/sink_development_system.gd")

var _runner: TestSuiteRunner
var GraphNodeKind
var PlacementDraft


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_reuse_tests()
	_runner.summary("Wire cell reuse tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	GraphNodeKind = load(root_dir.path_join("scripts/sim/graph/graph_node_kind.gd"))
	PlacementDraft = load(root_dir.path_join("scripts/sim/placement_draft.gd"))


func _run_reuse_tests() -> void:
	_runner.run_case("manual_delete_clears_occupancy_for_reuse", func() -> void:
		var sim = SimTestFactory.make_placement_sim(40)
		var first = _commit_straight_wire(sim)
		_runner.assert_true(first.ok, "WCR1 first place ok")
		_runner.assert_true(
			sim.placement.test_spatial_grid.has(sim.placement._cell_key(Vector3i(1, 0, 0))),
			"WCR1 occupancy after place",
		)
		var deleted = sim.placement.delete_connection_at_cell(Vector3i(1, 0, 0))
		_runner.assert_true(deleted.ok, "WCR1 delete ok")
		_assert_cell_clear(sim, Vector3i(1, 0, 0), "WCR1")
		_assert_cell_clear(sim, Vector3i(2, 0, 0), "WCR1")
		var second = _commit_straight_wire(sim)
		_runner.assert_true(second.ok, "WCR1 reuse place ok")
		_runner.assert_eq(
			sim.graph.find_interior_wire_cell_edge_id(Vector3i(1, 0, 0)),
			second.edge_id,
			"WCR1 reused cell owned by new edge",
		)
	)

	_runner.run_case("sink_development_replace_clears_wire_occupancy", func() -> void:
		var sim = SimTestFactory.make_placement_sim(40)
		var placed = _commit_straight_wire(sim)
		_runner.assert_true(placed.ok, "WCR2 first place ok")
		var development = SinkDevelopmentSystem.new()
		development.configure(sim, RunDefaults.mvp_config(), 9, 5)
		var development_id: int = development.begin_sink_development(Vector3i(1, 0, 0), 1, 0.1)
		_runner.assert_true(development_id > 0, "WCR2 development started")
		development.complete_sink_development(development_id)
		_runner.assert_eq(
			sim.graph.find_interior_wire_cell_edge_id(Vector3i(1, 0, 0)),
			-1,
			"WCR2 graph interior cleared",
		)
		_assert_cell_clear(sim, Vector3i(1, 0, 0), "WCR2")
		_assert_cell_clear(sim, Vector3i(2, 0, 0), "WCR2")
		var reused = _commit_straight_wire(sim)
		_runner.assert_true(reused.ok, "WCR2 reuse after sink development")
	)

	_runner.run_case("forced_spawn_fallback_replace_clears_occupancy", func() -> void:
		var sim = SimTestFactory.make_placement_sim(40)
		var placed = _commit_straight_wire(sim)
		_runner.assert_true(placed.ok, "WCR3 first place ok")
		var development = SinkDevelopmentSystem.new()
		development.configure(sim, RunDefaults.mvp_config(), 9, 5)
		var development_id: int = development.begin_sink_development(
			Vector3i(2, 0, 0),
			1,
			0.1,
			true,
		)
		_runner.assert_true(development_id > 0, "WCR3 fallback development started")
		development.complete_sink_development(development_id)
		_assert_cell_clear(sim, Vector3i(1, 0, 0), "WCR3")
		_assert_cell_clear(sim, Vector3i(2, 0, 0), "WCR3")
		var reused = _commit_straight_wire(sim)
		_runner.assert_true(reused.ok, "WCR3 reuse after forced fallback replace")
	)

	_runner.run_case("stale_occupancy_without_edge_is_purged", func() -> void:
		var sim = SimTestFactory.make_placement_sim(40)
		sim.placement.test_spatial_grid[sim.placement._cell_key(Vector3i(1, 0, 0))] = {"kind": "wire"}
		sim.placement.test_spatial_grid[sim.placement._cell_key(Vector3i(2, 0, 0))] = {"kind": "junction"}
		var missing = sim.placement.dismantle_wire_routes_at_cell(Vector3i(1, 0, 0), "sink_construction")
		_runner.assert_false(missing.ok, "WCR4 no edge remains a failed dismantle")
		_assert_cell_clear(sim, Vector3i(1, 0, 0), "WCR4")
		sim.placement.purge_stale_wire_occupancy_at_cell(Vector3i(2, 0, 0))
		_assert_cell_clear(sim, Vector3i(2, 0, 0), "WCR4")
		var placed = _commit_straight_wire(sim)
		_runner.assert_true(placed.ok, "WCR4 place after stale purge")
	)


func _commit_straight_wire(sim):
	var generator_id: int = _ensure_node(sim, GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	var sink_id: int = _ensure_node(sim, GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
	var draft = PlacementDraft.new()
	draft.is_active = true
	draft.layer = 0
	draft.start_kind = PlacementDraft.EndpointKind.NODE
	draft.end_kind = PlacementDraft.EndpointKind.NODE
	draft.start_node_id = generator_id
	draft.end_node_id = sink_id
	draft.start_cell = Vector3i(0, 0, 0)
	draft.end_cell = Vector3i(3, 0, 0)
	draft.draft_cells = _path([Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
	return sim.placement.commit_draft(draft)


func _ensure_node(sim, kind: int, cell: Vector3i) -> int:
	var existing = sim.graph.get_node_at_cell(cell)
	if existing != null:
		return existing.get_id()
	return sim.graph.add_node(kind, cell).node_id


func _assert_cell_clear(sim, cell: Vector3i, tag: String) -> void:
	_runner.assert_false(
		sim.placement.test_spatial_grid.has(sim.placement._cell_key(cell)),
		"%s occupancy gone at %s" % [tag, str(cell)],
	)
	_runner.assert_eq(
		sim.graph.find_interior_wire_cell_edge_id(cell),
		-1,
		"%s interior index gone at %s" % [tag, str(cell)],
	)
	_runner.assert_true(
		sim.placement._is_cell_available_for_new_wire(cell),
		"%s cell available at %s" % [tag, str(cell)],
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
