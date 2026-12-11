extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const BugReportManager = preload("res://scripts/debug/bug_report_manager.gd")
const BugReportCollector = preload("res://scripts/debug/bug_report_collector.gd")
const BugReportStore = preload("res://scripts/debug/bug_report_store.gd")
const BugReportLogger = preload("res://scripts/debug/bug_report_logger.gd")
const BugReportScreenshot = preload("res://scripts/debug/bug_report_screenshot.gd")
const BugReportUploader = preload("res://scripts/debug/bug_report_uploader.gd")
const BugReportPanel = preload("res://scripts/menu/bug_report_panel.gd")
const OptionsSetupPanel = preload("res://scripts/menu/options_setup_panel.gd")
const RunHudScene = preload("res://scenes/ui/run/run_hud.tscn")
const RunDirector = preload("res://scripts/run/run_director.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const RunState = preload("res://scripts/run/run_state.gd")
const MapDefinition = preload("res://scripts/map/map_definition.gd")
const TestSaveIsolation = preload("res://tests/test_save_isolation.gd")

const TEST_ROOT := TestSaveIsolation.BUG_REPORTS_TEST_ROOT

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	BugReportLogger.clear()
	_wipe_dir(TEST_ROOT)
	_run_filename_tests()
	_run_payload_tests()
	_run_collector_tests()
	_run_store_and_save_tests()
	_run_upload_tests()
	_run_ui_entry_tests()
	_wipe_dir(TEST_ROOT)
	BugReportLogger.clear()
	_runner.summary("Bug report tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_filename_tests() -> void:
	_runner.run_case("timestamp_slug_is_safe", func() -> void:
		var slug := BugReportStore.make_directory_slug({
			"year": 2026,
			"month": 8,
			"day": 14,
			"hour": 15,
			"minute": 53,
			"second": 0,
		})
		_runner.assert_eq(slug, "bug_2026-08-14_155300", "BR1 slug format")
	)

	_runner.run_case("duplicate_slugs_get_suffix", func() -> void:
		var base := "bug_2026-08-14_155300"
		_runner.assert_eq(BugReportStore.uniquify_slug(base, []), base, "BR2 first unique")
		_runner.assert_eq(
			BugReportStore.uniquify_slug(base, [base]),
			"bug_2026-08-14_155300_2",
			"BR3 second suffix",
		)
		_runner.assert_eq(
			BugReportStore.uniquify_slug(base, [base, "bug_2026-08-14_155300_2"]),
			"bug_2026-08-14_155300_3",
			"BR4 third suffix",
		)
	)


func _run_payload_tests() -> void:
	_runner.run_case("empty_description_is_rejected", func() -> void:
		_runner.assert_eq(
			BugReportManager.validate_description("   "),
			BugReportManager.EMPTY_DESCRIPTION_ERROR,
			"BR5 whitespace invalid",
		)
		var result := BugReportManager.save_report("\n\t", "", false, null, TEST_ROOT)
		_runner.assert_false(bool(result.get("ok", true)), "BR6 save rejected")
		_runner.assert_eq(String(result.get("error", "")), BugReportManager.EMPTY_DESCRIPTION_ERROR, "BR7 error code")
		_runner.assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TEST_ROOT)), "BR8 no dir on reject")
	)

	_runner.run_case("json_omits_missing_optional_fields", func() -> void:
		var payload := BugReportManager.build_report_payload(
			"packets stuck",
			"   ",
			{
				"timestamp": "2026-08-14T15:53:00",
				"mode": "menu",
				"os": "Windows",
			},
		)
		_runner.assert_eq(payload.get("description"), "packets stuck", "BR9 description kept")
		_runner.assert_false(payload.has("steps"), "BR10 empty steps omitted")
		_runner.assert_false(payload.has("level"), "BR11 level omitted")
		_runner.assert_false(payload.has("seed"), "BR12 seed omitted")
		_runner.assert_false(payload.has("grid"), "BR13 grid omitted")
		_runner.assert_false(payload.has("version"), "BR14 version omitted")
		_runner.assert_eq(payload.get("mode"), "menu", "BR15 mode kept")
		_runner.assert_eq(int(payload.get("report_format_version", -1)), 1, "BR15b format version")
		_runner.assert_false(payload.has("map_id"), "BR15c map_id omitted")
		_runner.assert_false(payload.has("paused"), "BR15d paused omitted")
		_runner.assert_false(payload.has("game_speed"), "BR15e game_speed omitted")
	)

	_runner.run_case("json_includes_optional_fields_when_present", func() -> void:
		var payload := BugReportManager.build_report_payload(
			"sink failed",
			"drawing wire",
			{
				"timestamp": "2026-08-14T15:53:00",
				"version": "0.1.0",
				"mode": "campaign",
				"level": 8,
				"map": "River Delta",
				"map_id": "river_delta",
				"seed": 12345,
				"run_time_seconds": 643,
				"paused": true,
				"game_speed": 1.0,
				"os": "Windows",
				"resolution": "1920 x 1080",
				"window_mode": "WINDOWED",
				"grid": {
					"current_width": 17,
					"current_height": 11,
					"final_width": 25,
					"final_height": 17,
				},
			},
		)
		_runner.assert_eq(int(payload.get("level", -1)), 8, "BR16 level")
		_runner.assert_eq(int(payload.get("seed", -1)), 12345, "BR17 seed")
		_runner.assert_eq(payload.get("steps"), "drawing wire", "BR18 steps")
		_runner.assert_eq(int(payload["grid"]["current_width"]), 17, "BR19 grid width")
		_runner.assert_eq(payload.get("window_mode"), "WINDOWED", "BR20 window mode")
		_runner.assert_eq(int(payload.get("report_format_version", -1)), 1, "BR20b format version")
		_runner.assert_eq(payload.get("map"), "River Delta", "BR20c map name")
		_runner.assert_eq(payload.get("map_id"), "river_delta", "BR20d map id")
		_runner.assert_eq(bool(payload.get("paused", false)), true, "BR20e paused")
		_runner.assert_eq(float(payload.get("game_speed", -1.0)), 1.0, "BR20f game speed")
	)


func _run_collector_tests() -> void:
	_runner.run_case("menu_state_omits_run_metadata", func() -> void:
		var data := BugReportCollector.collect({
			"director": null,
			"map_runtime": null,
			"grid_manager": null,
			"timestamp": "2026-08-14T15:53:00",
			"os": "Windows",
			"resolution": "1920 x 1080",
			"window_mode": "WINDOWED",
		})
		_runner.assert_eq(data.get("mode"), "menu", "BR21 menu mode")
		_runner.assert_false(data.has("level"), "BR22 no level")
		_runner.assert_false(data.has("seed"), "BR23 no seed")
		_runner.assert_false(data.has("run_time_seconds"), "BR24 no run time")
		_runner.assert_false(data.has("grid"), "BR25 no grid")
		_runner.assert_false(data.has("map"), "BR26 no map")
		_runner.assert_false(data.has("map_id"), "BR26b no map_id")
		_runner.assert_false(data.has("paused"), "BR26c no paused")
		_runner.assert_false(data.has("game_speed"), "BR26d no game_speed")
		var project_version := String(ProjectSettings.get_setting("application/config/version", ""))
		_runner.assert_true(not project_version.is_empty(), "BR26e project version exists")
		_runner.assert_eq(data.get("version"), project_version, "BR26f version from project settings")
	)

	_runner.run_case("campaign_run_collects_level_seed_and_time", func() -> void:
		var director = RunDirector.new()
		director.config = RunConfig.new()
		director.config.campaign_level_id = "first_connection"
		director.config.run_seed = 12345
		director.total_elapsed = 643.8
		var map_def := MapDefinition.new()
		map_def.map_id = &"first_connection_map"
		map_def.display_name = "First Connection"
		var map_runtime := MockMapRuntime.new()
		map_runtime.active = true
		map_runtime.map_definition = map_def
		map_runtime.playable_size = Vector2i(17, 11)
		map_runtime.maximum_half_extents = Vector2i(12, 8)
		var data := BugReportCollector.collect({
			"director": director,
			"map_runtime": map_runtime,
			"grid_manager": null,
			"game_state": null,
			"timestamp": "2026-08-14T15:53:00",
			"version": "0.1.0",
			"os": "Windows",
			"resolution": "1920 x 1080",
			"window_mode": "WINDOWED",
		})
		_runner.assert_eq(data.get("mode"), "campaign", "BR27 campaign mode")
		_runner.assert_eq(int(data.get("level", -1)), 1, "BR28 campaign level number")
		_runner.assert_eq(int(data.get("seed", -1)), 12345, "BR29 seed")
		_runner.assert_eq(int(data.get("run_time_seconds", -1)), 643, "BR30 elapsed")
		_runner.assert_eq(data.get("map"), "First Connection", "BR31 map")
		_runner.assert_eq(data.get("map_id"), "first_connection_map", "BR31b map_id")
		_runner.assert_eq(bool(data.get("paused", true)), false, "BR31c not paused in pre-run")
		_runner.assert_eq(int(data["grid"]["current_width"]), 17, "BR32 current width")
		_runner.assert_eq(int(data["grid"]["final_height"]), 17, "BR33 final height")
		director.free()
	)

	_runner.run_case("free_play_mode_from_director", func() -> void:
		var director := MockModeDirector.new()
		director.free_play = true
		director.config = RunConfig.new()
		director.config.free_play_map_id = "open_grid"
		director.config.run_seed = 99
		var data := BugReportCollector.collect({
			"director": director,
			"map_runtime": null,
			"grid_manager": null,
			"game_state": null,
			"timestamp": "t",
			"os": "Windows",
			"resolution": "800 x 600",
			"window_mode": "FULLSCREEN",
		})
		_runner.assert_eq(data.get("mode"), "free_play", "BR34 free play mode")
		_runner.assert_false(data.has("map"), "BR35 no display name without map runtime")
		_runner.assert_eq(data.get("map_id"), "open_grid", "BR35b free play map id")
		_runner.assert_false(data.has("level"), "BR36 free play has no campaign level")
	)

	_runner.run_case("paused_run_includes_pause_and_game_speed", func() -> void:
		var director = RunDirector.new()
		director.config = RunConfig.new()
		director.config.campaign_level_id = "first_connection"
		director.run_state = RunState.State.PAUSED
		var game_state := MockGameState.new()
		game_state.game_speed = 2
		var data := BugReportCollector.collect({
			"director": director,
			"map_runtime": null,
			"grid_manager": null,
			"game_state": game_state,
			"timestamp": "t",
			"os": "Windows",
			"resolution": "800 x 600",
			"window_mode": "WINDOWED",
		})
		_runner.assert_eq(bool(data.get("paused", false)), true, "BR36b paused from run state")
		_runner.assert_eq(float(data.get("game_speed", -1.0)), 2.0, "BR36c game speed from GameState")
		director.free()
	)


func _run_store_and_save_tests() -> void:
	_runner.run_case("report_directory_and_json_are_written", func() -> void:
		var result := BugReportManager.save_report(
			"wires vanished",
			"placing a transformer",
			false,
			null,
			TEST_ROOT,
			{
				"metadata": {
					"timestamp": "2026-08-14T15:53:00",
					"mode": "menu",
					"os": "Windows",
				},
			},
		)
		_runner.assert_true(bool(result.get("ok", false)), "BR37 save ok")
		var report_dir := String(result.get("path", ""))
		_runner.assert_true(report_dir.begins_with(TEST_ROOT), "BR38 under test root")
		_runner.assert_true(
			FileAccess.file_exists(report_dir + BugReportStore.REPORT_JSON_NAME),
			"BR39 report.json exists",
		)
		_runner.assert_false(
			FileAccess.file_exists(report_dir + BugReportStore.SCREENSHOT_NAME),
			"BR40 no screenshot when disabled",
		)
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(report_dir + BugReportStore.REPORT_JSON_NAME))
		_runner.assert_true(parsed is Dictionary, "BR41 json parses")
		_runner.assert_eq(parsed.get("description"), "wires vanished", "BR42 json description")
		_runner.assert_eq(parsed.get("steps"), "placing a transformer", "BR43 json steps")
		_runner.assert_eq(int(parsed.get("report_format_version", -1)), 1, "BR43b saved format version")
	)

	_runner.run_case("successive_reports_get_unique_directories", func() -> void:
		var stamp := {"year": 2026, "month": 8, "day": 14, "hour": 16, "minute": 1, "second": 2}
		var first := BugReportStore.allocate_report_directory(TEST_ROOT, stamp)
		var second := BugReportStore.allocate_report_directory(TEST_ROOT, stamp)
		_runner.assert_true(bool(first.get("ok", false)), "BR44 first dir ok")
		_runner.assert_true(bool(second.get("ok", false)), "BR45 second dir ok")
		_runner.assert_true(String(first.get("path", "")) != String(second.get("path", "")), "BR46 unique paths")
		_runner.assert_true(String(second.get("path", "")).ends_with("_2/"), "BR47 suffix on duplicate")
	)

	_runner.run_case("missing_screenshot_still_saves_text_report", func() -> void:
		var result := BugReportManager.save_report(
			"screenshot failed case",
			"",
			true,
			null,
			TEST_ROOT,
			{"metadata": {"mode": "menu", "timestamp": "t"}},
		)
		_runner.assert_true(bool(result.get("ok", false)), "BR48 save ok without screenshot")
		_runner.assert_false(bool(result.get("screenshot_saved", true)), "BR49 screenshot not saved")
		_runner.assert_true(
			FileAccess.file_exists(String(result.get("path", "")) + BugReportStore.REPORT_JSON_NAME),
			"BR50 json still written",
		)
		var parsed = JSON.parse_string(
			FileAccess.get_file_as_string(String(result.get("path", "")) + BugReportStore.REPORT_JSON_NAME)
		)
		_runner.assert_true(parsed is Dictionary, "BR50b json parses after screenshot failure")
		_runner.assert_eq(int(parsed.get("report_format_version", -1)), 1, "BR50c format version after screenshot failure")
		_runner.assert_eq(parsed.get("description"), "screenshot failed case", "BR50d description kept")
	)

	_runner.run_case("directory_create_failure_is_reported", func() -> void:
		var blocker := TestSaveIsolation.BUG_REPORT_BLOCKER_PATH
		var file := FileAccess.open(blocker, FileAccess.WRITE)
		_runner.assert_not_null(file, "BR51 blocker file")
		file.store_string("not a directory")
		file = null
		var allocated := BugReportStore.allocate_report_directory(blocker)
		_runner.assert_false(bool(allocated.get("ok", true)), "BR52 allocate fails on file path")
		_runner.assert_true(String(allocated.get("error", "")).length() > 0, "BR53 error set")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(blocker))
	)

	_runner.run_case("logger_ring_buffer_is_included", func() -> void:
		BugReportLogger.clear()
		BugReportLogger.record("diagnostic ping")
		var text := BugReportLogger.collect_log_text()
		_runner.assert_true(text.contains("diagnostic ping"), "BR54 logger text")
		var result := BugReportManager.save_report(
			"with log",
			"",
			false,
			null,
			TEST_ROOT,
			{"metadata": {"mode": "menu"}},
		)
		_runner.assert_true(bool(result.get("ok", false)), "BR55 save with log")
		var log_path := String(result.get("path", "")) + BugReportStore.LOG_NAME
		_runner.assert_true(FileAccess.file_exists(log_path), "BR56 game.log written")
		_runner.assert_true(
			FileAccess.get_file_as_string(log_path).contains("diagnostic ping"),
			"BR57 log contents",
		)
		BugReportLogger.clear()
	)

	_runner.run_case("logger_record_event_is_structured", func() -> void:
		BugReportLogger.clear()
		BugReportLogger.record_event("WirePlaced", "from=(4,2) to=(5,2)")
		var entries: Array[String] = BugReportLogger.get_entries()
		_runner.assert_eq(entries.size(), 1, "BR57b one event")
		_runner.assert_eq(entries[0], "[WirePlaced] from=(4,2) to=(5,2)", "BR57c event format")
		BugReportLogger.clear()
	)


func _run_upload_tests() -> void:
	_runner.run_case("multipart_includes_report_and_omits_missing_files", func() -> void:
		var report_dir := _make_upload_fixture(true, false, false)
		var prepared := BugReportUploader.prepare_request(report_dir, "TestBoundary")
		_runner.assert_true(bool(prepared.get("ok", false)), "BR83 prepare ok")
		var body: PackedByteArray = prepared.get("body", PackedByteArray())
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, 'name="report"'),
			"BR84 report field present",
		)
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, "filename=\"report.json\""),
			"BR85 report filename",
		)
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, "Content-Type: application/json"),
			"BR86 report content type",
		)
		_runner.assert_false(
			BugReportUploader.packed_contains_text(body, 'name="screenshot"'),
			"BR87 screenshot omitted",
		)
		_runner.assert_false(
			BugReportUploader.packed_contains_text(body, 'name="log"'),
			"BR88 log omitted",
		)
		var headers: PackedStringArray = prepared.get("headers", PackedStringArray())
		_runner.assert_eq(headers.size(), 1, "BR89 one content type header")
		_runner.assert_true(
			String(headers[0]).begins_with("Content-Type: multipart/form-data; boundary=TestBoundary"),
			"BR90 multipart content type",
		)
	)

	_runner.run_case("multipart_includes_optional_screenshot_and_log", func() -> void:
		var report_dir := _make_upload_fixture(true, true, true)
		var prepared := BugReportUploader.prepare_request(report_dir, "TestBoundary")
		_runner.assert_true(bool(prepared.get("ok", false)), "BR91 prepare with extras")
		var body: PackedByteArray = prepared.get("body", PackedByteArray())
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, 'name="screenshot"'),
			"BR92 screenshot field present",
		)
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, "Content-Type: image/png"),
			"BR93 screenshot content type",
		)
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, 'name="log"'),
			"BR94 log field present",
		)
		_runner.assert_true(
			BugReportUploader.packed_contains_text(body, "Content-Type: text/plain"),
			"BR95 log content type",
		)
	)

	_runner.run_case("upload_success_response_is_parsed", func() -> void:
		var parsed := BugReportUploader.parse_response(
			0,
			200,
			'{"ok":true,"report_id":"rep_123"}'.to_utf8_buffer(),
		)
		_runner.assert_true(bool(parsed.get("ok", false)), "BR96 success ok")
		_runner.assert_eq(String(parsed.get("report_id", "")), "rep_123", "BR97 report id")
	)

	_runner.run_case("upload_failure_and_malformed_responses_are_parsed", func() -> void:
		var rejected := BugReportUploader.parse_response(
			0,
			200,
			'{"ok":false,"error":"too_large"}'.to_utf8_buffer(),
		)
		_runner.assert_false(bool(rejected.get("ok", true)), "BR98 rejected ok false")
		_runner.assert_eq(String(rejected.get("error", "")), "too_large", "BR99 rejected error")
		var http_err := BugReportUploader.parse_response(0, 503, PackedByteArray())
		_runner.assert_false(bool(http_err.get("ok", true)), "BR100 http error")
		_runner.assert_eq(String(http_err.get("error", "")), "http_503", "BR101 http status")
		var malformed := BugReportUploader.parse_response(0, 200, "not-json".to_utf8_buffer())
		_runner.assert_false(bool(malformed.get("ok", true)), "BR102 malformed ok false")
		_runner.assert_eq(String(malformed.get("error", "")), "malformed_response", "BR103 malformed error")
		var timeout := BugReportUploader.parse_response(HTTPRequest.RESULT_TIMEOUT, 0, PackedByteArray())
		_runner.assert_false(bool(timeout.get("ok", true)), "BR104 timeout ok false")
		_runner.assert_eq(String(timeout.get("error", "")), "timeout", "BR105 timeout status")
		var dns := BugReportUploader.parse_response(HTTPRequest.RESULT_CANT_RESOLVE, 0, PackedByteArray())
		_runner.assert_eq(String(dns.get("error", "")), "dns", "BR105b dns status")
		var tls := BugReportUploader.parse_response(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, 0, PackedByteArray())
		_runner.assert_eq(String(tls.get("error", "")), "tls", "BR105c tls status")
	)

	_runner.run_case("local_report_is_kept_when_upload_fails", func() -> void:
		BugReportLogger.clear()
		BugReportLogger.record("keep after upload failure")
		var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.fill(Color.RED)
		var saved := BugReportManager.save_report(
			"upload failure retain",
			"testing",
			true,
			image,
			TEST_ROOT,
			{"metadata": {"mode": "menu", "timestamp": "t"}},
		)
		_runner.assert_true(bool(saved.get("ok", false)), "BR106 local save ok")
		var report_dir := String(saved.get("path", ""))
		_runner.assert_true(
			FileAccess.file_exists(report_dir + BugReportStore.REPORT_JSON_NAME),
			"BR107 report.json before upload",
		)
		var upload := BugReportUploader.validate_upload_target(report_dir, null)
		_runner.assert_false(bool(upload.get("ok", true)), "BR108 upload fails without host")
		_runner.assert_eq(String(upload.get("error", "")), "no_http_host", "BR108b no host error")
		_runner.assert_true(
			FileAccess.file_exists(report_dir + BugReportStore.REPORT_JSON_NAME),
			"BR109 report.json retained",
		)
		_runner.assert_true(
			FileAccess.file_exists(report_dir + BugReportStore.SCREENSHOT_NAME),
			"BR110 screenshot retained",
		)
		_runner.assert_true(
			FileAccess.file_exists(report_dir + BugReportStore.LOG_NAME),
			"BR111 log retained",
		)
		BugReportLogger.clear()
	)


func _make_upload_fixture(with_report: bool, with_screenshot: bool, with_log: bool) -> String:
	var allocated: Dictionary = BugReportStore.allocate_report_directory(TEST_ROOT, {
		"year": 2026,
		"month": 8,
		"day": 14,
		"hour": 17,
		"minute": 1,
		"second": int(Time.get_ticks_msec() % 60),
	})
	var report_dir := String(allocated.get("path", ""))
	if with_report:
		BugReportStore.write_json_file(report_dir + BugReportStore.REPORT_JSON_NAME, {
			"description": "fixture",
			"report_format_version": 1,
		})
	if with_screenshot:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.BLUE)
		image.save_png(report_dir + BugReportStore.SCREENSHOT_NAME)
	if with_log:
		BugReportStore.write_text_file(report_dir + BugReportStore.LOG_NAME, "fixture log\n")
	return report_dir


func _run_ui_entry_tests() -> void:
	_runner.run_case("options_panel_has_report_bug_button", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var panel := OptionsSetupPanel.new()
		tree.root.add_child(panel)
		_runner.assert_not_null(panel._report_bug_button, "BR58 options report button")
		_runner.assert_eq(panel._report_bug_button.text, "REPORT BUG", "BR59 options label")
		panel.queue_free()
	)

	_runner.run_case("pause_menu_has_report_bug_button", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var hud: RunHud = RunHudScene.instantiate() as RunHud
		tree.root.add_child(hud)
		_runner.assert_not_null(hud._report_bug_button, "BR60 pause report button")
		_runner.assert_eq(hud._report_bug_button.text, "Report Bug", "BR61 pause label")
		hud.queue_free()
	)

	_runner.run_case("panel_present_creates_overlay_once", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		BugReportPanel.present(tree)
		_runner.assert_true(BugReportPanel.is_open(tree), "BR62 overlay open")
		BugReportPanel.present(tree)
		var count := 0
		for child in tree.root.get_children():
			if child.name == BugReportPanel.OVERLAY_NAME:
				count += 1
		_runner.assert_eq(count, 1, "BR63 no duplicate overlay")
		var overlay := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		if overlay != null:
			overlay.queue_free()
	)

	_runner.run_case("empty_description_shows_inline_validation", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		BugReportPanel.present(tree)
		var overlay := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		_runner.assert_not_null(overlay, "BR64 overlay")
		var panel: BugReportPanel = overlay.get_child(0) as BugReportPanel
		panel._on_save_pressed()
		_runner.assert_true(panel._validation_label.visible, "BR65 validation visible")
		_runner.assert_true(panel._form_box.visible, "BR66 form remains")
		_runner.assert_false(panel._success_box.visible, "BR67 success hidden")
		overlay.queue_free()
	)

	_runner.run_case("cancel_closes_without_writing", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var before: PackedStringArray = BugReportStore.list_directory_names(BugReportStore.reports_root)
		BugReportPanel.present(tree)
		var overlay := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		var panel: BugReportPanel = overlay.get_child(0) as BugReportPanel
		panel._close()
		var after: PackedStringArray = BugReportStore.list_directory_names(BugReportStore.reports_root)
		_runner.assert_eq(after.size(), before.size(), "BR68 cancel writes nothing")
		_runner.assert_true(overlay.is_queued_for_deletion(), "BR69 overlay closing")
	)

	_runner.run_case("send_report_button_label", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		BugReportPanel.present(tree)
		var overlay := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		_runner.assert_not_null(overlay, "BR80 overlay")
		var panel: BugReportPanel = overlay.get_child(0) as BugReportPanel
		_runner.assert_eq(panel._save_button.text, "Send Report", "BR81 send label")
		overlay.queue_free()
	)

	_runner.run_case("duplicate_submission_is_ignored", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var before: PackedStringArray = BugReportStore.list_directory_names(BugReportStore.reports_root)
		BugReportPanel.present(tree)
		var overlay := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		var panel: BugReportPanel = overlay.get_child(0) as BugReportPanel
		panel._description_edit.text = "should not save while busy"
		panel._include_screenshot.button_pressed = false
		panel._saving = true
		panel._on_save_pressed()
		panel._saving = false
		panel._submitted = true
		panel._on_save_pressed()
		var after: PackedStringArray = BugReportStore.list_directory_names(BugReportStore.reports_root)
		_runner.assert_eq(after.size(), before.size(), "BR82 no extra reports while sending")
		overlay.queue_free()
	)

	_runner.run_case("result_ui_shows_send_outcome_and_keeps_path", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		BugReportPanel.present(tree)
		var overlay := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		var panel: BugReportPanel = overlay.get_child(0) as BugReportPanel
		panel._show_result(
			{"path": TEST_ROOT + "kept/"},
			{"ok": false, "error": "timeout", "report_id": ""},
		)
		_runner.assert_eq(
			panel._success_title.text,
			"Could not send the report. A local copy was saved.",
			"BR112 failure copy",
		)
		_runner.assert_true(panel._success_box.visible, "BR113 result visible")
		_runner.assert_false(panel._form_box.visible, "BR114 form hidden after send")
		panel._show_result(
			{"path": TEST_ROOT + "kept/"},
			{"ok": true, "report_id": "rep_debug"},
		)
		_runner.assert_eq(panel._success_title.text, "Bug report sent. Thank you.", "BR115 success copy")
		overlay.queue_free()
	)

	_runner.run_case("screenshot_hide_restores_pause_and_report_ui", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		for node in tree.get_nodes_in_group("run_hud"):
			if is_instance_valid(node):
				node.free()
		var leftover := tree.root.get_node_or_null(BugReportPanel.OVERLAY_NAME)
		if leftover != null:
			leftover.free()

		var hud: RunHud = RunHudScene.instantiate() as RunHud
		tree.root.add_child(hud)
		hud._pause_ui_state = RunHud.PauseUiState.MENU
		hud._pause_root.visible = true
		hud._pause_layer.visible = true
		var overlay := CanvasLayer.new()
		overlay.name = BugReportPanel.OVERLAY_NAME
		overlay.visible = true
		var report_root := ColorRect.new()
		report_root.visible = true
		overlay.add_child(report_root)
		tree.root.add_child(overlay)

		_runner.assert_eq(BugReportScreenshot.capture_viewport(null), null, "BR70 null viewport fails cleanly")
		var snapshot: Dictionary = BugReportScreenshot.hide_obstructing_ui(report_root, tree)
		_runner.assert_false(overlay.visible, "BR71 report overlay hidden for capture")
		_runner.assert_false(hud._pause_layer.visible, "BR72 pause layer hidden for capture")
		_runner.assert_eq(int(hud._pause_ui_state), int(RunHud.PauseUiState.MENU), "BR73 pause state unchanged")
		_runner.assert_eq(BugReportScreenshot.capture_viewport(null), null, "BR74 capture failure during hide")
		BugReportScreenshot.restore_obstructing_ui(snapshot)
		_runner.assert_true(overlay.visible, "BR75 report overlay restored")
		_runner.assert_true(report_root.visible, "BR76 report root restored")
		_runner.assert_true(hud._pause_layer.visible, "BR77 pause layer restored")
		_runner.assert_true(hud._pause_root.visible, "BR78 pause root still open")
		_runner.assert_eq(int(hud._pause_ui_state), int(RunHud.PauseUiState.MENU), "BR79 pause state still open")

		overlay.free()
		hud.free()
	)


func _wipe_dir(path: String) -> void:
	## Recursive delete: refuse anything that is not a suite-owned isolated path.
	if not TestSaveIsolation.is_safe_cleanup_target(path):
		push_error("test_bug_report: refusing recursive wipe of %s" % path)
		return
	var abs_path := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(abs_path):
		return
	_remove_recursive(path)


func _remove_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name != "." and file_name != "..":
			var child := path.path_join(file_name)
			if dir.current_is_dir():
				_remove_recursive(child)
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
		file_name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


class MockMapRuntime:
	extends RefCounted
	var active: bool = false
	var map_definition = null
	var playable_size: Vector2i = Vector2i.ZERO
	var maximum_half_extents: Vector2i = Vector2i.ZERO

	func get_playable_size() -> Vector2i:
		return playable_size

	func get_maximum_half_extents() -> Vector2i:
		return maximum_half_extents


class MockModeDirector:
	extends RefCounted
	var config = null
	var total_elapsed: float = 10.0
	var free_play: bool = false
	var daily: bool = false

	func is_daily_run() -> bool:
		return daily

	func is_free_play_run() -> bool:
		return free_play


class MockGameState:
	extends RefCounted
	var game_speed: int = 1

	func get_time_scale_for_speed(speed) -> float:
		match int(speed):
			0:
				return 0.5
			2:
				return 2.0
		return 1.0
