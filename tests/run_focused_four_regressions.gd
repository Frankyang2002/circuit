extends SceneTree

const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const PATIENCE_SUITE := preload("res://tests/sim/test_sink_patience_visual.gd")
const WIRE_RESET_SUITE := preload("res://tests/sim/test_wire_reset_visual.gd")
const MAIN_MENU_SUITE := preload("res://tests/sim/test_main_menu.gd")
const CAMPAIGN_10_12_SUITE := preload("res://tests/sim/test_campaign_levels_10_12.gd")
const CAMPAIGN_1_SUITE := preload("res://tests/sim/test_campaign_levels.gd")
const CAMPAIGN_4_6_SUITE := preload("res://tests/sim/test_campaign_levels_4_6.gd")
const CAMPAIGN_7_9_SUITE := preload("res://tests/sim/test_campaign_levels_7_9.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	RunTestContext.scene_tree = self
	var total_failures := 0
	var suites: Array[Dictionary] = [
		{"suite": PATIENCE_SUITE, "label": "sink_patience_visual"},
		{"suite": WIRE_RESET_SUITE, "label": "wire_reset_visual"},
		{"suite": MAIN_MENU_SUITE, "label": "main_menu"},
		{"suite": CAMPAIGN_10_12_SUITE, "label": "campaign_levels_10_12"},
		{"suite": CAMPAIGN_1_SUITE, "label": "campaign_levels"},
		{"suite": CAMPAIGN_4_6_SUITE, "label": "campaign_levels_4_6"},
		{"suite": CAMPAIGN_7_9_SUITE, "label": "campaign_levels_7_9"},
	]
	for entry in suites:
		var result: Dictionary = entry.suite.new().run_all()
		var failures: int = int(result.get("failures", 0))
		total_failures += failures
		print(
			"[%s] completed=%s failures=%s" % [
				entry.label,
				result.get("tests_completed", 0),
				failures,
			]
		)
	print("FOCUSED_FOUR_REGRESSIONS_FAILURES=%d" % total_failures)
	quit(0 if total_failures == 0 else 1)