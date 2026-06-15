extends SceneTree

const TEST_SUITE_SCRIPT := preload("res://sim/test_grid_graph.gd")


func _init() -> void:
	var suite = TEST_SUITE_SCRIPT.new()
	var failures: int = suite.run_all()
	print("Exit code: %d" % (1 if failures > 0 else 0))
	quit(1 if failures > 0 else 0)
