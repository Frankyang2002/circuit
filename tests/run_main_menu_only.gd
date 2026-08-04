extends SceneTree

const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const MAIN_MENU_SUITE := preload("res://tests/sim/test_main_menu.gd")


func _init() -> void:
	RunTestContext.scene_tree = self
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	var instance = MAIN_MENU_SUITE.new()
	var result: Dictionary = instance.run_all()
	print("failures=%d" % int(result.get("failures", 0)))
	quit(1 if int(result.get("failures", 0)) > 0 else 0)
