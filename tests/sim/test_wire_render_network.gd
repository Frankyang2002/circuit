extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const WireRenderNetwork = preload("res://scripts/sim/wire_render_network.gd")
const WireNetworkVisual = preload("res://scripts/visual/wire_network_visual.gd")
const GridGraph = preload("res://scripts/sim/graph/grid_graph.gd")
const GraphNodeKind = preload("res://scripts/sim/graph/graph_node_kind.gd")
const WireScript = preload("res://scenes/Entities/wire/wire.gd")
const WireFlowVisual = preload("res://scripts/visual/wire_flow_visual.gd")
const PowerLineVisual = preload("res://scripts/sim/power_line_visual.gd")
const PathInterpolator = preload("res://scripts/sim/packet/path_interpolator.gd")
const GridGraphEdge = preload("res://scripts/sim/graph/grid_graph_edge.gd")
const PowerLineVisualStyle = preload("res://scripts/visual/power_line_visual_style.gd")
const WirePathGeometry = preload("res://scripts/sim/wire_path_geometry.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_merge_tests()
	_run_visual_tests()
	_run_flow_route_tests()
	_runner.summary("Wire render network tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_merge_tests() -> void:
	_runner.run_case("case_a_simple_line_unique_segments", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
		])
		_runner.assert_eq(network.segment_count(), 3, "A unique segments")
		_runner.assert_eq(network.get_degree(Vector3i(1, 0, 0)), 2, "A mid degree 2")
		_runner.assert_false(network.is_endpoint(Vector3i(1, 0, 0)), "A mid not endpoint")
		_runner.assert_true(network.is_endpoint(Vector3i(0, 0, 0)), "A start endpoint")
	)

	_runner.run_case("case_b_t_junction", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
			_path([Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)]),
			_path([Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0)]),
		])
		_runner.assert_eq(network.segment_count(), 6, "B six unique segments")
		_runner.assert_eq(network.get_degree(Vector3i(2, 0, 0)), 3, "B T-junction degree 3")
	)

	_runner.run_case("case_c_shared_source_branch", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, -1, 0)]),
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 1, 0)]),
		])
		_runner.assert_eq(network.segment_count(), 3, "C three unique segments")
		_runner.assert_eq(network.get_degree(Vector3i(1, 0, 0)), 3, "C branch node degree 3")
	)

	_runner.run_case("case_d_four_way_cross", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([Vector3i(-1, 0, 0), Vector3i(0, 0, 0)]),
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0)]),
			_path([Vector3i(0, -1, 0), Vector3i(0, 0, 0)]),
			_path([Vector3i(0, 0, 0), Vector3i(0, 1, 0)]),
		])
		_runner.assert_eq(network.segment_count(), 4, "D four unique segments")
		_runner.assert_eq(network.get_degree(Vector3i(0, 0, 0)), 4, "D cross degree 4")
	)

	_runner.run_case("case_e_overlap_then_split", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(2, 1, 0),
				Vector3i(2, 2, 0),
			]),
		])
		_runner.assert_eq(network.segment_count(), 6, "E six unique after overlap merge")
		_runner.assert_eq(network.get_degree(Vector3i(2, 0, 0)), 3, "E split node degree 3")
	)

	_runner.run_case("case_f_duplicate_route_same_segment_once", func() -> void:
		var path := _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)])
		var network := WireRenderNetwork.build_from_paths([path, path])
		_runner.assert_eq(network.segment_count(), 2, "F duplicate path still two segments")
	)

	_runner.run_case("normalize_removes_consecutive_duplicates", func() -> void:
		var normalized := WireRenderNetwork.normalize_path(_path([
			Vector3i(0, 0, 0),
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
		]))
		_runner.assert_eq(normalized.size(), 3, "normalize size")
	)

	_runner.run_case("rejects_non_orthogonal_steps", func() -> void:
		var network := WireRenderNetwork.new()
		network.add_path(_path([Vector3i(0, 0, 0), Vector3i(2, 0, 0)]), 1)
		_runner.assert_eq(network.segment_count(), 0, "skip cell rejected")
		_runner.assert_eq(network.invalid_step_count, 1, "invalid counted")
		network.add_path(_path([Vector3i(0, 0, 0), Vector3i(1, 1, 0)]), 2)
		_runner.assert_eq(network.segment_count(), 0, "diagonal rejected")
		_runner.assert_eq(network.invalid_step_count, 2, "diagonal counted")
	)

	_runner.run_case("undirected_key_is_symmetric", func() -> void:
		var a := Vector3i(1, 2, 0)
		var b := Vector3i(3, 4, 0)
		_runner.assert_eq(
			WireRenderNetwork.undirected_edge_key(a, b),
			WireRenderNetwork.undirected_edge_key(b, a),
			"key symmetry",
		)
	)

	_runner.run_case("graph_t_split_builds_degree_three_render_node", func() -> void:
		var graph := GridGraph.new()
		var a := graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var b := graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var c := graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 2, 0))
		_runner.assert_true(a.ok, "generator ok")
		_runner.assert_true(b.ok, "sink b ok")
		_runner.assert_true(c.ok, "sink c ok")
		var ab := graph.add_edge(
			a.node_id,
			b.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
		)
		_runner.assert_true(ab.ok, "A-B edge ok")
		var branch := graph.split_and_add_edge(
			ab.edge_id,
			Vector3i(2, 0, 0),
			GridGraph.SplitDirection.BRANCH_OUT,
			c.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0)]),
		)
		_runner.assert_true(branch.ok, "branch ok")
		var network := WireRenderNetwork.build_from_graph(graph)
		_runner.assert_eq(network.get_degree(Vector3i(2, 0, 0)), 3, "split cell degree 3")
		_runner.assert_eq(network.segment_count(), 6, "split network unique segments")
	)


func _run_visual_tests() -> void:
	_runner.run_case("wire_entity_does_not_draw_local_stubs", func() -> void:
		var wire = WireScript.new()
		wire.grid_position = Vector3i(2, 0, 0)
		wire._ready()
		wire.set_neighbors([
			Vector3i(1, 0, 0),
			Vector3i(3, 0, 0),
			Vector3i(2, 1, 0),
		])
		wire.update_visuals()
		_runner.assert_eq(wire.lines.size(), 0, "wire entity draws no local lines")
		_runner.assert_false(wire.polygon.visible, "no floating joint disc on wire")
	)

	_runner.run_case("network_visual_draws_centre_to_centre_unique_edges", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
			_path([Vector3i(1, 0, 0), Vector3i(1, 1, 0)]),
		])
		var visual := WireNetworkVisual.new()
		visual.configure(func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		)
		visual.rebuild(network)
		_runner.assert_eq(visual.get_segment_count_for_tests(), 3, "three unique edges drawn")
		## degree>=2 nodes: (1,0) degree 3, (0,0)/(2,0)/(1,1) degree 1 — one fill
		_runner.assert_eq(visual.get_node_fill_count_for_tests(), 1, "one shared-node fill")
		visual.free()
	)

	_runner.run_case("corner_path_has_fill_at_bend", func() -> void:
		var network := WireRenderNetwork.build_from_paths([
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 1, 0)]),
		])
		var visual := WireNetworkVisual.new()
		visual.configure(func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		)
		visual.rebuild(network)
		_runner.assert_eq(visual.get_segment_count_for_tests(), 2, "corner two edges")
		_runner.assert_eq(visual.get_node_fill_count_for_tests(), 1, "bend node fill")
		visual.free()
	)


func _run_flow_route_tests() -> void:
	_runner.run_case("flow_spacing_is_one_cell_along_route", func() -> void:
		var flow := WireFlowVisual.new()
		var route := _path([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
			Vector3i(3, 0, 0),
			Vector3i(4, 0, 0),
		])
		flow.bind_visual_paths([route], func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		)
		## Length 256 world → floor(256/64)=4 regularly spaced particles.
		_runner.assert_eq(flow._routes[0]["pellet_count"], 4, "one particle per cell of length")
		_runner.assert_eq(flow._pellets.size(), 4, "pellet pool matches spacing")
		_runner.assert_true(absf(float(flow._routes[0]["length"]) - 256.0) < 0.5, "horizontal world length")
		flow._flow_distance = 0.0
		flow._update_pellet_positions()
		var spacing: float = float(flow._routes[0]["spacing"])
		var p0: Vector2 = flow._pellets[0].position
		var p1: Vector2 = flow._pellets[1].position
		_runner.assert_true(absf(p1.distance_to(p0) - spacing) < 0.5, "adjacent particles at flow spacing")
		_assert_circle_marker(flow._pellets[0], "ordinary wire flow")
		flow.free()
	)

	_runner.run_case("flow_diagonal_power_line_uses_world_spacing", func() -> void:
		var grid_to_world := func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		var diagonal := _path([Vector3i(0, 0, 0), Vector3i(3, 3, 0)])
		var wire_type: int = GridGraphEdge.WireType.POWER_LINE
		var world_len: float = PathInterpolator.edge_length_world(diagonal, grid_to_world, wire_type)
		var expected: float = 3.0 * sqrt(2.0) * 64.0
		_runner.assert_true(absf(world_len - expected) < 0.5, "diagonal world length")
		_runner.assert_true(world_len > 0.0, "non-zero diagonal length")
		var zero_len: float = PathInterpolator.edge_length_world(
			_path([Vector3i(1, 1, 0), Vector3i(1, 1, 0)]),
			grid_to_world,
			wire_type,
		)
		_runner.assert_true(zero_len <= 0.0, "zero-length diagonal safe")

		var flow := WireFlowVisual.new()
		flow.bind_visual_paths(
			[diagonal],
			grid_to_world,
			[wire_type],
		)
		_runner.assert_eq(flow._routes.size(), 1, "diagonal power line has one flow route")
		_runner.assert_eq(int(flow._routes[0]["wire_type"]), wire_type, "diagonal route is POWER_LINE")
		var spacing: float = float(flow._routes[0]["spacing"])
		var pellet_count: int = int(flow._routes[0]["pellet_count"])
		_runner.assert_eq(
			pellet_count,
			int(floor(expected / spacing)),
			"diagonal pellet count from configured power-line spacing",
		)
		flow._flow_distance = 0.0
		flow._update_pellet_positions()
		if pellet_count >= 2:
			var d0: Vector2 = flow._pellets[0].position
			var d1: Vector2 = flow._pellets[1].position
			_runner.assert_true(absf(d1.distance_to(d0) - spacing) < 1.0, "diagonal physical spacing")
		_assert_dash_marker(flow._pellets[0], "diagonal power-line flow")
		_assert_angle_near(
			flow._pellets[0].rotation,
			PI * 0.25,
			"diagonal 45-degree dash follows the span",
		)
		## Same physical length as a 4-cell horizontal should yield same pellet count.
		var horiz_len: float = 4.0 * 64.0
		var diag_match_len: float = 4.0 * 64.0
		_runner.assert_eq(
			flow._pellet_count_for_length(horiz_len, spacing),
			flow._pellet_count_for_length(diag_match_len, spacing),
			"equal physical length → equal pellet counts",
		)
		flow.free()
	)

	_runner.run_case("flow_vertical_world_spacing_matches_horizontal", func() -> void:
		var flow := WireFlowVisual.new()
		var route := _path([
			Vector3i(0, 0, 0),
			Vector3i(0, 1, 0),
			Vector3i(0, 2, 0),
			Vector3i(0, 3, 0),
			Vector3i(0, 4, 0),
		])
		flow.bind_visual_paths([route], func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		)
		_runner.assert_eq(flow._routes[0]["pellet_count"], 4, "vertical pellet count")
		flow._flow_distance = 0.0
		flow._update_pellet_positions()
		var spacing: float = float(flow._routes[0]["spacing"])
		var p0: Vector2 = flow._pellets[0].position
		var p1: Vector2 = flow._pellets[1].position
		_runner.assert_true(absf(p1.distance_to(p0) - spacing) < 0.5, "vertical physical spacing")
		flow.free()
	)

	_runner.run_case("flow_follows_ordered_route_around_corner", func() -> void:
		## Source at bottom, corner at top-left, house to the right.
		var route := _path([
			Vector3i(0, 2, 0),
			Vector3i(0, 1, 0),
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
		])
		var grid_to_world := func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		## Just after the corner: must be on the horizontal arm, not continuing up.
		var after_corner: Vector2 = PathInterpolator.position_along_path(route, 2.5, grid_to_world)
		_runner.assert_true(absf(after_corner.y - 0.0) < 0.01, "after corner y on horizontal")
		_runner.assert_true(after_corner.x > 0.0, "after corner moves right")
		_runner.assert_true(after_corner.x < 64.0, "after corner still on first horizontal segment")
	)

	_runner.run_case("flow_visual_uses_full_logical_routes_not_merged_edges", func() -> void:
		var flow := WireFlowVisual.new()
		var paths: Array = [
			_path([
				Vector3i(0, 2, 0),
				Vector3i(0, 1, 0),
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
			]),
			_path([
				Vector3i(0, 2, 0),
				Vector3i(0, 1, 0),
				Vector3i(0, 0, 0),
				Vector3i(-1, 0, 0),
			]),
		]
		flow.bind_visual_paths(paths, func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		)
		## Two logical connections, not one undirected edge per cell-pair only.
		_runner.assert_eq(flow._routes.size(), 2, "one route per logical connection")
		var route0: Array = flow._routes[0]["path"]
		_runner.assert_eq(route0.size(), 5, "first route keeps full ordered polyline")
		_runner.assert_eq(route0[0], Vector3i(0, 2, 0), "route starts at source")
		_runner.assert_eq(route0[route0.size() - 1], Vector3i(2, 0, 0), "route ends at target")
		## Shared phase in world units. Corner is at distance 128; place a pellet just after.
		## With spacing 64: flow=160 → base 32, i=2 → 160 (just onto horizontal arm).
		flow._flow_distance = 160.0
		flow._update_pellet_positions()
		var pellet: Polygon2D = flow._pellets[2]
		_runner.assert_true(pellet.visible, "corner pulse visible")
		_runner.assert_true(pellet.position.y > -0.01 and pellet.position.y < 0.01, "pulse on horizontal after turn")
		_runner.assert_true(pellet.position.x > 0.0, "pulse travels toward house, not both ways")
		flow.free()
	)

	_runner.run_case("flow_orients_path_from_source_node", func() -> void:
		var graph := GridGraph.new()
		var gen := graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink := graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 0, 0))
		_runner.assert_true(gen.ok and sink.ok, "nodes ok")
		var edge := graph.add_edge(
			gen.node_id,
			sink.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
		)
		_runner.assert_true(edge.ok, "edge ok")
		var flow := WireFlowVisual.new()
		flow._sim = {"graph": graph, "binding": null}
		flow._sync_network_routes(true)
		_runner.assert_eq(flow._routes.size(), 1, "one flow route")
		var path: Array = flow._routes[0]["path"]
		_runner.assert_eq(path[0], Vector3i(0, 0, 0), "oriented from generator")
		_runner.assert_eq(path[path.size() - 1], Vector3i(3, 0, 0), "oriented to sink")
		## Defensive reverse: if path were stored target→source, orient back.
		var reversed_path: Array[Vector3i] = path.duplicate()
		reversed_path.reverse()
		var mock_edge := _MockEdge.new(reversed_path, gen.node_id, sink.node_id)
		var oriented: Array[Vector3i] = flow._ordered_route_for_edge(mock_edge)
		_runner.assert_eq(oriented[0], Vector3i(0, 0, 0), "reversed input reoriented to source")
		_runner.assert_eq(oriented[oriented.size() - 1], Vector3i(3, 0, 0), "reversed input ends at target")
		flow.free()
	)

	_runner.run_case("flow_markers_are_circles_on_wires_and_oriented_dashes_on_power_lines", func() -> void:
		_runner.assert_eq(
			WireFlowVisual.marker_kind_for_wire_type(GridGraphEdge.WireType.STANDARD),
			WireFlowVisual.MARKER_KIND_CIRCLE,
			"wire type maps to circular marker",
		)
		_runner.assert_eq(
			WireFlowVisual.marker_kind_for_wire_type(GridGraphEdge.WireType.POWER_LINE),
			WireFlowVisual.MARKER_KIND_DASH,
			"power-line type maps to dash marker",
		)
		var grid_to_world := func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		var wire_path := _path([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
			Vector3i(3, 0, 0),
			Vector3i(4, 0, 0),
		])
		var vertical_line := _path([Vector3i(0, 0, 0), Vector3i(0, 4, 0)])
		var diagonal_line := _path([Vector3i(0, 0, 0), Vector3i(3, 3, 0)])
		var flow := WireFlowVisual.new()
		flow.bind_visual_paths(
			[wire_path, vertical_line, diagonal_line],
			grid_to_world,
			[
				GridGraphEdge.WireType.STANDARD,
				GridGraphEdge.WireType.POWER_LINE,
				GridGraphEdge.WireType.POWER_LINE,
			],
		)
		_runner.assert_eq(flow._routes.size(), 3, "mixed network keeps all routes")
		flow._flow_distance = 32.0
		flow._update_pellet_positions()

		var wire_route: Dictionary = flow._routes[0]
		var vertical_route: Dictionary = flow._routes[1]
		var diagonal_route: Dictionary = flow._routes[2]
		_runner.assert_true(int(wire_route["pellet_count"]) > 0, "wire route has markers")
		_runner.assert_true(int(vertical_route["pellet_count"]) > 0, "vertical power line has markers")
		_runner.assert_true(int(diagonal_route["pellet_count"]) > 0, "diagonal power line has markers")

		var wire_pellet: Polygon2D = flow._pellets[int(wire_route["pellet_start"])]
		_assert_circle_marker(wire_pellet, "mixed wire")
		_assert_wire_marker_colour(wire_pellet, "mixed wire")
		_runner.assert_true(absf(wire_pellet.position.y) < 0.5, "wire marker stays on horizontal path")

		var vertical_start: int = int(vertical_route["pellet_start"])
		var vertical_count: int = int(vertical_route["pellet_count"])
		for i in range(vertical_count):
			var dash: Polygon2D = flow._pellets[vertical_start + i]
			_assert_dash_marker(dash, "vertical power-line")
			_assert_power_line_marker_colour(dash, PowerLineVisualStyle.PRESET_YELLOW, "vertical power-line")
			_assert_angle_near(dash.rotation, PI * 0.5, "vertical power-line dash is 90 degrees")
			_runner.assert_true(absf(dash.position.x) < 0.5, "vertical dash is still on the vertical path")
			_runner.assert_true(dash.position.y >= -0.5 and dash.position.y <= 4.0 * 64.0 + 0.5, "vertical dash along span")

		var diagonal_start: int = int(diagonal_route["pellet_start"])
		var diagonal_count: int = int(diagonal_route["pellet_count"])
		for i in range(diagonal_count):
			var dash: Polygon2D = flow._pellets[diagonal_start + i]
			_assert_dash_marker(dash, "diagonal power-line")
			_assert_power_line_marker_colour(dash, PowerLineVisualStyle.PRESET_YELLOW, "diagonal power-line")
			_assert_angle_near(dash.rotation, PI * 0.25, "diagonal power-line dash is 45 degrees")
			_runner.assert_true(absf(dash.position.x - dash.position.y) < 1.0, "diagonal dash stays on diagonal path")
		flow.free()
	)

	_runner.run_case("flow_sync_styles_live_power_line_edges_as_dashes", func() -> void:
		var graph := GridGraph.new()
		var gen := graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tower := graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(4, 0, 0))
		var sink := graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		_runner.assert_true(gen.ok and tower.ok and sink.ok, "live graph nodes ok")
		var line := graph.add_edge(
			gen.node_id,
			tower.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(4, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var wire := graph.add_edge(
			tower.node_id,
			sink.node_id,
			_path([Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
		)
		_runner.assert_true(line.ok and wire.ok, "live graph edges ok")
		var flow := WireFlowVisual.new()
		flow._sim = {"graph": graph, "binding": null}
		flow._sync_network_routes(true)
		flow._flow_distance = 0.0
		flow._update_pellet_positions()
		_runner.assert_eq(flow._routes.size(), 2, "live sim has wire and power-line routes")
		var saw_circle := false
		var saw_dash := false
		for route in flow._routes:
			var start: int = int(route["pellet_start"])
			var count: int = int(route["pellet_count"])
			var wire_type: int = int(route["wire_type"])
			_runner.assert_true(count > 0, "live route has markers along the path")
			var pellet: Polygon2D = flow._pellets[start]
			if wire_type == GridGraphEdge.WireType.POWER_LINE:
				_assert_dash_marker(pellet, "live power line")
				_assert_angle_near(pellet.rotation, 0.0, "live horizontal power-line dash is 0 degrees")
				saw_dash = true
			else:
				_assert_circle_marker(pellet, "live wire")
				saw_circle = true
		_runner.assert_true(saw_circle, "live network still has circular wire markers")
		_runner.assert_true(saw_dash, "live network has directional power-line dashes")
		flow.free()
	)

	_runner.run_case("flow_power_line_dashes_follow_exact_local_tangent", func() -> void:
		var cell_grid := func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		var power_line: int = GridGraphEdge.WireType.POWER_LINE

		var horizontal := _bind_power_line_flow(_path([Vector3i(0, 0, 0), Vector3i(4, 0, 0)]), cell_grid)
		_assert_dash_marker(horizontal._pellets[0], "horizontal")
		_assert_angle_near(horizontal._pellets[0].rotation, 0.0, "horizontal dash ~0deg")
		horizontal.free()

		var vertical := _bind_power_line_flow(_path([Vector3i(0, 0, 0), Vector3i(0, 4, 0)]), cell_grid)
		_assert_dash_marker(vertical._pellets[0], "vertical")
		_assert_angle_near(vertical._pellets[0].rotation, PI * 0.5, "vertical dash ~90deg")
		vertical.free()

		var diag45 := _bind_power_line_flow(_path([Vector3i(0, 0, 0), Vector3i(3, 3, 0)]), cell_grid)
		_assert_dash_marker(diag45._pellets[0], "45-degree")
		_assert_angle_near(diag45._pellets[0].rotation, PI * 0.25, "45-degree dash ~45deg")
		diag45.free()

		var line30 := _bind_power_line_flow(
			_path([Vector3i(0, 0, 0), Vector3i(4, 0, 0)]),
			_rotated_grid_to_world(deg_to_rad(30.0)),
		)
		_assert_dash_marker(line30._pellets[0], "30-degree")
		_assert_angle_near(line30._pellets[0].rotation, deg_to_rad(30.0), "30-degree dash ~30deg")
		_runner.assert_true(
			_angle_delta(line30._pellets[0].rotation, deg_to_rad(45.0)) > deg_to_rad(10.0),
			"30-degree dash is not snapped to 45deg",
		)
		_runner.assert_true(
			_angle_delta(line30._pellets[0].rotation, 0.0) > deg_to_rad(20.0),
			"30-degree dash is not snapped to 0deg",
		)
		line30.free()

		var line63 := _bind_power_line_flow(
			_path([Vector3i(0, 0, 0), Vector3i(4, 0, 0)]),
			_rotated_grid_to_world(deg_to_rad(63.0)),
		)
		_assert_dash_marker(line63._pellets[0], "63-degree")
		_assert_angle_near(line63._pellets[0].rotation, deg_to_rad(63.0), "63-degree dash ~63deg")
		_runner.assert_true(
			_angle_delta(line63._pellets[0].rotation, deg_to_rad(45.0)) > deg_to_rad(10.0),
			"63-degree dash is not snapped to 45deg",
		)
		_runner.assert_true(
			_angle_delta(line63._pellets[0].rotation, PI * 0.5) > deg_to_rad(20.0),
			"63-degree dash is not snapped to 90deg",
		)
		line63.free()

		## Multi-segment POWER_LINE polyline: horizontal then vertical.
		var bent := WireFlowVisual.new()
		var bent_path := _path([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(2, 0, 0),
			Vector3i(3, 0, 0),
			Vector3i(4, 0, 0),
			Vector3i(4, 1, 0),
			Vector3i(4, 2, 0),
			Vector3i(4, 3, 0),
		])
		bent.bind_visual_paths([bent_path], cell_grid, [power_line])
		bent._flow_distance = 0.0
		bent._update_pellet_positions()
		_runner.assert_true(bent._pellets.size() >= 2, "bent path has markers on both arms")
		var horiz_pellet: Polygon2D = null
		var vert_pellet: Polygon2D = null
		for pellet in bent._pellets:
			if pellet == null:
				continue
			if pellet.position.y > -0.5 and pellet.position.y < 0.5 and pellet.position.x > 32.0 and pellet.position.x < 224.0:
				horiz_pellet = pellet
			if absf(pellet.position.x - 256.0) < 0.5 and pellet.position.y > 32.0:
				vert_pellet = pellet
		_runner.assert_true(horiz_pellet != null, "found a marker on the horizontal arm")
		_runner.assert_true(vert_pellet != null, "found a marker on the vertical arm")
		_assert_dash_marker(horiz_pellet, "bent horizontal arm")
		_assert_dash_marker(vert_pellet, "bent vertical arm")
		_assert_angle_near(horiz_pellet.rotation, 0.0, "marker on first arm stays ~0deg")
		_assert_angle_near(vert_pellet.rotation, PI * 0.5, "marker on second arm rotates to ~90deg")
		bent.free()
	)

	_runner.run_case("power_line_flow_marker_style_does_not_recolour_path", func() -> void:
		var style: PowerLineVisualStyle = PowerLineVisualStyle.load_default()
		_runner.assert_eq(style.colour_preset, PowerLineVisualStyle.ColourPreset.YELLOW, "default preset is YELLOW")
		_runner.assert_eq(style.flow_marker_colour(), PowerLineVisualStyle.PRESET_YELLOW, "default marker is yellow/gold")
		_runner.assert_eq(
			PowerLineVisualStyle.colour_for_preset(PowerLineVisualStyle.ColourPreset.CREAM),
			PowerLineVisualStyle.PRESET_CREAM,
			"CREAM preset is available",
		)
		_runner.assert_eq(
			PowerLineVisualStyle.colour_for_preset(PowerLineVisualStyle.ColourPreset.GOLD),
			PowerLineVisualStyle.PRESET_GOLD,
			"GOLD preset is available",
		)
		_runner.assert_eq(
			PowerLineVisualStyle.colour_for_preset(PowerLineVisualStyle.ColourPreset.STEEL),
			PowerLineVisualStyle.PRESET_STEEL,
			"STEEL preset is available",
		)

		var original: PowerLineVisualStyle = style
		var edited: PowerLineVisualStyle = original.duplicate(true) as PowerLineVisualStyle
		edited.colour_preset = PowerLineVisualStyle.ColourPreset.STEEL
		edited.power_line_flow_marker_length = 12.0
		edited.power_line_flow_marker_thickness = 4.0
		edited.power_line_flow_marker_spacing = 40.0
		PowerLineVisualStyle.replace_cached_for_tests(edited)

		var grid_to_world := func(cell: Vector3i) -> Vector2:
			return Vector2(cell.x * 64.0, cell.y * 64.0)
		var line := PowerLineVisual.new()
		line.configure(1, Vector3i(0, 0, 0), Vector3i(3, 0, 0), grid_to_world)
		line.update_visuals()
		_runner.assert_eq(line.lines.size(), 2, "placed power line has sheath and core")
		_runner.assert_eq(line.lines[0].default_color, GlobalColoursScript.WIRE_SHEATH, "path sheath colour is unchanged")
		_runner.assert_eq(line.lines[1].default_color, GlobalColoursScript.WIRE_CORE, "path core colour is unchanged")
		_runner.assert_true(
			absf(line.lines[0].width - WirePathGeometry.POWER_LINE_SHEATH_WIDTH) < 0.01,
			"path sheath width is unchanged",
		)
		_runner.assert_true(
			absf(line.lines[1].width - WirePathGeometry.POWER_LINE_CORE_WIDTH) < 0.01,
			"path core width is unchanged",
		)
		_runner.assert_true(
			line.lines[1].default_color != edited.flow_marker_colour(),
			"path colour is not the flow-marker colour",
		)
		line.free()

		var flow := _bind_power_line_flow(_path([Vector3i(0, 0, 0), Vector3i(4, 0, 0)]), grid_to_world)
		_runner.assert_true(absf(float(flow._routes[0]["spacing"]) - 40.0) < 0.01, "flow uses configured marker spacing")
		var dash: Polygon2D = flow._pellets[0]
		_assert_dash_marker(dash, "styled power-line marker")
		_assert_angle_near(dash.rotation, 0.0, "configured dash still follows local tangent")
		_assert_power_line_marker_colour(dash, edited.flow_marker_colour(), "styled power-line marker")
		_assert_power_line_marker_colour(dash, PowerLineVisualStyle.PRESET_STEEL, "preset switch recolours markers only")
		flow.free()

		var wire := WireFlowVisual.new()
		wire.bind_visual_paths(
			[_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0)])],
			grid_to_world,
		)
		_assert_circle_marker(wire._pellets[0], "ordinary wire after style edit")
		_assert_wire_marker_colour(wire._pellets[0], "ordinary wire after style edit")
		_runner.assert_true(
			absf(float(wire._routes[0]["spacing"]) - 64.0) < 0.5,
			"ordinary wire spacing is unchanged",
		)
		wire.free()
		PowerLineVisualStyle.replace_cached_for_tests(original)
	)


class _MockEdge:
	var _path: Array[Vector3i]
	var _from: int
	var _to: int

	func _init(path: Array[Vector3i], from_id: int, to_id: int) -> void:
		_path = path
		_from = from_id
		_to = to_id

	func get_grid_path() -> Array[Vector3i]:
		return _path.duplicate()

	func get_from_node_id() -> int:
		return _from

	func get_to_node_id() -> int:
		return _to


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path


func _rotated_grid_to_world(angle_rad: float) -> Callable:
	return func(cell: Vector3i) -> Vector2:
		return Vector2(float(cell.x) * 64.0, float(cell.y) * 64.0).rotated(angle_rad)


func _bind_power_line_flow(path: Array[Vector3i], grid_to_world: Callable) -> WireFlowVisual:
	var flow := WireFlowVisual.new()
	flow.bind_visual_paths([path], grid_to_world, [GridGraphEdge.WireType.POWER_LINE])
	flow._flow_distance = 32.0
	flow._update_pellet_positions()
	_runner.assert_true(flow._pellets.size() > 0, "power-line route produced flow markers")
	return flow


func _angle_delta(actual: float, expected: float) -> float:
	return absf(wrapf(actual - expected, -PI, PI))


func _assert_angle_near(actual: float, expected: float, label: String, max_deg: float = 1.0) -> void:
	_runner.assert_true(
		_angle_delta(actual, expected) <= deg_to_rad(max_deg),
		"%s (got %.2f deg, expected %.2f deg)" % [label, rad_to_deg(actual), rad_to_deg(expected)],
	)


func _assert_power_line_marker_colour(pellet: Polygon2D, expected: Color, label: String) -> void:
	_runner.assert_true(
		absf(pellet.color.r - expected.r) < 0.02
		and absf(pellet.color.g - expected.g) < 0.02
		and absf(pellet.color.b - expected.b) < 0.02,
		"%s uses power-line flow-marker colour" % label,
	)


func _assert_wire_marker_colour(pellet: Polygon2D, label: String) -> void:
	_runner.assert_true(
		absf(pellet.color.r - GlobalColoursScript.WIRE_FLOW_PELLET.r) < 0.02
		and absf(pellet.color.g - GlobalColoursScript.WIRE_FLOW_PELLET.g) < 0.02
		and absf(pellet.color.b - GlobalColoursScript.WIRE_FLOW_PELLET.b) < 0.02,
		"%s uses ordinary wire flow colour" % label,
	)


func _assert_circle_marker(pellet: Polygon2D, label: String) -> void:
	_runner.assert_true(pellet != null, "%s marker exists" % label)
	_runner.assert_eq(pellet.polygon.size(), 8, "%s is an octagon pellet" % label)
	_runner.assert_eq(
		pellet.get_meta("flow_marker_kind"),
		WireFlowVisual.MARKER_KIND_CIRCLE,
		"%s kind is circle" % label,
	)
	_runner.assert_true(is_equal_approx(pellet.rotation, 0.0), "%s rotation is unused" % label)


func _assert_dash_marker(pellet: Polygon2D, label: String) -> void:
	_runner.assert_true(pellet != null, "%s marker exists" % label)
	_runner.assert_eq(pellet.polygon.size(), 4, "%s is a rectangle dash" % label)
	_runner.assert_eq(
		pellet.get_meta("flow_marker_kind"),
		WireFlowVisual.MARKER_KIND_DASH,
		"%s kind is dash" % label,
	)
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for point in pellet.polygon:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		min_y = minf(min_y, point.y)
		max_y = maxf(max_y, point.y)
	var width: float = max_x - min_x
	var height: float = max_y - min_y
	var style: PowerLineVisualStyle = PowerLineVisualStyle.load_default()
	_runner.assert_true(width > height, "%s dash is longer than it is thick" % label)
	_runner.assert_true(
		absf(width - style.flow_marker_length()) <= style.flow_marker_length() * 0.2 + 0.1,
		"%s dash length follows config" % label,
	)
	_runner.assert_true(
		absf(height - style.flow_marker_thickness()) <= style.flow_marker_thickness() * 0.2 + 0.1,
		"%s dash thickness follows config" % label,
	)

