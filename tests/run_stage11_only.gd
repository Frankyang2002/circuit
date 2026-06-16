extends SceneTree

const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const RUN_CONFIG_SUITE := preload("res://tests/sim/test_run_config_stage11.gd")
const SINK_SPAWNING_SUITE := preload("res://tests/sim/test_sink_spawning_stage11.gd")
const RUN_STATE_SUITE := preload("res://tests/sim/test_run_state_stage11.gd")
const RUN_RESET_SUITE := preload("res://tests/sim/test_run_reset_stage11.gd")
const RUN_SERIALIZATION_SUITE := preload("res://tests/sim/test_run_serialization_stage11.gd")
const RUN_UI_SUITE := preload("res://tests/sim/test_run_ui_stage11.gd")


func _init() -> void:
	RunTestContext.scene_tree = self
	var failures := 0
	var started := 0
	var completed := 0
	for suite in [
		RUN_CONFIG_SUITE,
		SINK_SPAWNING_SUITE,
		RUN_STATE_SUITE,
		RUN_RESET_SUITE,
		RUN_SERIALIZATION_SUITE,
		RUN_UI_SUITE,
	]:
		var result: Dictionary = suite.new().run_all()
		failures += int(result.get("failures", 0))
		started += int(result.get("tests_started", 0))
		completed += int(result.get("tests_completed", 0))
	print("Stage11 only: started=%d completed=%d failures=%d" % [started, completed, failures])
	quit(1 if failures > 0 else 0)
