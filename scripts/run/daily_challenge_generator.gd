extends RefCounted
class_name DailyChallengeGenerator

## Deterministic Daily Challenge resolution from a local calendar date.
## Uses curated templates + Free Play settings that actually affect gameplay.
## Unimplemented RunModifier types are never marked active.

const DailyChallengeConfigScript = preload("daily_challenge_config.gd")
const DailyChallengeArchetypesScript = preload("daily_challenge_archetypes.gd")
const DailyColourMappingScript = preload("daily_colour_mapping.gd")
const DailyChallengeV2SelectorScript = preload("daily_challenge_v2_selector.gd")
const DailyMapVariantsScript = preload("daily_map_variants.gd")
const DailyStartingStateReconcilerScript = preload("daily_starting_state_reconciler.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const FreePlaySettingsScript = preload("free_play_settings.gd")
const MapCatalog = preload("../map/map_catalog.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")

## Earliest calendar day the archive browser may select (inclusive).
## Keep in sync with product launch / first supported Daily Challenge date.
const ARCHIVE_EARLIEST_DATE := {"year": 2026, "month": 1, "day": 1}
## Inclusive start of generator v2. Dates before this keep the v1 template table.
const GENERATOR_V2_START_DATE := {"year": 2026, "month": 9, "day": 11}
const GENERATOR_VERSION_V1 := 1
const GENERATOR_VERSION_V2 := 2
const STREAM_ARCHETYPE := "archetype"
const STREAM_MAP := "map"
const STREAM_VARIANT := "variant"
const STREAM_LOADOUT := "loadout"
const STREAM_RUN := "run"
const STREAM_COLOUR := DailyColourMappingScript.STREAM_NAME

static var _v2_cache: Dictionary = {}

## Curated templates. Only functional Free Play levers are applied.
const _TEMPLATES: Array[Dictionary] = [
	{
		"id": &"standard",
		"display_name": "GRIDLOCK",
		"map_id": &"small_open",
		"demand": FreePlaySettingsScript.DemandPreset.NORMAL,
		"resource": FreePlaySettingsScript.ResourcePreset.NORMAL,
		"lives": FreePlaySettingsScript.LivesMode.FIVE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 1,
		"wire": -1,
		"rules": ["Standard demand", "5 lives", "Progressive grid"],
	},
	{
		"id": &"rush_hour",
		"display_name": "RUSH HOUR",
		"map_id": &"shared_load",
		"demand": FreePlaySettingsScript.DemandPreset.FAST,
		"resource": FreePlaySettingsScript.ResourcePreset.NORMAL,
		"lives": FreePlaySettingsScript.LivesMode.FIVE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 1,
		"wire": -1,
		"rules": ["Demand arrives faster", "5 lives"],
	},
	{
		"id": &"thin_margins",
		"display_name": "THIN MARGINS",
		"map_id": &"small_open",
		"demand": FreePlaySettingsScript.DemandPreset.NORMAL,
		"resource": FreePlaySettingsScript.ResourcePreset.SCARCE,
		"lives": FreePlaySettingsScript.LivesMode.THREE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 1,
		"wire": -1,
		"rules": ["Limited starting wires", "3 lives"],
	},
	{
		"id": &"river_pressure",
		"display_name": "RIVER PRESSURE",
		"map_id": &"river_divide",
		"demand": FreePlaySettingsScript.DemandPreset.NORMAL,
		"resource": FreePlaySettingsScript.ResourcePreset.NORMAL,
		"lives": FreePlaySettingsScript.LivesMode.FIVE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 1,
		"wire": -1,
		"rules": ["River Divide map", "Route around water"],
	},
	{
		"id": &"high_voltage",
		"display_name": "HIGH VOLTAGE",
		"map_id": &"shared_load",
		"demand": FreePlaySettingsScript.DemandPreset.FAST,
		"resource": FreePlaySettingsScript.ResourcePreset.SCARCE,
		"lives": FreePlaySettingsScript.LivesMode.THREE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 2,
		"wire": -1,
		"rules": ["Demand arrives faster", "Limited wires", "Starts at Tier 2", "3 lives"],
	},
	{
		"id": &"long_haul",
		"display_name": "LONG HAUL",
		"map_id": &"river_divide",
		"demand": FreePlaySettingsScript.DemandPreset.RELAXED,
		"resource": FreePlaySettingsScript.ResourcePreset.GENEROUS,
		"lives": FreePlaySettingsScript.LivesMode.FIVE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 1,
		"wire": -1,
		"rules": ["Slower demand", "Generous wires", "River Divide map"],
	},
	{
		"id": &"open_field",
		"display_name": "OPEN FIELD",
		"map_id": &"small_open",
		"demand": FreePlaySettingsScript.DemandPreset.NORMAL,
		"resource": FreePlaySettingsScript.ResourcePreset.NORMAL,
		"lives": FreePlaySettingsScript.LivesMode.FIVE,
		"grid": FreePlaySettingsScript.GridMode.FULLY_OPEN,
		"sink_tier": 1,
		"wire": -1,
		"rules": ["Full grid unlocked", "5 lives"],
	},
	{
		"id": &"tight_circuit",
		"display_name": "TIGHT CIRCUIT",
		"map_id": &"shared_load",
		"demand": FreePlaySettingsScript.DemandPreset.FAST,
		"resource": FreePlaySettingsScript.ResourcePreset.SCARCE,
		"lives": FreePlaySettingsScript.LivesMode.ONE,
		"grid": FreePlaySettingsScript.GridMode.PROGRESSIVE,
		"sink_tier": 1,
		"wire": 20,
		"rules": ["Demand arrives faster", "20 starting wires", "1 life"],
	},
]


static func local_date_dict(unix_time: int = -1) -> Dictionary:
	if unix_time < 0:
		return Time.get_datetime_dict_from_system()
	return Time.get_datetime_dict_from_unix_time(unix_time)


static func date_key_from_dict(date: Dictionary) -> String:
	return "%04d-%02d-%02d" % [
		int(date.get("year", 1970)),
		int(date.get("month", 1)),
		int(date.get("day", 1)),
	]


static func challenge_id_for_date(date: Dictionary) -> StringName:
	var key := date_key_from_dict(date)
	return StringName("daily_%s" % key.replace("-", "_"))


static func seed_for_date(date: Dictionary) -> int:
	var year: int = int(date.get("year", 1970))
	var month: int = int(date.get("month", 1))
	var day: int = int(date.get("day", 1))
	## Stable positive seed derived from calendar date.
	var value: int = year * 10000 + month * 100 + day
	value = (value * 1103515245 + 12345) & 0x7fffffff
	return maxi(1, value % 1000000007)


static func resolve_for_today() -> DailyChallengeConfig:
	return resolve_for_date(local_date_dict())


static func generator_version_for_date(date: Dictionary) -> int:
	if compare_dates(date, GENERATOR_V2_START_DATE) >= 0:
		return GENERATOR_VERSION_V2
	return GENERATOR_VERSION_V1


## Independent stream from the date seed. Changing variant count must not change run_seed.
static func derive_stream_seed(date_seed: int, stream: String) -> int:
	var value: int = maxi(1, date_seed)
	for i in range(stream.length()):
		value = (value * 1103515245 + int(stream.unicode_at(i)) + 12345) & 0x7fffffff
	return maxi(1, value)


static func resolve_for_date(date: Dictionary) -> DailyChallengeConfig:
	MapCatalog.ensure_built()
	if generator_version_for_date(date) >= GENERATOR_VERSION_V2:
		return _resolve_v2_cached(date)
	return _resolve_v1(date)


static func reset() -> void:
	_v2_cache.clear()


static func _resolve_v1(date: Dictionary) -> DailyChallengeConfig:
	var config = DailyChallengeConfigScript.new()
	config.generator_version = GENERATOR_VERSION_V1
	config.date_key = date_key_from_dict(date)
	config.challenge_id = challenge_id_for_date(date)
	config.seed = seed_for_date(date)
	config.leaderboard_id = "daily_%s" % config.date_key

	var template: Dictionary = _select_template(config.seed)
	config.template_id = template.get("id", &"standard")
	config.archetype_id = config.template_id
	config.map_variant_id = &"v1_default"
	config.display_name = String(template.get("display_name", "GRIDLOCK"))
	config.map_id = _resolve_map_id(template.get("map_id", &"small_open"))
	config.demand_preset = int(template.get("demand", FreePlaySettingsScript.DemandPreset.NORMAL))
	config.resource_preset = int(template.get("resource", FreePlaySettingsScript.ResourcePreset.NORMAL))
	config.lives_mode = int(template.get("lives", FreePlaySettingsScript.LivesMode.FIVE))
	config.grid_mode = int(template.get("grid", FreePlaySettingsScript.GridMode.PROGRESSIVE))
	config.starting_sink_tier = EnergyTier.clamp_energy_tier(int(template.get("sink_tier", 1)))
	config.override_starting_wire = int(template.get("wire", -1))
	config.starting_wire = config.override_starting_wire
	config.rule_lines.clear()
	var rules = template.get("rules", [])
	if rules is Array:
		for line in rules:
			config.rule_lines.append(String(line))
	config.starting_entities = _v1_starting_entities(config.starting_sink_tier)
	config.colour_mapping_id = DailyColourMappingScript.IDENTITY_ID
	config.colour_map = DailyColourMappingScript.identity_tiers()
	return config


static func _resolve_v2_cached(date: Dictionary) -> DailyChallengeConfig:
	_ensure_v2_history(date)
	var key := date_key_from_dict(date)
	var cached = _v2_cache.get(key, null)
	if cached != null and cached.has_method("duplicate_config"):
		return cached.duplicate_config()
	return cached


static func _ensure_v2_history(date: Dictionary) -> void:
	var cursor: Dictionary = GENERATOR_V2_START_DATE.duplicate()
	while compare_dates(cursor, date) <= 0:
		var key := date_key_from_dict(cursor)
		if not _v2_cache.has(key):
			_v2_cache[key] = _resolve_v2_fresh(cursor)
		cursor = add_days(cursor, 1)


static func _v2_history_before(date: Dictionary) -> Array:
	var history: Array = []
	var cursor: Dictionary = GENERATOR_V2_START_DATE.duplicate()
	while compare_dates(cursor, date) < 0:
		var cached = _v2_cache.get(date_key_from_dict(cursor), null)
		if cached != null:
			history.append(cached)
		cursor = add_days(cursor, 1)
	return history


static func _v2_day_index(date: Dictionary) -> int:
	var start_unix: int = Time.get_unix_time_from_datetime_dict({
		"year": int(GENERATOR_V2_START_DATE.get("year", 1970)),
		"month": int(GENERATOR_V2_START_DATE.get("month", 1)),
		"day": int(GENERATOR_V2_START_DATE.get("day", 1)),
		"hour": 12,
		"minute": 0,
		"second": 0,
	})
	var date_unix: int = Time.get_unix_time_from_datetime_dict({
		"year": int(date.get("year", 1970)),
		"month": int(date.get("month", 1)),
		"day": int(date.get("day", 1)),
		"hour": 12,
		"minute": 0,
		"second": 0,
	})
	return maxi(0, int((date_unix - start_unix) / 86400))


static func _resolve_v2_fresh(date: Dictionary) -> DailyChallengeConfig:
	var date_seed: int = seed_for_date(date)
	var map_seed: int = derive_stream_seed(date_seed, STREAM_MAP)
	var variant_seed: int = derive_stream_seed(date_seed, STREAM_VARIANT)
	var loadout_seed: int = derive_stream_seed(date_seed, STREAM_LOADOUT)
	var colour_seed: int = derive_stream_seed(date_seed, STREAM_COLOUR)
	var run_seed: int = derive_stream_seed(date_seed, STREAM_RUN)
	var history: Array = _v2_history_before(date)
	var day_index: int = _v2_day_index(date)
	var slot: int = posmod(day_index, DailyChallengeV2SelectorScript.BAG_LENGTH)
	var block_start: Dictionary = add_days(
		GENERATOR_V2_START_DATE,
		day_index - slot,
	)
	var bag_seed: int = derive_stream_seed(seed_for_date(block_start), STREAM_ARCHETYPE)
	var archetypes: Array = DailyChallengeArchetypesScript.all_archetypes()
	var used_in_block: Array = DailyChallengeV2SelectorScript.used_archetype_ids_in_block(history, slot)
	var recent_archetypes: Array = DailyChallengeV2SelectorScript.recent_ids(
		history,
		"archetype_id",
		DailyChallengeV2SelectorScript.ARCHETYPE_RECENT_DAYS,
	)
	var archetype_order: Array = DailyChallengeV2SelectorScript.archetype_candidates(
		archetypes,
		bag_seed,
		slot,
		used_in_block,
		recent_archetypes,
	)
	var recent_maps: Array = DailyChallengeV2SelectorScript.recent_ids(
		history,
		"map_id",
		DailyChallengeV2SelectorScript.MAP_RECENT_DAYS,
	)
	var map_last_used: Dictionary = DailyChallengeV2SelectorScript.last_used_indices(history, "map_id")
	var recent_map_variants: Array = DailyChallengeV2SelectorScript.recent_map_variant_keys(
		history,
		DailyChallengeV2SelectorScript.MAP_VARIANT_RECENT_DAYS,
	)
	var variant_last_used: Dictionary = DailyChallengeV2SelectorScript.last_used_map_variant_indices(
		history
	)
	var recent_fingerprints: Dictionary = {}
	var fingerprint_start: int = maxi(
		0,
		history.size() - DailyChallengeV2SelectorScript.CONFIG_RECENT_DAYS,
	)
	for index in range(fingerprint_start, history.size()):
		var previous = history[index]
		if previous != null and previous.has_method("selection_fingerprint"):
			recent_fingerprints[previous.selection_fingerprint()] = true
	var chosen = _select_v2_assignment(
		archetype_order,
		map_seed,
		variant_seed,
		recent_maps,
		map_last_used,
		recent_map_variants,
		variant_last_used,
		recent_fingerprints,
		date,
		loadout_seed,
		colour_seed,
		run_seed,
		true,
	)
	if chosen == null:
		chosen = _select_v2_assignment(
			archetype_order,
			map_seed,
			variant_seed,
			recent_maps,
			map_last_used,
			recent_map_variants,
			variant_last_used,
			{},
			date,
			loadout_seed,
			colour_seed,
			run_seed,
			false,
		)
	if chosen == null:
		var fallback_archetype: Dictionary = (
			archetype_order[0]
			if not archetype_order.is_empty()
			else DailyChallengeArchetypesScript.all_archetypes()[0]
		)
		chosen = _assemble_v2(
			date,
			fallback_archetype,
			_resolve_map_id(&"small_open"),
			null,
			loadout_seed,
			colour_seed,
			run_seed,
		)
	return chosen


static func _select_v2_assignment(
	archetype_order: Array,
	map_seed: int,
	variant_seed: int,
	recent_maps: Array,
	map_last_used: Dictionary,
	recent_map_variants: Array,
	variant_last_used: Dictionary,
	recent_fingerprints: Dictionary,
	date: Dictionary,
	loadout_seed: int,
	colour_seed: int,
	run_seed: int,
	require_unique_config: bool,
):
	if archetype_order.is_empty():
		return null
	for archetype in archetype_order:
		var map_ids: Array[StringName] = DailyChallengeV2SelectorScript.compatible_map_ids(archetype)
		if map_ids.is_empty():
			map_ids = [_resolve_map_id(&"small_open")]
		var maps: Array[StringName] = DailyChallengeV2SelectorScript.map_candidates(
			map_ids,
			map_seed,
			map_last_used,
			recent_maps,
		)
		for map_id in maps:
			var variants: Array = DailyChallengeV2SelectorScript.variant_candidates(
				DailyMapVariantsScript.variants_for(map_id),
				variant_seed,
				variant_last_used,
				recent_map_variants,
				map_id,
			)
			var refuses: bool = DailyChallengeArchetypesScript.refuses_bonus_infrastructure(archetype)
			var max_power_lines: int = DailyChallengeArchetypesScript.max_power_lines(archetype)
			if variants.is_empty():
				if refuses:
					continue
				var config = _assemble_v2(
					date,
					archetype,
					map_id,
					null,
					loadout_seed,
					colour_seed,
					run_seed,
				)
				if not require_unique_config or not recent_fingerprints.has(config.selection_fingerprint()):
					return config
				continue
			for variant in variants:
				if (
					refuses
					and variant != null
					and int(variant.min_power_lines) > max_power_lines
				):
					continue
				var config = _assemble_v2(
					date,
					archetype,
					map_id,
					variant,
					loadout_seed,
					colour_seed,
					run_seed,
				)
				if not require_unique_config or not recent_fingerprints.has(config.selection_fingerprint()):
					return config
	return null


static func _assemble_v2(
	date: Dictionary,
	archetype: Dictionary,
	map_id: StringName,
	variant,
	loadout_seed: int,
	colour_seed: int,
	run_seed: int,
):
	var config = DailyChallengeConfigScript.new()
	config.generator_version = GENERATOR_VERSION_V2
	config.date_key = date_key_from_dict(date)
	config.challenge_id = challenge_id_for_date(date)
	config.leaderboard_id = "daily_%s" % config.date_key
	config.seed = run_seed
	config.archetype_id = archetype.get("id", &"standard")
	config.template_id = config.archetype_id
	config.display_name = String(archetype.get("display_name", "GRIDLOCK"))
	config.map_id = map_id
	if variant == null:
		config.map_variant_id = &"fallback"
		config.starting_entities = _v1_starting_entities(1)
	else:
		config.map_variant_id = variant.variant_id
	_apply_v2_loadout(config, archetype, loadout_seed, variant)
	var colour_mapping: Dictionary = DailyColourMappingScript.pick(
		colour_seed,
		config.map_id,
		archetype,
	)
	config.colour_mapping_id = colour_mapping.get("id", DailyColourMappingScript.IDENTITY_ID)
	config.colour_map = DailyColourMappingScript.copy_tiers(colour_mapping.get("tiers", []))
	if variant != null:
		config.starting_entities = variant.copy_starting_entities(config.starting_sink_tier)
	var resolved_map = DailyColourMappingScript.map_for_challenge(config)
	DailyColourMappingScript.apply_to_entities(
		config.starting_entities,
		resolved_map,
		config.colour_map,
	)
	DailyColourMappingScript.apply_to_inventory(config, config.colour_map)
	_apply_v2_generation_constraints(config, archetype, variant)
	DailyStartingStateReconcilerScript.reconcile(config)
	config.rule_lines = build_derived_rule_lines(config)
	return config


static func build_derived_rule_lines(config) -> Array[String]:
	var lines: Array[String] = []
	if config == null:
		return lines
	var demand: int = int(config.demand_preset)
	if demand == FreePlaySettingsScript.DemandPreset.FAST:
		lines.append("Demand arrives faster")
	elif demand == FreePlaySettingsScript.DemandPreset.RELAXED:
		lines.append("Slower demand")
	else:
		lines.append("Standard demand")
	var resource: int = int(config.resource_preset)
	if resource == FreePlaySettingsScript.ResourcePreset.SCARCE:
		lines.append("Limited starting wires")
	elif resource == FreePlaySettingsScript.ResourcePreset.GENEROUS:
		lines.append("Generous wires")
	if int(config.starting_wire) >= 0:
		lines.append("%d starting wires" % int(config.starting_wire))
	lines.append(
		"Unlimited lives"
		if int(config.lives_mode) == FreePlaySettingsScript.LivesMode.UNLIMITED
		else (
			"1 life" if int(config.lives_mode) == 1
			else "%d lives" % int(config.lives_mode)
		)
	)
	if int(config.grid_mode) == FreePlaySettingsScript.GridMode.FULLY_OPEN:
		lines.append("Full grid unlocked")
	if int(config.starting_sink_tier) > 1:
		lines.append("Starts at Tier %d" % int(config.starting_sink_tier))
	if not DailyColourMappingScript.is_identity(config.colour_map):
		lines.append(
			DailyColourMappingScript.format_label(config.colour_mapping_id, config.colour_map)
		)
	if int(config.starting_power_line_count) > 0:
		lines.append(
			"1 power line"
			if int(config.starting_power_line_count) == 1
			else "%d power lines" % int(config.starting_power_line_count)
		)
	var generator_tokens: int = 0
	for count in [
		int(config.starting_generator_tokens_t1),
		int(config.starting_generator_tokens_t2),
		int(config.starting_generator_tokens_t3),
		int(config.starting_generator_tokens_t4),
		int(config.starting_generator_tokens_t5),
	]:
		generator_tokens += maxi(0, count)
	if generator_tokens > 1:
		lines.append("Extra generator tokens")
	if (
		int(config.starting_step_up_transformer_tokens) > 0
		or int(config.starting_step_down_transformer_tokens) > 0
	):
		lines.append("Transformer inventory")
	if int(config.starting_demolish_tokens) > 0:
		lines.append(
			"1 remover"
			if int(config.starting_demolish_tokens) == 1
			else "%d removers" % int(config.starting_demolish_tokens)
		)
	var entry = MapCatalog.get_entry(config.map_id)
	if entry != null:
		var map_name := String(entry.get_display_name())
		if not map_name.is_empty() and config.map_id != &"small_open":
			lines.append("%s map" % map_name)
	return lines


static func format_date_label(date: Dictionary) -> String:
	var month_names := [
		"JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE",
		"JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER",
	]
	var month: int = clampi(int(date.get("month", 1)), 1, 12)
	var day: int = int(date.get("day", 1))
	return "%s %d" % [month_names[month - 1], day]


static func format_short_date_label(date: Dictionary) -> String:
	var month_names := [
		"JAN", "FEB", "MAR", "APR", "MAY", "JUN",
		"JUL", "AUG", "SEP", "OCT", "NOV", "DEC",
	]
	var month: int = clampi(int(date.get("month", 1)), 1, 12)
	var day: int = int(date.get("day", 1))
	return "%s %d" % [month_names[month - 1], day]


static func date_dict_from_key(date_key: String) -> Dictionary:
	var parts: PackedStringArray = date_key.split("-")
	if parts.size() != 3:
		return {}
	return {
		"year": int(parts[0]),
		"month": int(parts[1]),
		"day": int(parts[2]),
	}


static func add_days(date: Dictionary, delta_days: int) -> Dictionary:
	var unix: int = Time.get_unix_time_from_datetime_dict({
		"year": int(date.get("year", 1970)),
		"month": int(date.get("month", 1)),
		"day": int(date.get("day", 1)),
		"hour": 12,
		"minute": 0,
		"second": 0,
	})
	var shifted: Dictionary = Time.get_datetime_dict_from_unix_time(unix + delta_days * 86400)
	return {
		"year": int(shifted.get("year", 1970)),
		"month": int(shifted.get("month", 1)),
		"day": int(shifted.get("day", 1)),
	}


static func compare_dates(a: Dictionary, b: Dictionary) -> int:
	var a_key := date_key_from_dict(a)
	var b_key := date_key_from_dict(b)
	if a_key < b_key:
		return -1
	if a_key > b_key:
		return 1
	return 0


static func is_same_date(a: Dictionary, b: Dictionary) -> bool:
	return compare_dates(a, b) == 0


static func is_future_date(date: Dictionary, relative_to: Dictionary = {}) -> bool:
	var anchor: Dictionary = relative_to if not relative_to.is_empty() else local_date_dict()
	return compare_dates(date, anchor) > 0


static func get_archive_earliest_date() -> Dictionary:
	return ARCHIVE_EARLIEST_DATE.duplicate()


static func get_archive_latest_date(today: Dictionary = {}) -> Dictionary:
	var anchor: Dictionary = today if not today.is_empty() else local_date_dict()
	return {
		"year": int(anchor.get("year", 1970)),
		"month": int(anchor.get("month", 1)),
		"day": int(anchor.get("day", 1)),
	}


static func is_before_archive_start(date: Dictionary) -> bool:
	return compare_dates(date, ARCHIVE_EARLIEST_DATE) < 0


static func can_select_date(date: Dictionary, today: Dictionary = {}) -> bool:
	## Normal archive flow: no future dates, and nothing before archive start.
	var anchor: Dictionary = today if not today.is_empty() else local_date_dict()
	if is_future_date(date, anchor):
		return false
	if is_before_archive_start(date):
		return false
	return true


static func can_browse_month(year: int, month: int, today: Dictionary = {}) -> bool:
	var anchor: Dictionary = today if not today.is_empty() else local_date_dict()
	var earliest := ARCHIVE_EARLIEST_DATE
	var earliest_y: int = int(earliest.get("year", 1970))
	var earliest_m: int = int(earliest.get("month", 1))
	var latest_y: int = int(anchor.get("year", 1970))
	var latest_m: int = int(anchor.get("month", 1))
	if year < earliest_y or (year == earliest_y and month < earliest_m):
		return false
	if year > latest_y or (year == latest_y and month > latest_m):
		return false
	return true


static func can_browse_year(year: int, today: Dictionary = {}) -> bool:
	var anchor: Dictionary = today if not today.is_empty() else local_date_dict()
	var earliest_y: int = int(ARCHIVE_EARLIEST_DATE.get("year", 1970))
	var latest_y: int = int(anchor.get("year", 1970))
	return year >= earliest_y and year <= latest_y


## True when the challenge date matches the date the run started (today's official daily).
static func is_leaderboard_eligible(challenge_date: Dictionary, started_at_date: Dictionary) -> bool:
	if challenge_date.is_empty() or started_at_date.is_empty():
		return false
	return is_same_date(challenge_date, started_at_date)


## Today first, then the previous `previous_count` calendar days. Never includes future dates.
static func list_archive_dates(previous_count: int = 30, today: Dictionary = {}) -> Array[Dictionary]:
	var anchor: Dictionary = today if not today.is_empty() else local_date_dict()
	var dates: Array[Dictionary] = []
	dates.append({
		"year": int(anchor.get("year", 1970)),
		"month": int(anchor.get("month", 1)),
		"day": int(anchor.get("day", 1)),
	})
	var count: int = maxi(0, previous_count)
	for offset in range(1, count + 1):
		dates.append(add_days(anchor, -offset))
	return dates


static func _select_template(seed_value: int) -> Dictionary:
	if _TEMPLATES.is_empty():
		return {}
	var index: int = posmod(seed_value, _TEMPLATES.size())
	return _TEMPLATES[index]


static func _resolve_map_id(preferred: StringName) -> StringName:
	var entry = MapCatalog.get_entry(preferred)
	if entry != null and entry.map_definition != null:
		return preferred
	## Fall back through Free Play pool.
	var free_play_entries: Array = MapCatalog.get_free_play_entries()
	if not free_play_entries.is_empty():
		return free_play_entries[0].map_id
	return &"small_open"


static func _v1_starting_entities(sink_tier: int) -> Array:
	var tier: int = EnergyTier.clamp_energy_tier(sink_tier)
	return [
		_make_v1_sink(tier, -3, 0),
		_make_v1_sink(tier, 3, 0),
	]


static func _make_v1_sink(tier: int, cell_x: int, cell_y: int):
	var entity = StartingEntityPlacementScript.new()
	entity.entity_type = StartingEntityPlacementScript.EntityType.SINK
	entity.tier = tier
	entity.cell_x = cell_x
	entity.cell_y = cell_y
	entity.initial_request_deadline = 35.0
	return entity


static func _pick_archetype(archetype_seed: int) -> Dictionary:
	var archetypes: Array[Dictionary] = DailyChallengeArchetypesScript.all_archetypes()
	if archetypes.is_empty():
		return {}
	return archetypes[posmod(archetype_seed, archetypes.size())]


static func _pick_archetype_map(archetype: Dictionary, map_seed: int) -> StringName:
	var candidates: Array[StringName] = []
	var raw_ids = archetype.get("map_ids", [])
	if raw_ids is Array:
		for map_id in raw_ids:
			var typed_id: StringName = map_id
			if not DailyMapVariantsScript.has_variants(typed_id):
				continue
			if MapCatalog.get_entry(typed_id) == null:
				continue
			candidates.append(typed_id)
	if candidates.is_empty():
		return _resolve_map_id(&"small_open")
	return candidates[posmod(map_seed, candidates.size())]


static func _apply_v2_loadout(
	config,
	archetype: Dictionary,
	loadout_seed: int,
	variant,
) -> void:
	config.demand_preset = int(_pick_from(
		archetype.get("demand", []),
		derive_stream_seed(loadout_seed, "demand"),
		FreePlaySettingsScript.DemandPreset.NORMAL,
	))
	config.resource_preset = int(_pick_from(
		archetype.get("resource", []),
		derive_stream_seed(loadout_seed, "resource"),
		FreePlaySettingsScript.ResourcePreset.NORMAL,
	))
	config.lives_mode = int(_pick_from(
		archetype.get("lives", []),
		derive_stream_seed(loadout_seed, "lives"),
		FreePlaySettingsScript.LivesMode.FIVE,
	))
	config.grid_mode = int(_pick_from(
		archetype.get("grid", []),
		derive_stream_seed(loadout_seed, "grid"),
		FreePlaySettingsScript.GridMode.PROGRESSIVE,
	))
	config.starting_sink_tier = EnergyTier.clamp_energy_tier(int(_pick_from(
		archetype.get("sink_tier", []),
		derive_stream_seed(loadout_seed, "sink_tier"),
		1,
	)))
	config.starting_wire = int(_pick_from(
		archetype.get("wire", []),
		derive_stream_seed(loadout_seed, "wire"),
		-1,
	))
	config.starting_generator_tokens_t1 = int(_pick_from(
		archetype.get("gen_t1", []),
		derive_stream_seed(loadout_seed, "gen_t1"),
		1,
	))
	config.starting_generator_tokens_t2 = int(_pick_from(
		archetype.get("gen_t2", []),
		derive_stream_seed(loadout_seed, "gen_t2"),
		0,
	))
	config.starting_generator_tokens_t3 = 0
	config.starting_power_line_count = int(_pick_from(
		archetype.get("power_lines", []),
		derive_stream_seed(loadout_seed, "power_lines"),
		0,
	))
	config.starting_step_up_transformer_tokens = int(_pick_from(
		archetype.get("step_up", []),
		derive_stream_seed(loadout_seed, "step_up"),
		0,
	))
	config.starting_step_down_transformer_tokens = int(_pick_from(
		archetype.get("step_down", []),
		derive_stream_seed(loadout_seed, "step_down"),
		0,
	))
	config.starting_demolish_tokens = int(_pick_from(
		archetype.get("removers", []),
		derive_stream_seed(loadout_seed, "removers"),
		0,
	))
	if variant != null:
		if int(variant.override_starting_wire) >= 0:
			config.starting_wire = int(variant.override_starting_wire)
		if int(variant.override_generator_tokens_t1) >= 0:
			config.starting_generator_tokens_t1 = int(variant.override_generator_tokens_t1)
		if int(variant.override_generator_tokens_t2) >= 0:
			config.starting_generator_tokens_t2 = int(variant.override_generator_tokens_t2)
		if int(variant.override_power_line_count) >= 0:
			config.starting_power_line_count = int(variant.override_power_line_count)
		if int(variant.override_step_up_transformer_tokens) >= 0:
			config.starting_step_up_transformer_tokens = int(
				variant.override_step_up_transformer_tokens
			)
		if int(variant.override_step_down_transformer_tokens) >= 0:
			config.starting_step_down_transformer_tokens = int(
				variant.override_step_down_transformer_tokens
			)
		if int(variant.override_demolish_tokens) >= 0:
			config.starting_demolish_tokens = int(variant.override_demolish_tokens)
	config.override_starting_wire = config.starting_wire


static func _apply_v2_generation_constraints(config, archetype: Dictionary, variant) -> void:
	var refuses: bool = DailyChallengeArchetypesScript.refuses_bonus_infrastructure(archetype)
	if variant != null and not refuses:
		var min_power_lines: int = int(variant.min_power_lines)
		if min_power_lines > 0:
			config.starting_power_line_count = maxi(
				int(config.starting_power_line_count),
				min_power_lines,
			)
	if refuses:
		return
	DailyColourMappingScript.apply_declared_inventory_requirements(
		config,
		config.colour_mapping_id,
	)
	DailyStartingStateReconcilerScript.apply_tier_inventory_floors(config)


static func _pick_from(values, seed_value: int, fallback):
	if values is Array and not values.is_empty():
		return values[posmod(seed_value, values.size())]
	return fallback
