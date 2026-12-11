extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunDefaults = preload("res://scripts/run/run_defaults.gd")
const SinkSpawnSystem = preload("res://scripts/run/sink_spawn_system.gd")
const SpawnPositionFinder = preload("res://scripts/run/spawn_position_finder.gd")
const SinkDevelopmentSystem = preload("res://scripts/run/sink_development_system.gd")
const SpawnPhaseConfig = preload("res://scripts/run/spawn_phase_config.gd")

var _runner: TestSuiteRunner
var GridGraph
var GraphNodeKind


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_priority_tests()
	_runner.summary("Sink spawn guarantee tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	GridGraph = load(root_dir.path_join("scripts/sim/graph/grid_graph.gd"))
	GraphNodeKind = load(root_dir.path_join("scripts/sim/graph/graph_node_kind.gd"))


func _sim_with_graph() -> Dictionary:
	var graph = GridGraph.new()
	graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
	return {"graph": graph, "sinks": _SinkRegistryStub.new()}


func _occupy_all_except(except_cell: Vector3i) -> Dictionary:
	var occupied: Dictionary = {}
	for x in range(-5, 6):
		for y in range(-3, 4):
			var cell := Vector3i(x, y, 0)
			if cell == except_cell:
				continue
			if cell == Vector3i(0, 0, 0):
				continue
			occupied[cell] = true
	return occupied


func _run_priority_tests() -> void:
	_runner.run_case("spawn_prefers_empty_cells_before_wires", func() -> void:
		var sim = _sim_with_graph()
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		var wire_cell := Vector3i(3, 0, 0)
		finder.debug_wire_cells[wire_cell] = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 1
		var pick: Dictionary = finder.pick_spawn_attempt_for_tier(1, rng, {}, {})
		_runner.assert_true(bool(pick.get("ok", false)), "SG1 found a cell")
		_runner.assert_true(bool(pick.get("reachable", false)), "SG1 prefers reachable cells")
	)

	_runner.run_case("spawn_falls_back_to_replacing_a_wire", func() -> void:
		var sim = _sim_with_graph()
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		var wire_cell := Vector3i(3, 0, 0)
		finder.debug_wire_cells[wire_cell] = true
		var occupied: Dictionary = _occupy_all_except(wire_cell)
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		finder.configure(sim, config)
		var rng := RandomNumberGenerator.new()
		var pick: Dictionary = finder.pick_spawn_attempt_for_tier(1, rng, occupied, {})
		_runner.assert_true(bool(pick.get("ok", false)), "SG2 found a cell")
		_runner.assert_eq(pick.get("cell"), wire_cell, "SG2 uses the remaining wire cell")
		_runner.assert_true(bool(pick.get("replaces_wire", false)), "SG2 replaces wire")
	)

	_runner.run_case("scheduled_spawn_does_not_fail_silently_when_a_cell_exists", func() -> void:
		var sim = _sim_with_graph()
		var spawn = SinkSpawnSystem.new()
		spawn.configure(sim, RunDefaults.mvp_config())
		var config = RunDefaults.mvp_config()
		config.min_building_distance = 1
		spawn.configure(sim, config)
		spawn._position_finder.debug_wire_cells[Vector3i(3, 0, 0)] = true
		var occupied: Dictionary = _occupy_all_except(Vector3i(3, 0, 0))
		var phase := SpawnPhaseConfig.new()
		phase.tier_1_weight = 1.0
		var rng := RandomNumberGenerator.new()
		var result: Dictionary = spawn.try_spawn_dynamic_sink(phase, rng, occupied, {})
		_runner.assert_true(bool(result.get("ok", false)), "SG3 spawn succeeds")
		_runner.assert_eq(result.get("cell"), Vector3i(3, 0, 0), "SG3 cell is the occupiable wire")
		_runner.assert_true((result.get("attempts", []) as Array).size() >= 1, "SG3 has attempts")
	)

	_runner.run_case("force_path_break_begins_development_when_accessibility_fails", func() -> void:
		var graph = GridGraph.new()
		graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sinks = _SinkRegistryStub.new()
		for cell in [
			Vector3i(0, 3, 0),
			Vector3i(1, 3, 0),
			Vector3i(-1, 3, 0),
			Vector3i(0, 4, 0),
		]:
			var node = graph.add_node(GraphNodeKind.Kind.SINK, cell)
			sinks.register(node.node_id)
		var sim = {"graph": graph, "sinks": sinks}
		var development = SinkDevelopmentSystem.new()
		development.configure(sim, RunDefaults.mvp_config(), 9, 5)
		var development_id: int = development.begin_sink_development(Vector3i(0, 2, 0), 1, 0.2, false)
		_runner.assert_true(development_id >= 0, "SG4 occupiable cell can still start development")
	)

	_runner.run_case("sinks_may_spawn_adjacent_to_existing_sinks", func() -> void:
		var ctx = _sim_with_graph()
		var graph = ctx.graph
		var sim = ctx.sim
		var sink = graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		sim.sinks.register(sink.node_id)
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		var occupied := {Vector3i(3, 0, 0): true}
		_runner.assert_true(
			finder.is_valid_spawn_cell(Vector3i(4, 0, 0), occupied),
			"SG5 adjacent to sink is allowed",
		)
		_runner.assert_false(
			finder.is_valid_spawn_cell(Vector3i(3, 0, 0), occupied),
			"SG5 cannot occupy the existing sink",
		)
	)

	_runner.run_case("reachable_cells_are_preferred_when_available", func() -> void:
		var sim = _sim_with_graph()
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		var reachable_cell := Vector3i(2, 0, 0)
		var walled_cell := Vector3i(4, 2, 0)
		var extra_blocked: Dictionary = {}
		for x in range(-5, 6):
			for y in range(-3, 4):
				var cell := Vector3i(x, y, 0)
				if cell == Vector3i(0, 0, 0) or cell == reachable_cell or cell == walled_cell:
					continue
				if cell.x == 1 and cell.y == 0:
					continue
				extra_blocked[cell] = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var pick: Dictionary = finder.pick_spawn_attempt_for_tier(1, rng, {}, extra_blocked)
		_runner.assert_true(bool(pick.get("ok", false)), "SG6 found a cell")
		_runner.assert_true(bool(pick.get("reachable", false)), "SG6 prefers reachable")
		_runner.assert_ne(pick.get("cell"), walled_cell, "SG6 does not pick walled cell first")
	)

	_runner.run_case("unpathed_cell_is_used_when_no_reachable_candidate_exists", func() -> void:
		var sim = _sim_with_graph()
		var finder = SpawnPositionFinder.new()
		finder.configure(sim, RunDefaults.mvp_config())
		var walled := Vector3i(4, 2, 0)
		var extra_blocked: Dictionary = {}
		for x in range(-5, 6):
			for y in range(-3, 4):
				var cell := Vector3i(x, y, 0)
				if cell == Vector3i(0, 0, 0) or cell == walled:
					continue
				extra_blocked[cell] = true
		var rng := RandomNumberGenerator.new()
		var pick: Dictionary = finder.pick_spawn_attempt_for_tier(1, rng, {}, extra_blocked)
		_runner.assert_true(bool(pick.get("ok", false)), "SG7 still spawns")
		_runner.assert_eq(pick.get("cell"), walled, "SG7 uses the remaining valid cell")
		_runner.assert_false(bool(pick.get("reachable", true)), "SG7 relaxed path requirement")
	)


class _SinkRegistryStub:
	var _ids: Array[int] = []

	func register(node_id: int) -> void:
		if node_id not in _ids:
			_ids.append(node_id)

	func get_all_sink_node_ids() -> Array[int]:
		return _ids
