extends SceneTree

const GRAPH_SUITE := preload("res://sim/test_grid_graph.gd")
const PLACEMENT_SUITE := preload("res://sim/test_placement_controller.gd")
const INTERACTION_SUITE := preload("res://sim/test_placement_interaction.gd")
const REJECTION_SUITE := preload("res://sim/test_placement_rejection.gd")
const GEOMETRY_SUITE := preload("res://sim/test_wire_path_geometry.gd")
const BRANCH_DELETE_SUITE := preload("res://sim/test_placement_branch_delete.gd")
const INVENTORY_SUITE := preload("res://sim/test_placement_inventory.gd")
const ORPHAN_SUITE := preload("res://sim/test_placement_orphan_prune.gd")
const DIRECT_CONNECTOR_SUITE := preload("res://sim/test_placement_direct_connector.gd")


func _init() -> void:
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

	print(
		"Total: started=%d completed=%d failures=%d"
		% [tests_started, tests_completed, failures]
	)
	if tests_started != tests_completed:
		push_error("Test harness incomplete: started != completed")
		quit(1)
	quit(1 if failures > 0 else 0)
