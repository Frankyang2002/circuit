extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const SimTestFactory = preload("res://tests/sim/sim_test_factory.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

var _runner: TestSuiteRunner

var GraphNodeKind
var GridGraph
var GridGraphEdge
var GraphOpResult
var PowerLineDraft
var PowerLineCost
var PlacementController
var PathInterpolator
var WirePathGeometry
var PowerLineVisual
var GeneratorRegistry
var GeneratorSystem
var SinkSystem
var DemandDispatcher
var PacketSystem
var TransformerRegistry
var TransformerSystem
var TransformerRules
var EnergyTier
var DemandRequestState
var ProductionTimingConfig
var RouteFinder


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	if PlacementController == null:
		push_error("Power line test dependencies failed to load.")
		_runner.failures += 1
		return _result()
	_run_power_line_tests()
	_run_power_line_chain_tests()
	_run_power_line_on_wire_tests()
	_run_power_line_cycle_tests()
	_run_power_line_deletion_tests()
	_runner.summary("Power line tests")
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
	GridGraphEdge = load(graph_dir.path_join("grid_graph_edge.gd"))
	PowerLineDraft = load(sim_dir.path_join("power_line_draft.gd"))
	PowerLineCost = load(sim_dir.path_join("power_line_cost.gd"))
	PlacementController = load(sim_dir.path_join("placement_controller.gd"))
	PathInterpolator = load(sim_dir.path_join("packet/path_interpolator.gd"))
	WirePathGeometry = load(sim_dir.path_join("wire_path_geometry.gd"))
	PowerLineVisual = load(sim_dir.path_join("power_line_visual.gd"))
	GeneratorRegistry = load(sim_dir.path_join("generator/generator_registry.gd"))
	GeneratorSystem = load(sim_dir.path_join("generator/generator_system.gd"))
	SinkSystem = load(sim_dir.path_join("sink/sink_system.gd"))
	DemandDispatcher = load(sim_dir.path_join("dispatch/demand_dispatcher.gd"))
	PacketSystem = load(sim_dir.path_join("packet/packet_system.gd"))
	TransformerRegistry = load(sim_dir.path_join("transformer/transformer_registry.gd"))
	TransformerSystem = load(sim_dir.path_join("transformer/transformer_system.gd"))
	TransformerRules = load(sim_dir.path_join("transformer/transformer_rules.gd"))
	EnergyTier = load(sim_dir.path_join("energy/energy_tier.gd"))
	DemandRequestState = load(sim_dir.path_join("demand/demand_request_state.gd"))
	ProductionTimingConfig = load(sim_dir.path_join("generator/production_timing_config.gd"))
	RouteFinder = load(sim_dir.path_join("route/route_finder.gd"))
	load(sim_dir.path_join("route/route_validator.gd"))
	load(sim_dir.path_join("route/route_reservation_record.gd"))
	if PlacementController != null and not PlacementController.can_instantiate():
		PlacementController = null


func _harness(power_lines: int = 3):
	return SimTestFactory.make_placement_sim(100, power_lines, false)


func _harness_bound(power_lines: int = 3):
	var sim = SimTestFactory.make_placement_sim(100, power_lines, true)
	sim.placement.test_spatial_grid = {}
	sim.placement.test_use_spatial_grid = true
	return sim


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


func _run_power_line_tests() -> void:
	_runner.run_case("power_line_placement", func() -> void:
		var sim = _harness(2)
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))

		var draft = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		_runner.assert_true(draft.is_active, "PL1 first click creates pending draft")
		_runner.assert_true(draft.awaiting_second, "PL1 draft awaits second endpoint")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), 2, "PL1 first click consumes nothing")

		sim.placement.cancel_power_line_draft(draft)
		_runner.assert_false(draft.is_active, "PL2 cancel clears draft")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), 2, "PL2 cancel consumes nothing")

		draft = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var preview = sim.placement.preview_power_line_commit(draft, Vector3i(5, 0, 0))
		_runner.assert_true(preview.ok, "PL3 preview valid max-radius connection")
		var commit = sim.placement.commit_power_line_draft(draft, Vector3i(5, 0, 0))
		_runner.assert_true(commit.ok, "PL3 commit ok")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 1, "PL3 one edge")
		var edge = sim.graph.get_edge(commit.edge_id)
		_runner.assert_eq(edge.get_wire_type(), GridGraphEdge.WireType.POWER_LINE, "PL3 power line type")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), 1, "PL9 consumes one item")

		draft = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var same = sim.placement.preview_power_line_commit(draft, Vector3i(0, 0, 0))
		_runner.assert_false(same.ok, "PL4 same cell rejected")
		sim.placement.cancel_power_line_draft(draft)

		var occupied_cell := Vector3i(2, 0, 0)
		sim.placement.test_spatial_grid[sim.placement._cell_key(occupied_cell)] = {"kind": "occupied"}
		var occupied = sim.placement.begin_power_line_draft(occupied_cell)
		_runner.assert_false(occupied.is_active, "PL5 occupied endpoint rejected")

		draft = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var dup = sim.placement.preview_power_line_commit(draft, Vector3i(5, 0, 0))
		_runner.assert_false(dup.ok, "PL6 duplicate connection rejected")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), 1, "PL8 invalid duplicate consumes nothing")

		var sim_cycle = _harness(5)
		var a = sim_cycle.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var b = sim_cycle.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var c = sim_cycle.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(5, 0, 0))
		sim_cycle.graph.add_edge(
			a.node_id,
			b.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(3, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		sim_cycle.graph.add_edge(
			b.node_id,
			c.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(5, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var cycle_draft = sim_cycle.placement.begin_power_line_draft(Vector3i(5, 0, 0))
		var cycle_preview = sim_cycle.placement.preview_power_line_commit(cycle_draft, Vector3i(0, 0, 0))
		_runner.assert_true(cycle_preview.ok, "PL7 loop-producing connection allowed")
		var cycle_commit = sim_cycle.placement.commit_power_line_draft(cycle_draft, Vector3i(0, 0, 0))
		_runner.assert_true(cycle_commit.ok, "PL7 loop-producing connection commits")
		_runner.assert_eq(sim_cycle.graph.get_all_edge_ids().size(), 3, "PL7 triangle has three power-line edges")

		var refund_sim = _harness(1)
		refund_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		refund_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))
		var d = refund_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		refund_sim.placement.commit_power_line_draft(d, Vector3i(5, 0, 0))
		_runner.assert_eq(SimTestFactory.power_line_count(refund_sim), 0, "PL9b inventory empty after place")
		var edge_id = refund_sim.graph.get_all_edge_ids()[0]
		refund_sim.placement.delete_connection_selection({
			"edge_id": edge_id,
			"cell": Vector3i(2, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_eq(SimTestFactory.power_line_count(refund_sim), 1, "PL10 deletion refunds one")

		var del_sim = _harness(2)
		del_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		del_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 3, 0))
		var dd = del_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		del_sim.placement.commit_power_line_draft(dd, Vector3i(4, 3, 0))
		var del_edge_id = del_sim.graph.get_all_edge_ids()[0]
		del_sim.placement.delete_connection_selection({
			"edge_id": del_edge_id,
			"cell": Vector3i(4, 3, 0),
			"selection_mode": "segment",
		})
		_runner.assert_eq(del_sim.graph.get_all_edge_ids().size(), 0, "PL11 endpoint delete removes connection")
		_runner.assert_false(
			del_sim.binding.has_edge_direct_connector(del_edge_id),
			"PL11 power line visual binding cleared",
		)

		var seg_sim = _harness(2)
		seg_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		seg_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))
		var sd = seg_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		seg_sim.placement.commit_power_line_draft(sd, Vector3i(5, 0, 0))
		var seg_edge_id = seg_sim.graph.get_all_edge_ids()[0]
		var mid_world: Vector2 = seg_sim.placement._grid_to_world(Vector3i(2, 0, 0))
		var selection = seg_sim.placement.resolve_delete_selection(mid_world)
		_runner.assert_eq(selection.get("edge_id", -1), seg_edge_id, "PL12 segment hit selects edge")
		seg_sim.placement.delete_connection_selection(selection)
		_runner.assert_eq(seg_sim.graph.get_all_edge_ids().size(), 0, "PL12 segment delete removes connection")

		var cross_sim = _harness(3)
		cross_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		cross_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))
		cross_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(0, 5, 0))
		var d1 = cross_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		cross_sim.placement.commit_power_line_draft(d1, Vector3i(5, 0, 0))
		var d2 = cross_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		cross_sim.placement.commit_power_line_draft(d2, Vector3i(0, 5, 0))
		_runner.assert_eq(cross_sim.graph.get_all_edge_ids().size(), 2, "PL13 two independent edges")
		var middle := Vector3i(2, 2, 0)
		_runner.assert_eq(
			cross_sim.graph.find_interior_wire_cell_edge_id(middle),
			GridGraph.NOT_FOUND_ID,
			"PL14 middle cell not occupied",
		)

		var geom_path := _path([Vector3i(0, 0, 0), Vector3i(3, 4, 0)])
		var length: float = PathInterpolator.edge_length_cells(geom_path, GridGraphEdge.WireType.POWER_LINE)
		_runner.assert_true(absf(length - 5.0) < 0.01, "PL16 travel length scales with geometry")

		var wire_sim = _harness(0)
		wire_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		wire_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var PlacementDraft = load(ProjectSettings.globalize_path("res://").path_join("scripts/sim/placement_draft.gd"))
		var wire_draft = wire_sim.placement.begin_draft(Vector3i(0, 0, 0))
		wire_sim.placement.extend_draft(wire_draft, Vector3i(1, 0, 0))
		wire_sim.placement.extend_draft(wire_draft, Vector3i(2, 0, 0))
		var wire_preview = wire_sim.placement.preview_commit(wire_draft)
		_runner.assert_true(wire_preview.ok, "PL21 normal wire preview still ok")

		var click_sim = _harness(2)
		click_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		click_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var c1 = click_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var c_preview = click_sim.placement.preview_power_line_commit(c1, Vector3i(4, 0, 0))
		var c_commit = click_sim.placement.commit_power_line_draft(c1, Vector3i(4, 0, 0))
		_runner.assert_true(c_preview.ok, "PL22 preview ok")
		_runner.assert_true(c_commit.ok, "PL22 click-click commit ok")
	)

	_runner.run_case("power_line_radius_limit", func() -> void:
		var sim = _harness(2)
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(8, 0, 0))
		sim.placement.max_power_line_radius_cells = 5

		var within = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var within_preview = sim.placement.preview_power_line_commit(within, Vector3i(3, 0, 0))
		_runner.assert_true(within_preview.ok, "PL23 below max radius allowed")
		sim.placement.cancel_power_line_draft(within)

		var exact = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var exact_preview = sim.placement.preview_power_line_commit(exact, Vector3i(3, 4, 0))
		_runner.assert_true(exact_preview.ok, "PL24 exact max radius allowed")
		var exact_commit = sim.placement.commit_power_line_draft(exact, Vector3i(3, 4, 0))
		_runner.assert_true(exact_commit.ok, "PL24 exact max radius commits")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), 1, "PL24 exact radius consumes one")

		var over = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var inventory_before: int = SimTestFactory.power_line_count(sim)
		var over_preview = sim.placement.preview_power_line_commit(over, Vector3i(6, 0, 0))
		_runner.assert_false(over_preview.ok, "PL25 above max radius rejected")
		var over_commit = sim.placement.commit_power_line_draft(over, Vector3i(6, 0, 0))
		_runner.assert_false(over_commit.ok, "PL25 above max radius cannot commit")
		_runner.assert_eq(
			SimTestFactory.power_line_count(sim),
			inventory_before,
			"PL25 out-of-range placement consumes nothing",
		)
		sim.placement.cancel_power_line_draft(over)
	)

	_runner.run_case("power_line_range_from_game_balance", func() -> void:
		var sim = _harness(2)
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var balance := GameBalance.new()
		balance.power_line_max_range_cells = 3
		balance.apply_to_placement(sim.placement)
		_runner.assert_eq(sim.placement.max_power_line_radius_cells, 3, "PL-GB radius comes from GameBalance")

		var within = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var within_preview = sim.placement.preview_power_line_commit(within, Vector3i(3, 0, 0))
		_runner.assert_true(within_preview.ok, "PL-GB distance 3 allowed when balance range is 3")
		sim.placement.cancel_power_line_draft(within)

		var over = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var over_preview = sim.placement.preview_power_line_commit(over, Vector3i(4, 0, 0))
		_runner.assert_false(over_preview.ok, "PL-GB distance 4 rejected when balance range is 3")
		sim.placement.cancel_power_line_draft(over)
	)

	_runner.run_case("power_line_preview_width", func() -> void:
		_runner.assert_true(
			WirePathGeometry.POWER_LINE_SHEATH_WIDTH > WirePathGeometry.POWER_LINE_CORE_WIDTH,
			"PL26 sheath wider than core",
		)
		var visual = PowerLineVisual.new()
		visual.configure(
			1,
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			func(cell: Vector3i) -> Vector2:
				return Vector2(cell.x * 64.0, cell.y * 64.0)
		)
		visual.update_visuals()
		_runner.assert_eq(visual.lines.size(), 2, "PL26 sheath and core exist")
		_runner.assert_true(
			absf(visual.lines[0].width - WirePathGeometry.POWER_LINE_SHEATH_WIDTH) < 0.01,
			"PL26 placed sheath width",
		)
		_runner.assert_eq(visual.lines[0].default_color, GlobalColoursScript.WIRE_SHEATH, "PL26 sheath uses original dark colour")
		_runner.assert_true(
			absf(visual.lines[1].width - WirePathGeometry.POWER_LINE_CORE_WIDTH) < 0.01,
			"PL26 placed core width",
		)
		_runner.assert_eq(visual.lines[1].default_color, GlobalColoursScript.WIRE_CORE, "PL26 core uses original dark colour")
		visual.free()
	)

	_runner.run_case("power_line_preview_uses_placed_pole_texture", func() -> void:
		var PowerLineTowerMarker = preload("res://scenes/Entities/power_line/power_line_tower_marker.gd")
		var UpgradeIcons = preload("res://scripts/visual/upgrade_icons.gd")
		var placed: Texture2D = PowerLineTowerMarker.placed_texture()
		var inventory: Texture2D = UpgradeIcons.power_line_icon()
		_runner.assert_true(placed != null, "PL27 placed pole texture exists")
		_runner.assert_true(inventory != null, "PL27 inventory icon exists")
		## Distinct resources: preview must use placed art, not inventory token.
		_runner.assert_true(
			placed.resource_path != inventory.resource_path
			or placed != inventory,
			"PL27 placed texture differs from inventory icon",
		)
	)


func _routing_harness(power_lines: int = 6):
	var sim = _harness(power_lines)
	sim["generators"] = GeneratorRegistry.new()
	sim["sinks"] = SinkSystem.new()
	sim["transformers"] = TransformerRegistry.new()
	var generator_system = GeneratorSystem.new()
	generator_system.configure(sim)
	sim["generator_system"] = generator_system
	var transformer_system = TransformerSystem.new()
	transformer_system.configure(sim)
	sim["transformer_system"] = transformer_system
	var dispatcher = DemandDispatcher.new()
	dispatcher.configure(sim)
	sim["dispatcher"] = dispatcher
	var packet_system = PacketSystem.new()
	packet_system.configure(sim)
	sim["packet_system"] = packet_system
	return sim


func _run_power_line_deletion_tests() -> void:
	_runner.run_case("deleting_one_power_line_keeps_independent_lines", func() -> void:
		var sim = _harness(5)
		var a = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var b = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
		var c = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 5, 0))
		var d = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 5, 0))
		var e = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 10, 0))
		var f = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 10, 0))
		var ab = sim.graph.add_edge(
			a.node_id,
			b.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(4, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var cd = sim.graph.add_edge(
			c.node_id,
			d.node_id,
			_path([Vector3i(0, 5, 0), Vector3i(4, 5, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var ef = sim.graph.add_edge(
			e.node_id,
			f.node_id,
			_path([Vector3i(0, 10, 0), Vector3i(4, 10, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		_runner.assert_eq(_power_line_ids(sim).size(), 3, "PLD1 three independent power lines")
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": ab.edge_id,
			"cell": Vector3i(2, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted.ok, "PLD1 delete A-B")
		_runner.assert_false(sim.graph.has_edge(ab.edge_id), "PLD1 A-B removed")
		_runner.assert_true(sim.graph.has_edge(cd.edge_id), "PLD1 C-D kept")
		_runner.assert_true(sim.graph.has_edge(ef.edge_id), "PLD1 E-F kept")
		_runner.assert_eq(_power_line_ids(sim).size(), 2, "PLD1 two power lines remain")
	)

	_runner.run_case("deleting_one_power_line_keeps_others_in_shared_wire_network", func() -> void:
		var sim = _harness(8)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var hub = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var sink_a = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 4, 0))
		var sink_b = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(8, 0, 0))
		var sink_c = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, -4, 0))
		var trunk = sim.graph.add_edge(
			gen.node_id,
			hub.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
		)
		var pl_a = sim.graph.add_edge(
			hub.node_id,
			sink_a.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(3, 4, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var pl_b = sim.graph.add_edge(
			hub.node_id,
			sink_b.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(8, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var pl_c = sim.graph.add_edge(
			hub.node_id,
			sink_c.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(3, -4, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": pl_a.edge_id,
			"cell": Vector3i(3, 2, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted.ok, "PLD2 delete hub-A")
		_runner.assert_false(sim.graph.has_edge(pl_a.edge_id), "PLD2 selected power line gone")
		_runner.assert_true(sim.graph.has_edge(pl_b.edge_id), "PLD2 hub-B power line kept")
		_runner.assert_true(sim.graph.has_edge(pl_c.edge_id), "PLD2 hub-C power line kept")
		_runner.assert_true(sim.graph.has_edge(trunk.edge_id), "PLD2 shared ordinary trunk kept")
	)

	_runner.run_case("deleting_one_power_line_does_not_remove_series_power_line", func() -> void:
		var sim = _harness(6)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var t1 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var t2 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(6, 0, 0))
		var t3 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(9, 0, 0))
		var sink_far = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(12, 0, 0))
		var sink_local = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 3, 0))
		var lead = sim.graph.add_edge(
			gen.node_id,
			t1.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
		)
		var local = sim.graph.add_edge(
			t1.node_id,
			sink_local.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0), Vector3i(3, 3, 0)]),
		)
		var pl_ab = sim.graph.add_edge(
			t1.node_id,
			t2.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(6, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var pl_bc = sim.graph.add_edge(
			t2.node_id,
			t3.node_id,
			_path([Vector3i(6, 0, 0), Vector3i(9, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var tail = sim.graph.add_edge(
			t3.node_id,
			sink_far.node_id,
			_path([Vector3i(9, 0, 0), Vector3i(10, 0, 0), Vector3i(11, 0, 0), Vector3i(12, 0, 0)]),
		)
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": pl_ab.edge_id,
			"cell": Vector3i(4, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted.ok, "PLD3 delete first hop")
		_runner.assert_false(sim.graph.has_edge(pl_ab.edge_id), "PLD3 first power line gone")
		_runner.assert_true(sim.graph.has_edge(pl_bc.edge_id), "PLD3 second power line kept")
		_runner.assert_true(sim.graph.has_edge(lead.edge_id), "PLD3 generator-side wire kept")
		_runner.assert_true(sim.graph.has_edge(local.edge_id), "PLD3 local ordinary wire kept")
		_runner.assert_false(sim.graph.has_edge(tail.edge_id), "PLD3 far ordinary wire pruned")
	)

	_runner.run_case("unsplit_power_line_delete_clears_visual_binding", func() -> void:
		var sim = _harness_bound(2)
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var placed = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		_runner.assert_true(placed.ok, "PLV1 placed")
		_bind_power_line_stub(sim, placed.edge_id, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": placed.edge_id,
			"cell": Vector3i(0, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted.ok, "PLV1 deleted")
		_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV1 no power-line edges")
		_runner.assert_eq(_power_line_binding_ids(sim).size(), 0, "PLV1 no leftover power-line visuals")
		var again = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		_runner.assert_true(again.ok, "PLV1 reconnect")
		_runner.assert_eq(_power_line_ids(sim).size(), 1, "PLV1 exactly one power line after reconnect")
		sim.placement.refresh_edge_visuals_for_tests(_power_line_ids(sim))
		_runner.assert_eq(_power_line_binding_ids(sim).size(), 1, "PLV1 exactly one visual after reconnect")
	)

	_runner.run_case("junction_split_power_line_segments_delete_together", func() -> void:
		var sim = _harness_bound(3)
		var a = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(0, 0, 0))
		var j1 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var j2 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(6, 0, 0))
		var b = sim.graph.add_node(GraphNodeKind.Kind.POWER_LINE_TOWER, Vector3i(9, 0, 0))
		var first = sim.graph.add_edge(
			a.node_id,
			j1.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(3, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var second = sim.graph.add_edge(
			j1.node_id,
			j2.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(6, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var third = sim.graph.add_edge(
			j2.node_id,
			b.node_id,
			_path([Vector3i(6, 0, 0), Vector3i(9, 0, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		var connection_id: int = sim.graph.get_edge(first.edge_id).get_connection_id()
		sim.graph.get_edge(second.edge_id).set_connection_id(connection_id)
		sim.graph.get_edge(third.edge_id).set_connection_id(connection_id)
		_bind_power_line_stub(sim, first.edge_id, Vector3i(0, 0, 0), Vector3i(3, 0, 0))
		_bind_power_line_stub(sim, second.edge_id, Vector3i(3, 0, 0), Vector3i(6, 0, 0))
		_bind_power_line_stub(sim, third.edge_id, Vector3i(6, 0, 0), Vector3i(9, 0, 0))
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": second.edge_id,
			"cell": Vector3i(3, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted.ok, "PLV2 delete middle split segment")
		_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV2 all split segments removed")
		_runner.assert_eq(_power_line_binding_ids(sim).size(), 0, "PLV2 all split visuals removed")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), 4, "PLV2 refunds one connection not three")
	)

	_runner.run_case("power_line_on_wire_junction_delete_keeps_ordinary_branches", func() -> void:
		var sim = _harness_bound(4)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		var branch_sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 3, 0))
		var trunk = sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
				Vector3i(5, 0, 0),
				Vector3i(6, 0, 0),
			]),
		)
		var placed = _place_power_line(sim, Vector3i(3, 0, 0), Vector3i(3, 4, 0))
		_runner.assert_true(placed.ok, "PLV3 attach power line onto wire interior")
		var tower = sim.graph.get_node_at_cell(Vector3i(3, 0, 0))
		var branch = sim.graph.add_edge(
			tower.get_id(),
			branch_sink.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(3, 1, 0), Vector3i(3, 2, 0), Vector3i(3, 3, 0)]),
		)
		_runner.assert_true(branch.ok, "PLV3 ordinary branch on the junction")
		_bind_power_line_stub(sim, placed.edge_id, Vector3i(3, 0, 0), Vector3i(3, 4, 0))
		var misbound_id: int = trunk.edge_id
		if not sim.graph.has_edge(misbound_id):
			misbound_id = _first_standard_edge_id(sim)
		sim.binding.bind_edge_direct_connector(misbound_id, {
			"kind": "power_line",
			"from": Vector3i(3, 0, 0),
			"to": Vector3i(3, 4, 0),
		})
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": placed.edge_id,
			"cell": Vector3i(3, 4, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted.ok, "PLV3 delete power line")
		_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV3 power line gone")
		_runner.assert_eq(_power_line_binding_ids(sim).size(), 0, "PLV3 leftover power-line visual gone")
		_runner.assert_true(sim.graph.is_reachable(gen.node_id, sink.node_id), "PLV3 trunk still reaches sink")
		_runner.assert_true(sim.graph.has_edge(branch.edge_id), "PLV3 ordinary branch kept")
	)

	_runner.run_case("delete_either_power_line_endpoint_removes_connection", func() -> void:
		var sim = _harness_bound(3)
		sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(5, 0, 0))
		var placed = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(5, 0, 0))
		_bind_power_line_stub(sim, placed.edge_id, Vector3i(0, 0, 0), Vector3i(5, 0, 0))
		var from_delete = sim.placement.delete_connection_selection({
			"edge_id": placed.edge_id,
			"cell": Vector3i(0, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(from_delete.ok, "PLV4 start pole delete")
		_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV4 start pole removes connection")
		var placed_b = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(5, 0, 0))
		_bind_power_line_stub(sim, placed_b.edge_id, Vector3i(0, 0, 0), Vector3i(5, 0, 0))
		var to_delete = sim.placement.delete_connection_selection({
			"edge_id": placed_b.edge_id,
			"cell": Vector3i(5, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(to_delete.ok, "PLV4 end pole delete")
		_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV4 end pole removes connection")
		_runner.assert_eq(_power_line_binding_ids(sim).size(), 0, "PLV4 no leftover visual")
	)

	_runner.run_case("deleting_attached_wire_does_not_remove_power_line", func() -> void:
		var sim = _harness_bound(3)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var extra = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 3, 0))
		sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
		)
		var placed = _place_power_line(sim, Vector3i(2, 0, 0), Vector3i(2, 4, 0))
		_runner.assert_true(placed.ok, "PLV5 power line on wire")
		var tower = sim.graph.get_node_at_cell(Vector3i(2, 0, 0))
		var branch = sim.graph.add_edge(
			tower.get_id(),
			extra.node_id,
			_path([Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0), Vector3i(2, 3, 0)]),
		)
		_bind_power_line_stub(sim, placed.edge_id, Vector3i(2, 0, 0), Vector3i(2, 4, 0))
		var deleted_wire = sim.placement.delete_connection_selection({
			"edge_id": branch.edge_id,
			"cell": Vector3i(2, 1, 0),
			"selection_mode": "interior_cell",
		})
		_runner.assert_true(deleted_wire.ok, "PLV5 attached wire deleted first")
		_runner.assert_true(sim.graph.has_edge(placed.edge_id), "PLV5 power line kept after wire delete")
		_runner.assert_eq(_power_line_ids(sim).size(), 1, "PLV5 unrelated power line survives")
		var deleted_line = sim.placement.delete_connection_selection({
			"edge_id": placed.edge_id,
			"cell": Vector3i(2, 4, 0),
			"selection_mode": "segment",
		})
		_runner.assert_true(deleted_line.ok, "PLV5 power line delete after wire")
		_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV5 power line gone")
		_runner.assert_eq(_power_line_binding_ids(sim).size(), 0, "PLV5 visual gone")
	)

	_runner.run_case("deleting_power_line_while_packets_load_travel_unload", func() -> void:
		for phase_name in ["loading", "travelling", "unloading"]:
			var sim = _routing_harness(3)
			var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
			var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
			sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
			sim.generator_system.on_generator_registered(gen.node_id, 1)
			var placed = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
			_runner.assert_true(placed.ok, "PLV6 %s place" % phase_name)
			_bind_power_line_stub(sim, placed.edge_id, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
			var request_id := _make_request(sim, sink.node_id, 1)
			sim.dispatcher.advance(sim.dispatcher.dispatch_interval)
			_tick(sim, ProductionTimingConfig.duration_for_tier(1) + 0.05)
			var packet = sim.packet_system.get_packet_for_request(request_id)
			_runner.assert_true(packet != null, "PLV6 %s packet spawned" % phase_name)
			if phase_name == "travelling":
				_tick(sim, 1.05)
			elif phase_name == "unloading":
				_tick(sim, 8.0)
			packet = sim.packet_system.get_packet_for_request(request_id)
			var deleted = sim.placement.delete_connection_selection({
				"edge_id": placed.edge_id,
				"cell": Vector3i(0, 0, 0),
				"selection_mode": "segment",
			})
			_runner.assert_true(deleted.ok, "PLV6 %s delete" % phase_name)
			sim.packet_system.on_topology_changed()
			_runner.assert_eq(_power_line_ids(sim).size(), 0, "PLV6 %s edge gone" % phase_name)
			_runner.assert_eq(_power_line_binding_ids(sim).size(), 0, "PLV6 %s visual gone" % phase_name)
			_runner.assert_true(
				sim.packet_system.get_packet_for_request(request_id) == null,
				"PLV6 %s packet cleaned" % phase_name,
			)
			_runner.assert_true(
				sim.packet_system.get_edge_occupancy(placed.edge_id) == null,
				"PLV6 %s occupancy cleaned" % phase_name,
			)
	)

	_runner.run_case("deleting_junction_wire_does_not_remove_unrelated_power_line", func() -> void:
		var sim = _harness_bound(3)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var hub = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		var far = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(3, 4, 0))
		var lead = sim.graph.add_edge(
			gen.node_id,
			hub.node_id,
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)]),
		)
		var tail = sim.graph.add_edge(
			hub.node_id,
			sink.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
		)
		var placed = sim.graph.add_edge(
			hub.node_id,
			far.node_id,
			_path([Vector3i(3, 0, 0), Vector3i(3, 4, 0)]),
			GridGraphEdge.WireType.POWER_LINE,
		)
		_bind_power_line_stub(sim, placed.edge_id, Vector3i(3, 0, 0), Vector3i(3, 4, 0))
		var deleted = sim.placement.delete_connection_selection({
			"edge_id": tail.edge_id,
			"cell": Vector3i(4, 0, 0),
			"selection_mode": "interior_cell",
		})
		_runner.assert_true(deleted.ok, "PLV7 ordinary wire deleted")
		_runner.assert_true(sim.graph.has_edge(placed.edge_id), "PLV7 unrelated power line kept")
		_runner.assert_eq(_power_line_ids(sim).size(), 1, "PLV7 power line still present")
		_runner.assert_true(sim.graph.has_edge(lead.edge_id), "PLV7 generator lead kept")
	)


func _power_line_ids(sim) -> Array[int]:
	var ids: Array[int] = []
	for edge_id in sim.graph.get_all_edge_ids():
		var edge = sim.graph.get_edge(edge_id)
		if edge != null and edge.get_wire_type() == GridGraphEdge.WireType.POWER_LINE:
			ids.append(edge_id)
	return ids


func _power_line_binding_ids(sim) -> Array[int]:
	var ids: Array[int] = []
	if sim.binding == null:
		return ids
	for edge_id in sim.binding.get_bound_edge_ids():
		var connector = sim.binding.get_edge_direct_connector(edge_id)
		if connector is Dictionary and String(connector.get("kind", "")) == "power_line":
			ids.append(int(edge_id))
		elif connector != null and not (connector is Dictionary) and String(connector.name).begins_with("PowerLine_"):
			ids.append(int(edge_id))
	return ids


func _bind_power_line_stub(sim, edge_id: int, from_cell: Vector3i, to_cell: Vector3i) -> void:
	if sim.binding == null:
		return
	sim.binding.bind_edge_direct_connector(edge_id, {
		"kind": "power_line",
		"from": from_cell,
		"to": to_cell,
	})
	sim.binding.bind_edge_wires(edge_id, [])


func _first_standard_edge_id(sim) -> int:
	for edge_id in sim.graph.get_all_edge_ids():
		var edge = sim.graph.get_edge(edge_id)
		if edge != null and edge.get_wire_type() != GridGraphEdge.WireType.POWER_LINE:
			return int(edge_id)
	return -1


func _place_power_line(sim, from_cell: Vector3i, to_cell: Vector3i):
	var draft = sim.placement.begin_power_line_draft(from_cell)
	return sim.placement.commit_power_line_draft(draft, to_cell)


func _find_route(sim, request_id: int, sink_id: int, tier: int) -> Dictionary:
	var finder = RouteFinder.new()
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


func _make_request(sim, sink_id: int, tier: int = 1) -> int:
	return SimTestFactory.make_request(sim, sink_id, tier)


func _tick(sim, seconds: float) -> void:
	sim.sinks.advance(seconds)
	sim.dispatcher.advance(seconds)
	sim.generator_system.advance(seconds)
	sim.transformer_system.advance(seconds)
	sim.packet_system.advance(seconds)


func _deliver_request(sim, request_id: int, max_seconds: float = 30.0) -> bool:
	var elapsed: float = 0.0
	while elapsed < max_seconds:
		_tick(sim, 1.0 / 60.0)
		elapsed += 1.0 / 60.0
		var request = sim.sinks.get_request(request_id)
		if request != null and request.state == DemandRequestState.State.DELIVERED:
			return true
		if request != null and request.state in [
			DemandRequestState.State.FAILED,
			DemandRequestState.State.CANCELLED,
		]:
			return false
	return false


func _run_power_line_chain_tests() -> void:
	_runner.run_case("power_line_connects_directly_to_power_line", func() -> void:
		var sim = _routing_harness(6)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(9, 0, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		sim.generator_system.on_generator_registered(gen.node_id, 1)

		var first = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0))
		_runner.assert_true(first.ok, "PLC1 gen to tower A")
		var tower_a = sim.graph.get_node_at_cell(Vector3i(3, 0, 0))
		_runner.assert_not_null(tower_a, "PLC1 tower A exists")
		_runner.assert_eq(tower_a.get_kind(), GraphNodeKind.Kind.POWER_LINE_TOWER, "PLC1 tower A kind")

		var mid_draft = sim.placement.begin_power_line_draft(Vector3i(3, 0, 0))
		_runner.assert_true(mid_draft.is_active, "PLC1 used tower can start a new power line")
		var mid_preview = sim.placement.preview_power_line_commit(mid_draft, Vector3i(6, 0, 0))
		_runner.assert_true(mid_preview.ok, "PLC1 preview of direct tower-to-tower connection")
		_runner.assert_true(
			bool(sim.placement.get_power_line_preview_state(mid_draft, Vector3i(6, 0, 0)).get("valid", false)),
			"PLC1 preview state marks the connection valid",
		)
		var second = sim.placement.commit_power_line_draft(mid_draft, Vector3i(6, 0, 0))
		_runner.assert_true(second.ok, "PLC1 tower A connects directly to tower B")
		var tower_b = sim.graph.get_node_at_cell(Vector3i(6, 0, 0))
		_runner.assert_not_null(tower_b, "PLC1 tower B exists")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 2, "PLC1 two power-line edges")
		var mid_edge = sim.graph.get_edge(second.edge_id)
		_runner.assert_eq(mid_edge.get_from_node_id(), tower_a.get_id(), "PLC1 A is from")
		_runner.assert_eq(mid_edge.get_to_node_id(), tower_b.get_id(), "PLC1 B is to")
		_runner.assert_eq(mid_edge.get_wire_type(), GridGraphEdge.WireType.POWER_LINE, "PLC1 mid is power line")
		_runner.assert_eq(mid_edge.get_grid_path().size(), 2, "PLC1 no normal wire tiles between towers")

		var third = _place_power_line(sim, Vector3i(6, 0, 0), Vector3i(9, 0, 0))
		_runner.assert_true(third.ok, "PLC4 tower B to sink")
		var request_id := _make_request(sim, sink.node_id, 1)
		var routed: Dictionary = _find_route(sim, request_id, sink.node_id, 1)
		_runner.assert_true(bool(routed.get("ok", false)), "PLC2 RouteFinder uses tower-to-tower edge")
		_runner.assert_true(
			int(second.edge_id) in routed.get("edge_ids", []),
			"PLC2 route includes the direct power-line connection",
		)

		sim.dispatcher.advance(sim.dispatcher.dispatch_interval)
		_runner.assert_eq(
			sim.sinks.get_request(request_id).state,
			DemandRequestState.State.RESERVED,
			"PLC4 sink supplied through chained power lines",
		)
		_tick(sim, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_runner.assert_true(_deliver_request(sim, request_id), "PLC3 packet traverses direct connection")

		var dup = sim.placement.begin_power_line_draft(Vector3i(3, 0, 0))
		var dup_preview = sim.placement.preview_power_line_commit(dup, Vector3i(6, 0, 0))
		_runner.assert_false(dup_preview.ok, "PLC6 duplicate A→B rejected")
		sim.placement.cancel_power_line_draft(dup)

		var reverse = sim.placement.begin_power_line_draft(Vector3i(6, 0, 0))
		var reverse_preview = sim.placement.preview_power_line_commit(reverse, Vector3i(3, 0, 0))
		_runner.assert_false(reverse_preview.ok, "PLC6 reverse B→A pair rejected")
		_runner.assert_eq(reverse_preview.code, GraphOpResult.Code.DUPLICATE_EDGE, "PLC6 reverse uses duplicate-edge code")
		sim.placement.cancel_power_line_draft(reverse)

		var sink_start = sim.placement.begin_power_line_draft(Vector3i(9, 0, 0))
		_runner.assert_false(sink_start.is_active, "PLC6 sink cannot emit a power line")

		var gen_end = sim.placement.begin_power_line_draft(Vector3i(6, 0, 0))
		var gen_preview = sim.placement.preview_power_line_commit(gen_end, Vector3i(0, 0, 0))
		_runner.assert_false(gen_preview.ok, "PLC6 generator cannot receive a power line")
		sim.placement.cancel_power_line_draft(gen_end)
	)

	_runner.run_case("removing_power_line_invalidates_chain", func() -> void:
		var sim = _routing_harness(6)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(9, 0, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		_place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0))
		var mid = _place_power_line(sim, Vector3i(3, 0, 0), Vector3i(6, 0, 0))
		_place_power_line(sim, Vector3i(6, 0, 0), Vector3i(9, 0, 0))
		var request_id := _make_request(sim, sink.node_id, 1)
		_runner.assert_true(
			bool(_find_route(sim, request_id, sink.node_id, 1).get("ok", false)),
			"PLC5 route exists before deletion",
		)
		sim.placement.delete_connection_selection({
			"edge_id": mid.edge_id,
			"cell": Vector3i(3, 0, 0),
			"selection_mode": "segment",
		})
		_runner.assert_false(sim.graph.has_edge(mid.edge_id), "PLC5 middle edge removed")
		var after: Dictionary = _find_route(sim, request_id, sink.node_id, 1)
		_runner.assert_false(bool(after.get("ok", false)), "PLC5 RouteFinder drops stale power-line link")
	)

	_runner.run_case("wire_to_power_line_still_works", func() -> void:
		var sim = _routing_harness(2)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		var pl = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(4, 0, 0))
		_runner.assert_true(pl.ok, "PLC7 power line placed")
		var tower = sim.graph.get_node_at_cell(Vector3i(4, 0, 0))
		_runner.assert_not_null(tower, "PLC7 tower for wire attach")
		var wire_draft = sim.placement.begin_draft(Vector3i(4, 0, 0))
		_runner.assert_true(wire_draft.is_active, "PLC7 wire can start on tower")
		sim.placement.extend_draft(wire_draft, Vector3i(5, 0, 0))
		sim.placement.extend_draft(wire_draft, Vector3i(6, 0, 0))
		var preview = sim.placement.preview_commit(wire_draft)
		_runner.assert_true(preview.ok, "PLC7 wire-to-power-line preview ok")
		var wire = sim.graph.add_edge(
			tower.get_id(),
			sink.node_id,
			_path([Vector3i(4, 0, 0), Vector3i(5, 0, 0), Vector3i(6, 0, 0)]),
		)
		_runner.assert_true(wire.ok, "PLC7 wire-to-power-line graph edge")
		var request_id := _make_request(sim, sink.node_id, 1)
		_runner.assert_true(
			bool(_find_route(sim, request_id, sink.node_id, 1).get("ok", false)),
			"PLC7 RouteFinder still uses wire plus power line",
		)
	)

	_runner.run_case("transformer_routing_through_power_lines", func() -> void:
		var sim = _routing_harness(6)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var tx = sim.graph.add_node(GraphNodeKind.Kind.TRANSFORMER, Vector3i(5, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(8, 0, 0))
		sim.generators.register_dedicated_generator(gen.node_id, 1)
		sim.generator_system.on_generator_registered(gen.node_id, 1)
		sim.transformers.register_generic_transformer(tx.node_id, TransformerRules.Direction.STEP_UP)
		sim.transformer_system.on_transformer_registered(tx.node_id)
		_runner.assert_true(_place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0)).ok, "PLC8 gen to tower")
		_runner.assert_true(_place_power_line(sim, Vector3i(3, 0, 0), Vector3i(5, 0, 0)).ok, "PLC8 tower to transformer")
		_runner.assert_true(_place_power_line(sim, Vector3i(5, 0, 0), Vector3i(8, 0, 0)).ok, "PLC8 transformer to sink")
		var request_id := _make_request(sim, sink.node_id, 2)
		var routed: Dictionary = _find_route(sim, request_id, sink.node_id, 2)
		_runner.assert_true(bool(routed.get("ok", false)), "PLC8 transformer path through power lines")
		sim.dispatcher.advance(sim.dispatcher.dispatch_interval)
		_runner.assert_eq(
			sim.sinks.get_request(request_id).state,
			DemandRequestState.State.RESERVED,
			"PLC8 dispatcher reserves transformer-plus-power-line route",
		)
	)


func _run_power_line_on_wire_tests() -> void:
	_runner.run_case("power_line_pole_on_existing_wire_route", func() -> void:
		var sim = _harness(3)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var wire = sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
			]),
		)
		_runner.assert_true(wire.ok, "PLW1 existing wire placed")
		var original_edge_id: int = wire.edge_id
		var wire_before: int = SimTestFactory.wire_length(sim)
		var lines_before: int = SimTestFactory.power_line_count(sim)

		_runner.assert_true(
			sim.placement.can_begin_power_line_at(Vector3i(2, 0, 0)),
			"PLW1 can begin on interior wire cell",
		)
		var draft = sim.placement.begin_power_line_draft(Vector3i(2, 0, 0))
		_runner.assert_true(draft.is_active, "PLW1 draft starts on wire cell")
		_runner.assert_eq(draft.start_kind, PowerLineDraft.EndpointKind.WIRE_INTERIOR, "PLW1 start is wire interior")
		var preview = sim.placement.preview_power_line_commit(draft, Vector3i(2, 3, 0))
		_runner.assert_true(preview.ok, "PLW1 preview onto empty cell")
		var commit = sim.placement.commit_power_line_draft(draft, Vector3i(2, 3, 0))
		_runner.assert_true(commit.ok, "PLW1 commit places pole on wire")

		var tower = sim.graph.get_node_at_cell(Vector3i(2, 0, 0))
		_runner.assert_not_null(tower, "PLW1 pole occupies the wire cell")
		_runner.assert_eq(tower.get_kind(), GraphNodeKind.Kind.POWER_LINE_TOWER, "PLW1 occupant is a power-line tower")
		_runner.assert_eq(
			sim.graph.find_interior_wire_cell_edge_id(Vector3i(2, 0, 0)),
			GridGraph.NOT_FOUND_ID,
			"PLW1 split cell is no longer a wire interior",
		)
		_runner.assert_true(
			sim.graph.is_reachable(gen.node_id, sink.node_id),
			"PLW1 original wire still reaches sink through the pole",
		)
		_runner.assert_true(sim.graph.has_edge(original_edge_id), "PLW1 upstream wire segment kept")
		_runner.assert_eq(sim.graph.get_edge(original_edge_id).get_to_node_id(), tower.get_id(), "PLW1 upstream ends at pole")
		_runner.assert_eq(SimTestFactory.wire_length(sim), wire_before, "PLW1 does not consume or refund wire")
		_runner.assert_eq(SimTestFactory.power_line_count(sim), lines_before - 1, "PLW1 consumes one power line")

		var empty_tower = sim.graph.get_node_at_cell(Vector3i(2, 3, 0))
		_runner.assert_not_null(empty_tower, "PLW1 far endpoint tower exists")
		_runner.assert_eq(
			empty_tower.get_kind(),
			GraphNodeKind.Kind.POWER_LINE_TOWER,
			"PLW1 far endpoint is a tower",
		)
		var pl_edge = sim.graph.get_edge(commit.edge_id)
		_runner.assert_eq(pl_edge.get_wire_type(), GridGraphEdge.WireType.POWER_LINE, "PLW1 new edge is a power line")
		_runner.assert_eq(pl_edge.get_from_node_id(), tower.get_id(), "PLW1 power line starts at converted pole")
	)

	_runner.run_case("power_line_on_wire_rejects_cycle_and_buildings", func() -> void:
		var sim = _harness(3)
		var a = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var b = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(4, 0, 0))
		sim.graph.add_edge(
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
		var cycle_draft = sim.placement.begin_power_line_draft(Vector3i(2, 0, 0))
		var cycle_preview = sim.placement.preview_power_line_commit(cycle_draft, Vector3i(0, 0, 0))
		_runner.assert_true(cycle_preview.ok, "PLW2 back-edge onto upstream is allowed")
		sim.placement.cancel_power_line_draft(cycle_draft)

		var building_sim = _harness(2)
		building_sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		building_sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(2, 0, 0))
		var occupied = building_sim.placement.begin_power_line_draft(Vector3i(2, 0, 0))
		_runner.assert_false(occupied.is_active, "PLW2 sink cell cannot host a new pole")

		var gen_start = building_sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		_runner.assert_true(gen_start.is_active, "PLW2 generator still starts a power line as a node")
		building_sim.placement.cancel_power_line_draft(gen_start)
	)

	_runner.run_case("power_line_on_wire_then_tower_to_tower_still_works", func() -> void:
		var sim = _harness(4)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(6, 0, 0))
		sim.graph.add_edge(
			gen.node_id,
			sink.node_id,
			_path([
				Vector3i(0, 0, 0),
				Vector3i(1, 0, 0),
				Vector3i(2, 0, 0),
				Vector3i(3, 0, 0),
				Vector3i(4, 0, 0),
				Vector3i(5, 0, 0),
				Vector3i(6, 0, 0),
			]),
		)
		var first = _place_power_line(sim, Vector3i(2, 0, 0), Vector3i(2, 3, 0))
		_runner.assert_true(first.ok, "PLW3 convert first wire cell")
		var second = _place_power_line(sim, Vector3i(2, 3, 0), Vector3i(5, 3, 0))
		_runner.assert_true(second.ok, "PLW3 tower-to-tower still works")
		var tower_a = sim.graph.get_node_at_cell(Vector3i(2, 3, 0))
		var tower_b = sim.graph.get_node_at_cell(Vector3i(5, 3, 0))
		_runner.assert_eq(tower_a.get_kind(), GraphNodeKind.Kind.POWER_LINE_TOWER, "PLW3 A is tower")
		_runner.assert_eq(tower_b.get_kind(), GraphNodeKind.Kind.POWER_LINE_TOWER, "PLW3 B is tower")
		var hop = sim.graph.get_edge(second.edge_id)
		_runner.assert_eq(hop.get_from_node_id(), tower_a.get_id(), "PLW3 hop from A")
		_runner.assert_eq(hop.get_to_node_id(), tower_b.get_id(), "PLW3 hop to B")
		_runner.assert_eq(hop.get_wire_type(), GridGraphEdge.WireType.POWER_LINE, "PLW3 hop is power line")
	)


func _ids_are_unique(values: Array) -> bool:
	var seen: Dictionary = {}
	for value in values:
		if seen.has(value):
			return false
		seen[value] = true
	return true


func _run_power_line_cycle_tests() -> void:
	_runner.run_case("power_line_unordered_pair_rejects_reverse", func() -> void:
		var sim = _harness(4)
		sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 3, 0))

		var first = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0))
		_runner.assert_true(first.ok, "PLC-P1 A→B succeeds")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 1, "PLC-P1 one edge after A→B")

		var dup = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var dup_preview = sim.placement.preview_power_line_commit(dup, Vector3i(3, 0, 0))
		_runner.assert_false(dup_preview.ok, "PLC-P1 second A→B fails")
		_runner.assert_eq(dup_preview.code, GraphOpResult.Code.DUPLICATE_EDGE, "PLC-P1 duplicate uses DUPLICATE_EDGE")
		sim.placement.cancel_power_line_draft(dup)

		var reverse = sim.placement.begin_power_line_draft(Vector3i(3, 0, 0))
		var reverse_preview = sim.placement.preview_power_line_commit(reverse, Vector3i(0, 0, 0))
		_runner.assert_false(reverse_preview.ok, "PLC-P1 B→A after A→B fails")
		_runner.assert_eq(reverse_preview.code, GraphOpResult.Code.DUPLICATE_EDGE, "PLC-P1 reverse uses DUPLICATE_EDGE")
		sim.placement.cancel_power_line_draft(reverse)

		var star = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(0, 3, 0))
		_runner.assert_true(star.ok, "PLC-P1 A→C still allowed")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 2, "PLC-P1 two edges A→B and A→C")
	)

	_runner.run_case("power_line_triangle_cycle_allowed", func() -> void:
		var sim = _harness(4)
		var p1 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 0, 0))
		var p2 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(3, 0, 0))
		var p3 = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(0, 3, 0))

		var first = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0))
		_runner.assert_true(first.ok, "PLC-C1 P1-P2 allowed")
		var second = _place_power_line(sim, Vector3i(3, 0, 0), Vector3i(0, 3, 0))
		_runner.assert_true(second.ok, "PLC-C1 P2-P3 allowed")
		var third = _place_power_line(sim, Vector3i(0, 3, 0), Vector3i(0, 0, 0))
		_runner.assert_true(third.ok, "PLC-C1 P3-P1 triangle close allowed")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 3, "PLC-C1 three power-line edges")
		_runner.assert_true(sim.graph.has_node(p1.node_id), "PLC-C1 P1 kept")
		_runner.assert_true(sim.graph.has_node(p2.node_id), "PLC-C1 P2 kept")
		_runner.assert_true(sim.graph.has_node(p3.node_id), "PLC-C1 P3 kept")
	)

	_runner.run_case("power_line_larger_loop_and_duplicate_still_rejected", func() -> void:
		var sim = _harness(6)
		var a = _place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0))
		var b = _place_power_line(sim, Vector3i(3, 0, 0), Vector3i(3, 3, 0))
		var c = _place_power_line(sim, Vector3i(3, 3, 0), Vector3i(0, 3, 0))
		var d = _place_power_line(sim, Vector3i(0, 3, 0), Vector3i(0, 0, 0))
		_runner.assert_true(a.ok and b.ok and c.ok and d.ok, "PLC-C2 four-pole loop commits")
		_runner.assert_eq(sim.graph.get_all_edge_ids().size(), 4, "PLC-C2 four power-line edges")

		var dup = sim.placement.begin_power_line_draft(Vector3i(0, 0, 0))
		var dup_preview = sim.placement.preview_power_line_commit(dup, Vector3i(3, 0, 0))
		_runner.assert_false(dup_preview.ok, "PLC-C2 duplicate P1-P2 still rejected")
		sim.placement.cancel_power_line_draft(dup)
	)

	_runner.run_case("cyclic_normal_wire_network_still_routes", func() -> void:
		var sim = _routing_harness(0)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(4, 0, 0))
		var junction_a = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 0, 0))
		var junction_b = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(2, 3, 0))
		var junction_c = sim.graph.add_node(GraphNodeKind.Kind.JUNCTION, Vector3i(5, 3, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		sim.generator_system.on_generator_registered(gen.node_id, 1)

		_runner.assert_true(sim.graph.add_edge(gen.node_id, junction_a.node_id, _path([
			Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0),
		])).ok, "PLC-C3 trunk G-A")
		_runner.assert_true(sim.graph.add_edge(junction_a.node_id, sink.node_id, _path([
			Vector3i(2, 0, 0), Vector3i(3, 0, 0), Vector3i(4, 0, 0),
		])).ok, "PLC-C3 trunk A-S")
		_runner.assert_true(sim.graph.add_edge(junction_a.node_id, junction_b.node_id, _path([
			Vector3i(2, 0, 0), Vector3i(2, 1, 0), Vector3i(2, 2, 0), Vector3i(2, 3, 0),
		])).ok, "PLC-C3 cycle A-B")
		_runner.assert_true(sim.graph.add_edge(junction_b.node_id, junction_c.node_id, _path([
			Vector3i(2, 3, 0), Vector3i(3, 3, 0), Vector3i(4, 3, 0), Vector3i(5, 3, 0),
		])).ok, "PLC-C3 cycle B-C")
		_runner.assert_true(sim.graph.add_edge(junction_c.node_id, junction_a.node_id, _path([
			Vector3i(5, 3, 0), Vector3i(5, 2, 0), Vector3i(5, 1, 0), Vector3i(5, 0, 0),
			Vector3i(5, -1, 0), Vector3i(5, -2, 0), Vector3i(5, -3, 0),
			Vector3i(4, -3, 0), Vector3i(3, -3, 0), Vector3i(2, -3, 0),
			Vector3i(2, -2, 0), Vector3i(2, -1, 0), Vector3i(2, 0, 0),
		])).ok, "PLC-C3 cycle C-A closes loop")

		var request_id := _make_request(sim, sink.node_id, 1)
		var routed: Dictionary = _find_route(sim, request_id, sink.node_id, 1)
		_runner.assert_true(bool(routed.get("ok", false)), "PLC-C3 cyclic wire route terminates")
		_runner.assert_true(_ids_are_unique(routed.get("edge_ids", [])), "PLC-C3 wire route has no repeated edges")
		sim.dispatcher.advance(sim.dispatcher.dispatch_interval)
		_tick(sim, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_runner.assert_true(_deliver_request(sim, request_id), "PLC-C3 packet delivers on cyclic wires")
	)

	_runner.run_case("packet_traverses_cyclic_power_line_graph", func() -> void:
		var sim = _routing_harness(8)
		var gen = sim.graph.add_node(GraphNodeKind.Kind.GENERATOR, Vector3i(0, 0, 0))
		var sink = sim.graph.add_node(GraphNodeKind.Kind.SINK, Vector3i(9, 0, 0))
		sim.generators.register_generator(gen.node_id, EnergyTier.all_tiers())
		sim.generator_system.on_generator_registered(gen.node_id, 1)

		_runner.assert_true(_place_power_line(sim, Vector3i(0, 0, 0), Vector3i(3, 0, 0)).ok, "PLC-C4 gen to A")
		_runner.assert_true(_place_power_line(sim, Vector3i(3, 0, 0), Vector3i(6, 0, 0)).ok, "PLC-C4 A to B")
		_runner.assert_true(_place_power_line(sim, Vector3i(6, 0, 0), Vector3i(9, 0, 0)).ok, "PLC-C4 B to sink")
		_runner.assert_true(_place_power_line(sim, Vector3i(6, 0, 0), Vector3i(3, 3, 0)).ok, "PLC-C4 B to C")
		_runner.assert_true(_place_power_line(sim, Vector3i(3, 3, 0), Vector3i(3, 0, 0)).ok, "PLC-C4 C to A closes cycle")

		var request_id := _make_request(sim, sink.node_id, 1)
		var routed: Dictionary = _find_route(sim, request_id, sink.node_id, 1)
		_runner.assert_true(bool(routed.get("ok", false)), "PLC-C4 route through cyclic power lines terminates")
		_runner.assert_true(_ids_are_unique(routed.get("edge_ids", [])), "PLC-C4 route has no repeated edges")
		_runner.assert_true(_ids_are_unique(routed.get("node_ids", [])), "PLC-C4 route has no repeated nodes")

		sim.dispatcher.advance(sim.dispatcher.dispatch_interval)
		_tick(sim, ProductionTimingConfig.duration_for_tier(1) + 0.1)
		_runner.assert_true(_deliver_request(sim, request_id, 45.0), "PLC-C4 packet delivers without circulating forever")
		_runner.assert_eq(
			sim.sinks.get_request(request_id).state,
			DemandRequestState.State.DELIVERED,
			"PLC-C4 request delivered",
		)
		_runner.assert_eq(sim.packet_system.get_packet_for_request(request_id), null, "PLC-C4 packet exited")
	)
