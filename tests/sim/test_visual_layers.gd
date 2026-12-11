extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")

var _runner: TestSuiteRunner

var VisualLayers
var TierVisuals
var WireScript
var EdgeDirectConnector
var PowerSourceScript
var PowerSinkScript
var PacketVisualScript
var PowerLineTowerMarker
var LoadingIndicatorScript
var PlacementController
var GridGraph
var GraphNodeKind
var GridGraphBinding


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_layer_tests()
	_run_texture_tests()
	_run_binding_tests()
	_run_wire_layer_tests()
	_runner.summary("Visual layer tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var root_dir := ProjectSettings.globalize_path("res://")
	VisualLayers = load(root_dir.path_join("scripts/visual/visual_layers.gd"))
	TierVisuals = load(root_dir.path_join("scripts/visual/tier_visuals.gd"))
	WireScript = load(root_dir.path_join("scenes/Entities/wire/wire.gd"))
	EdgeDirectConnector = load(root_dir.path_join("scripts/sim/edge_direct_connector.gd"))
	PowerSourceScript = load(root_dir.path_join("scenes/Entities/PowerSource/power_source.gd"))
	PowerSinkScript = load(root_dir.path_join("scenes/Entities/PowerSink/power_sink.gd"))
	PacketVisualScript = load(root_dir.path_join("scenes/Entities/packet/packet_visual.gd"))
	PowerLineTowerMarker = load(root_dir.path_join("scenes/Entities/power_line/power_line_tower_marker.gd"))
	LoadingIndicatorScript = load(root_dir.path_join("scenes/ui/LoadingIndicator/loading_indicator.gd"))
	PlacementController = load(root_dir.path_join("scripts/sim/placement_controller.gd"))
	GridGraph = load(root_dir.path_join("scripts/sim/graph/grid_graph.gd"))
	GraphNodeKind = load(root_dir.path_join("scripts/sim/graph/graph_node_kind.gd"))
	GridGraphBinding = load(root_dir.path_join("scripts/sim/graph/grid_graph_binding.gd"))


func _run_layer_tests() -> void:
	_runner.run_case("visual_layers", func() -> void:
		_runner.assert_true(VisualLayers.WIRES < VisualLayers.BUILDINGS, "V1 wire below building")
		_runner.assert_true(VisualLayers.WIRE_PREVIEW < VisualLayers.BUILDINGS, "V2 preview below building")
		_runner.assert_true(VisualLayers.JUNCTIONS < VisualLayers.BUILDINGS, "V3 junction below building")
		_runner.assert_true(VisualLayers.BUILDINGS < VisualLayers.PACKETS, "V4 building below packet")
		_runner.assert_true(VisualLayers.PACKETS < VisualLayers.DEBUG_LABELS, "V5 packet below debug")
		_runner.assert_true(VisualLayers.DEBUG_LABELS < VisualLayers.OVERLAYS, "V6 debug below overlay")
		_runner.assert_true(VisualLayers.PACKETS < VisualLayers.INDICATORS, "V6b packet below indicator")
		_runner.assert_true(VisualLayers.OVERLAYS < VisualLayers.INDICATORS, "V6c overlay below indicator")
	)


func _run_texture_tests() -> void:
	_runner.run_case("tier_textures", func() -> void:
		for tier in [1, 2, 3, 4, 5]:
			_runner.assert_not_null(TierVisuals.generator_texture(tier), "V7 gen tier %d" % tier)
			_runner.assert_not_null(TierVisuals.sink_texture(tier), "V8 sink tier %d" % tier)
			_runner.assert_not_null(TierVisuals.packet_texture(tier), "V9 packet tier %d" % tier)
		_runner.assert_not_null(TierVisuals.transformer_texture(true), "V10 up transformer")
		_runner.assert_not_null(TierVisuals.transformer_texture(false), "V11 down transformer")
	)


func _run_binding_tests() -> void:
	_runner.run_case("proxy_binding", func() -> void:
		var source = PowerSourceScript.new()
		source.supply_tier = 3
		source._ready()
		_runner.assert_not_null(source.sprite.texture, "V12 source sprite ready")
		_runner.assert_eq(source.z_index, VisualLayers.BUILDINGS, "V14 source building layer")

		var sink = PowerSinkScript.new()
		sink.demand_tier = 2
		sink._ready()
		_runner.assert_not_null(sink.sprite.texture, "V13 sink sprite ready")
		_runner.assert_eq(sink.z_index, VisualLayers.BUILDINGS, "V15 sink building layer")

		source.bind_simulation_proxy(null, 1)
		_runner.assert_eq(source._generator_node_id, -1, "V16 null sim rejected")
		sink.bind_simulation_proxy(null, 2)
		_runner.assert_eq(sink._sink_node_id, -1, "V17 null sim rejected")
	)


func _run_wire_layer_tests() -> void:
	_runner.run_case("wire_layers", func() -> void:
		var wire = WireScript.new()
		wire._ready()
		_runner.assert_eq(wire.z_index, VisualLayers.WIRES, "V16 wire root layer")
		_runner.assert_false(wire.z_as_relative, "V17 wire absolute z")

		var connector = EdgeDirectConnector.new()
		connector.configure(1, Vector3i(0, 0, 0), Vector3i(1, 0, 0), func(c: Vector3i) -> Vector2:
			return Vector2(c.x * 64.0, c.y * 64.0)
		)
		_runner.assert_eq(connector.z_index, VisualLayers.WIRES, "V17 direct connector layer")

		var packet_visual = PacketVisualScript.new()
		packet_visual.configure(1, 2, 4)
		_runner.assert_eq(packet_visual.z_index, VisualLayers.PACKETS, "V18 packet visual layer")
		_runner.assert_not_null(packet_visual.sprite.texture, "V19 packet texture")

		var wire_after_branch = WireScript.new()
		wire_after_branch._ready()
		VisualLayers.apply_wire_root(wire_after_branch)
		_runner.assert_eq(wire_after_branch.z_index, VisualLayers.WIRES, "V20 branch rebind wire layer")
		_runner.assert_true(wire_after_branch.z_index < VisualLayers.BUILDINGS, "V21 wire below buildings")

		var tower = PowerLineTowerMarker.new()
		tower._ready()
		_runner.assert_eq(tower.z_index, VisualLayers.JUNCTIONS, "V22 pole stays on junction layer")
		_runner.assert_true(tower.production_indicator_anchor != null, "V22 pole has indicator")
		_runner.assert_eq(
			tower.production_indicator_anchor.z_index,
			VisualLayers.INDICATORS,
			"V22 indicator renders in front",
		)
		_runner.assert_false(
			tower.production_indicator_anchor.z_as_relative,
			"V22 indicator z is absolute",
		)
		_runner.assert_true(
			tower.z_index < tower.production_indicator_anchor.z_index,
			"V22 pole itself is not moved to the front",
		)
		_runner.assert_true(
			tower.production_indicator_anchor.has_method("show_progress"),
			"V22 pole uses shared loading indicator",
		)

		var source_indicator_host = PowerSourceScript.new()
		source_indicator_host._ready()
		_runner.assert_true(
			source_indicator_host.production_indicator_anchor.has_method("show_progress"),
			"V23 generator uses shared loading indicator",
		)
		_runner.assert_eq(
			source_indicator_host.production_indicator_anchor.z_index,
			VisualLayers.INDICATORS,
			"V23 generator indicator renders in front",
		)
		source_indicator_host.free()
		tower.free()
	)

	_runner.run_case("loading_indicator_uses_packet_symbols", func() -> void:
		var indicator = LoadingIndicatorScript.new()
		indicator.ensure_ready()
		_runner.assert_eq(indicator.z_index, VisualLayers.INDICATORS, "V24 indicator overlay layer")
		_runner.assert_false(indicator.z_as_relative, "V24 indicator z is absolute")
		_runner.assert_eq(indicator.position.y, -46.0, "V24 sits above the owner")
		for tier in [1, 2, 3, 4, 5]:
			indicator.show_progress(tier, 0.35, tier)
			_runner.assert_eq(indicator.get_packet_tier(), tier, "V24 T%d symbol selected" % tier)
			_runner.assert_true(indicator.is_progress_visible(), "V24 T%d visible while loading" % tier)
		indicator.hide_progress()
		_runner.assert_false(indicator.is_progress_visible(), "V24 hides when idle")
		indicator.free()
	)

	_runner.run_case("power_line_indicator_shows_after_proxy_bind", func() -> void:
		var tower = PowerLineTowerMarker.new()
		tower._ready()
		tower._refresh_production_indicator()
		_runner.assert_false(
			tower.production_indicator_anchor.is_progress_visible(),
			"V25 hidden before simulation bind",
		)
		var packet_system := _PowerLineProcessStub.new()
		packet_system.state_by_node[7] = {
			"stage_tiers": [2],
			"fills": [0.5],
			"energy_tier": 2,
			"progress": 0.5,
			"packet_id": 11,
		}
		tower.bind_simulation_proxy({"packet_system": packet_system}, 7)
		_runner.assert_true(
			tower.production_indicator_anchor.is_progress_visible(),
			"V25 visible after bind with LOADING state",
		)
		_runner.assert_eq(tower.production_indicator_anchor.get_packet_tier(), 2, "V25 uses packet tier")
		_runner.assert_eq(
			tower.production_indicator_anchor.get_fill().z_index,
			VisualLayers.INDICATORS,
			"V25 fill itself is on the indicator layer",
		)
		_runner.assert_false(
			tower.production_indicator_anchor.get_fill().z_as_relative,
			"V25 fill z is absolute",
		)
		packet_system.state_by_node.clear()
		tower._refresh_production_indicator()
		_runner.assert_false(
			tower.production_indicator_anchor.is_progress_visible(),
			"V25 hides when process state is idle",
		)
		tower.free()
	)


func _path(cells: Array) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for cell in cells:
		out.append(cell)
	return out


class _PowerLineProcessStub:
	var state_by_node: Dictionary = {}

	func get_power_line_process_state(node_id: int) -> Dictionary:
		return state_by_node.get(node_id, {})
