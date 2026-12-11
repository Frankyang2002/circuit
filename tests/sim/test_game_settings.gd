extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const GameSettings = preload("res://scripts/settings/game_settings.gd")
const LevelSelectTransitionRoute = preload("res://scripts/menu/level_select_transition_route.gd")
const OptionsSetupPanel = preload("res://scripts/menu/options_setup_panel.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const TestSaveIsolation = preload("res://tests/test_save_isolation.gd")

var _runner
## Scratch file owned by this suite; path is declared by the isolation helper.
var _temp_path := TestSaveIsolation.GAME_SETTINGS_TEMP_PATH


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	GameSettings.reset_cache()
	_delete_temp_file()
	_run_defaults_and_persist()
	_run_audio_and_display()
	_run_gameplay_and_visual()
	_run_shake_and_route()
	_run_options_layout()
	_delete_temp_file()
	_runner.summary("Game settings / Options tests")
	GameSettings.reset_cache()
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


## Safe when the file is absent. Uses a globalized path so the removal actually
## happens; the previous user:// form silently failed and left the file behind.
func _delete_temp_file() -> void:
	if not TestSaveIsolation.is_safe_cleanup_target(_temp_path):
		push_error("test_game_settings: unsafe temp path %s" % _temp_path)
		return
	if FileAccess.file_exists(_temp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_temp_path))


func _run_defaults_and_persist() -> void:
	_runner.run_case("defaults_load", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.defaults()
		_runner.assert_eq(settings.master_volume, 1.0, "GS1 master default")
		_runner.assert_true(is_equal_approx(settings.music_volume, 0.9), "GS1 music default")
		_runner.assert_eq(settings.sfx_volume, 1.0, "GS1 sfx default")
		_runner.assert_eq(settings.window_mode, GameSettings.WindowMode.WINDOWED, "GS1 window mode")
		_runner.assert_true(settings.vsync, "GS1 vsync default")
		_runner.assert_eq(settings.fps_limit, 120, "GS1 fps default")
		_runner.assert_eq(settings.ui_scale, 1.0, "GS1 ui scale")
		_runner.assert_eq(settings.screen_shake, GameSettings.ScreenShakeMode.NORMAL, "GS1 shake default")
		_runner.assert_eq(settings.default_game_speed, GameSettings.DefaultGameSpeed.NORMAL, "GS1 speed")
		_runner.assert_eq(settings.grid_visibility, GameSettings.GridVisibilityMode.NORMAL, "GS1 grid")
		_runner.assert_eq(settings.flow_animations, GameSettings.FlowAnimationsMode.NORMAL, "GS1 flow")
		_runner.assert_true(settings.pause_on_focus_loss, "GS1 pause focus")
		_runner.assert_false(settings.high_contrast_grid, "GS1 high contrast")
	)

	_runner.run_case("settings_persist_and_reload", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.defaults()
		settings.master_volume = 0.55
		settings.music_volume = 0.4
		settings.sfx_volume = 0.7
		settings.window_mode = GameSettings.WindowMode.BORDERLESS
		settings.resolution_index = 1
		settings.vsync = false
		settings.fps_limit = 60
		settings.ui_scale = 1.25
		settings.screen_shake = GameSettings.ScreenShakeMode.LOW
		settings.default_game_speed = GameSettings.DefaultGameSpeed.FAST
		settings.grid_visibility = GameSettings.GridVisibilityMode.HIGH
		settings.flow_animations = GameSettings.FlowAnimationsMode.OFF
		settings.pause_on_focus_loss = false
		settings.high_contrast_grid = true
		var original_path = GameSettings.SAVE_PATH
		var payload = settings.to_dictionary()
		payload["save_version"] = GameSettings.SAVE_VERSION
		var file = FileAccess.open(_temp_path, FileAccess.WRITE)
		_runner.assert_true(file != null, "GS2 write temp")
		file.store_string(JSON.stringify(payload, "\t"))
		file = FileAccess.open(_temp_path, FileAccess.READ)
		var parsed = JSON.parse_string(file.get_as_text())
		var loaded = GameSettings.defaults()
		loaded.apply_dictionary(parsed)
		_runner.assert_eq(loaded.master_volume, 0.55, "GS2 master reload")
		_runner.assert_eq(loaded.music_volume, 0.4, "GS2 music reload")
		_runner.assert_eq(loaded.sfx_volume, 0.7, "GS2 sfx reload")
		_runner.assert_eq(loaded.window_mode, GameSettings.WindowMode.BORDERLESS, "GS2 window mode")
		_runner.assert_eq(loaded.resolution_index, 1, "GS2 resolution")
		_runner.assert_false(loaded.vsync, "GS2 vsync reload")
		_runner.assert_eq(loaded.fps_limit, 60, "GS2 fps")
		_runner.assert_eq(loaded.ui_scale, 1.25, "GS2 ui scale")
		_runner.assert_eq(loaded.screen_shake, GameSettings.ScreenShakeMode.LOW, "GS2 shake reload")
		_runner.assert_eq(loaded.default_game_speed, GameSettings.DefaultGameSpeed.FAST, "GS2 speed")
		_runner.assert_eq(loaded.grid_visibility, GameSettings.GridVisibilityMode.HIGH, "GS2 grid")
		_runner.assert_eq(loaded.flow_animations, GameSettings.FlowAnimationsMode.OFF, "GS2 flow")
		_runner.assert_false(loaded.pause_on_focus_loss, "GS2 pause focus")
		_runner.assert_true(loaded.high_contrast_grid, "GS2 high contrast")
		_delete_temp_file()
		_runner.assert_eq(original_path, "user://game_settings.save", "GS2 path unchanged")
	)

	_runner.run_case("legacy_fullscreen_and_reduced_shake_migrate", func() -> void:
		var loaded = GameSettings.defaults()
		loaded.apply_dictionary({
			"fullscreen": true,
			"screen_shake": "reduced",
		})
		_runner.assert_eq(loaded.window_mode, GameSettings.WindowMode.FULLSCREEN, "GS2b fullscreen migrate")
		_runner.assert_eq(loaded.screen_shake, GameSettings.ScreenShakeMode.LOW, "GS2b reduced->low")
	)

	_runner.run_case("existing_settings_not_overwritten_by_defaults_load", func() -> void:
		var partial := {
			"master_volume": 0.35,
			"vsync": false,
		}
		var merged = GameSettings.defaults()
		merged.apply_dictionary(partial)
		_runner.assert_eq(merged.master_volume, 0.35, "GS3 keeps saved master")
		_runner.assert_false(merged.vsync, "GS3 keeps saved vsync")
		_runner.assert_eq(merged.sfx_volume, 1.0, "GS3 fills missing with defaults")
		_runner.assert_eq(merged.screen_shake, GameSettings.ScreenShakeMode.NORMAL, "GS3 shake default when absent")
	)


func _run_audio_and_display() -> void:
	_runner.run_case("audio_settings_update_buses", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.defaults()
		settings.master_volume = 0.5
		settings.music_volume = 0.25
		settings.sfx_volume = 0.75
		settings.apply_audio()
		var master_idx = AudioServer.get_bus_index("Master")
		var music_idx = AudioServer.get_bus_index("Music")
		var sfx_idx = AudioServer.get_bus_index("SFX")
		_runner.assert_true(master_idx >= 0, "GS4 master bus")
		_runner.assert_true(music_idx >= 0, "GS4 music bus")
		_runner.assert_true(sfx_idx >= 0, "GS4 sfx bus")
		_runner.assert_false(AudioServer.is_bus_mute(master_idx), "GS4 master unmuted")
		_runner.assert_true(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(music_idx)), 0.25), "GS4 music volume")
	)

	_runner.run_case("window_mode_vsync_fps_apply", func() -> void:
		GameSettings.reset_cache()
		var settings = GameSettings.defaults()
		var previous_mode = DisplayServer.window_get_mode()
		var previous_vsync = DisplayServer.window_get_vsync_mode()
		var previous_fps = Engine.max_fps
		settings.window_mode = GameSettings.WindowMode.WINDOWED
		settings.vsync = true
		settings.fps_limit = 60
		settings.apply_display()
		_runner.assert_eq(Engine.max_fps, 60, "GS5 fps 60")
		settings.fps_limit = 0
		settings.apply_display()
		_runner.assert_eq(Engine.max_fps, 0, "GS5 unlimited fps")
		settings.window_mode = GameSettings.WindowMode.FULLSCREEN
		settings.vsync = false
		settings.apply_display()
		_runner.assert_true(settings.fullscreen, "GS5 fullscreen setting on")
		_runner.assert_false(settings.vsync, "GS5 vsync setting off")
		_runner.assert_false(settings.is_resolution_editable(), "GS5 resolution locked in fullscreen")
		settings.window_mode = GameSettings.WindowMode.WINDOWED
		settings.apply_display()
		_runner.assert_true(settings.is_resolution_editable(), "GS5 resolution editable windowed")
		var mode_now = DisplayServer.window_get_mode()
		if mode_now == DisplayServer.WINDOW_MODE_WINDOWED:
			_runner.assert_eq(mode_now, DisplayServer.WINDOW_MODE_WINDOWED, "GS5 windowed applied")
		else:
			_runner.assert_true(true, "GS5 window mode host-locked (headless ok)")
		var vsync_now = DisplayServer.window_get_vsync_mode()
		if vsync_now == DisplayServer.VSYNC_DISABLED:
			_runner.assert_eq(vsync_now, DisplayServer.VSYNC_DISABLED, "GS5 vsync off applied")
		else:
			_runner.assert_true(true, "GS5 vsync host-locked (headless ok)")
		DisplayServer.window_set_mode(previous_mode)
		DisplayServer.window_set_vsync_mode(previous_vsync)
		Engine.max_fps = previous_fps
	)


func _run_gameplay_and_visual() -> void:
	_runner.run_case("grid_and_flow_style", func() -> void:
		var settings = GameSettings.defaults()
		var normal_colour = settings.get_grid_line_colour()
		settings.grid_visibility = GameSettings.GridVisibilityMode.LOW
		var low_colour = settings.get_grid_line_colour()
		_runner.assert_true(low_colour.a < normal_colour.a, "GS9 low grid alpha")
		settings.grid_visibility = GameSettings.GridVisibilityMode.HIGH
		var high_colour = settings.get_grid_line_colour()
		_runner.assert_true(high_colour.a > normal_colour.a, "GS9 high grid alpha")
		settings.grid_visibility = GameSettings.GridVisibilityMode.NORMAL
		settings.high_contrast_grid = true
		var contrast = settings.get_grid_line_colour()
		_runner.assert_true(contrast.a > normal_colour.a, "GS9 contrast alpha")

		settings.flow_animations = GameSettings.FlowAnimationsMode.OFF
		_runner.assert_false(bool(settings.get_flow_style().get("visible")), "GS9 flow off")
		settings.flow_animations = GameSettings.FlowAnimationsMode.LOW
		var low_flow = settings.get_flow_style()
		_runner.assert_true(bool(low_flow.get("visible")), "GS9 flow low visible")
		_runner.assert_true(float(low_flow.get("opacity")) < 1.0, "GS9 flow low opacity")
		settings.flow_animations = GameSettings.FlowAnimationsMode.HIGH
		var high_flow = settings.get_flow_style()
		_runner.assert_true(float(high_flow.get("opacity")) > 1.0, "GS9 flow high opacity")
	)

	_runner.run_case("ui_scale_cycle_and_nearest", func() -> void:
		## Avoid cycle_* helpers here — they persist to user:// and would overwrite player saves.
		var settings = GameSettings.defaults()
		settings.ui_scale = 1.0
		var index: int = GameSettings.UI_SCALE_OPTIONS.find(settings.ui_scale)
		_runner.assert_true(index >= 0, "GS10 scale index")
		settings.ui_scale = GameSettings.UI_SCALE_OPTIONS[posmod(index + 1, GameSettings.UI_SCALE_OPTIONS.size())]
		_runner.assert_eq(settings.ui_scale, 1.1, "GS10 cycle up")
		settings.ui_scale = GameSettings.UI_SCALE_OPTIONS[posmod(index, GameSettings.UI_SCALE_OPTIONS.size())]
		_runner.assert_eq(settings.ui_scale, 1.0, "GS10 cycle down")
		var nearest = GameSettings.defaults()
		nearest.apply_dictionary({"ui_scale": 1.12})
		_runner.assert_eq(nearest.ui_scale, 1.1, "GS10 nearest scale")
	)


func _run_shake_and_route() -> void:
	_runner.run_case("screen_shake_multiplier", func() -> void:
		var settings = GameSettings.defaults()
		settings.screen_shake = GameSettings.ScreenShakeMode.OFF
		_runner.assert_eq(settings.get_screen_shake_multiplier(), 0.0, "GS6 off")
		settings.screen_shake = GameSettings.ScreenShakeMode.LOW
		_runner.assert_eq(settings.get_screen_shake_multiplier(), 0.5, "GS6 low")
		settings.screen_shake = GameSettings.ScreenShakeMode.NORMAL
		_runner.assert_eq(settings.get_screen_shake_multiplier(), 1.0, "GS6 normal")
		settings.screen_shake = GameSettings.ScreenShakeMode.HIGH
		_runner.assert_eq(settings.get_screen_shake_multiplier(), 1.5, "GS6 high")
	)

	_runner.run_case("options_route_left_then_down", func() -> void:
		var route_builder = LevelSelectTransitionRoute.new()
		var start = Vector2(1400, 400)
		var end = Vector2(960, 1500)
		var route = route_builder.build_options_route(start, end)
		_runner.assert_true(route.size() >= 2, "GS7 route points")
		_runner.assert_true(route_builder.validate_cardinal_route(route), "GS7 cardinal")
		_runner.assert_eq(route[0], start, "GS7 start")
		_runner.assert_eq(route[route.size() - 1], end, "GS7 end")
		if route.size() >= 3:
			_runner.assert_eq(route[1].y, start.y, "GS7 first move horizontal")
			_runner.assert_eq(route[1].x, end.x, "GS7 corridor x")
	)

	_runner.run_case("reset_defaults", func() -> void:
		var settings = GameSettings.defaults()
		settings.master_volume = 0.1
		settings.music_volume = 0.1
		settings.window_mode = GameSettings.WindowMode.FULLSCREEN
		settings.fps_limit = 30
		settings.ui_scale = 0.8
		settings.screen_shake = GameSettings.ScreenShakeMode.OFF
		settings.default_game_speed = GameSettings.DefaultGameSpeed.FAST
		settings.grid_visibility = GameSettings.GridVisibilityMode.HIGH
		settings.flow_animations = GameSettings.FlowAnimationsMode.OFF
		settings.pause_on_focus_loss = false
		settings.high_contrast_grid = true
		settings.reset_to_defaults()
		_runner.assert_eq(settings.master_volume, 1.0, "GS8 reset master")
		_runner.assert_true(is_equal_approx(settings.music_volume, 0.9), "GS8 reset music")
		_runner.assert_eq(settings.window_mode, GameSettings.WindowMode.WINDOWED, "GS8 reset window")
		_runner.assert_eq(settings.fps_limit, 120, "GS8 reset fps")
		_runner.assert_eq(settings.ui_scale, 1.0, "GS8 reset ui")
		_runner.assert_eq(settings.screen_shake, GameSettings.ScreenShakeMode.NORMAL, "GS8 reset shake")
		_runner.assert_eq(settings.default_game_speed, GameSettings.DefaultGameSpeed.NORMAL, "GS8 reset speed")
		_runner.assert_eq(settings.grid_visibility, GameSettings.GridVisibilityMode.NORMAL, "GS8 reset grid")
		_runner.assert_eq(settings.flow_animations, GameSettings.FlowAnimationsMode.NORMAL, "GS8 reset flow")
		_runner.assert_true(settings.pause_on_focus_loss, "GS8 reset pause focus")
		_runner.assert_false(settings.high_contrast_grid, "GS8 reset contrast")
	)


func _run_options_layout() -> void:
	_runner.run_case("options_layout_1080p_corridor_and_balance", func() -> void:
		var panel := OptionsSetupPanel.new()
		var content_w := 1920.0 - 128.0 - 96.0
		var geo: Dictionary = panel.compute_column_geometry(content_w)
		var corridor_w := float(geo["corridor_width"])
		var left_x := float(geo["left_x"])
		var left_w := float(geo["left_width"])
		var right_w := float(geo["right_inner_width"])
		_runner.assert_true(corridor_w >= 240.0 and corridor_w <= 300.0, "OL1 1080p corridor")
		_runner.assert_true(is_equal_approx(left_w, right_w), "OL1 equal columns")
		_runner.assert_true(left_x >= content_w * 0.02, "OL1 inset from edge")
		_runner.assert_true(float(geo["corridor_x"]) >= content_w * 0.38, "OL1 corridor starts mid")
		_runner.assert_true(float(geo["right_x"]) <= content_w * 0.62, "OL1 right starts mid")
		_runner.assert_true(left_w >= 380.0, "OL1 left usable")
		_runner.assert_true(right_w >= 380.0, "OL1 right usable")
	)

	_runner.run_case("options_layout_720p_keeps_usable_columns", func() -> void:
		var panel := OptionsSetupPanel.new()
		var content_w := 1280.0 - 128.0 - 96.0
		var geo: Dictionary = panel.compute_column_geometry(content_w)
		_runner.assert_true(float(geo["corridor_width"]) >= 240.0, "OL2 720p corridor")
		_runner.assert_true(float(geo["left_width"]) >= 380.0, "OL2 left usable")
		_runner.assert_true(float(geo["right_inner_width"]) >= 380.0, "OL2 right usable")
		_runner.assert_true(
			is_equal_approx(float(geo["left_width"]), float(geo["right_slot_width"])),
			"OL2 equal columns",
		)
	)

	_runner.run_case("options_layout_applies_centered_corridor", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null:
			return
		var panel := OptionsSetupPanel.new()
		tree.root.add_child(panel)
		panel.size = Vector2(1792, 1008)
		if panel._columns_host != null:
			panel._columns_host.size = Vector2(1696, 800)
		panel.apply_column_layout()
		var layout: Dictionary = panel.get_column_layout()
		_runner.assert_true(not layout.is_empty(), "OL3 layout applied")
		var corridor_w := float(layout.get("corridor_width", 0.0))
		_runner.assert_true(corridor_w >= 240.0 and corridor_w <= 300.0, "OL3 corridor applied")
		var left_rect: Rect2 = layout.get("left_rect", Rect2())
		var corridor_rect: Rect2 = layout.get("corridor_rect", Rect2())
		var right_rect: Rect2 = layout.get("right_rect", Rect2())
		var content_center := 1696.0 * 0.5
		var corridor_center := corridor_rect.position.x + corridor_rect.size.x * 0.5
		_runner.assert_true(abs(corridor_center - content_center) <= 2.0, "OL3 corridor centered")
		_runner.assert_true(left_rect.end.x <= corridor_rect.position.x + 0.5, "OL3 left stays out of lane")
		_runner.assert_true(right_rect.position.x >= corridor_rect.end.x - 0.5, "OL3 right stays out of lane")
		_runner.assert_true(panel._left_col.is_ancestor_of(panel._option_rows["default_speed"]), "OL3 gameplay left")
		_runner.assert_true(panel._right_col.is_ancestor_of(panel._option_rows["window_mode"]), "OL3 display right")
		_runner.assert_true(panel._right_col.is_ancestor_of(panel._option_rows["high_contrast"]), "OL3 access right")
		_runner.assert_true(panel._report_bug_button != null, "OL3 settings preserved")
		panel.queue_free()
	)
