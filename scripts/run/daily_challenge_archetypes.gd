extends RefCounted
class_name DailyChallengeArchetypes

## v2 Daily archetypes: compatible map pools and allowed setting ranges.
## A resolved challenge picks one value from each range using independent seeds.
## Optional colour_mapping_ids restricts DailyColourMapping for that archetype.
## restricted_infrastructure refuses bonus gens/transformers/power lines; incompatible
## maps and colour mappings are excluded instead of repaired.

const FreePlaySettingsScript = preload("free_play_settings.gd")


static func all_archetypes() -> Array[Dictionary]:
	return [
		{
			"id": &"standard",
			"display_name": "GRIDLOCK",
			"map_ids": [&"small_open", &"growing_grid", &"shared_load", &"separate_supplies", &"patchwork"],
			"demand": [FreePlaySettingsScript.DemandPreset.NORMAL],
			"resource": [FreePlaySettingsScript.ResourcePreset.NORMAL],
			"lives": [FreePlaySettingsScript.LivesMode.FIVE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [1],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [0],
			"step_up": [0],
			"step_down": [0],
			"removers": [0],
		},
		{
			"id": &"rush_hour",
			"display_name": "RUSH HOUR",
			"map_ids": [&"shared_load", &"growing_grid", &"four_districts", &"five_demands", &"colour_cycle"],
			"demand": [FreePlaySettingsScript.DemandPreset.FAST],
			"resource": [FreePlaySettingsScript.ResourcePreset.NORMAL],
			"lives": [FreePlaySettingsScript.LivesMode.THREE, FreePlaySettingsScript.LivesMode.FIVE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [1],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [0, 1],
			"step_up": [0],
			"step_down": [0],
			"removers": [0],
		},
		{
			"id": &"thin_margins",
			"display_name": "THIN MARGINS",
			"map_ids": [&"small_open", &"converter_ring", &"separate_supplies", &"growing_grid"],
			"demand": [FreePlaySettingsScript.DemandPreset.NORMAL],
			"resource": [FreePlaySettingsScript.ResourcePreset.SCARCE],
			"lives": [FreePlaySettingsScript.LivesMode.THREE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [1],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [0],
			"step_up": [0],
			"step_down": [0],
			"removers": [0, 1],
			"restricted_infrastructure": true,
			"colour_mapping_ids": [
				&"identity",
				&"swap_23",
				&"swap_45",
				&"rotate_late",
			],
		},
		{
			"id": &"river_pressure",
			"display_name": "RIVER PRESSURE",
			"map_ids": [&"river_divide", &"two_banks", &"uneven_shores", &"twin_rivers", &"three_regions"],
			"demand": [FreePlaySettingsScript.DemandPreset.NORMAL],
			"resource": [FreePlaySettingsScript.ResourcePreset.NORMAL],
			"lives": [FreePlaySettingsScript.LivesMode.FIVE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [1],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [1, 2],
			"step_up": [0, 1],
			"step_down": [0],
			"removers": [0],
		},
		{
			"id": &"high_voltage",
			"display_name": "HIGH VOLTAGE",
			"map_ids": [&"shared_load", &"five_demands", &"colour_cycle", &"river_delta", &"converter_ring"],
			"demand": [FreePlaySettingsScript.DemandPreset.FAST],
			"resource": [FreePlaySettingsScript.ResourcePreset.SCARCE],
			"lives": [FreePlaySettingsScript.LivesMode.THREE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [2],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0, 1],
			"power_lines": [0, 1],
			"step_up": [0, 1],
			"step_down": [0, 1],
			"removers": [0],
		},
		{
			"id": &"long_haul",
			"display_name": "LONG HAUL",
			"map_ids": [&"river_divide", &"twin_rivers", &"concentric_moats", &"river_labyrinth", &"island_planner"],
			"demand": [FreePlaySettingsScript.DemandPreset.RELAXED],
			"resource": [FreePlaySettingsScript.ResourcePreset.GENEROUS],
			"lives": [FreePlaySettingsScript.LivesMode.FIVE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [1],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [2, 4],
			"step_up": [0, 1],
			"step_down": [0, 1],
			"removers": [0],
		},
		{
			"id": &"open_field",
			"display_name": "OPEN FIELD",
			"map_ids": [&"small_open", &"growing_grid", &"patchwork", &"separate_supplies", &"four_districts"],
			"demand": [FreePlaySettingsScript.DemandPreset.NORMAL],
			"resource": [FreePlaySettingsScript.ResourcePreset.NORMAL],
			"lives": [FreePlaySettingsScript.LivesMode.FIVE],
			"grid": [FreePlaySettingsScript.GridMode.FULLY_OPEN],
			"sink_tier": [1],
			"wire": [-1],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [0],
			"step_up": [0],
			"step_down": [0],
			"removers": [0],
		},
		{
			"id": &"tight_circuit",
			"display_name": "TIGHT CIRCUIT",
			"map_ids": [
				&"shared_load",
				&"converter_ring",
				&"small_open",
				&"growing_grid",
				&"separate_supplies",
			],
			"demand": [FreePlaySettingsScript.DemandPreset.FAST],
			"resource": [FreePlaySettingsScript.ResourcePreset.SCARCE],
			"lives": [FreePlaySettingsScript.LivesMode.ONE],
			"grid": [FreePlaySettingsScript.GridMode.PROGRESSIVE],
			"sink_tier": [1],
			"wire": [16, 20, 24],
			"gen_t1": [1],
			"gen_t2": [0],
			"power_lines": [0],
			"step_up": [0],
			"step_down": [0],
			"removers": [0, 1, 2],
			"restricted_infrastructure": true,
			"colour_mapping_ids": [
				&"identity",
				&"swap_23",
				&"swap_45",
				&"rotate_late",
			],
		},
	]


static func refuses_bonus_infrastructure(archetype: Dictionary) -> bool:
	return bool(archetype.get("restricted_infrastructure", false))


static func range_max(values, fallback: int = 0) -> int:
	var highest: int = fallback
	if values is Array and not values.is_empty():
		highest = int(values[0])
		for value in values:
			highest = maxi(highest, int(value))
	return highest


static func max_power_lines(archetype: Dictionary) -> int:
	return range_max(archetype.get("power_lines", [0]), 0)
