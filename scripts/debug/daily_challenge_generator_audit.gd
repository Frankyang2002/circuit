extends RefCounted
class_name DailyChallengeGeneratorAudit

## Temporary v2 calendar dump. Does not change generation.

const DailyChallengeGenerator = preload("../run/daily_challenge_generator.gd")
const DailyColourMapping = preload("../run/daily_colour_mapping.gd")
const DailyMapVariants = preload("../run/daily_map_variants.gd")
const FreePlaySettings = preload("../run/free_play_settings.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const RunBootstrap = preload("../run/run_bootstrap.gd")

const AUDIT_DAY_COUNT := 60
const RECENT_REPEAT_WINDOW_DAYS := 3


static func start_date() -> Dictionary:
	return DailyChallengeGenerator.GENERATOR_V2_START_DATE.duplicate()


static func build_report(day_count: int = AUDIT_DAY_COUNT) -> String:
	var challenges: Array = collect_challenges(day_count)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Daily Challenge Generator v2 audit")
	lines.append(
		"Dates: %s .. %s (%d days)"
		% [
			DailyChallengeGenerator.date_key_from_dict(start_date()),
			_last_date_key(challenges),
			challenges.size(),
		]
	)
	lines.append("Read-only dump of the current v2 generator, including colour mapping.")
	lines.append("")
	for challenge in challenges:
		_append_challenge_block(lines, challenge)
	lines.append("")
	lines.append("========== SUMMARY ==========")
	_append_compact_calendar(lines, challenges)
	_append_archetype_gap_section(lines, challenges)
	_append_count_section(lines, "Map counts", _count_maps(challenges))
	_append_gap_summary(lines, "Minimum gap between repeated archetypes", _archetype_keys(challenges))
	_append_gap_summary(lines, "Minimum gap between repeated maps", _map_keys(challenges))
	_append_repeated_map_variants(lines, challenges)
	_append_duplicate_section(lines, challenges)
	_append_count_section(lines, "Colour mapping counts", _count_colour_mappings(challenges))
	_append_verification_section(lines, challenges)
	return "\n".join(lines)


static func collect_challenges(day_count: int = AUDIT_DAY_COUNT) -> Array:
	DailyChallengeGenerator.reset()
	var challenges: Array = []
	var date: Dictionary = start_date()
	var count: int = maxi(1, day_count)
	for _i in range(count):
		challenges.append(DailyChallengeGenerator.resolve_for_date(date))
		date = DailyChallengeGenerator.add_days(date, 1)
	return challenges


static func _last_date_key(challenges: Array) -> String:
	if challenges.is_empty():
		return ""
	return String(challenges[challenges.size() - 1].date_key)


static func _append_challenge_block(lines: PackedStringArray, challenge) -> void:
	lines.append("=== %s ===" % String(challenge.date_key))
	lines.append(
		"archetype: %s / %s"
		% [String(challenge.archetype_id), String(challenge.display_name)]
	)
	lines.append("map: %s" % String(challenge.map_id))
	lines.append("variant: %s" % String(challenge.map_variant_id))
	lines.append(
		"colour mapping: %s"
		% DailyColourMapping.format_label(challenge.colour_mapping_id, challenge.colour_map)
	)
	lines.append("entities: %s" % _format_entities(challenge.starting_entities))
	lines.append("demand: %s" % FreePlaySettings.demand_label(int(challenge.demand_preset)))
	lines.append("lives: %s" % FreePlaySettings.lives_label(int(challenge.lives_mode)))
	lines.append("wire: %s" % _format_wire(challenge))
	lines.append(
		"generators: T1=%s T2=%s T3=%s T4=%s T5=%s"
		% [
			_format_inventory(int(challenge.starting_generator_tokens_t1)),
			_format_inventory(int(challenge.starting_generator_tokens_t2)),
			_format_inventory(int(challenge.starting_generator_tokens_t3)),
			_format_inventory(int(challenge.starting_generator_tokens_t4)),
			_format_inventory(int(challenge.starting_generator_tokens_t5)),
		]
	)
	lines.append(
		"transformers: step-up=%s step-down=%s"
		% [
			_format_inventory(int(challenge.starting_step_up_transformer_tokens)),
			_format_inventory(int(challenge.starting_step_down_transformer_tokens)),
		]
	)
	lines.append(
		"power lines: %s" % _format_inventory(int(challenge.starting_power_line_count))
	)
	lines.append("removers: %s" % _format_inventory(int(challenge.starting_demolish_tokens)))
	var rules: PackedStringArray = PackedStringArray()
	for line in challenge.rule_lines:
		rules.append(String(line))
	if rules.is_empty():
		lines.append("rules: (none)")
	else:
		lines.append("rules:")
		for rule in rules:
			lines.append("  - %s" % rule)
	lines.append("run_seed: %d" % int(challenge.seed))
	lines.append("")


static func _format_entities(entities: Array) -> String:
	if entities.is_empty():
		return "(none)"
	var parts: PackedStringArray = PackedStringArray()
	for entity in entities:
		if entity == null:
			continue
		parts.append(
			"%s T%d (%d,%d)"
			% [
				_entity_type_name(int(entity.entity_type)),
				int(entity.tier),
				int(entity.cell_x),
				int(entity.cell_y),
			]
		)
	return "; ".join(parts) if not parts.is_empty() else "(none)"


static func _entity_type_name(entity_type: int) -> String:
	match entity_type:
		StartingEntityPlacementScript.EntityType.GENERATOR:
			return "generator"
		StartingEntityPlacementScript.EntityType.TRANSFORMER:
			return "transformer"
		_:
			return "sink"


static func _format_wire(challenge) -> String:
	var wire: int = int(challenge.starting_wire)
	if wire < 0:
		return "inherit (%s resource)" % FreePlaySettings.resource_label(
			int(challenge.resource_preset)
		)
	return str(wire)


static func _format_inventory(value: int) -> String:
	if value < 0:
		return "inherit"
	return str(value)


static func _count_archetypes(challenges: Array) -> Dictionary:
	var counts: Dictionary = {}
	for challenge in challenges:
		var key := "%s / %s" % [String(challenge.archetype_id), String(challenge.display_name)]
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


static func _count_maps(challenges: Array) -> Dictionary:
	var counts: Dictionary = {}
	for challenge in challenges:
		var key := String(challenge.map_id)
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


static func _count_variants(challenges: Array) -> Dictionary:
	var counts: Dictionary = {}
	for challenge in challenges:
		var key := "%s / %s" % [String(challenge.map_id), String(challenge.map_variant_id)]
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


static func _count_colour_mappings(challenges: Array) -> Dictionary:
	var counts: Dictionary = {}
	for challenge in challenges:
		var key := String(challenge.colour_mapping_id)
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


static func _appearance_stats(values: PackedStringArray) -> Dictionary:
	var indices: Dictionary = {}
	for index in range(values.size()):
		var key := String(values[index])
		if not indices.has(key):
			indices[key] = []
		indices[key].append(index)
	var stats: Dictionary = {}
	for key in indices.keys():
		var hits: Array = indices[key]
		var min_gap := 9999
		var max_gap := 0
		for hit_index in range(1, hits.size()):
			var gap: int = int(hits[hit_index]) - int(hits[hit_index - 1])
			min_gap = mini(min_gap, gap)
			max_gap = maxi(max_gap, gap)
		stats[key] = {
			"count": hits.size(),
			"min_gap": min_gap if hits.size() >= 2 else -1,
			"max_gap": max_gap if hits.size() >= 2 else -1,
		}
	return stats


static func _append_archetype_gap_section(lines: PackedStringArray, challenges: Array) -> void:
	lines.append("")
	lines.append("--- Archetype counts and maximum gap ---")
	var stats: Dictionary = _appearance_stats(_archetype_keys(challenges))
	var keys: Array = stats.keys()
	keys.sort()
	if keys.is_empty():
		lines.append("(none)")
		return
	for key in keys:
		var entry: Dictionary = stats[key]
		var max_gap: int = int(entry.get("max_gap", -1))
		lines.append(
			"%s: %d  max_gap=%s"
			% [
				String(key),
				int(entry.get("count", 0)),
				str(max_gap) if max_gap >= 0 else "—",
			]
		)


static func _append_gap_summary(lines: PackedStringArray, title: String, values: PackedStringArray) -> void:
	lines.append("")
	lines.append("--- %s ---" % title)
	var stats: Dictionary = _appearance_stats(values)
	var min_gap := 9999
	for key in stats.keys():
		var gap: int = int(stats[key].get("min_gap", -1))
		if gap >= 0:
			min_gap = mini(min_gap, gap)
	if min_gap == 9999:
		lines.append("(no repeats)")
	else:
		lines.append("%d days" % min_gap)


static func _append_repeated_map_variants(lines: PackedStringArray, challenges: Array) -> void:
	lines.append("")
	lines.append("--- Repeated map+variant combinations ---")
	var keys := PackedStringArray()
	for challenge in challenges:
		keys.append("%s / %s" % [String(challenge.map_id), String(challenge.map_variant_id)])
	var groups: Dictionary = {}
	var order: Array[String] = []
	for index in range(keys.size()):
		var key := String(keys[index])
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		groups[key].append(String(challenges[index].date_key))
	var repeats: int = 0
	for key in order:
		var dates: Array = groups[key]
		if dates.size() < 2:
			continue
		repeats += 1
		lines.append("%s  x%d  %s" % [key, dates.size(), " | ".join(PackedStringArray(dates))])
	if repeats == 0:
		lines.append("(none)")


static func _archetype_keys(challenges: Array) -> PackedStringArray:
	var keys := PackedStringArray()
	for challenge in challenges:
		keys.append("%s / %s" % [String(challenge.archetype_id), String(challenge.display_name)])
	return keys


static func _map_keys(challenges: Array) -> PackedStringArray:
	var keys := PackedStringArray()
	for challenge in challenges:
		keys.append(String(challenge.map_id))
	return keys


static func _consecutive_streaks(values: PackedStringArray, challenges: Array) -> Array:
	var streaks: Array = []
	var index: int = 0
	while index < values.size():
		var end: int = index + 1
		while end < values.size() and values[end] == values[index]:
			end += 1
		if end - index >= 2:
			streaks.append({
				"value": values[index],
				"length": end - index,
				"start": String(challenges[index].date_key),
				"end": String(challenges[end - 1].date_key),
			})
		index = end
	return streaks


static func _near_repeats(values: PackedStringArray, challenges: Array, window_days: int) -> Array:
	var repeats: Array = []
	for index in range(values.size()):
		var later: int = index + 2
		var last: int = mini(values.size() - 1, index + window_days)
		while later <= last:
			if values[later] == values[index]:
				repeats.append({
					"value": values[index],
					"first": String(challenges[index].date_key),
					"second": String(challenges[later].date_key),
					"gap_days": later - index,
				})
			later += 1
	return repeats


static func _append_compact_calendar(lines: PackedStringArray, challenges: Array) -> void:
	lines.append("")
	lines.append("--- Compact calendar ---")
	for challenge in challenges:
		lines.append(
			"%s  %-14s  %-18s  %-18s  %s"
			% [
				String(challenge.date_key),
				String(challenge.archetype_id),
				String(challenge.map_id),
				String(challenge.map_variant_id),
				String(challenge.colour_mapping_id),
			]
		)


static func _append_count_section(lines: PackedStringArray, title: String, counts: Dictionary) -> void:
	lines.append("")
	lines.append("--- %s ---" % title)
	var keys: Array = counts.keys()
	keys.sort()
	if keys.is_empty():
		lines.append("(none)")
		return
	for key in keys:
		lines.append("%s: %d" % [String(key), int(counts[key])])


static func _append_repeat_section(lines: PackedStringArray, title: String, streaks: Array) -> void:
	lines.append("")
	lines.append("--- %s ---" % title)
	if streaks.is_empty():
		lines.append("(none)")
		return
	for streak in streaks:
		lines.append(
			"%s .. %s: %s (%d days)"
			% [
				String(streak.get("start", "")),
				String(streak.get("end", "")),
				String(streak.get("value", "")),
				int(streak.get("length", 0)),
			]
		)


static func _append_near_repeat_section(
	lines: PackedStringArray,
	title: String,
	repeats: Array,
) -> void:
	lines.append("")
	lines.append("--- %s ---" % title)
	if repeats.is_empty():
		lines.append("(none)")
		return
	for repeat in repeats:
		lines.append(
			"%s and %s: %s (gap %d days)"
			% [
				String(repeat.get("first", "")),
				String(repeat.get("second", "")),
				String(repeat.get("value", "")),
				int(repeat.get("gap_days", 0)),
			]
		)


static func _append_duplicate_section(lines: PackedStringArray, challenges: Array) -> void:
	lines.append("")
	lines.append("--- Duplicate resolved configs (ignoring date and run_seed) ---")
	var groups: Dictionary = {}
	var order: Array[String] = []
	for challenge in challenges:
		var fingerprint := String(challenge.selection_fingerprint())
		if not groups.has(fingerprint):
			groups[fingerprint] = []
			order.append(fingerprint)
		groups[fingerprint].append(challenge)
	var duplicate_count: int = 0
	for fingerprint in order:
		var group: Array = groups[fingerprint]
		if group.size() < 2:
			continue
		duplicate_count += 1
		var sample = group[0]
		var dates: PackedStringArray = PackedStringArray()
		for challenge in group:
			dates.append(String(challenge.date_key))
		lines.append(
			"x%d  %s"
			% [group.size(), " | ".join(dates)]
		)
		lines.append(
			"     archetype=%s map=%s variant=%s demand=%s lives=%s wire=%s gen=%s/%s/%s xfmr=%s/%s lines=%s removers=%s"
			% [
				String(sample.archetype_id),
				String(sample.map_id),
				String(sample.map_variant_id),
				FreePlaySettings.demand_label(int(sample.demand_preset)),
				FreePlaySettings.lives_label(int(sample.lives_mode)),
				_format_wire(sample),
				_format_inventory(int(sample.starting_generator_tokens_t1)),
				_format_inventory(int(sample.starting_generator_tokens_t2)),
				_format_inventory(int(sample.starting_generator_tokens_t3)),
				_format_inventory(int(sample.starting_step_up_transformer_tokens)),
				_format_inventory(int(sample.starting_step_down_transformer_tokens)),
				_format_inventory(int(sample.starting_power_line_count)),
				_format_inventory(int(sample.starting_demolish_tokens)),
			]
		)
		lines.append("     entities: %s" % _format_entities(sample.starting_entities))
	if duplicate_count == 0:
		lines.append("(none)")


static func _append_verification_section(lines: PackedStringArray, challenges: Array) -> void:
	lines.append("")
	lines.append("--- Colour mapping verification ---")
	var failures: PackedStringArray = PackedStringArray()
	var checked: int = 0
	for challenge in challenges:
		checked += 1
		for issue in verify_challenge(challenge):
			failures.append("%s: %s" % [String(challenge.date_key), issue])
	if failures.is_empty():
		lines.append("PASS  %d days checked" % checked)
		return
	lines.append("FAIL  %d issue(s) in %d days" % [failures.size(), checked])
	for issue in failures:
		lines.append("  - %s" % issue)


static func verify_challenge(challenge) -> PackedStringArray:
	var issues: PackedStringArray = PackedStringArray()
	if challenge == null:
		issues.append("missing challenge")
		return issues
	var preview_map = DailyColourMapping.map_for_challenge(challenge)
	if preview_map == null:
		issues.append("preview map missing")
		return issues
	_verify_sinks_match_zones(issues, challenge, preview_map)
	_verify_entities_match_mapping(issues, challenge, preview_map)
	_verify_inventory_mapping(issues, challenge)
	var bootstrap = RunBootstrap.from_daily(challenge)
	if bootstrap == null or not bootstrap.validation_ok:
		issues.append("gameplay bootstrap failed")
		return issues
	_verify_preview_matches_gameplay(issues, challenge, preview_map, bootstrap)
	return issues


static func _verify_sinks_match_zones(issues: PackedStringArray, challenge, preview_map) -> void:
	for entity in challenge.starting_entities:
		if entity == null:
			continue
		if int(entity.entity_type) != StartingEntityPlacementScript.EntityType.SINK:
			continue
		var zone_tier: int = int(preview_map.get_zone_tier_at(Vector2i(int(entity.cell_x), int(entity.cell_y))))
		if DailyColourMapping.is_coloured_generator_zone(zone_tier) and int(entity.tier) != zone_tier:
			issues.append(
				"sink (%d,%d) T%d != zone T%d"
				% [int(entity.cell_x), int(entity.cell_y), int(entity.tier), zone_tier]
			)


static func _verify_entities_match_mapping(
	issues: PackedStringArray,
	challenge,
	preview_map,
) -> void:
	var variant = DailyMapVariants.get_variant(challenge.map_id, challenge.map_variant_id)
	if variant == null:
		return
	var expected: Array = variant.copy_starting_entities(int(challenge.starting_sink_tier))
	DailyColourMapping.apply_to_entities(expected, preview_map, challenge.colour_map)
	if expected.size() != challenge.starting_entities.size():
		issues.append("entity count %d != expected %d" % [challenge.starting_entities.size(), expected.size()])
		return
	for index in range(expected.size()):
		var want = expected[index]
		var got = challenge.starting_entities[index]
		if want == null or got == null:
			continue
		if (
			int(want.entity_type) != int(got.entity_type)
			or int(want.tier) != int(got.tier)
			or int(want.cell_x) != int(got.cell_x)
			or int(want.cell_y) != int(got.cell_y)
			or bool(want.is_universal) != bool(got.is_universal)
		):
			issues.append(
				"entity %d mismatch got %s T%d (%d,%d) expected %s T%d (%d,%d)"
				% [
					index,
					_entity_type_name(int(got.entity_type)),
					int(got.tier),
					int(got.cell_x),
					int(got.cell_y),
					_entity_type_name(int(want.entity_type)),
					int(want.tier),
					int(want.cell_x),
					int(want.cell_y),
				]
			)


static func _verify_inventory_mapping(issues: PackedStringArray, challenge) -> void:
	var current: Array[int] = [
		maxi(0, int(challenge.starting_generator_tokens_t1)),
		maxi(0, int(challenge.starting_generator_tokens_t2)),
		maxi(0, int(challenge.starting_generator_tokens_t3)),
		maxi(0, int(challenge.starting_generator_tokens_t4)),
		maxi(0, int(challenge.starting_generator_tokens_t5)),
	]
	var inverse: Array[int] = DailyColourMapping.invert_tiers(challenge.colour_map)
	var authored: Array[int] = DailyColourMapping.remap_token_counts(current, inverse)
	var remapped: Array[int] = DailyColourMapping.remap_token_counts(authored, challenge.colour_map)
	for index in range(5):
		if remapped[index] != current[index]:
			issues.append("generator tokens not a consistent colour remap")
			return


static func _verify_preview_matches_gameplay(
	issues: PackedStringArray,
	challenge,
	preview_map,
	bootstrap,
) -> void:
	var gameplay_map = bootstrap.map_definition
	if gameplay_map == null:
		issues.append("gameplay map missing")
		return
	if preview_map.tier_zone_cells.size() != gameplay_map.tier_zone_cells.size():
		issues.append(
			"preview/gameplay zone count %d != %d"
			% [preview_map.tier_zone_cells.size(), gameplay_map.tier_zone_cells.size()]
		)
	var preview_lookup: Dictionary = preview_map.get_authored_zone_lookup()
	var gameplay_lookup: Dictionary = gameplay_map.get_authored_zone_lookup()
	if preview_lookup.size() != gameplay_lookup.size():
		issues.append(
			"preview/gameplay zone lookup %d != %d"
			% [preview_lookup.size(), gameplay_lookup.size()]
		)
	for cell in preview_lookup.keys():
		if int(preview_lookup[cell]) != int(gameplay_lookup.get(cell, -999)):
			issues.append("preview/gameplay zone mismatch at %s" % str(cell))
			break
	if bootstrap.run_config == null:
		issues.append("gameplay run config missing")
		return
	for entity in challenge.starting_entities:
		if entity == null:
			continue
		if int(entity.entity_type) == StartingEntityPlacementScript.EntityType.SINK:
			var found := false
			for sink in bootstrap.run_config.starting_sinks:
				if (
					sink != null
					and int(sink.tier) == int(entity.tier)
					and int(sink.cell_x) == int(entity.cell_x)
					and int(sink.cell_y) == int(entity.cell_y)
				):
					found = true
					break
			if not found:
				issues.append(
					"gameplay missing sink T%d (%d,%d)"
					% [int(entity.tier), int(entity.cell_x), int(entity.cell_y)]
				)
		elif int(entity.entity_type) == StartingEntityPlacementScript.EntityType.GENERATOR:
			var found_gen := false
			for generator in bootstrap.run_config.starting_generators:
				if (
					generator != null
					and int(generator.tier) == int(entity.tier)
					and int(generator.cell_x) == int(entity.cell_x)
					and int(generator.cell_y) == int(entity.cell_y)
					and bool(generator.is_universal) == bool(entity.is_universal)
				):
					found_gen = true
					break
			if not found_gen:
				issues.append(
					"gameplay missing generator T%d (%d,%d)"
					% [int(entity.tier), int(entity.cell_x), int(entity.cell_y)]
				)
	if int(challenge.starting_generator_tokens_t1) >= 0:
		if int(bootstrap.run_config.starting_generator_tokens_t1) != int(challenge.starting_generator_tokens_t1):
			issues.append("gameplay gen T1 tokens mismatch")
	if int(challenge.starting_generator_tokens_t2) >= 0:
		if int(bootstrap.run_config.starting_generator_tokens_t2) != int(challenge.starting_generator_tokens_t2):
			issues.append("gameplay gen T2 tokens mismatch")
	if int(challenge.starting_generator_tokens_t4) >= 0:
		if int(bootstrap.run_config.starting_generator_tokens_t4) != int(challenge.starting_generator_tokens_t4):
			issues.append("gameplay gen T4 tokens mismatch")
	if int(challenge.starting_generator_tokens_t5) >= 0:
		if int(bootstrap.run_config.starting_generator_tokens_t5) != int(challenge.starting_generator_tokens_t5):
			issues.append("gameplay gen T5 tokens mismatch")


static func _fingerprint(challenge) -> String:
	var data: Dictionary = challenge.to_dictionary()
	data.erase("date_key")
	data.erase("challenge_id")
	data.erase("leaderboard_id")
	data.erase("seed")
	return JSON.stringify(data)
