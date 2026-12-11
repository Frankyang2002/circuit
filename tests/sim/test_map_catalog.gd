extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const MapCatalogEntryScript = preload("res://scripts/map/map_catalog_entry.gd")
const MapPresets = preload("res://scripts/map/map_presets.gd")
const LevelPresets = preload("res://scripts/level/level_presets.gd")
const FreePlaySettings = preload("res://scripts/run/free_play_settings.gd")
const FreePlaySaveData = preload("res://scripts/run/free_play_save_data.gd")
const FreePlaySetupPanelScript = preload("res://scripts/menu/free_play_setup_panel.gd")
const FreePlayMapSelectOverlayScript = preload("res://scripts/menu/free_play_map_select_overlay.gd")
const SceneManagerScript = preload("res://autoloader/SceneManager.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const DailyChallengeGenerator = preload("res://scripts/run/daily_challenge_generator.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")

var _runner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	MapCatalog.reset()
	_run_catalog_tests()
	_run_free_play_pool_tests()
	_run_overlay_tests()
	_run_save_compat_tests()
	_runner.summary("Map catalog / Free Play map select tests")
	MapCatalog.reset()
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_catalog_tests() -> void:
	_runner.run_case("campaign_maps_discoverable", func() -> void:
		MapCatalog.reset()
		var entries = MapCatalog.get_free_play_entries()
		var campaign_map_ids = {}
		for level in LevelPresets.get_all_levels():
			if level == null or not level.is_playable or level.map_definition == null:
				continue
			campaign_map_ids[level.map_definition.map_id] = true
			_runner.assert_not_null(LevelPresets.get_by_id(level.level_id), "MC1 level lookup %s" % String(level.level_id))
		for map_id in campaign_map_ids.keys():
			var entry = MapCatalog.get_entry(map_id)
			_runner.assert_not_null(entry, "MC1 entry exists for %s" % String(map_id))
			_runner.assert_true(entry.available_in_free_play, "MC1 free play eligible %s" % String(map_id))
		_runner.assert_true(entries.size() >= campaign_map_ids.size(), "MC1 pool covers campaign maps")
	)

	_runner.run_case("duplicate_map_definitions_deduped", func() -> void:
		MapCatalog.reset()
		MapCatalog.ensure_built()
		var before = MapCatalog.get_all_entries().size()
		var level = LevelPresets.first_connection()
		MapCatalog.register_map(
			level.map_definition,
			MapCatalogEntryScript.Source.CAMPAIGN,
			true,
			level.map_definition.display_name,
			level.starting_entities,
			level.level_id,
			level.level_number,
			false,
		)
		_runner.assert_eq(MapCatalog.get_all_entries().size(), before, "MC2 no duplicate small_open")
		var entry = MapCatalog.get_entry(&"small_open")
		_runner.assert_eq(entry.campaign_level_id, &"first_connection", "MC2 keeps first campaign source")
	)

	_runner.run_case("future_daily_map_can_register", func() -> void:
		MapCatalog.reset()
		var daily = MapPresets.medium_blocked()
		daily.map_id = &"daily_test_map"
		daily.display_name = "Daily Test"
		var entry = MapCatalog.register_daily_map(daily, true)
		_runner.assert_not_null(entry, "MC3 daily registered")
		_runner.assert_eq(entry.source, MapCatalogEntryScript.Source.DAILY, "MC3 source daily")
		_runner.assert_true(entry.available_in_free_play, "MC3 free play eligible")
		var found = false
		for free_entry in MapCatalog.get_free_play_entries():
			if free_entry.map_id == &"daily_test_map":
				found = true
				break
		_runner.assert_true(found, "MC3 appears in free play pool")
		var exclusive = MapPresets.medium_blocked()
		exclusive.map_id = &"daily_exclusive"
		exclusive.display_name = "Daily Exclusive"
		var locked_entry = MapCatalog.register_daily_map(exclusive, false)
		_runner.assert_false(locked_entry.available_in_free_play, "MC3 exclusive not free play")
		for free_entry in MapCatalog.get_free_play_entries():
			_runner.assert_ne(free_entry.map_id, &"daily_exclusive", "MC3 exclusive omitted from pool")
	)

	_runner.run_case("campaign_locking_api_unchanged", func() -> void:
		var scene_manager = SceneManagerScript.new()
		_runner.assert_true(scene_manager.is_level_unlocked(&"first_connection"), "MC4 unlock stub open")
		_runner.assert_true(scene_manager.is_level_unlocked(&"river_labyrinth"), "MC4 later levels open")
		scene_manager.free()
	)

	_runner.run_case("catalog_map_ids_are_unique", func() -> void:
		MapCatalog.reset()
		var seen: Dictionary = {}
		for entry in MapCatalog.get_all_entries():
			_runner.assert_false(seen.has(entry.map_id), "MC12 duplicate catalog id %s" % String(entry.map_id))
			seen[entry.map_id] = true
			var preset := MapPresets.get_by_id(entry.map_id)
			_runner.assert_not_null(preset, "MC12 MapPresets %s" % String(entry.map_id))
			_runner.assert_eq(preset.map_id, entry.map_id, "MC12 geometry id %s" % String(entry.map_id))
		for alias in [&"marked_ground", &"split_demand", &"zoned_grid", &"first_steps", &"tier_bridge", &"open_grid", &"full_spectrum"]:
			_runner.assert_eq(MapCatalog.get_entry(alias), null, "MC12 alias not a catalog id %s" % String(alias))
	)


func _run_free_play_pool_tests() -> void:
	_runner.run_case("free_play_uses_shared_pool", func() -> void:
		MapCatalog.reset()
		var catalog_ids: Array[StringName] = []
		for entry in MapCatalog.get_free_play_entries():
			catalog_ids.append(entry.map_id)
			var config = MapCatalog.free_play_map_config(entry.map_id)
			_runner.assert_not_null(config, "MC5 resolve %s" % String(entry.map_id))
			_runner.assert_eq(config.map_id, entry.map_id, "MC5 id once %s" % String(entry.map_id))
			_runner.assert_eq(config.map_definition.map_id, entry.map_id, "MC5 definition %s" % String(entry.map_id))
		_runner.assert_not_null(MapCatalog.free_play_map_config(&"small_open"), "MC5 small_open")
		_runner.assert_not_null(MapCatalog.free_play_map_config(&"shared_load"), "MC5 shared_load")
		_runner.assert_not_null(MapCatalog.free_play_map_config(&"river_divide"), "MC5 river_divide")
		_runner.assert_not_null(MapCatalog.free_play_map_config(&"two_banks"), "MC5 campaign map")
		_runner.assert_true(catalog_ids.has(&"small_open"), "MC5 pool has small_open")
		_runner.assert_true(catalog_ids.has(&"shared_load"), "MC5 pool has shared_load")
		_runner.assert_true(catalog_ids.has(&"river_divide"), "MC5 pool has river_divide")
	)

	_runner.run_case("legacy_save_ids_remain_valid", func() -> void:
		MapCatalog.reset()
		for legacy_id in [&"small_open", &"shared_load", &"river_divide"]:
			var config = MapCatalog.free_play_map_config(legacy_id)
			_runner.assert_not_null(config, "MC6 legacy id %s" % String(legacy_id))
			_runner.assert_eq(config.map_id, legacy_id, "MC6 stable id %s" % String(legacy_id))
	)

	_runner.run_case("catalog_only_maps_stay_out_of_free_play", func() -> void:
		MapCatalog.reset()
		_runner.assert_not_null(MapPresets.get_by_id(&"medium_blocked"), "MC13 geometry exists")
		_runner.assert_eq(MapCatalog.get_entry(&"medium_blocked"), null, "MC13 not in catalog")
		_runner.assert_eq(MapCatalog.free_play_map_config(&"medium_blocked"), null, "MC13 not free play")
		for entry in MapCatalog.get_free_play_entries():
			_runner.assert_ne(entry.map_id, &"medium_blocked", "MC13 omitted from pool")
	)

	_runner.run_case("map_wire_override_reaches_run_config", func() -> void:
		MapCatalog.reset()
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		map_config = map_config.duplicate_config()
		map_config.override_starting_wire = 41
		var run_config := LevelRunBuilder.build_free_play_config(map_config)
		_runner.assert_eq(run_config.starting_standard_wire, 41, "MC14 wire override")
		var baseline = MapCatalog.free_play_map_config(&"small_open")
		_runner.assert_eq(baseline.override_starting_wire, -1, "MC14 catalog maps inherit wire")
	)

	_runner.run_case("daily_uses_catalog_not_a_second_registry", func() -> void:
		MapCatalog.reset()
		var date := {"year": 2026, "month": 3, "day": 15}
		var first = DailyChallengeGenerator.resolve_for_date(date)
		var second = DailyChallengeGenerator.resolve_for_date(date)
		_runner.assert_eq(String(first.map_id), String(second.map_id), "MC15 deterministic map")
		_runner.assert_not_null(MapCatalog.get_entry(first.map_id), "MC15 catalog entry")
		var bootstrap = RunBootstrap.from_daily(first)
		_runner.assert_true(bootstrap.validation_ok, "MC15 daily bootstrap")
		_runner.assert_eq(bootstrap.free_play_map_id, first.map_id, "MC15 bootstrap catalog id")
	)


func _run_overlay_tests() -> void:
	_runner.run_case("setup_cycles_shared_pool", func() -> void:
		MapCatalog.reset()
		var panel = FreePlaySetupPanelScript.new()
		panel._catalog_entries = MapCatalog.get_free_play_entries()
		panel.settings = FreePlaySettings.standard_defaults()
		panel.settings.demand_preset = FreePlaySettings.DemandPreset.FAST
		panel.settings.resource_preset = FreePlaySettings.ResourcePreset.SCARCE
		panel.settings.lives_mode = FreePlaySettings.LivesMode.THREE
		panel.settings.grid_mode = FreePlaySettings.GridMode.FULLY_OPEN
		panel._map_index = 0
		panel.settings.map_id = panel._catalog_entries[0].map_id
		var first_id = panel._catalog_entries[0].map_id
		panel._map_index = posmod(panel._map_index + 1, panel._catalog_entries.size())
		panel.settings.map_id = panel._catalog_entries[panel._map_index].map_id
		_runner.assert_ne(panel.settings.map_id, first_id, "MC7 cycle changes map")
		_runner.assert_eq(panel.settings.demand_preset, FreePlaySettings.DemandPreset.FAST, "MC7 demand kept")
		_runner.assert_eq(panel.settings.resource_preset, FreePlaySettings.ResourcePreset.SCARCE, "MC7 resources kept")
		_runner.assert_eq(panel.settings.lives_mode, FreePlaySettings.LivesMode.THREE, "MC7 lives kept")
		_runner.assert_eq(panel.settings.grid_mode, FreePlaySettings.GridMode.FULLY_OPEN, "MC7 grid kept")
		panel.free()
	)

	_runner.run_case("overlay_selection_updates_map_keeps_settings", func() -> void:
		MapCatalog.reset()
		var panel = FreePlaySetupPanelScript.new()
		panel._catalog_entries = MapCatalog.get_free_play_entries()
		panel.settings = FreePlaySettings.standard_defaults()
		panel.settings.demand_preset = FreePlaySettings.DemandPreset.FAST
		panel.settings.resource_preset = FreePlaySettings.ResourcePreset.SCARCE
		panel.settings.lives_mode = FreePlaySettings.LivesMode.THREE
		panel.settings.grid_mode = FreePlaySettings.GridMode.FULLY_OPEN
		panel._map_index = 0
		panel.settings.map_id = panel._catalog_entries[0].map_id
		panel._select_map_id(&"river_divide")
		_runner.assert_eq(panel.settings.map_id, &"river_divide", "MC8 selected map")
		_runner.assert_eq(panel.settings.demand_preset, FreePlaySettings.DemandPreset.FAST, "MC8 demand kept")
		_runner.assert_eq(panel.settings.resource_preset, FreePlaySettings.ResourcePreset.SCARCE, "MC8 resources kept")
		_runner.assert_eq(panel.settings.lives_mode, FreePlaySettings.LivesMode.THREE, "MC8 lives kept")
		_runner.assert_eq(panel.settings.grid_mode, FreePlaySettings.GridMode.FULLY_OPEN, "MC8 grid kept")
		panel.free()
	)

	_runner.run_case("overlay_open_blocks_underlying_and_close_keeps_map", func() -> void:
		MapCatalog.reset()
		var panel = FreePlaySetupPanelScript.new()
		panel._reload_map_pool()
		panel._sync_map_index_from_settings()
		panel._build_ui()
		panel._refresh_all()
		var previous_id = panel.settings.map_id
		panel.settings.demand_preset = FreePlaySettings.DemandPreset.RELAXED
		_runner.assert_false(panel.is_map_select_open(), "MC9 closed initially")
		panel._on_select_map_pressed()
		_runner.assert_true(panel.is_map_select_open(), "MC9 overlay opens")
		_runner.assert_true(panel._start_button.disabled, "MC9 start blocked")
		_runner.assert_true(panel.handle_back_input(), "MC9 back closes overlay")
		_runner.assert_false(panel.is_map_select_open(), "MC9 overlay closed")
		_runner.assert_eq(panel.settings.map_id, previous_id, "MC9 map unchanged")
		_runner.assert_eq(panel.settings.demand_preset, FreePlaySettings.DemandPreset.RELAXED, "MC9 settings kept")
		panel.free()
	)

	_runner.run_case("overlay_grid_uses_shared_entries", func() -> void:
		MapCatalog.reset()
		var overlay = FreePlayMapSelectOverlayScript.new()
		overlay._build_ui()
		overlay.configure_providers(
			func(_map_id: StringName) -> int: return 0,
			func(_entry) -> bool: return true,
		)
		var entries = MapCatalog.get_free_play_entries()
		overlay.open(&"small_open", entries)
		_runner.assert_eq(overlay._entries.size(), entries.size(), "MC10 overlay entry count")
		_runner.assert_eq(overlay.selected_map_id, &"small_open", "MC10 selected highlighted")
		overlay.close(false)
		overlay.free()
	)


func _run_save_compat_tests() -> void:
	_runner.run_case("personal_best_uses_stable_map_id", func() -> void:
		MapCatalog.reset()
		var map_id = &"shared_load"
		var config = MapCatalog.free_play_map_config(map_id)
		_runner.assert_not_null(config, "MC11 config")
		var settings = FreePlaySettings.standard_defaults()
		settings.map_id = map_id
		_runner.assert_eq(settings.map_id, config.map_id, "MC11 settings id matches")
		## Use a disposable key so we do not disturb real Free Play bests.
		var probe_id = &"test_map_catalog_pb"
		var maps = FreePlaySaveData.load_scores()
		maps.erase(String(probe_id))
		FreePlaySaveData.save_scores(maps)
		var result = FreePlaySaveData.record_result(probe_id, 1234, 10.0, 2, settings.to_dictionary())
		_runner.assert_eq(int(result.get("best_score", 0)), 1234, "MC11 recorded")
		_runner.assert_eq(FreePlaySaveData.get_best_score(probe_id), 1234, "MC11 lookup by id")
		maps = FreePlaySaveData.load_scores()
		maps.erase(String(probe_id))
		FreePlaySaveData.save_scores(maps)
	)
