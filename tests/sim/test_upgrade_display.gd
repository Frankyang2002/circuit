extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const UpgradeDefaults = preload("res://scripts/upgrades/upgrade_defaults.gd")
const UpgradeDisplayText = preload("res://scripts/upgrades/upgrade_display_text.gd")
const UpgradeBalanceConfig = preload("res://scripts/upgrades/upgrade_balance_config.gd")
const UpgradeType = preload("res://scripts/upgrades/upgrade_type.gd")
const UpgradeInventory = preload("res://scripts/upgrades/upgrade_inventory.gd")
const GameBalance = preload("res://scripts/balance/game_balance.gd")
const UpgradeRewardCatalog = preload("res://scripts/ui/rewards/upgrade_reward_catalog.gd")
const RewardType = preload("res://scripts/progression/reward_type.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_wire_display_tests()
	_run_all_definition_tests()
	_run_icon_mapping_tests()
	_runner.summary("Upgrade display tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_wire_display_tests() -> void:
	_runner.run_case("wire_reward_shows_exact_quantity", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display("minor_standard_wire_bundle", {"balance": balance})
		_runner.assert_eq(display.get("display_name"), "10 Wires", "UD1 wire title")
		_runner.assert_true(
			String(display.get("description")).find("10 additional wire") >= 0,
			"UD1 wire description",
		)
	)


func _run_all_definition_tests() -> void:
	_runner.run_case("every_definition_has_exact_display_text", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		for upgrade_id in registry.get_all_ids():
			var display: Dictionary = registry.get_display(String(upgrade_id), {"balance": balance})
			_runner.assert_ne(String(display.get("display_name", "")), "", "UD2 title %s" % upgrade_id)
			_runner.assert_ne(String(display.get("description", "")), "", "UD2 desc %s" % upgrade_id)
			_runner.assert_false(
				UpgradeDisplayText.is_vague_description(String(display.get("description", ""))),
				"UD2 not vague %s" % upgrade_id,
			)
	)

	_runner.run_case("duration_upgrade_uses_balance_percentage", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display("minor_global_duration", {"balance": balance})
		_runner.assert_true(
			String(display.get("display_name")).find("15%") >= 0,
			"UD3 duration percent in title",
		)
		_runner.assert_true(
			String(display.get("description")).find("15%") >= 0,
			"UD3 duration percent in description",
		)
	)

	_runner.run_case("transformer_reward_shows_token_counts", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display("minor_transformer_pair", {"balance": balance})
		_runner.assert_eq(display.get("display_name"), "1 Step-Up + 1 Step-Down", "UD4 transformer title")
		_runner.assert_true(
			String(display.get("description")).find("step-up and 1 step-down") >= 0,
			"UD4 transformer description",
		)
	)

	_runner.run_case("production_token_shows_exact_bonus", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display("minor_production_speed_token", {"balance": balance})
		_runner.assert_true(String(display.get("display_name")).find("20%") >= 0, "UD5 prod title")
	)

	_runner.run_case("display_amount_matches_application_service", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var def = registry.get_definition("minor_power_line_bundle")
		var amount := UpgradeDisplayText.inventory_amount_for(def, balance)
		_runner.assert_eq(amount, balance.power_line_bundle_amount, "UD6 power line amount")
	)

	_runner.run_case("power_line_description_uses_game_balance_range", func() -> void:
		var balance := GameBalance.load_default()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display(
			"minor_power_line_bundle",
			{"balance": balance.upgrade_balance},
		)
		var expected := "Maximum range: %d cells." % balance.power_line_max_range_cells
		_runner.assert_true(
			String(display.get("description")).find(expected) >= 0,
			"UD9 power line range from GameBalance",
		)
	)

	_runner.run_case("power_specific_rewards_use_colour_and_shape_names", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var generator: Dictionary = registry.get_display("major_generator_t1", {"balance": balance})
		_runner.assert_true(
			String(generator.get("display_name")).find("Green Circle") >= 0,
			"UD12 generator title uses colour+shape",
		)
		_runner.assert_true(
			String(generator.get("display_name")).find("T1") < 0,
			"UD12 generator title has no T1",
		)
		var zone: Dictionary = registry.get_display("minor_zone_t4", {"balance": balance})
		_runner.assert_true(
			String(zone.get("display_name")).find("Orange Pentagon") >= 0,
			"UD12 zone title uses colour+shape",
		)
		var duration: Dictionary = registry.get_display("minor_global_duration", {"balance": balance})
		_runner.assert_true(
			String(duration.get("description")).find("Green Circle powered duration") >= 0,
			"UD12 duration example uses colour+shape",
		)
		_runner.assert_true(
			String(duration.get("description")).find("T1") < 0,
			"UD12 duration example has no T1",
		)
	)

	_runner.run_case("tier_minors_use_colour_specific_effect_text", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var green_prod: Dictionary = registry.get_display("minor_tier_production_t1", {"balance": balance})
		var blue_prod: Dictionary = registry.get_display("minor_tier_production_t2", {"balance": balance})
		var cyan_speed: Dictionary = registry.get_display("minor_tier_packet_speed_t3", {"balance": balance})
		var blue_duration: Dictionary = registry.get_display("minor_tier_duration_t2", {"balance": balance})
		_runner.assert_eq(green_prod.get("display_name"), "Power Production", "UD15 production title")
		_runner.assert_eq(blue_duration.get("display_name"), "Powered Duration", "UD15 duration title")
		_runner.assert_eq(cyan_speed.get("display_name"), "Infrastructure Efficiency", "UD15 transport title")
		var green_desc := String(green_prod.get("description"))
		_runner.assert_true(green_desc.find("Green Circle Production Speed +15%") >= 0, "UD15 green production speed")
		_runner.assert_true(green_desc.find("Green Circle Powered Duration -5%") >= 0, "UD15 green production duration")
		_runner.assert_true(green_desc.find("Blue") < 0, "UD15 green production no blue")
		var blue_prod_desc := String(blue_prod.get("description"))
		_runner.assert_true(blue_prod_desc.find("Blue Triangle Production Speed +15%") >= 0, "UD15 blue production speed")
		_runner.assert_true(blue_prod_desc.find("Green") < 0, "UD15 blue production no green")
		var blue_dur_desc := String(blue_duration.get("description"))
		_runner.assert_true(blue_dur_desc.find("Blue Triangle Powered Duration +15%") >= 0, "UD15 blue duration")
		_runner.assert_true(blue_dur_desc.find("Blue Triangle Power Points +15%") >= 0, "UD15 blue power points")
		var cyan_desc := String(cyan_speed.get("description"))
		_runner.assert_true(cyan_desc.find("Cyan Diamond Infrastructure Efficiency +15%") >= 0, "UD15 cyan infrastructure")
		_runner.assert_true(cyan_desc.find("Cyan Diamond Packet Speed +15%") >= 0, "UD15 cyan packet speed")
		_runner.assert_true(cyan_desc.find("Cyan Diamond Powered Duration -10%") >= 0, "UD15 cyan duration penalty")
		_runner.assert_true(cyan_desc.find("Wires") < 0, "UD15 cyan infrastructure has no wire grant")
		_runner.assert_true(cyan_desc.find("Green") < 0, "UD15 cyan no green")
		_runner.assert_true(green_desc.find("Wires") < 0, "UD15 production has no wire grant")
		_runner.assert_true(blue_dur_desc.find("Wires") < 0, "UD15 duration has no wire grant")
	)

	_runner.run_case("transport_description_omits_negative_production_wording", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var display: Dictionary = registry.get_display("minor_global_transport", {"balance": balance})
		var description := String(display.get("description"))
		_runner.assert_true(description.find("packets travel") >= 0, "UD13 packet speed")
		_runner.assert_true(description.find("Transformers process") >= 0, "UD13 transformer speed")
		_runner.assert_true(description.find("Sink powered duration") >= 0, "UD13 sink duration")
		_runner.assert_true(description.find("unchanged") < 0, "UD13 no unchanged wording")
		_runner.assert_true(description.find("does not") < 0, "UD13 no negative production wording")
	)

	_runner.run_case("zoning_and_infrastructure_display_granted_items", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var zone: Dictionary = registry.get_display("minor_zone_t1", {"balance": balance})
		var zone_desc := String(zone.get("description"))
		_runner.assert_eq(int(zone.get("reward_type", -1)), int(RewardType.Type.MINOR), "UD14 zoning is minor")
		_runner.assert_true(String(zone.get("display_name")).find("Zoning") >= 0, "UD14 zoning title")
		_runner.assert_true(zone_desc.find("5 additional wire") >= 0, "UD14 zoning wires")
		_runner.assert_true(zone_desc.find("1 power line") >= 0, "UD14 zoning power line")
		var infra: Dictionary = registry.get_display("major_infrastructure", {"balance": balance})
		_runner.assert_eq(infra.get("display_name"), "Infrastructure", "UD14 infrastructure title")
		var infra_desc := String(infra.get("description"))
		_runner.assert_true(infra_desc.find("10 additional wire") >= 0, "UD14 infra wires")
		_runner.assert_true(infra_desc.find("2 power line") >= 0, "UD14 infra power lines")
		_runner.assert_true(infra_desc.find("3 removers") >= 0, "UD14 infra removers")
		var icon = UpgradeRewardCatalog.icon_for_upgrade(registry.get_definition("major_infrastructure"))
		_runner.assert_true(_path_of(icon).find("wireicon") >= 0, "UD14 infrastructure uses wire icon")
	)

	_runner.run_case("level_card_center_font_sizes", func() -> void:
		var card = load("res://scripts/menu/level_select/level_carousel_card.gd").new()
		card.set_visual_state(card.VisualState.CENTER)
		card._apply_typography()
		_runner.assert_eq(
			card._title_label.get_theme_font_size("font_size"),
			card.CENTER_FONT_TITLE,
			"UD7 center title font",
		)
		card.set_visual_state(card.VisualState.SIDE)
		card._apply_typography()
		_runner.assert_true(
			card._title_label.get_theme_font_size("font_size") < card.CENTER_FONT_TITLE,
			"UD8 side title smaller",
		)
		card.free()
	)


func _run_icon_mapping_tests() -> void:
	_runner.run_case("regular_global_upgrades_use_new_asset_families", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var production = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_production"),
			RewardType.Type.MINOR,
		)
		var duration = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_duration"),
			RewardType.Type.MINOR,
		)
		var transport = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_transport"),
			RewardType.Type.MINOR,
		)
		_runner.assert_not_null(production, "UD10 production icon")
		_runner.assert_not_null(duration, "UD10 duration icon")
		_runner.assert_not_null(transport, "UD10 transport icon")
		_runner.assert_true(_path_of(production).find("Production") >= 0, "UD10 production folder")
		_runner.assert_true(_path_of(duration).find("Duration") >= 0, "UD10 duration folder")
		_runner.assert_true(_path_of(transport).find("packet") >= 0, "UD10 packet prefix")
		_runner.assert_true(_path_of(production).find("supericon") < 0, "UD10 production not super")
		_runner.assert_true(_path_of(duration).find("supericon") < 0, "UD10 duration not super")
		_runner.assert_true(_path_of(transport).find("supericon") < 0, "UD10 transport not super")
	)

	_runner.run_case("super_rewards_use_previous_supericon_family", func() -> void:
		var registry = UpgradeDefaults.build_registry()
		var production = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_production"),
			RewardType.Type.SUPER,
		)
		var duration = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_duration"),
			RewardType.Type.SUPER,
		)
		var transport = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_transport"),
			RewardType.Type.SUPER,
		)
		var universal = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("super_universal_generator"),
			RewardType.Type.SUPER,
		)
		_runner.assert_true(_path_of(production).find("supericon") >= 0, "UD11 super production")
		_runner.assert_true(_path_of(production).find("pwpdtspdicon") >= 0, "UD11 production file")
		_runner.assert_true(_path_of(duration).find("supericon") >= 0, "UD11 super duration")
		_runner.assert_true(_path_of(duration).find("pwduricon") >= 0, "UD11 duration file")
		_runner.assert_true(_path_of(transport).find("supericon") >= 0, "UD11 super transport")
		_runner.assert_true(_path_of(transport).find("pwrpcktspdicon") >= 0, "UD11 transport file")
		_runner.assert_true(_path_of(universal).find("unigenicon") >= 0, "UD11 universal icon")
		var regular_production = UpgradeRewardCatalog.icon_for_upgrade(
			registry.get_definition("minor_global_production"),
			RewardType.Type.MINOR,
		)
		_runner.assert_ne(_path_of(production), _path_of(regular_production), "UD11 super differs from regular")
	)


	_runner.run_case("wire_reward_shows_current_inventory_count", func() -> void:
		var balance := UpgradeBalanceConfig.new()
		var registry = UpgradeDefaults.build_registry()
		var inventory := UpgradeInventory.new()
		inventory.standard_wire_length = 24
		var display: Dictionary = registry.get_display(
			"minor_standard_wire_bundle",
			{"balance": balance, "inventory": inventory},
		)
		_runner.assert_eq(display.get("current_inventory_line"), "Currently: 24", "UD16 wires currently")
		var duration: Dictionary = registry.get_display(
			"minor_global_duration",
			{"balance": balance, "inventory": inventory},
		)
		_runner.assert_eq(duration.get("current_inventory_line"), "", "UD16 duration has no currently")
		var infra: Dictionary = registry.get_display(
			"minor_tier_packet_speed_t1",
			{"balance": balance, "inventory": inventory},
		)
		_runner.assert_eq(infra.get("current_inventory_line"), "", "UD16 infrastructure efficiency has no currently")
	)


func _path_of(texture: Texture2D) -> String:
	if texture == null:
		return ""
	return String(texture.resource_path)
