extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")
const DailyChallengeGenerator = preload("res://scripts/run/daily_challenge_generator.gd")
const DailyChallengeSaveData = preload("res://scripts/run/daily_challenge_save_data.gd")
const DailyArchiveStats = preload("res://scripts/run/daily_archive_stats.gd")
const DailyLeaderboardService = preload("res://scripts/run/daily_leaderboard_service.gd")
const DailyArchiveCalendar = preload("res://scripts/menu/daily_archive_calendar.gd")
const RunBootstrap = preload("res://scripts/run/run_bootstrap.gd")
const MapCatalog = preload("res://scripts/map/map_catalog.gd")
const DailyMapVariants = preload("res://scripts/run/daily_map_variants.gd")
const DailyColourMapping = preload("res://scripts/run/daily_colour_mapping.gd")
const DailyChallengeArchetypes = preload("res://scripts/run/daily_challenge_archetypes.gd")
const DailyChallengePlayabilityAudit = preload("res://scripts/debug/daily_challenge_playability_audit.gd")
const DailyStartingStateReconciler = preload("res://scripts/run/daily_starting_state_reconciler.gd")
const LevelSimulation = preload("res://scripts/sim/level_simulation.gd")
const StartingEntityPlacement = preload("res://scripts/map/starting_entity_placement.gd")
const EnergyTier = preload("res://scripts/sim/energy/energy_tier.gd")
const MapDefinition = preload("res://scripts/map/map_definition.gd")
const MapTierZoneCell = preload("res://scripts/map/map_tier_zone_cell.gd")
const LevelSelectTransitionRoute = preload("res://scripts/menu/level_select_transition_route.gd")
const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const MenuTransitionControllerScript = preload("res://scripts/menu/menu_transition_controller.gd")
const FreePlaySettings = preload("res://scripts/run/free_play_settings.gd")

var _runner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	MapCatalog.reset()
	DailyMapVariants.reset()
	DailyChallengeGenerator.reset()
	_run_generator_tests()
	_run_v2_generator_tests()
	_run_colour_mapping_tests()
	_run_v2_distribution_tests()
	_run_playability_audit_tests()
	_run_reconciliation_tests()
	_run_bootstrap_tests()
	_run_save_tests()
	_run_archive_and_eligibility_tests()
	_run_route_and_menu_tests()
	_run_leaderboard_tests()
	_runner.summary("Daily Challenge tests")
	MapCatalog.reset()
	DailyMapVariants.reset()
	DailyChallengeGenerator.reset()
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_generator_tests() -> void:
	_runner.run_case("daily_ids_differ_by_date", func() -> void:
		var a := {"year": 2026, "month": 8, "day": 9}
		var b := {"year": 2026, "month": 8, "day": 10}
		_runner.assert_ne(
			String(DailyChallengeGenerator.challenge_id_for_date(a)),
			String(DailyChallengeGenerator.challenge_id_for_date(b)),
			"DC1 ids differ",
		)
		_runner.assert_ne(
			DailyChallengeGenerator.seed_for_date(a),
			DailyChallengeGenerator.seed_for_date(b),
			"DC1 seeds differ",
		)
	)

	_runner.run_case("daily_config_resolves_deterministically", func() -> void:
		var date := {"year": 2026, "month": 3, "day": 15}
		var first = DailyChallengeGenerator.resolve_for_date(date)
		var second = DailyChallengeGenerator.resolve_for_date(date)
		_runner.assert_eq(String(first.challenge_id), String(second.challenge_id), "DC2 id")
		_runner.assert_eq(first.seed, second.seed, "DC2 seed")
		_runner.assert_eq(String(first.map_id), String(second.map_id), "DC2 map")
		_runner.assert_eq(first.display_name, second.display_name, "DC2 title")
		_runner.assert_eq(first.demand_preset, second.demand_preset, "DC2 demand")
		_runner.assert_eq(first.resource_preset, second.resource_preset, "DC2 resource")
		_runner.assert_eq(first.lives_mode, second.lives_mode, "DC2 lives")
	)

	_runner.run_case("v1_historical_dates_keep_template_table", func() -> void:
		var cases: Array[Dictionary] = [
			{
				"date": {"year": 2026, "month": 1, "day": 1},
				"seed": 465992026,
				"template": &"thin_margins",
				"name": "THIN MARGINS",
				"map": &"small_open",
			},
			{
				"date": {"year": 2026, "month": 3, "day": 15},
				"seed": 395053176,
				"template": &"standard",
				"name": "GRIDLOCK",
				"map": &"small_open",
			},
			{
				"date": {"year": 2026, "month": 6, "day": 1},
				"seed": 320316990,
				"template": &"open_field",
				"name": "OPEN FIELD",
				"map": &"small_open",
			},
			{
				"date": {"year": 2026, "month": 7, "day": 4},
				"seed": 165753881,
				"template": &"rush_hour",
				"name": "RUSH HOUR",
				"map": &"shared_load",
			},
			{
				"date": {"year": 2026, "month": 9, "day": 10},
				"seed": 4111297,
				"template": &"rush_hour",
				"name": "RUSH HOUR",
				"map": &"shared_load",
			},
		]
		for case in cases:
			var date: Dictionary = case["date"]
			var config = DailyChallengeGenerator.resolve_for_date(date)
			_runner.assert_eq(config.generator_version, 1, "DCV1 version %s" % config.date_key)
			_runner.assert_eq(config.seed, int(case["seed"]), "DCV1 seed %s" % config.date_key)
			_runner.assert_eq(config.template_id, case["template"], "DCV1 template %s" % config.date_key)
			_runner.assert_eq(config.display_name, String(case["name"]), "DCV1 name %s" % config.date_key)
			_runner.assert_eq(config.map_id, case["map"], "DCV1 map %s" % config.date_key)
			_runner.assert_eq(config.map_variant_id, &"v1_default", "DCV1 variant %s" % config.date_key)
			_runner.assert_eq(config.colour_mapping_id, &"identity", "DCV1 colour %s" % config.date_key)
			var bootstrap = RunBootstrap.from_daily(config)
			_runner.assert_eq(bootstrap.run_config.starting_sinks.size(), 2, "DCV1 two sinks %s" % config.date_key)
			_runner.assert_eq(bootstrap.run_config.starting_sinks[0].cell_x, -3, "DCV1 sink a %s" % config.date_key)
			_runner.assert_eq(bootstrap.run_config.starting_sinks[1].cell_x, 3, "DCV1 sink b %s" % config.date_key)
	)

	_runner.run_case("daily_references_shared_map_catalogue", func() -> void:
		MapCatalog.ensure_built()
		var config = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 1, "day": 1})
		var entry = MapCatalog.get_entry(config.map_id)
		_runner.assert_true(entry != null, "DC3 catalogue entry")
		_runner.assert_true(entry.map_definition != null, "DC3 map definition")
	)


func _run_bootstrap_tests() -> void:
	_runner.run_case("starting_daily_creates_daily_mode", func() -> void:
		var config = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 6, "day": 1})
		var bootstrap = RunBootstrap.from_daily(config)
		_runner.assert_true(bootstrap.validation_ok, "DC4 validation")
		_runner.assert_true(bootstrap.is_daily(), "DC4 mode daily")
		_runner.assert_false(bootstrap.is_free_play(), "DC4 not free play")
		_runner.assert_false(bootstrap.is_campaign(), "DC4 not campaign")
		_runner.assert_eq(bootstrap.mode, RunBootstrap.Mode.DAILY, "DC4 enum")
		_runner.assert_eq(bootstrap.authored_run_seed, config.seed, "DC4 seed locked")
		_runner.assert_true(bootstrap.is_endless(), "DC4 endless")
		_runner.assert_eq(bootstrap.free_play_map_id, config.map_id, "DC4 map id from catalog")
		_runner.assert_not_null(MapCatalog.get_entry(config.map_id), "DC4 catalog lookup")
		_runner.assert_eq(
			bootstrap.map_definition.map_id,
			MapCatalog.get_entry(config.map_id).map_id,
			"DC4 geometry from catalog",
		)
	)

	_runner.run_case("daily_run_has_no_player_editable_settings", func() -> void:
		var config = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 7, "day": 4})
		var bootstrap = RunBootstrap.from_daily(config)
		_runner.assert_true(bootstrap.free_play_settings != null, "DC5 settings present")
		## Fixed by challenge — no custom quick-preset path; modifiers stay empty.
		_runner.assert_true(bootstrap.free_play_settings.modifiers.is_empty(), "DC5 no modifiers")
		_runner.assert_eq(
			bootstrap.free_play_settings.demand_preset,
			config.demand_preset,
			"DC5 demand fixed",
		)
		_runner.assert_eq(
			bootstrap.free_play_settings.lives_mode,
			config.lives_mode,
			"DC5 lives fixed",
		)
	)

	_runner.run_case("date_rollover_does_not_mutate_active_daily_run", func() -> void:
		var day_a := {"year": 2026, "month": 8, "day": 9}
		var day_b := {"year": 2026, "month": 8, "day": 10}
		var started = DailyChallengeGenerator.resolve_for_date(day_a)
		var bootstrap = RunBootstrap.from_daily(started)
		var later_menu = DailyChallengeGenerator.resolve_for_date(day_b)
		_runner.assert_ne(String(started.challenge_id), String(later_menu.challenge_id), "DC6 dates differ")
		_runner.assert_eq(
			String(bootstrap.daily_challenge_id),
			String(started.challenge_id),
			"DC6 active id unchanged",
		)
		_runner.assert_eq(bootstrap.authored_run_seed, started.seed, "DC6 active seed unchanged")
	)


func _run_save_tests() -> void:
	_runner.run_case("player_best_updates_only_when_score_increases", func() -> void:
		## Use isolated path via direct dictionary round-trip semantics.
		var challenge_id := &"daily_test_best_only"
		var first = DailyChallengeSaveData.record_result(challenge_id, 1000, 30.0, 2)
		_runner.assert_true(first.get("is_new_best", false), "DC7 first is best")
		_runner.assert_eq(int(first.get("best_score", 0)), 1000, "DC7 best 1000")
		var lower = DailyChallengeSaveData.record_result(challenge_id, 800, 20.0, 1)
		_runner.assert_false(lower.get("is_new_best", true), "DC7 lower not best")
		_runner.assert_eq(int(lower.get("best_score", 0)), 1000, "DC7 keeps 1000")
		var higher = DailyChallengeSaveData.record_result(challenge_id, 1200, 40.0, 3)
		_runner.assert_true(higher.get("is_new_best", false), "DC7 higher is best")
		_runner.assert_eq(int(higher.get("best_score", 0)), 1200, "DC7 best 1200")
		## Cleanup test key from user save.
		_erase_challenge_score(challenge_id)
	)

	_runner.run_case("v1_daily_save_migrates_to_personal_and_official", func() -> void:
		var challenge_id := "daily_test_migrate_v1"
		var migrated: Dictionary = DailyChallengeSaveData.migrate_legacy_to_v3({
			challenge_id: {
				"best_score": 900,
				"best_time": 12.0,
				"attempts": 2,
			},
		})
		_runner.assert_eq(
			DailyChallengeSaveData.get_personal_best(StringName(challenge_id), migrated),
			900,
			"DC13 personal migrated",
		)
		_runner.assert_eq(
			DailyChallengeSaveData.get_official_best(StringName(challenge_id), migrated),
			900,
			"DC13 official migrated",
		)
		var entry: Dictionary = migrated[challenge_id]
		_runner.assert_eq(int(entry.get("best_score", 0)), 900, "DC13 compat best_score")
		_runner.assert_eq(int(entry.get("attempts", 0)), 2, "DC13 attempts preserved")
	)

	_runner.run_case("archived_run_improves_personal_not_official", func() -> void:
		var challenge_id := &"daily_test_archive_pb"
		var official = DailyChallengeSaveData.record_result(
			challenge_id, 900, 30.0, 1, {"official_daily_rank": 28}, true
		)
		_runner.assert_eq(int(official.get("official_daily_score", 0)), 900, "DC14 official 900")
		_runner.assert_eq(int(official.get("official_daily_rank", 0)), 28, "DC14 rank 28")
		var archive = DailyChallengeSaveData.record_result(
			challenge_id, 1200, 40.0, 2, {}, false
		)
		_runner.assert_true(bool(archive.get("is_new_personal_best", false)), "DC14 personal up")
		_runner.assert_false(bool(archive.get("is_new_official_best", true)), "DC14 not official")
		_runner.assert_eq(int(archive.get("personal_best_score", 0)), 1200, "DC14 PB 1200")
		_runner.assert_eq(int(archive.get("official_daily_score", 0)), 900, "DC14 official stays 900")
		_runner.assert_eq(DailyChallengeSaveData.get_daily_rank(challenge_id), 28, "DC14 rank frozen")
		_runner.assert_eq(DailyChallengeSaveData.get_daily_score(challenge_id), 900, "DC14 day score frozen")
		_runner.assert_eq(DailyChallengeSaveData.get_personal_best(challenge_id), 1200, "DC14 PB getter")
		_erase_challenge_score(challenge_id)
	)

	_runner.run_case("scores_are_isolated_by_challenge_id", func() -> void:
		var id_a := &"daily_test_iso_a"
		var id_b := &"daily_test_iso_b"
		DailyChallengeSaveData.record_result(id_a, 500, 10.0, 1, {}, true)
		DailyChallengeSaveData.record_result(id_b, 800, 10.0, 1, {}, true)
		_runner.assert_eq(DailyChallengeSaveData.get_personal_best(id_a), 500, "DC15 a")
		_runner.assert_eq(DailyChallengeSaveData.get_personal_best(id_b), 800, "DC15 b")
		_erase_challenge_score(id_a)
		_erase_challenge_score(id_b)
	)


func _run_archive_and_eligibility_tests() -> void:
	_runner.run_case("same_date_always_regenerates_same_challenge", func() -> void:
		var date := {"year": 2026, "month": 8, "day": 9}
		var first = DailyChallengeGenerator.resolve_for_date(date)
		var second = DailyChallengeGenerator.resolve_for_date(date)
		_runner.assert_eq(String(first.challenge_id), String(second.challenge_id), "DC16 id")
		_runner.assert_eq(first.seed, second.seed, "DC16 seed")
		_runner.assert_eq(first.display_name, second.display_name, "DC16 name")
		_runner.assert_eq(String(first.map_id), String(second.map_id), "DC16 map")
		_runner.assert_eq(first.template_id, second.template_id, "DC16 template")
	)

	_runner.run_case("previous_date_can_start_challenge", func() -> void:
		var yesterday := DailyChallengeGenerator.add_days(
			DailyChallengeGenerator.local_date_dict(),
			-1,
		)
		var config = DailyChallengeGenerator.resolve_for_date(yesterday)
		var bootstrap = RunBootstrap.from_daily(config)
		_runner.assert_true(bootstrap.validation_ok, "DC17 validation")
		_runner.assert_true(bootstrap.is_daily(), "DC17 daily mode")
		_runner.assert_eq(String(bootstrap.daily_date_key), config.date_key, "DC17 date key")
		_runner.assert_false(bootstrap.leaderboard_eligible, "DC17 archived not eligible")
	)

	_runner.run_case("future_date_rejected_by_archive_flow", func() -> void:
		var tomorrow := DailyChallengeGenerator.add_days(
			DailyChallengeGenerator.local_date_dict(),
			1,
		)
		_runner.assert_false(
			DailyChallengeGenerator.can_select_date(tomorrow),
			"DC18 cannot select future",
		)
		var tree: SceneTree = RunTestContext.scene_tree
		var panel_script = load("res://scripts/menu/daily_setup_panel.gd")
		var panel = panel_script.new()
		tree.root.add_child(panel)
		_runner.assert_false(panel.select_challenge_date(tomorrow), "DC18 panel rejects future")
		_runner.assert_true(panel.is_selected_today(), "DC18 stays on today")
		panel.queue_free()
	)

	_runner.run_case("today_run_is_leaderboard_eligible", func() -> void:
		var today := DailyChallengeGenerator.local_date_dict()
		var config = DailyChallengeGenerator.resolve_for_date(today)
		var bootstrap = RunBootstrap.from_daily(config, today)
		_runner.assert_true(bootstrap.leaderboard_eligible, "DC19 eligible")
		_runner.assert_eq(
			bootstrap.daily_started_at_date_key,
			DailyChallengeGenerator.date_key_from_dict(today),
			"DC19 started_at",
		)
		_runner.assert_true(
			bool(bootstrap.run_config.free_play_settings.get("leaderboard_eligible", false)),
			"DC19 settings flag",
		)
	)

	_runner.run_case("archived_run_is_not_leaderboard_eligible", func() -> void:
		var today := {"year": 2026, "month": 8, "day": 12}
		var archived := {"year": 2026, "month": 8, "day": 9}
		var config = DailyChallengeGenerator.resolve_for_date(archived)
		var bootstrap = RunBootstrap.from_daily(config, today)
		_runner.assert_false(bootstrap.leaderboard_eligible, "DC20 not eligible")
		_runner.assert_false(
			DailyLeaderboardService.create_default().submit_score_if_eligible(
				config.leaderboard_id,
				1200,
				bootstrap.leaderboard_eligible,
			),
			"DC20 submit blocked",
		)
	)

	_runner.run_case("run_started_before_midnight_stays_eligible", func() -> void:
		var start_day := {"year": 2026, "month": 8, "day": 10}
		var next_day := {"year": 2026, "month": 8, "day": 11}
		var config = DailyChallengeGenerator.resolve_for_date(start_day)
		var bootstrap = RunBootstrap.from_daily(config, start_day)
		_runner.assert_true(bootstrap.leaderboard_eligible, "DC21 eligible at start")
		## Simulate calendar rollover after start — stored flag must remain true.
		var menu_now = DailyChallengeGenerator.resolve_for_date(next_day)
		_runner.assert_ne(String(menu_now.challenge_id), String(config.challenge_id), "DC21 day changed")
		_runner.assert_true(bootstrap.leaderboard_eligible, "DC21 still eligible")
		_runner.assert_eq(
			bootstrap.daily_started_at_date_key,
			DailyChallengeGenerator.date_key_from_dict(start_day),
			"DC21 started_at frozen",
		)
		_runner.assert_eq(String(bootstrap.daily_challenge_id), String(config.challenge_id), "DC21 id frozen")
	)

	_runner.run_case("archive_list_excludes_future_and_defaults_today", func() -> void:
		var today := {"year": 2026, "month": 8, "day": 10}
		var dates: Array[Dictionary] = DailyChallengeGenerator.list_archive_dates(30, today)
		_runner.assert_eq(dates.size(), 31, "DC22 today + 30 previous")
		_runner.assert_true(DailyChallengeGenerator.is_same_date(dates[0], today), "DC22 today first")
		for date in dates:
			_runner.assert_false(
				DailyChallengeGenerator.is_future_date(date, today),
				"DC22 no future",
			)
	)

	_runner.run_case("selecting_archived_challenge_updates_preview", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var panel_script = load("res://scripts/menu/daily_setup_panel.gd")
		var panel = panel_script.new()
		tree.root.add_child(panel)
		_runner.assert_true(panel.is_selected_today(), "DC23 default today")
		_runner.assert_eq(panel._status_badge.text, "TODAY · OFFICIAL", "DC23 today badge")
		_runner.assert_true(panel._archive_button != null, "DC23 archive button")
		_runner.assert_eq(panel._archive_button.text, "Archive", "DC23 archive label")
		var yesterday := DailyChallengeGenerator.add_days(
			DailyChallengeGenerator.local_date_dict(),
			-1,
		)
		var archived = DailyChallengeGenerator.resolve_for_date(yesterday)
		panel.open_archive()
		_runner.assert_true(panel.is_archive_open(), "DC23 archive opens")
		_runner.assert_true(panel.select_challenge_date(yesterday), "DC23 select archive")
		panel.close_archive()
		_runner.assert_false(panel.is_archive_open(), "DC23 archive closes")
		_runner.assert_false(panel.is_selected_today(), "DC23 not today")
		_runner.assert_eq(panel.challenge_config.display_name, archived.display_name, "DC23 title")
		_runner.assert_eq(String(panel.challenge_config.map_id), String(archived.map_id), "DC23 map")
		_runner.assert_eq(panel._status_badge.text, "ARCHIVED CHALLENGE", "DC23 archived badge")
		_runner.assert_true(panel._archive_note.visible, "DC23 archive note")
		_runner.assert_eq(panel._leaderboard_status.text, "ARCHIVED", "DC23 LB archived")
		_runner.assert_true(panel._leaderboard_practice_note.visible, "DC23 practice note")
		_runner.assert_true(panel._daily_rank_label.text.begins_with("Daily Rank:"), "DC23 rank label")
		_runner.assert_true(panel._daily_score_label.text.begins_with("Daily Score:"), "DC23 day score label")
		_runner.assert_true(
			panel._personal_best_label.text.begins_with("Personal Best:"),
			"DC23 PB label",
		)
		panel.queue_free()
	)

	_runner.run_case("archive_year_overview_and_month_navigation", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		var panel_script = load("res://scripts/menu/daily_setup_panel.gd")
		var panel = panel_script.new()
		tree.root.add_child(panel)
		panel.open_archive()
		var calendar = panel._archive_calendar
		_runner.assert_true(calendar != null and calendar.is_open(), "DC24 archive open")
		_runner.assert_eq(
			calendar.get_view_mode_for_tests(),
			DailyArchiveCalendar.ViewMode.YEAR_OVERVIEW,
			"DC24 opens year overview",
		)
		_runner.assert_eq(calendar.get_month_card_count_for_tests(), 12, "DC24 twelve month cards")
		_runner.assert_eq(calendar.get_panel_size_for_tests(), Vector2(1120, 780), "DC24 fixed panel size")

		var today := DailyChallengeGenerator.local_date_dict()
		var today_month: int = int(today.get("month", 1))
		var future_month: int = today_month + 1 if today_month < 12 else -1
		if future_month > 0:
			_runner.assert_false(
				calendar.is_month_card_enabled_for_tests(future_month),
				"DC24 future month disabled",
			)
			_runner.assert_false(calendar.open_month_for_tests(future_month), "DC24 future click blocked")
		_runner.assert_true(calendar.is_month_card_enabled_for_tests(today_month), "DC24 current month enabled")
		_runner.assert_true(calendar.open_month_for_tests(today_month), "DC24 open current month")
		_runner.assert_eq(
			calendar.get_view_mode_for_tests(),
			DailyArchiveCalendar.ViewMode.MONTH_CALENDAR,
			"DC24 month calendar",
		)
		_runner.assert_eq(calendar.get_grid_slot_count_for_tests(), 42, "DC24 fixed day grid")

		calendar.set_year_scroll_for_tests(40.0)
		var year_before: int = calendar.get_view_year_for_tests()
		calendar.return_to_year_overview_for_tests()
		_runner.assert_eq(
			calendar.get_view_mode_for_tests(),
			DailyArchiveCalendar.ViewMode.YEAR_OVERVIEW,
			"DC24 back to year",
		)
		_runner.assert_eq(calendar.get_view_year_for_tests(), year_before, "DC24 year preserved")

		calendar.shift_year_for_tests(1)
		_runner.assert_eq(calendar.get_view_year_for_tests(), year_before, "DC24 cannot go past current year")
		var earliest = DailyChallengeGenerator.get_archive_earliest_date()
		var earliest_year: int = int(earliest.get("year", 2026))
		while calendar.get_view_year_for_tests() > earliest_year:
			calendar.shift_year_for_tests(-1)
		_runner.assert_eq(calendar.get_view_year_for_tests(), earliest_year, "DC24 earliest year")
		calendar.shift_year_for_tests(-1)
		_runner.assert_eq(calendar.get_view_year_for_tests(), earliest_year, "DC24 cannot go earlier")
		_runner.assert_false(
			DailyChallengeGenerator.can_select_date({"year": 2025, "month": 12, "day": 31}),
			"DC24 before archive start blocked",
		)
		if earliest_year == int(today.get("year", 2026)) and int(earliest.get("month", 1)) > 1:
			_runner.assert_false(
				calendar.is_month_card_enabled_for_tests(1),
				"DC24 pre-archive month disabled",
			)
		calendar.close_calendar()
		panel.queue_free()
	)

	_runner.run_case("archive_year_and_month_summary_stats", func() -> void:
		var today := {"year": 2026, "month": 8, "day": 20}
		var scores := {}
		## Aug 9: rank 28 score 900
		var id_a := String(DailyChallengeGenerator.challenge_id_for_date({"year": 2026, "month": 8, "day": 9}))
		scores[id_a] = {
			"official_daily_rank": 28,
			"official_daily_score": 900,
			"personal_best_score": 900,
			"attempts": 1,
		}
		## Aug 17: rank 12 score 1200  (best rank + contributes to best score)
		var id_b := String(DailyChallengeGenerator.challenge_id_for_date({"year": 2026, "month": 8, "day": 17}))
		var name_b: String = DailyChallengeGenerator.resolve_for_date(
			{"year": 2026, "month": 8, "day": 17}
		).display_name
		scores[id_b] = {
			"official_daily_rank": 12,
			"official_daily_score": 1200,
			"personal_best_score": 1500,
			"attempts": 2,
		}
		## July 4: rank 40 score 4820 (year best score)
		var id_c := String(DailyChallengeGenerator.challenge_id_for_date({"year": 2026, "month": 7, "day": 4}))
		scores[id_c] = {
			"official_daily_rank": 40,
			"official_daily_score": 4820,
			"personal_best_score": 4820,
			"attempts": 1,
		}

		var month := DailyArchiveStats.summarize_month(2026, 8, today, scores)
		_runner.assert_eq(int(month.get("best_rank", 0)), 12, "DC25 month best rank")
		_runner.assert_eq(int(month.get("best_rank_date", {}).get("day", 0)), 17, "DC25 month best day")
		_runner.assert_eq(String(month.get("best_rank_challenge_name", "")), name_b, "DC25 month challenge")
		_runner.assert_eq(int(month.get("played", 0)), 2, "DC25 month played")
		_runner.assert_eq(int(month.get("valid", 0)), 20, "DC25 month valid through Aug 20")
		_runner.assert_eq(int(month.get("best_daily_score", 0)), 1200, "DC25 month best score")
		_runner.assert_true(bool(month.get("enabled", false)), "DC25 August enabled")

		var future := DailyArchiveStats.summarize_month(2026, 11, today, scores)
		_runner.assert_false(bool(future.get("enabled", true)), "DC25 November disabled")
		_runner.assert_eq(int(future.get("valid", -1)), 0, "DC25 future valid 0")

		var year := DailyArchiveStats.summarize_year(2026, today, scores)
		_runner.assert_eq(int(year.get("best_rank", 0)), 12, "DC25 year best rank")
		_runner.assert_eq(int(year.get("best_rank_date", {}).get("day", 0)), 17, "DC25 year best day")
		_runner.assert_eq(String(year.get("best_rank_challenge_name", "")), name_b, "DC25 year challenge")
		_runner.assert_eq(int(year.get("played", 0)), 3, "DC25 year played")
		_runner.assert_eq(int(year.get("best_daily_score", 0)), 4820, "DC25 year best score")
		_runner.assert_eq(int(year.get("best_month", 0)), 7, "DC25 best month by score")
		_runner.assert_true(int(year.get("valid", 0)) >= 20, "DC25 year valid days")
	)


func _erase_challenge_score(challenge_id: StringName) -> void:
	var scores: Dictionary = DailyChallengeSaveData.load_scores()
	scores.erase(String(challenge_id))
	DailyChallengeSaveData.save_scores(scores)


func _run_route_and_menu_tests() -> void:
	_runner.run_case("cyan_route_is_left_then_up", func() -> void:
		var route := LevelSelectTransitionRoute.new()
		var start := Vector2(1400.0, 500.0)
		var end := Vector2(960.0, -200.0)
		var points: Array[Vector2] = route.build_daily_route(start, end)
		_runner.assert_eq(points.size(), 3, "DC8 three points")
		_runner.assert_true(route.validate_cardinal_route(points), "DC8 cardinal")
		_runner.assert_true(points[1].x < points[0].x, "DC8 first leg left")
		_runner.assert_true(is_equal_approx(points[1].y, points[0].y), "DC8 horizontal")
		_runner.assert_true(is_equal_approx(points[1].x, points[2].x), "DC8 corridor x")
		_runner.assert_true(points[2].y < points[1].y, "DC8 second leg up")
		route.free()
	)

	_runner.run_case("daily_back_skip_returns_to_main_menu", func() -> void:
		var controller = MenuTransitionControllerScript.new()
		controller.menu_state = MenuStateScript.State.MOVING_TO_DAILY
		controller.complete_open_daily_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.DAILY, "DC9 open")
		controller.menu_state = MenuStateScript.State.MOVING_FROM_DAILY
		controller.complete_return_from_daily_immediately()
		_runner.assert_eq(controller.menu_state, MenuStateScript.State.MAIN_MENU, "DC9 back")
		controller.free()
	)

	_runner.run_case("daily_section_positioned_above_main_menu", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "DC10 scene tree")
			return
		var menu_scene = preload("res://scenes/menu/main_menu.tscn")
		var menu = menu_scene.instantiate()
		tree.root.add_child(menu)
		var world: Node2D = menu.get_menu_world()
		var main_section: Control = world.get_node_or_null("MainMenuSection")
		var daily_section: Control = world.get_node_or_null("DailySection")
		_runner.assert_true(main_section != null, "DC10 main section")
		_runner.assert_true(daily_section != null, "DC10 daily section")
		_runner.assert_true(daily_section.position.y < main_section.position.y, "DC10 above")
		_runner.assert_true(daily_section.position.y < 0.0, "DC10 negative y")
		menu.queue_free()
	)


func _run_leaderboard_tests() -> void:
	_runner.run_case("leaderboard_offline_state", func() -> void:
		var service = DailyLeaderboardService.create_default()
		_runner.assert_false(service.is_online(), "DC11 offline")
		_runner.assert_true(service.fetch_top_entries("daily_2026_08_09").is_empty(), "DC11 empty")
		_runner.assert_true(service.fetch_player_entry("daily_2026_08_09") == null, "DC11 no player")
		_runner.assert_true(service.get_status_message().contains("Coming soon"), "DC11 message")
	)

	_runner.run_case("leaderboard_panel_keeps_placeholder_rows", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "DC11b scene tree")
			return
		var panel_script = load("res://scripts/menu/daily_setup_panel.gd")
		var panel = panel_script.new()
		tree.root.add_child(panel)
		_runner.assert_eq(panel._LEADERBOARD_ROWS, 10, "DC11b ten rows")
		_runner.assert_eq(panel._leaderboard_rows.size(), 10, "DC11b row widgets")
		_runner.assert_true(panel._preview_frame != null, "DC11b preview frame")
		_runner.assert_true(
			panel._preview_frame.custom_minimum_size.y >= 300.0,
			"DC11b large preview",
		)
		## Offline refresh keeps rank placeholders, not a blank board.
		panel._refresh_leaderboard()
		var first: Dictionary = panel._leaderboard_rows[0]
		_runner.assert_eq(first["rank"].text, "1", "DC11b rank 1")
		_runner.assert_eq(first["name"].text, "—", "DC11b name placeholder")
		_runner.assert_eq(first["score"].text, "—", "DC11b score placeholder")
		_runner.assert_eq(panel._leaderboard_status.text, "Offline", "DC11b offline chrome")
		## Pinned player row sits above the scrollable body.
		_runner.assert_true(panel._player_row_panel != null, "DC11b pinned player panel")
		_runner.assert_true(panel._leaderboard_scroll != null, "DC11b scroll body")
		_runner.assert_eq(panel._player_name_label.text, "YOU", "DC11b pinned name")
		_runner.assert_eq(panel._player_rank_label.text, "—", "DC11b pinned rank placeholder")
		_runner.assert_eq(panel._player_score_label.text, "—", "DC11b pinned score placeholder")
		_runner.assert_true(
			panel._player_row_panel.get_parent() != panel._leaderboard_scroll,
			"DC11b pinned outside scroll",
		)
		_runner.assert_true(
			panel._leaderboard_rows[0]["panel"].get_parent().get_parent() == panel._leaderboard_scroll,
			"DC11b body rows inside scroll",
		)
		_runner.assert_true(panel._ROW_SIZE >= 20, "DC11b readable row font")
		_runner.assert_true(panel._ROW_HEIGHT >= 40.0, "DC11b taller rows")
		_runner.assert_true(panel._power_anchor.offset_top >= 12.0, "DC11b diamond lowered")
		_runner.assert_true(panel._archive_button != null, "DC11b archive button")
		_runner.assert_true(panel._archive_calendar != null, "DC11b archive calendar")
		_runner.assert_false(panel.is_archive_open(), "DC11b archive closed by default")
		_runner.assert_true(panel.get_node_or_null("ArchiveScroll") == null, "DC11b no left history list")
		panel.queue_free()
	)

	_runner.run_case("campaign_and_free_play_modes_unchanged", func() -> void:
		var free_play_settings = FreePlaySettings.standard_defaults()
		free_play_settings.map_id = &"small_open"
		var map_config = MapCatalog.free_play_map_config(&"small_open")
		var fp = RunBootstrap.from_free_play_settings(map_config, free_play_settings)
		_runner.assert_true(fp.is_free_play(), "DC12 free play")
		_runner.assert_false(fp.is_daily(), "DC12 free play not daily")
	)


func _run_v2_generator_tests() -> void:
	var v2_start := {"year": 2026, "month": 9, "day": 11}

	_runner.run_case("v2_same_date_resolves_identically", func() -> void:
		var first = DailyChallengeGenerator.resolve_for_date(v2_start)
		var second = DailyChallengeGenerator.resolve_for_date(v2_start)
		_runner.assert_eq(first.generator_version, 2, "DCV2 version")
		_runner.assert_eq(String(first.challenge_id), String(second.challenge_id), "DCV2 id")
		_runner.assert_eq(first.seed, second.seed, "DCV2 run seed")
		_runner.assert_eq(String(first.archetype_id), String(second.archetype_id), "DCV2 archetype")
		_runner.assert_eq(String(first.map_id), String(second.map_id), "DCV2 map")
		_runner.assert_eq(String(first.map_variant_id), String(second.map_variant_id), "DCV2 variant")
		_runner.assert_eq(String(first.colour_mapping_id), String(second.colour_mapping_id), "DCV2 colour id")
		_runner.assert_eq(str(first.colour_map), str(second.colour_map), "DCV2 colour map")
		_runner.assert_eq(first.demand_preset, second.demand_preset, "DCV2 demand")
		_runner.assert_eq(first.starting_wire, second.starting_wire, "DCV2 wire")
		_runner.assert_eq(first.starting_entities.size(), second.starting_entities.size(), "DCV2 entities")
		_runner.assert_eq(
			first.seed,
			DailyChallengeGenerator.derive_stream_seed(
				DailyChallengeGenerator.seed_for_date(v2_start),
				DailyChallengeGenerator.STREAM_RUN,
			),
			"DCV2 run seed independent of variant count",
		)
		_runner.assert_true(first.rule_lines.size() > 0, "DCV2 derived rules")
	)

	_runner.run_case("v2_dates_can_resolve_different_archetypes_maps_variants", func() -> void:
		var dates: Array[Dictionary] = [
			{"year": 2026, "month": 9, "day": 11},
			{"year": 2026, "month": 9, "day": 12},
			{"year": 2026, "month": 10, "day": 1},
			{"year": 2026, "month": 12, "day": 25},
			{"year": 2027, "month": 1, "day": 1},
			{"year": 2027, "month": 3, "day": 15},
			{"year": 2027, "month": 6, "day": 1},
			{"year": 2027, "month": 8, "day": 20},
		]
		var archetypes: Dictionary = {}
		var maps: Dictionary = {}
		var variants: Dictionary = {}
		for date in dates:
			var config = DailyChallengeGenerator.resolve_for_date(date)
			_runner.assert_eq(config.generator_version, 2, "DCV2b version %s" % config.date_key)
			archetypes[String(config.archetype_id)] = true
			maps[String(config.map_id)] = true
			variants["%s:%s" % [String(config.map_id), String(config.map_variant_id)]] = true
			_runner.assert_true(
				DailyChallengeGenerator.generator_version_for_date(date) == 2,
				"DCV2b cutoff %s" % config.date_key,
			)
		_runner.assert_true(archetypes.size() > 1, "DCV2b multiple archetypes")
		_runner.assert_true(maps.size() > 1, "DCV2b multiple maps")
		_runner.assert_true(variants.size() > 1, "DCV2b multiple variants")
	)

	_runner.run_case("v2_preview_entities_match_gameplay", func() -> void:
		var config = DailyChallengeGenerator.resolve_for_date(v2_start)
		var bootstrap = RunBootstrap.from_daily(config)
		_runner.assert_true(bootstrap.validation_ok, "DCV2c bootstrap")
		_runner.assert_true(config.starting_entities.size() > 0, "DCV2c challenge entities")
		_runner.assert_eq(
			bootstrap.run_config.starting_sinks.size(),
			_count_sinks(config.starting_entities),
			"DCV2c sink count",
		)
		for entity in config.starting_entities:
			_runner.assert_true(
				_run_has_entity(bootstrap.run_config, entity),
				"DCV2c gameplay has %s" % _entity_key(entity),
			)
		var tree: SceneTree = RunTestContext.scene_tree
		var panel_script = load("res://scripts/menu/daily_setup_panel.gd")
		var panel = panel_script.new()
		tree.root.add_child(panel)
		_runner.assert_true(panel.select_challenge_date(v2_start), "DCV2c select")
		var preview: Array = panel._preview_starting_entities(panel.challenge_config, null)
		_runner.assert_eq(preview.size(), config.starting_entities.size(), "DCV2c preview count")
		for index in range(preview.size()):
			_runner.assert_eq(
				_entity_key(preview[index]),
				_entity_key(config.starting_entities[index]),
				"DCV2c preview entity %d" % index,
			)
		panel.queue_free()
	)

	_runner.run_case("v2_restart_preserves_run_seed", func() -> void:
		var tree: SceneTree = RunTestContext.scene_tree
		if tree == null or tree.root == null:
			_runner.assert_true(false, "DCV2d no scene tree")
			return
		_purge_daily_sims(tree)
		var config = DailyChallengeGenerator.resolve_for_date(v2_start)
		var bootstrap = RunBootstrap.from_daily(config)
		var sim = LevelSimulation.new()
		sim.autostart_run = false
		sim.process_mode = Node.PROCESS_MODE_DISABLED
		tree.root.add_child(sim)
		_runner.assert_true(sim.run_director.start_from_bootstrap(bootstrap), "DCV2d start")
		var seed_before: int = sim.run_director.config.run_seed
		_runner.assert_eq(seed_before, config.seed, "DCV2d authored seed")
		_runner.assert_true(sim.run_director.restart_run(), "DCV2d restart")
		_runner.assert_eq(sim.run_director.config.run_seed, seed_before, "DCV2d seed preserved")
		_runner.assert_eq(sim.run_director.rng.seed, seed_before, "DCV2d rng seed preserved")
		_purge_daily_sims(tree)
	)

	_runner.run_case("v2_archive_reconstruction_matches", func() -> void:
		var first = DailyChallengeGenerator.resolve_for_date(v2_start)
		var reconstructed = DailyChallengeGenerator.resolve_for_date(v2_start)
		_runner.assert_eq(String(first.archetype_id), String(reconstructed.archetype_id), "DCV2e archetype")
		_runner.assert_eq(String(first.map_id), String(reconstructed.map_id), "DCV2e map")
		_runner.assert_eq(String(first.map_variant_id), String(reconstructed.map_variant_id), "DCV2e variant")
		_runner.assert_eq(first.seed, reconstructed.seed, "DCV2e seed")
		_runner.assert_eq(first.starting_wire, reconstructed.starting_wire, "DCV2e wire")
		_runner.assert_eq(first.lives_mode, reconstructed.lives_mode, "DCV2e lives")
		var tree: SceneTree = RunTestContext.scene_tree
		var panel_script = load("res://scripts/menu/daily_setup_panel.gd")
		var panel = panel_script.new()
		tree.root.add_child(panel)
		_runner.assert_true(panel.select_challenge_date(v2_start), "DCV2e select archive date")
		_runner.assert_eq(String(panel.challenge_config.archetype_id), String(first.archetype_id), "DCV2e panel archetype")
		_runner.assert_eq(String(panel.challenge_config.map_variant_id), String(first.map_variant_id), "DCV2e panel variant")
		_runner.assert_eq(panel.challenge_config.seed, first.seed, "DCV2e panel seed")
		panel.queue_free()
	)

	_runner.run_case("v2_inventory_overrides_reach_run_config", func() -> void:
		var config = DailyChallengeGenerator.resolve_for_date(v2_start)
		config.starting_wire = 41
		config.starting_generator_tokens_t1 = 2
		config.starting_generator_tokens_t2 = 1
		config.starting_step_up_transformer_tokens = 3
		config.starting_step_down_transformer_tokens = 4
		config.starting_power_line_count = 5
		config.starting_demolish_tokens = 6
		var bootstrap = RunBootstrap.from_daily(config)
		_runner.assert_true(bootstrap.validation_ok, "DCV2f bootstrap")
		_runner.assert_eq(bootstrap.run_config.starting_standard_wire, 41, "DCV2f wire")
		_runner.assert_eq(bootstrap.run_config.starting_generator_tokens_t1, 2, "DCV2f gen t1")
		_runner.assert_eq(bootstrap.run_config.starting_generator_tokens_t2, 1, "DCV2f gen t2")
		_runner.assert_eq(bootstrap.run_config.starting_step_up_transformer_tokens, 3, "DCV2f step up")
		_runner.assert_eq(bootstrap.run_config.starting_step_down_transformer_tokens, 4, "DCV2f step down")
		_runner.assert_eq(bootstrap.run_config.starting_power_line_count, 5, "DCV2f power lines")
		_runner.assert_eq(bootstrap.run_config.starting_demolish_tokens, 6, "DCV2f removers")
	)

	_runner.run_case("v2_variant_cells_are_land", func() -> void:
		MapCatalog.ensure_built()
		var checked: int = 0
		for entry in MapCatalog.get_all_entries():
			if entry == null:
				continue
			for variant in DailyMapVariants.variants_for(entry.map_id):
				var invalid: Array[Vector2i] = DailyMapVariants.land_cells_invalid(entry.map_id, variant)
				_runner.assert_eq(
					invalid.size(),
					0,
					"DCV2g %s/%s water %s" % [String(entry.map_id), String(variant.variant_id), str(invalid)],
				)
				checked += 1
		_runner.assert_true(checked >= 30, "DCV2g variants authored")
	)


func _run_v2_distribution_tests() -> void:
	var v2_start := {"year": 2026, "month": 9, "day": 11}

	_runner.run_case("v2_shuffle_bag_contains_each_archetype_once_per_block", func() -> void:
		for block in range(3):
			var seen: Dictionary = {}
			for slot in range(8):
				var date: Dictionary = DailyChallengeGenerator.add_days(v2_start, block * 8 + slot)
				var config = DailyChallengeGenerator.resolve_for_date(date)
				var archetype_id := String(config.archetype_id)
				_runner.assert_false(
					seen.has(archetype_id),
					"DCV2h block %d duplicate %s" % [block, archetype_id],
				)
				seen[archetype_id] = true
				_runner.assert_eq(
					config.seed,
					DailyChallengeGenerator.derive_stream_seed(
						DailyChallengeGenerator.seed_for_date(date),
						DailyChallengeGenerator.STREAM_RUN,
					),
					"DCV2h run seed %s" % config.date_key,
				)
			_runner.assert_eq(seen.size(), 8, "DCV2h block %d has 8 archetypes" % block)
		var first = DailyChallengeGenerator.resolve_for_date(v2_start)
		var second = DailyChallengeGenerator.resolve_for_date(v2_start)
		_runner.assert_eq(String(first.archetype_id), String(second.archetype_id), "DCV2h bag det")
		_runner.assert_eq(String(first.map_id), String(second.map_id), "DCV2h map det")
		_runner.assert_eq(String(first.map_variant_id), String(second.map_variant_id), "DCV2h variant det")
	)

	_runner.run_case("v2_recent_history_constraints", func() -> void:
		var date: Dictionary = v2_start.duplicate()
		var history: Array = []
		for _day in range(60):
			var config = DailyChallengeGenerator.resolve_for_date(date)
			for lookback in range(1, 3):
				if history.size() < lookback:
					continue
				var previous = history[history.size() - lookback]
				_runner.assert_ne(
					String(config.archetype_id),
					String(previous.archetype_id),
					"DCV2i archetype gap %s" % config.date_key,
				)
			for lookback in range(1, 4):
				if history.size() < lookback:
					continue
				var previous = history[history.size() - lookback]
				_runner.assert_ne(
					String(config.map_id),
					String(previous.map_id),
					"DCV2i map gap %s" % config.date_key,
				)
			for lookback in range(1, 15):
				if history.size() < lookback:
					continue
				var previous = history[history.size() - lookback]
				_runner.assert_true(
					String(config.map_id) != String(previous.map_id)
					or String(config.map_variant_id) != String(previous.map_variant_id),
					"DCV2i map+variant gap %s" % config.date_key,
				)
			for lookback in range(1, 31):
				if history.size() < lookback:
					continue
				var previous = history[history.size() - lookback]
				_runner.assert_ne(
					config.selection_fingerprint(),
					previous.selection_fingerprint(),
					"DCV2i config gap %s" % config.date_key,
				)
			history.append(config)
			date = DailyChallengeGenerator.add_days(date, 1)
	)


func _run_playability_audit_tests() -> void:
	var v2_start := {"year": 2026, "month": 9, "day": 11}

	_runner.run_case("playability_audit_is_read_only_and_reports_starting_layout", func() -> void:
		DailyChallengeGenerator.reset()
		var before = DailyChallengeGenerator.resolve_for_date(v2_start)
		var row: Dictionary = DailyChallengePlayabilityAudit.analyze_challenge(before)
		var after = DailyChallengeGenerator.resolve_for_date(v2_start)
		_runner.assert_eq(before.selection_fingerprint(), after.selection_fingerprint(), "DCPA fingerprint")
		_runner.assert_eq(String(row.get("date_key", "")), String(before.date_key), "DCPA date")
		_runner.assert_eq(String(row.get("archetype_id", "")), String(before.archetype_id), "DCPA archetype")
		_runner.assert_eq(String(row.get("map_id", "")), String(before.map_id), "DCPA map")
		_runner.assert_eq(String(row.get("variant_id", "")), String(before.map_variant_id), "DCPA variant")
		_runner.assert_true(not String(row.get("colour_label", "")).is_empty(), "DCPA colour")
		var sinks: Array = row.get("sinks", [])
		_runner.assert_true(sinks.size() >= 1, "DCPA has starting sinks")
		var sink: Dictionary = sinks[0]
		_runner.assert_true(sink.has("cell"), "DCPA sink cell")
		_runner.assert_true(int(sink.get("tier", 0)) >= 1, "DCPA sink tier")
		_runner.assert_true(sink.has("zone"), "DCPA sink zone")
		_runner.assert_true(sink.has("min_steps"), "DCPA min steps")
		_runner.assert_true(sink.has("physically_reachable"), "DCPA physical")
		_runner.assert_true(row.has("additions"), "DCPA additions")
		_runner.assert_true(row.has("hard_failures"), "DCPA hard failures")
		var inventory: Dictionary = row.get("inventory", {})
		_runner.assert_true(inventory.has("t1"), "DCPA gen t1")
		_runner.assert_true(inventory.has("universal"), "DCPA universal")
		_runner.assert_true(inventory.has("step_up"), "DCPA step-up")
		_runner.assert_true(inventory.has("power_lines"), "DCPA power lines")
		_runner.assert_true(inventory.has("wires"), "DCPA wires")
		_runner.assert_true(inventory.has("removers"), "DCPA removers")
		_runner.assert_true(int(inventory.get("wires", -1)) >= 0, "DCPA resolved wire")
	)

	_runner.run_case("playability_audit_conversion_and_warning_codes", func() -> void:
		var reachable := {
			"tokens": [1, 0, 0, 0, 0],
			"universal": 0,
			"step_up": 2,
			"step_down": 0,
			"placed": [],
		}
		_runner.assert_eq(
			DailyChallengePlayabilityAudit._min_conversion_steps(1, reachable),
			0,
			"DCPA t1 direct",
		)
		_runner.assert_eq(
			DailyChallengePlayabilityAudit._min_conversion_steps(3, reachable),
			2,
			"DCPA t3 via two step-ups",
		)
		var blocked := reachable.duplicate(true)
		blocked["step_up"] = 1
		_runner.assert_eq(
			DailyChallengePlayabilityAudit._min_conversion_steps(3, blocked),
			-1,
			"DCPA t3 blocked with one step-up",
		)
		var rows: Array = DailyChallengePlayabilityAudit.collect_rows(8)
		_runner.assert_eq(rows.size(), 8, "DCPA eight days")
		for row in rows:
			_runner.assert_true(not String(row.get("date_key", "")).is_empty(), "DCPA row date")
			_runner.assert_eq((row.get("hard_failures", []) as Array).size(), 0, "DCPA hard %s" % row.get("date_key", ""))
			_runner.assert_true(bool(row.get("all_sinks_compatible", false)), "DCPA supply %s" % row.get("date_key", ""))
			_runner.assert_true(bool(row.get("all_sinks_physical", false)), "DCPA physical %s" % row.get("date_key", ""))
			for warning in row.get("warnings", []):
				var code := String(warning.get("code", ""))
				_runner.assert_true(
					code == DailyChallengePlayabilityAudit.WARN_T4_T5_COLOUR_REMAP
					or code == DailyChallengePlayabilityAudit.WARN_LOW_WIRE_SEPARATED
					or code == DailyChallengePlayabilityAudit.WARN_SEPARATED_REGIONS,
					"DCPA known warning %s" % code,
				)
	)

	_runner.run_case("playability_audit_reconciliation_stats_are_read_only", func() -> void:
		DailyChallengeGenerator.reset()
		var before = DailyChallengeGenerator.resolve_for_date(v2_start)
		var rows: Array = DailyChallengePlayabilityAudit.collect_reconciliation_stat_rows(16)
		var after = DailyChallengeGenerator.resolve_for_date(v2_start)
		_runner.assert_eq(before.selection_fingerprint(), after.selection_fingerprint(), "DCRS fingerprint")
		_runner.assert_eq(rows.size(), 16, "DCRS 16 days")
		_runner.assert_eq(String(rows[0].get("date_key", "")), String(before.date_key), "DCRS first date")
		_runner.assert_true(rows[0].has("generators"), "DCRS gen field")
		_runner.assert_true(rows[0].has("transformers"), "DCRS xf field")
		_runner.assert_true(rows[0].has("power_lines"), "DCRS pl field")
		_runner.assert_true(rows[0].has("total"), "DCRS total field")
		var report: String = DailyChallengePlayabilityAudit.build_reconciliation_stats_report(16)
		_runner.assert_true(report.contains("By archetype"), "DCRS archetype section")
		_runner.assert_true(report.contains("By map"), "DCRS map section")
		_runner.assert_true(report.contains("By archetype + map"), "DCRS pair section")
		_runner.assert_true(report.contains("By colour mapping"), "DCRS colour section")
		_runner.assert_true(report.contains("Top 10 largest repairs"), "DCRS top 10")
	)


func _run_reconciliation_tests() -> void:
	var v2_start := {"year": 2026, "month": 9, "day": 11}

	_runner.run_case("v2_reconciliation_is_deterministic_and_preserves_authored_layout", func() -> void:
		DailyChallengeGenerator.reset()
		var first = DailyChallengeGenerator.resolve_for_date(v2_start)
		var second = DailyChallengeGenerator.resolve_for_date(v2_start)
		_runner.assert_eq(str(first.starting_state_additions), str(second.starting_state_additions), "DCR det additions")
		_runner.assert_eq(first.starting_generator_tokens_t1, second.starting_generator_tokens_t1, "DCR det t1")
		_runner.assert_eq(first.starting_power_line_count, second.starting_power_line_count, "DCR det pl")
		_runner.assert_eq(first.starting_entities.size(), second.starting_entities.size(), "DCR entity count")
		for index in range(first.starting_entities.size()):
			_runner.assert_eq(
				_entity_key(first.starting_entities[index]),
				_entity_key(second.starting_entities[index]),
				"DCR entity %d" % index,
			)
		_runner.assert_eq(String(first.colour_mapping_id), String(second.colour_mapping_id), "DCR colour")
		_runner.assert_eq(String(first.map_id), String(second.map_id), "DCR map")
		_runner.assert_eq(String(first.map_variant_id), String(second.map_variant_id), "DCR variant")
		var evaluation: Dictionary = DailyStartingStateReconciler.evaluate(first)
		_runner.assert_true(bool(evaluation.get("all_theoretically_supplied", false)), "DCR supply")
		_runner.assert_true(bool(evaluation.get("all_physically_reachable", false)), "DCR physical")
		_runner.assert_eq(int(evaluation.get("power_lines_deficit", 1)), 0, "DCR pl deficit")
		_runner.assert_false(bool(evaluation.get("missing_power_line_impossibility", true)), "DCR pl gap")
	)

	_runner.run_case("v2_reconciliation_does_not_change_v1_or_frequency_inputs", func() -> void:
		var v1 = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 9, "day": 10})
		_runner.assert_eq(v1.generator_version, 1, "DCR v1 version")
		_runner.assert_eq((v1.starting_state_additions as Array).size(), 0, "DCR v1 no additions")
		DailyChallengeGenerator.reset()
		var archetypes: Dictionary = {}
		for slot in range(8):
			var date: Dictionary = DailyChallengeGenerator.add_days(v2_start, slot)
			var config = DailyChallengeGenerator.resolve_for_date(date)
			archetypes[String(config.archetype_id)] = true
			_runner.assert_eq(
				config.seed,
				DailyChallengeGenerator.derive_stream_seed(
					DailyChallengeGenerator.seed_for_date(date),
					DailyChallengeGenerator.STREAM_RUN,
				),
				"DCR run seed %s" % config.date_key,
			)
		_runner.assert_eq(archetypes.size(), 8, "DCR bag still 8 archetypes")
	)

	_runner.run_case("v2_reconciliation_covers_120_day_starting_state", func() -> void:
		var rows: Array = DailyChallengePlayabilityAudit.collect_rows(120)
		_runner.assert_eq(rows.size(), 120, "DCR 120 days")
		for row in rows:
			_runner.assert_eq(
				(row.get("hard_failures", []) as Array).size(),
				0,
				"DCR hard %s" % String(row.get("date_key", "")),
			)
			_runner.assert_true(
				bool(row.get("all_sinks_compatible", false)),
				"DCR supply %s" % String(row.get("date_key", "")),
			)
			_runner.assert_true(
				bool(row.get("all_sinks_physical", false)),
				"DCR physical %s" % String(row.get("date_key", "")),
			)
			for addition in row.get("additions", []):
				var kind := String(addition.get("type", ""))
				_runner.assert_true(
					kind == DailyStartingStateReconciler.ADD_GENERATOR
					or kind == DailyStartingStateReconciler.ADD_TRANSFORMER
					or kind == DailyStartingStateReconciler.ADD_POWER_LINE,
					"DCR addition type %s" % kind,
				)
	)

	_runner.run_case("v2_generation_encodes_geography_and_mapping_constraints", func() -> void:
		var outer = DailyMapVariants.get_variant(&"three_regions", &"outer_cores")
		var mid = DailyMapVariants.get_variant(&"three_regions", &"mid_and_east")
		var diagonal = DailyMapVariants.get_variant(&"three_regions", &"diagonal_outers")
		_runner.assert_true(outer != null, "DCR three_regions outer")
		_runner.assert_eq(int(outer.min_power_lines), 2, "DCR three_regions outer min pl")
		_runner.assert_eq(int(mid.min_power_lines), 1, "DCR three_regions mid min pl")
		_runner.assert_eq(int(diagonal.min_power_lines), 2, "DCR three_regions diagonal min pl")
		for variant_id in [&"west_east", &"far_banks", &"diagonal"]:
			var patch = DailyMapVariants.get_variant(&"patchwork", variant_id)
			_runner.assert_true(patch != null, "DCR patchwork %s" % String(variant_id))
			_runner.assert_eq(int(patch.min_power_lines), 1, "DCR patchwork %s min pl" % String(variant_id))
		for variant_id in [&"opposite", &"adjacent_east", &"far_diagonal"]:
			var district = DailyMapVariants.get_variant(&"four_districts", variant_id)
			_runner.assert_true(district != null, "DCR four_districts %s" % String(variant_id))
			_runner.assert_eq(int(district.min_power_lines), 1, "DCR four_districts %s min pl" % String(variant_id))
		for variant_id in [&"east_bank", &"west_bank", &"spine"]:
			var five = DailyMapVariants.get_variant(&"five_demands", variant_id)
			_runner.assert_true(five != null, "DCR five_demands %s" % String(variant_id))
			_runner.assert_eq(int(five.min_power_lines), 1, "DCR five_demands %s min pl" % String(variant_id))
		for variant_id in [&"green_blue", &"blue_cyan", &"green_cyan"]:
			var cycle_map = DailyMapVariants.get_variant(&"colour_cycle", variant_id)
			_runner.assert_true(cycle_map != null, "DCR colour_cycle %s" % String(variant_id))
			_runner.assert_eq(int(cycle_map.min_power_lines), 1, "DCR colour_cycle %s min pl" % String(variant_id))
		var rotate_early: Dictionary = DailyColourMapping.mapping_by_id(&"rotate_early")
		var swap_12: Dictionary = DailyColourMapping.mapping_by_id(&"swap_12")
		var cycle: Dictionary = DailyColourMapping.mapping_by_id(&"cycle")
		var cycle_rev: Dictionary = DailyColourMapping.mapping_by_id(&"cycle_rev")
		_runner.assert_eq(int(rotate_early.get("min_step_down", 0)), 1, "DCR rotate_early xf")
		_runner.assert_eq(int(swap_12.get("min_step_down", 0)), 1, "DCR swap_12 xf")
		_runner.assert_eq(int(cycle.get("min_step_down", 0)), 1, "DCR cycle xf")
		_runner.assert_true(bool(cycle_rev.get("preserve_t1_generator", false)), "DCR cycle_rev t1")
		var tight: Dictionary = {}
		var thin: Dictionary = {}
		for archetype in DailyChallengeArchetypes.all_archetypes():
			if String(archetype.get("id", "")) == "tight_circuit":
				tight = archetype
			elif String(archetype.get("id", "")) == "thin_margins":
				thin = archetype
		_runner.assert_true(bool(tight.get("restricted_infrastructure", false)), "DCR tight restricted")
		_runner.assert_true(bool(thin.get("restricted_infrastructure", false)), "DCR thin restricted")
		var tight_maps = tight.get("map_ids", [])
		_runner.assert_false(tight_maps.has(&"three_regions"), "DCR tight no three_regions")
		_runner.assert_false(tight_maps.has(&"patchwork"), "DCR tight no patchwork")
		_runner.assert_false(tight_maps.has(&"four_districts"), "DCR tight no four_districts")
		var thin_maps = thin.get("map_ids", [])
		_runner.assert_false(thin_maps.has(&"river_delta"), "DCR thin no river_delta")
		var tight_allowed: Array[StringName] = DailyColourMapping.allowed_ids_for(&"shared_load", tight)
		_runner.assert_false(tight_allowed.has(&"cycle_rev"), "DCR tight no cycle_rev")
		_runner.assert_false(tight_allowed.has(&"rotate_early"), "DCR tight no rotate_early")
		_runner.assert_false(tight_allowed.has(&"swap_12"), "DCR tight no swap_12")
		_runner.assert_false(tight_allowed.has(&"cycle"), "DCR tight no cycle")
		_runner.assert_true(tight_allowed.has(&"identity"), "DCR tight identity")
		DailyChallengeGenerator.reset()
		var date: Dictionary = v2_start.duplicate()
		for _i in range(365):
			var config = DailyChallengeGenerator.resolve_for_date(date)
			if String(config.archetype_id) == "tight_circuit":
				_runner.assert_ne(String(config.map_id), "three_regions", "DCR tight map %s" % config.date_key)
				_runner.assert_ne(String(config.map_id), "patchwork", "DCR tight patch %s" % config.date_key)
				_runner.assert_ne(String(config.map_id), "four_districts", "DCR tight district %s" % config.date_key)
				_runner.assert_false(
					String(config.colour_mapping_id) in ["cycle_rev", "rotate_early", "swap_12", "cycle"],
					"DCR tight mapping %s" % config.date_key,
				)
			date = DailyChallengeGenerator.add_days(date, 1)
	)


func _run_colour_mapping_tests() -> void:
	_runner.run_case("colour_mappings_are_curated_bijections", func() -> void:
		var seen: Dictionary = {}
		for mapping in DailyColourMapping.all_mappings():
			var mapping_id: StringName = mapping.get("id", &"")
			_runner.assert_false(seen.has(mapping_id), "DCM unique %s" % String(mapping_id))
			seen[mapping_id] = true
			var tiers: Array[int] = DailyColourMapping.copy_tiers(mapping.get("tiers", []))
			var found: Dictionary = {}
			for source in range(1, 6):
				var mapped: int = DailyColourMapping.remap_packet_tier(source, tiers)
				_runner.assert_true(EnergyTier.is_valid(mapped), "DCM range %s" % String(mapping_id))
				_runner.assert_false(found.has(mapped), "DCM bijection %s" % String(mapping_id))
				found[mapped] = true
			_runner.assert_eq(
				DailyColourMapping.remap_packet_tier(EnergyTier.UNIVERSAL_ZONE_TIER, tiers),
				EnergyTier.UNIVERSAL_ZONE_TIER,
				"DCM yellow %s" % String(mapping_id),
			)
			_runner.assert_eq(
				DailyColourMapping.remap_packet_tier(EnergyTier.TRANSFORMER_ZONE_TIER, tiers),
				EnergyTier.TRANSFORMER_ZONE_TIER,
				"DCM purple %s" % String(mapping_id),
			)
			_runner.assert_eq(DailyColourMapping.remap_packet_tier(0, tiers), 0, "DCM unzoned %s" % String(mapping_id))
		_runner.assert_true(seen.has(&"identity"), "DCM has identity")
		_runner.assert_true(seen.size() < 20, "DCM curated not 120")
	)

	_runner.run_case("colour_mapping_skips_yellow_purple_and_universals", func() -> void:
		var map := MapDefinition.new()
		map.tier_zone_cells = [
			_zone_cell(0, 0, 1),
			_zone_cell(1, 0, EnergyTier.UNIVERSAL_ZONE_TIER),
			_zone_cell(2, 0, EnergyTier.TRANSFORMER_ZONE_TIER),
		]
		var cycle: Array[int] = [2, 3, 4, 5, 1]
		DailyColourMapping.apply_to_map(map, cycle)
		_runner.assert_eq(map.get_zone_tier_at(Vector2i(0, 0)), 2, "DCM zone packet remap")
		_runner.assert_eq(
			map.get_zone_tier_at(Vector2i(1, 0)),
			EnergyTier.UNIVERSAL_ZONE_TIER,
			"DCM yellow zone stays",
		)
		_runner.assert_eq(
			map.get_zone_tier_at(Vector2i(2, 0)),
			EnergyTier.TRANSFORMER_ZONE_TIER,
			"DCM purple zone stays",
		)
		var dedicated := StartingEntityPlacement.new()
		dedicated.entity_type = StartingEntityPlacement.EntityType.GENERATOR
		dedicated.tier = 1
		dedicated.is_universal = false
		var universal := StartingEntityPlacement.new()
		universal.entity_type = StartingEntityPlacement.EntityType.GENERATOR
		universal.tier = 1
		universal.is_universal = true
		var transformer := StartingEntityPlacement.new()
		transformer.entity_type = StartingEntityPlacement.EntityType.TRANSFORMER
		transformer.tier = 2
		DailyColourMapping.apply_to_entities([dedicated, universal, transformer], map, cycle)
		_runner.assert_eq(dedicated.tier, 2, "DCM dedicated generator remapped")
		_runner.assert_eq(universal.tier, 1, "DCM universal generator unchanged")
		_runner.assert_eq(transformer.tier, 2, "DCM transformer unchanged")
		var remapped: Array[int] = DailyColourMapping.remap_token_counts([1, 0, 0, 0, 0], cycle)
		_runner.assert_eq(remapped[0], 0, "DCM inventory t1")
		_runner.assert_eq(remapped[1], 1, "DCM inventory t2")
		_runner.assert_eq(remapped[2], 0, "DCM inventory t3")
		_runner.assert_eq(remapped[3], 0, "DCM inventory t4")
		_runner.assert_eq(remapped[4], 0, "DCM inventory t5")
	)

	_runner.run_case("v2_colour_seed_independent_and_deterministic", func() -> void:
		var date := {"year": 2026, "month": 9, "day": 11}
		var date_seed: int = DailyChallengeGenerator.seed_for_date(date)
		var first = DailyChallengeGenerator.resolve_for_date(date)
		var second = DailyChallengeGenerator.resolve_for_date(date)
		_runner.assert_eq(String(first.colour_mapping_id), String(second.colour_mapping_id), "DCM det id")
		_runner.assert_eq(str(first.colour_map), str(second.colour_map), "DCM det map")
		_runner.assert_eq(
			first.seed,
			DailyChallengeGenerator.derive_stream_seed(date_seed, DailyChallengeGenerator.STREAM_RUN),
			"DCM run seed unchanged by colour stream",
		)
		_runner.assert_ne(
			DailyChallengeGenerator.derive_stream_seed(date_seed, DailyChallengeGenerator.STREAM_COLOUR),
			first.seed,
			"DCM colour seed distinct",
		)
		_runner.assert_ne(
			DailyChallengeGenerator.derive_stream_seed(date_seed, DailyChallengeGenerator.STREAM_COLOUR),
			DailyChallengeGenerator.derive_stream_seed(date_seed, DailyChallengeGenerator.STREAM_LOADOUT),
			"DCM colour seed distinct from loadout",
		)
	)

	_runner.run_case("v2_colour_cycle_map_uses_restricted_mappings", func() -> void:
		var allowed: Array[StringName] = DailyColourMapping.allowed_ids_for(&"colour_cycle")
		_runner.assert_true(allowed.has(&"identity"), "DCM colour_cycle identity")
		_runner.assert_false(allowed.has(&"cycle"), "DCM colour_cycle no full cycle")
		_runner.assert_false(allowed.has(&"cycle_rev"), "DCM colour_cycle no reverse cycle")
	)

	_runner.run_case("colour_mapping_requirements_floor_inventory", func() -> void:
		var config = DailyChallengeGenerator.resolve_for_date({"year": 2026, "month": 9, "day": 11})
		config.starting_generator_tokens_t1 = 0
		config.starting_step_down_transformer_tokens = 0
		DailyColourMapping.apply_declared_inventory_requirements(config, &"cycle_rev")
		_runner.assert_eq(int(config.starting_generator_tokens_t1), 1, "DCM cycle_rev keeps t1")
		DailyColourMapping.apply_declared_inventory_requirements(config, &"rotate_early")
		_runner.assert_eq(int(config.starting_step_down_transformer_tokens), 1, "DCM rotate_early step_down")
	)

	_runner.run_case("v2_preview_and_gameplay_share_resolved_colours", func() -> void:
		var date := {"year": 2026, "month": 9, "day": 11}
		var end := {"year": 2026, "month": 11, "day": 9}
		var saw_non_identity := false
		while DailyChallengeGenerator.compare_dates(date, end) <= 0:
			var config = DailyChallengeGenerator.resolve_for_date(date)
			if not DailyColourMapping.is_identity(config.colour_map):
				saw_non_identity = true
			var preview_map = DailyColourMapping.map_for_challenge(config)
			_runner.assert_true(preview_map != null, "DCM preview map %s" % config.date_key)
			for entity in config.starting_entities:
				if entity == null or int(entity.entity_type) != StartingEntityPlacement.EntityType.SINK:
					continue
				var zone_tier: int = int(preview_map.get_zone_tier_at(Vector2i(int(entity.cell_x), int(entity.cell_y))))
				if DailyColourMapping.is_coloured_generator_zone(zone_tier):
					_runner.assert_eq(
						int(entity.tier),
						zone_tier,
						"DCM sink zone %s (%d,%d)" % [config.date_key, int(entity.cell_x), int(entity.cell_y)],
					)
			var bootstrap = RunBootstrap.from_daily(config)
			_runner.assert_true(bootstrap.validation_ok, "DCM bootstrap %s" % config.date_key)
			var gameplay_lookup: Dictionary = bootstrap.map_definition.get_authored_zone_lookup()
			var preview_lookup: Dictionary = preview_map.get_authored_zone_lookup()
			_runner.assert_true(
				preview_lookup == gameplay_lookup,
				"DCM preview/gameplay zones %s" % config.date_key,
			)
			for entity in config.starting_entities:
				_runner.assert_true(
					_run_has_entity(bootstrap.run_config, entity),
					"DCM gameplay entity %s %s" % [config.date_key, _entity_key(entity)],
				)
			if int(config.starting_generator_tokens_t1) >= 0:
				_runner.assert_eq(
					bootstrap.run_config.starting_generator_tokens_t1,
					config.starting_generator_tokens_t1,
					"DCM gen t1 %s" % config.date_key,
				)
			if int(config.starting_generator_tokens_t4) >= 0:
				_runner.assert_eq(
					bootstrap.run_config.starting_generator_tokens_t4,
					config.starting_generator_tokens_t4,
					"DCM gen t4 %s" % config.date_key,
				)
			if int(config.starting_generator_tokens_t5) >= 0:
				_runner.assert_eq(
					bootstrap.run_config.starting_generator_tokens_t5,
					config.starting_generator_tokens_t5,
					"DCM gen t5 %s" % config.date_key,
				)
			date = DailyChallengeGenerator.add_days(date, 1)
		_runner.assert_true(saw_non_identity, "DCM some non-identity mappings in window")
	)


func _zone_cell(cell_x: int, cell_y: int, tier: int):
	var zone := MapTierZoneCell.new()
	zone.cell_x = cell_x
	zone.cell_y = cell_y
	zone.tier = tier
	return zone


func _count_sinks(entities: Array) -> int:
	var count: int = 0
	for entity in entities:
		if entity != null and int(entity.entity_type) == 1:
			count += 1
	return count


func _run_has_entity(run_config, entity) -> bool:
	if entity == null or run_config == null:
		return false
	var key := _entity_key(entity)
	if int(entity.entity_type) == StartingEntityPlacement.EntityType.SINK:
		for sink in run_config.starting_sinks:
			if _sink_key(sink) == key:
				return true
	elif int(entity.entity_type) == StartingEntityPlacement.EntityType.GENERATOR:
		for generator in run_config.starting_generators:
			if generator == null:
				continue
			if (
				"%d:%d:%d:%d" % [0, int(generator.tier), int(generator.cell_x), int(generator.cell_y)]
				== key
			):
				return true
	return false


func _entity_key(entity) -> String:
	if entity == null:
		return ""
	return "%d:%d:%d:%d" % [
		int(entity.entity_type),
		int(entity.tier),
		int(entity.cell_x),
		int(entity.cell_y),
	]


func _sink_key(sink) -> String:
	if sink == null:
		return ""
	return "1:%d:%d:%d" % [int(sink.tier), int(sink.cell_x), int(sink.cell_y)]


func _purge_daily_sims(tree: SceneTree) -> void:
	for child in tree.root.get_children():
		var script: Script = child.get_script()
		if script != null and script.resource_path.ends_with("level_simulation.gd"):
			child.get_parent().remove_child(child)
			child.free()
