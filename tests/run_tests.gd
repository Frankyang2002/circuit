extends SceneTree

const RunTestContext = preload("res://tests/sim/run_test_context.gd")

const GRAPH_SUITE := preload("res://tests/sim/test_grid_graph.gd")
const PLACEMENT_SUITE := preload("res://tests/sim/test_placement_controller.gd")
const INTERACTION_SUITE := preload("res://tests/sim/test_placement_interaction.gd")
const REJECTION_SUITE := preload("res://tests/sim/test_placement_rejection.gd")
const CYCLE_VALIDATION_SUITE := preload("res://tests/sim/test_placement_cycle_validation.gd")
const GEOMETRY_SUITE := preload("res://tests/sim/test_wire_path_geometry.gd")
const BRANCH_DELETE_SUITE := preload("res://tests/sim/test_placement_branch_delete.gd")
const INVENTORY_SUITE := preload("res://tests/sim/test_placement_inventory.gd")
const ORPHAN_SUITE := preload("res://tests/sim/test_placement_orphan_prune.gd")
const DIRECT_CONNECTOR_SUITE := preload("res://tests/sim/test_placement_direct_connector.gd")
const SINK_SUITE := preload("res://tests/sim/test_sink_system.gd")
const DISPATCH_SUITE := preload("res://tests/sim/test_demand_dispatcher.gd")
const GENERATOR_SUITE := preload("res://tests/sim/test_generator_system.gd")
const PACKET_SUITE := preload("res://tests/sim/test_packet_system.gd")
const VISUAL_SUITE := preload("res://tests/sim/test_visual_layers.gd")
const MERGE_SUITE := preload("res://tests/sim/test_merge_arbitration.gd")
const CONGESTION_SUITE := preload("res://tests/sim/test_congestion_metrics.gd")
const SINK_ANIM_SUITE := preload("res://tests/sim/test_sink_delivery_animation.gd")
const TOPOLOGY_SUITE := preload("res://tests/sim/test_topology_preservation.gd")
const TRANSFORMER_ROUTING_SUITE := preload("res://tests/sim/test_transformer_routing.gd")
const TRANSFORMER_SYSTEM_SUITE := preload("res://tests/sim/test_transformer_system.gd")
const TRANSFORMER_INTEGRATION_SUITE := preload("res://tests/sim/test_transformer_integration.gd")
const PROGRESSION_CONFIG_SUITE := preload("res://tests/sim/test_progression_config.gd")
const PROGRESSION_SYSTEM_SUITE := preload("res://tests/sim/test_progression_system.gd")
const PROGRESSION_PAUSE_SUITE := preload("res://tests/sim/test_progression_pause.gd")
const PROGRESSION_BAR_MATH_SUITE := preload("res://tests/sim/test_progression_bar_math.gd")
const PROGRESSION_INTEGRATION_SUITE := preload("res://tests/sim/test_progression_integration.gd")
const UPGRADE_STAGE10_SUITE := preload("res://tests/sim/test_upgrade_stage10.gd")
const STARTUP_STAGE10_SUITE := preload("res://tests/sim/test_startup_stage10.gd")
const RUN_CONFIG_STAGE11_SUITE := preload("res://tests/sim/test_run_config_stage11.gd")
const SINK_SPAWNING_STAGE11_SUITE := preload("res://tests/sim/test_sink_spawning_stage11.gd")
const RUN_STATE_STAGE11_SUITE := preload("res://tests/sim/test_run_state_stage11.gd")
const RUN_RESET_STAGE11_SUITE := preload("res://tests/sim/test_run_reset_stage11.gd")
const RUN_SERIALIZATION_STAGE11_SUITE := preload("res://tests/sim/test_run_serialization_stage11.gd")
const RUN_UI_STAGE11_SUITE := preload("res://tests/sim/test_run_ui_stage11.gd")
const SINK_ACCESSIBILITY_SUITE := preload("res://tests/sim/test_sink_accessibility.gd")
const WIRE_REFUND_SUITE := preload("res://tests/sim/test_wire_refund.gd")
const SINK_DEVELOPMENT_SUITE := preload("res://tests/sim/test_sink_development.gd")


func _init() -> void:
	RunTestContext.scene_tree = self
	var failures := 0
	var tests_started := 0
	var tests_completed := 0

	var graph_result := GRAPH_SUITE.new().run_all()
	failures += int(graph_result.get("failures", graph_result))
	tests_started += int(graph_result.get("tests_started", 0))
	tests_completed += int(graph_result.get("tests_completed", 0))

	var placement_result := PLACEMENT_SUITE.new().run_all()
	failures += int(placement_result.get("failures", placement_result))
	tests_started += int(placement_result.get("tests_started", 0))
	tests_completed += int(placement_result.get("tests_completed", 0))

	var interaction_result := INTERACTION_SUITE.new().run_all()
	failures += int(interaction_result.get("failures", interaction_result))
	tests_started += int(interaction_result.get("tests_started", 0))
	tests_completed += int(interaction_result.get("tests_completed", 0))

	var rejection_result := REJECTION_SUITE.new().run_all()
	failures += int(rejection_result.get("failures", rejection_result))
	tests_started += int(rejection_result.get("tests_started", 0))
	tests_completed += int(rejection_result.get("tests_completed", 0))

	var cycle_validation_result := CYCLE_VALIDATION_SUITE.new().run_all()
	failures += int(cycle_validation_result.get("failures", cycle_validation_result))
	tests_started += int(cycle_validation_result.get("tests_started", 0))
	tests_completed += int(cycle_validation_result.get("tests_completed", 0))

	var geometry_result := GEOMETRY_SUITE.new().run_all()
	failures += int(geometry_result.get("failures", geometry_result))
	tests_started += int(geometry_result.get("tests_started", 0))
	tests_completed += int(geometry_result.get("tests_completed", 0))

	var branch_delete_result := BRANCH_DELETE_SUITE.new().run_all()
	failures += int(branch_delete_result.get("failures", branch_delete_result))
	tests_started += int(branch_delete_result.get("tests_started", 0))
	tests_completed += int(branch_delete_result.get("tests_completed", 0))

	var inventory_result := INVENTORY_SUITE.new().run_all()
	failures += int(inventory_result.get("failures", inventory_result))
	tests_started += int(inventory_result.get("tests_started", 0))
	tests_completed += int(inventory_result.get("tests_completed", 0))

	var orphan_result := ORPHAN_SUITE.new().run_all()
	failures += int(orphan_result.get("failures", orphan_result))
	tests_started += int(orphan_result.get("tests_started", 0))
	tests_completed += int(orphan_result.get("tests_completed", 0))

	var direct_connector_result := DIRECT_CONNECTOR_SUITE.new().run_all()
	failures += int(direct_connector_result.get("failures", direct_connector_result))
	tests_started += int(direct_connector_result.get("tests_started", 0))
	tests_completed += int(direct_connector_result.get("tests_completed", 0))

	var sink_result := SINK_SUITE.new().run_all()
	failures += int(sink_result.get("failures", sink_result))
	tests_started += int(sink_result.get("tests_started", 0))
	tests_completed += int(sink_result.get("tests_completed", 0))

	var dispatch_result := DISPATCH_SUITE.new().run_all()
	failures += int(dispatch_result.get("failures", dispatch_result))
	tests_started += int(dispatch_result.get("tests_started", 0))
	tests_completed += int(dispatch_result.get("tests_completed", 0))

	var generator_result := GENERATOR_SUITE.new().run_all()
	failures += int(generator_result.get("failures", generator_result))
	tests_started += int(generator_result.get("tests_started", 0))
	tests_completed += int(generator_result.get("tests_completed", 0))

	var packet_result := PACKET_SUITE.new().run_all()
	failures += int(packet_result.get("failures", packet_result))
	tests_started += int(packet_result.get("tests_started", 0))
	tests_completed += int(packet_result.get("tests_completed", 0))

	var visual_result := VISUAL_SUITE.new().run_all()
	failures += int(visual_result.get("failures", visual_result))
	tests_started += int(visual_result.get("tests_started", 0))
	tests_completed += int(visual_result.get("tests_completed", 0))

	var merge_result := MERGE_SUITE.new().run_all()
	failures += int(merge_result.get("failures", merge_result))
	tests_started += int(merge_result.get("tests_started", 0))
	tests_completed += int(merge_result.get("tests_completed", 0))

	var congestion_result := CONGESTION_SUITE.new().run_all()
	failures += int(congestion_result.get("failures", congestion_result))
	tests_started += int(congestion_result.get("tests_started", 0))
	tests_completed += int(congestion_result.get("tests_completed", 0))

	var sink_anim_result := SINK_ANIM_SUITE.new().run_all()
	failures += int(sink_anim_result.get("failures", sink_anim_result))
	tests_started += int(sink_anim_result.get("tests_started", 0))
	tests_completed += int(sink_anim_result.get("tests_completed", 0))

	var topology_result := TOPOLOGY_SUITE.new().run_all()
	failures += int(topology_result.get("failures", topology_result))
	tests_started += int(topology_result.get("tests_started", 0))
	tests_completed += int(topology_result.get("tests_completed", 0))

	var transformer_routing_result := TRANSFORMER_ROUTING_SUITE.new().run_all()
	failures += int(transformer_routing_result.get("failures", transformer_routing_result))
	tests_started += int(transformer_routing_result.get("tests_started", 0))
	tests_completed += int(transformer_routing_result.get("tests_completed", 0))

	var transformer_system_result := TRANSFORMER_SYSTEM_SUITE.new().run_all()
	failures += int(transformer_system_result.get("failures", transformer_system_result))
	tests_started += int(transformer_system_result.get("tests_started", 0))
	tests_completed += int(transformer_system_result.get("tests_completed", 0))

	var transformer_integration_result := TRANSFORMER_INTEGRATION_SUITE.new().run_all()
	failures += int(transformer_integration_result.get("failures", transformer_integration_result))
	tests_started += int(transformer_integration_result.get("tests_started", 0))
	tests_completed += int(transformer_integration_result.get("tests_completed", 0))

	var progression_config_result := PROGRESSION_CONFIG_SUITE.new().run_all()
	failures += int(progression_config_result.get("failures", progression_config_result))
	tests_started += int(progression_config_result.get("tests_started", 0))
	tests_completed += int(progression_config_result.get("tests_completed", 0))

	var progression_system_result := PROGRESSION_SYSTEM_SUITE.new().run_all()
	failures += int(progression_system_result.get("failures", progression_system_result))
	tests_started += int(progression_system_result.get("tests_started", 0))
	tests_completed += int(progression_system_result.get("tests_completed", 0))

	var progression_pause_result := PROGRESSION_PAUSE_SUITE.new().run_all()
	failures += int(progression_pause_result.get("failures", progression_pause_result))
	tests_started += int(progression_pause_result.get("tests_started", 0))
	tests_completed += int(progression_pause_result.get("tests_completed", 0))

	var progression_bar_math_result := PROGRESSION_BAR_MATH_SUITE.new().run_all()
	failures += int(progression_bar_math_result.get("failures", progression_bar_math_result))
	tests_started += int(progression_bar_math_result.get("tests_started", 0))
	tests_completed += int(progression_bar_math_result.get("tests_completed", 0))

	var progression_integration_result := PROGRESSION_INTEGRATION_SUITE.new().run_all()
	failures += int(progression_integration_result.get("failures", progression_integration_result))
	tests_started += int(progression_integration_result.get("tests_started", 0))
	tests_completed += int(progression_integration_result.get("tests_completed", 0))

	var upgrade_stage10_result := UPGRADE_STAGE10_SUITE.new().run_all()
	failures += int(upgrade_stage10_result.get("failures", upgrade_stage10_result))
	tests_started += int(upgrade_stage10_result.get("tests_started", 0))
	tests_completed += int(upgrade_stage10_result.get("tests_completed", 0))

	var startup_stage10_result := STARTUP_STAGE10_SUITE.new().run_all()
	failures += int(startup_stage10_result.get("failures", startup_stage10_result))
	tests_started += int(startup_stage10_result.get("tests_started", 0))
	tests_completed += int(startup_stage10_result.get("tests_completed", 0))

	var run_config_stage11_result := RUN_CONFIG_STAGE11_SUITE.new().run_all()
	failures += int(run_config_stage11_result.get("failures", run_config_stage11_result))
	tests_started += int(run_config_stage11_result.get("tests_started", 0))
	tests_completed += int(run_config_stage11_result.get("tests_completed", 0))

	var sink_spawning_stage11_result := SINK_SPAWNING_STAGE11_SUITE.new().run_all()
	failures += int(sink_spawning_stage11_result.get("failures", sink_spawning_stage11_result))
	tests_started += int(sink_spawning_stage11_result.get("tests_started", 0))
	tests_completed += int(sink_spawning_stage11_result.get("tests_completed", 0))

	var run_state_stage11_result := RUN_STATE_STAGE11_SUITE.new().run_all()
	failures += int(run_state_stage11_result.get("failures", run_state_stage11_result))
	tests_started += int(run_state_stage11_result.get("tests_started", 0))
	tests_completed += int(run_state_stage11_result.get("tests_completed", 0))

	var run_reset_stage11_result := RUN_RESET_STAGE11_SUITE.new().run_all()
	failures += int(run_reset_stage11_result.get("failures", run_reset_stage11_result))
	tests_started += int(run_reset_stage11_result.get("tests_started", 0))
	tests_completed += int(run_reset_stage11_result.get("tests_completed", 0))

	var run_serialization_stage11_result := RUN_SERIALIZATION_STAGE11_SUITE.new().run_all()
	failures += int(run_serialization_stage11_result.get("failures", run_serialization_stage11_result))
	tests_started += int(run_serialization_stage11_result.get("tests_started", 0))
	tests_completed += int(run_serialization_stage11_result.get("tests_completed", 0))

	var run_ui_stage11_result := RUN_UI_STAGE11_SUITE.new().run_all()
	failures += int(run_ui_stage11_result.get("failures", run_ui_stage11_result))
	tests_started += int(run_ui_stage11_result.get("tests_started", 0))
	tests_completed += int(run_ui_stage11_result.get("tests_completed", 0))

	var sink_accessibility_result := SINK_ACCESSIBILITY_SUITE.new().run_all()
	failures += int(sink_accessibility_result.get("failures", sink_accessibility_result))
	tests_started += int(sink_accessibility_result.get("tests_started", 0))
	tests_completed += int(sink_accessibility_result.get("tests_completed", 0))

	var wire_refund_result := WIRE_REFUND_SUITE.new().run_all()
	failures += int(wire_refund_result.get("failures", wire_refund_result))
	tests_started += int(wire_refund_result.get("tests_started", 0))
	tests_completed += int(wire_refund_result.get("tests_completed", 0))

	var sink_development_result := SINK_DEVELOPMENT_SUITE.new().run_all()
	failures += int(sink_development_result.get("failures", sink_development_result))
	tests_started += int(sink_development_result.get("tests_started", 0))
	tests_completed += int(sink_development_result.get("tests_completed", 0))

	print(
		"Total: started=%d completed=%d failures=%d"
		% [tests_started, tests_completed, failures]
	)
	if tests_started != tests_completed:
		push_error("Test harness incomplete: started != completed")
		quit(1)
	quit(1 if failures > 0 else 0)
