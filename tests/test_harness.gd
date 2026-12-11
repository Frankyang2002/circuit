extends RefCounted
class_name TestHarness

const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const TestSaveIsolationScript = preload("res://tests/test_save_isolation.gd")
const TestRuntimeResetScript = preload("res://tests/test_runtime_reset.gd")
const CampaignAutosaveStoreScript = preload("res://scripts/run/campaign_autosave_store.gd")
const CampaignProgressSaveDataScript = preload("res://scripts/run/campaign_progress_save_data.gd")
const DailyChallengeSaveDataScript = preload("res://scripts/run/daily_challenge_save_data.gd")
const FreePlaySaveDataScript = preload("res://scripts/run/free_play_save_data.gd")
const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")

## Set by prepare(); run_suites() refuses to run anything while false.
static var isolation_ok: bool = false


static func prepare(tree: SceneTree) -> void:
	RunTestContext.scene_tree = tree
	var tutorial_service = load("res://scripts/tutorial/tutorial_service.gd")
	if tutorial_service != null:
		tutorial_service.suppress_auto_present = true
	isolation_ok = TestSaveIsolationScript.isolate_all()
	print(TestSaveIsolationScript.describe())
	if not isolation_ok:
		push_error("TestHarness: save isolation could not be established; suites will not run")
		return
	TestSaveIsolationScript.reset_all()
	_reset_persistent_stores()


## Re-assert isolated paths, then clear every isolated store.
static func _reset_persistent_stores() -> void:
	if not TestSaveIsolationScript.isolate_all():
		isolation_ok = false
		push_error("TestHarness: save isolation lost mid-run\n%s" % TestSaveIsolationScript.describe())
		return
	CampaignAutosaveStoreScript.reset_for_tests()
	CampaignProgressSaveDataScript.reset_for_tests()
	DailyChallengeSaveDataScript.reset_for_tests()
	FreePlaySaveDataScript.reset_for_tests()
	GameSettingsScript.reset_for_tests()


static func run_suites(tree: SceneTree, suites: Array) -> Dictionary:
	if not isolation_ok:
		push_error("TestHarness: refusing to run suites without verified save isolation")
		return {"failures": 1, "tests_started": 1, "tests_completed": 1}
	## Done here rather than in prepare(): runners call prepare() from
	## SceneTree._init(), before the autoloads this resets exist.
	TestRuntimeResetScript.reset(tree)
	var failures := 0
	var tests_started := 0
	var tests_completed := 0
	for entry in suites:
		if not isolation_ok:
			push_error("TestHarness: aborting remaining suites; save isolation was lost")
			failures += 1
			tests_started += 1
			tests_completed += 1
			break
		var suite_script: GDScript = entry.get("script")
		var label: String = String(entry.get("label", "suite"))
		if OS.has_environment("TEST_VERBOSE"):
			print("SUITE_BEGIN: %s" % label)
		var suite_result := _run_suite(tree, suite_script, label)
		failures += int(suite_result.get("failures", 0))
		tests_started += int(suite_result.get("tests_started", 0))
		tests_completed += int(suite_result.get("tests_completed", 0))
		if OS.has_environment("TEST_VERBOSE"):
			print(
				"SUITE_END: %s started=%d completed=%d failures=%d"
				% [
					label,
					int(suite_result.get("tests_started", 0)),
					int(suite_result.get("tests_completed", 0)),
					int(suite_result.get("failures", 0)),
				]
			)
	return {
		"failures": failures,
		"tests_started": tests_started,
		"tests_completed": tests_completed,
	}


static func finish(tree: SceneTree, result: Dictionary, results_path: String = "") -> void:
	TestSaveIsolationScript.reset_all()
	var residual := TestSaveIsolationScript.list_residual_entries()
	print(
		"SAVE_ISOLATION_TEARDOWN: root=%s residual=%d%s"
		% [
			TestSaveIsolationScript.ROOT,
			residual.size(),
			"" if residual.is_empty() else " [" + ", ".join(residual) + "]",
		]
	)
	print(
		"Total: started=%d completed=%d failures=%d"
		% [
			int(result.get("tests_started", 0)),
			int(result.get("tests_completed", 0)),
			int(result.get("failures", 0)),
		]
	)
	if not results_path.is_empty():
		_write_results(results_path, result)
	if int(result.get("tests_started", 0)) != int(result.get("tests_completed", 0)):
		push_error("Test harness incomplete: started != completed")
		tree.quit(1)
		return
	tree.quit(1 if int(result.get("failures", 0)) > 0 else 0)


static func _run_suite(tree: SceneTree, suite_script: GDScript, label: String) -> Dictionary:
	if suite_script == null:
		push_error("Missing suite script: %s" % label)
		return {"failures": 1, "tests_started": 1, "tests_completed": 1}
	if not suite_script.can_instantiate():
		push_error("Cannot instantiate suite: %s" % label)
		return {"failures": 1, "tests_started": 1, "tests_completed": 1}
	var instance = suite_script.new()
	if instance == null:
		push_error("Suite instance was null: %s" % label)
		return {"failures": 1, "tests_started": 1, "tests_completed": 1}
	var result: Dictionary = instance.run_all()
	_reset_shared_runtime(tree)
	return result


## Runs after every suite. Clears MapRuntime, restores GridManager to its
## canonical field, then re-isolates and clears the persistent stores.
static func _reset_shared_runtime(tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		return
	TestRuntimeResetScript.reset(tree)
	_reset_persistent_stores()


static func _write_results(results_path: String, result: Dictionary) -> void:
	var path := ProjectSettings.globalize_path(results_path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(
		"started=%d completed=%d failures=%d"
		% [
			int(result.get("tests_started", 0)),
			int(result.get("tests_completed", 0)),
			int(result.get("failures", 0)),
		]
	)
	file.close()
