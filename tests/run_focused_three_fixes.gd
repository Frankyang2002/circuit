extends SceneTree

const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const ISLAND_PLANNER_SUITE := preload("res://tests/sim/test_island_planner_map.gd")
const UNIVERSAL_TRANSFORMER_SUITE := preload("res://tests/sim/test_universal_transformer_routing.gd")
const CAMPAIGN_10_12_SUITE := preload("res://tests/sim/test_campaign_levels_10_12.gd")
const MAIN_MENU_SUITE := preload("res://tests/sim/test_main_menu.gd")
const CAMPAIGN_1_SUITE := preload("res://tests/sim/test_campaign_levels.gd")
const CAMPAIGN_4_6_SUITE := preload("res://tests/sim/test_campaign_levels_4_6.gd")
const CAMPAIGN_7_9_SUITE := preload("res://tests/sim/test_campaign_levels_7_9.gd")


func _init() -> void:
	RunTestContext.scene_tree = self
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	var failures := 0
	var tests_started := 0
	var tests_completed := 0
	for entry in [
		{"script": ISLAND_PLANNER_SUITE, "label": "island_planner_map"},
		{"script": UNIVERSAL_TRANSFORMER_SUITE, "label": "universal_transformer_routing"},
		{"script": CAMPAIGN_10_12_SUITE, "label": "campaign_levels_10_12"},
		{"script": MAIN_MENU_SUITE, "label": "main_menu"},
		{"script": CAMPAIGN_1_SUITE, "label": "campaign_levels_1_3"},
		{"script": CAMPAIGN_4_6_SUITE, "label": "campaign_levels_4_6"},
		{"script": CAMPAIGN_7_9_SUITE, "label": "campaign_levels_7_9"},
	]:
		var suite_script: GDScript = entry.get("script")
		var instance = suite_script.new()
		var suite_result: Dictionary = instance.run_all()
		failures += int(suite_result.get("failures", 0))
		tests_started += int(suite_result.get("tests_started", 0))
		tests_completed += int(suite_result.get("tests_completed", 0))
		print(
			"%s: started=%d completed=%d failures=%d"
			% [
				String(entry.get("label", "")),
				int(suite_result.get("tests_started", 0)),
				int(suite_result.get("tests_completed", 0)),
				int(suite_result.get("failures", 0)),
			]
		)
	print("Focused total: started=%d completed=%d failures=%d" % [tests_started, tests_completed, failures])
	quit(1 if failures > 0 else 0)
