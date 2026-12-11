extends RefCounted
class_name DailyChallengePlayabilityAudit

## Read-only Daily v2 playability dump. Does not change generation.

const DailyChallengeGenerator = preload("../run/daily_challenge_generator.gd")
const DailyColourMapping = preload("../run/daily_colour_mapping.gd")
const DailyStartingStateReconciler = preload("../run/daily_starting_state_reconciler.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const MapCatalog = preload("../map/map_catalog.gd")
const RunBootstrap = preload("../run/run_bootstrap.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")
const TransformerRules = preload("../sim/transformer/transformer_rules.gd")

const AUDIT_DAY_COUNT := 120
const RECONCILIATION_STATS_DAY_COUNT := 365
const LOW_WIRE_THRESHOLD := 20
const RECON_HIGHLIGHT_RATE := 0.5
const REPEATED_REPAIR_SHARE := 0.75
const RESTRICTIVE_ARCHETYPE_IDS: Array[String] = [
	"tight_circuit",
	"thin_margins",
	"rush_hour",
	"high_voltage",
]

const WARN_T4_T5_COLOUR_REMAP := "t4_t5_from_colour_remap"
const WARN_LOW_WIRE_SEPARATED := "low_wire_separated_sinks"
const WARN_SEPARATED_REGIONS := "separated_regions"
const HARD_UNREACHABLE_SUPPLY := "unreachable_supply"
const HARD_PHYSICALLY_UNREACHABLE := "physically_unreachable"
const HARD_MISSING_POWER_LINES := "missing_power_lines"


static func start_date() -> Dictionary:
	return DailyChallengeGenerator.GENERATOR_V2_START_DATE.duplicate()


static func build_report(day_count: int = AUDIT_DAY_COUNT) -> String:
	var rows: Array = collect_rows(day_count)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Daily Challenge v2 playability audit")
	lines.append(
		"Dates: %s .. %s (%d days)"
		% [
			DailyChallengeGenerator.date_key_from_dict(start_date()),
			_last_date_key(rows),
			rows.size(),
		]
	)
	lines.append("Diagnostic after starting-state reconciliation. Generation frequency is unchanged.")
	lines.append(
		"A starting sink is valid only if its tier is producible and a supply source can physically reach it."
	)
	lines.append("")
	for row in rows:
		_append_day_block(lines, row)
	lines.append("")
	lines.append("========== HARD CHECKS ==========")
	_append_hard_check_summary(lines, rows)
	lines.append("")
	lines.append("========== RECONCILIATION ADDITIONS ==========")
	_append_addition_summary(lines, rows)
	lines.append("")
	lines.append("========== SOFT WARNING SUMMARY ==========")
	_append_warning_summary(lines, rows)
	lines.append("")
	lines.append(build_reconciliation_stats_report(RECONCILIATION_STATS_DAY_COUNT))
	return "\n".join(lines)


static func collect_rows(day_count: int = AUDIT_DAY_COUNT) -> Array:
	DailyChallengeGenerator.reset()
	var rows: Array = []
	var date: Dictionary = start_date()
	var count: int = maxi(1, day_count)
	for _i in range(count):
		rows.append(analyze_challenge(DailyChallengeGenerator.resolve_for_date(date)))
		date = DailyChallengeGenerator.add_days(date, 1)
	return rows


static func collect_reconciliation_stat_rows(
	day_count: int = RECONCILIATION_STATS_DAY_COUNT,
) -> Array:
	DailyChallengeGenerator.reset()
	var rows: Array = []
	var date: Dictionary = start_date()
	var count: int = maxi(1, day_count)
	for _i in range(count):
		rows.append(_reconciliation_stat_row(DailyChallengeGenerator.resolve_for_date(date)))
		date = DailyChallengeGenerator.add_days(date, 1)
	return rows


static func build_reconciliation_stats_report(
	day_count: int = RECONCILIATION_STATS_DAY_COUNT,
) -> String:
	var rows: Array = collect_reconciliation_stat_rows(day_count)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("========== RECONCILIATION STATISTICS ==========")
	lines.append(
		"Dates: %s .. %s (%d days)"
		% [
			DailyChallengeGenerator.date_key_from_dict(start_date()),
			_last_date_key(rows),
			rows.size(),
		]
	)
	lines.append("Diagnostic only. Selection, balance, colour mapping, and reconciliation are unchanged.")
	lines.append("Lightweight pass: resolved additions only, no per-day playability dump.")
	lines.append("")
	_append_overall_reconciliation_line(lines, rows)
	lines.append("")
	lines.append("--- By archetype ---")
	_append_reconciliation_group_table(lines, _group_reconciliation_rows(rows, "archetype"))
	lines.append("")
	lines.append("--- By map ---")
	_append_reconciliation_group_table(lines, _group_reconciliation_rows(rows, "map"))
	lines.append("")
	lines.append("--- By archetype + map ---")
	_append_reconciliation_group_table(lines, _group_reconciliation_rows(rows, "archetype_map"))
	lines.append("")
	lines.append("--- By colour mapping ---")
	_append_reconciliation_group_table(lines, _group_reconciliation_rows(rows, "colour"))
	lines.append("")
	lines.append("--- Highlights ---")
	_append_reconciliation_highlights(lines, rows)
	lines.append("")
	lines.append("--- Top 10 largest repairs ---")
	_append_top_reconciliation_challenges(lines, rows, 10)
	return "\n".join(lines)


static func _reconciliation_stat_row(challenge) -> Dictionary:
	if challenge == null:
		return {
			"date_key": "",
			"archetype_id": "",
			"display_name": "",
			"map_id": "",
			"colour_mapping_id": "",
			"colour_label": "",
			"additions": [],
			"generators": 0,
			"transformers": 0,
			"power_lines": 0,
			"total": 0,
		}
	var totals: Dictionary = _tally_additions(challenge.starting_state_additions)
	return {
		"date_key": String(challenge.date_key),
		"archetype_id": String(challenge.archetype_id),
		"display_name": String(challenge.display_name),
		"map_id": String(challenge.map_id),
		"colour_mapping_id": String(challenge.colour_mapping_id),
		"colour_label": DailyColourMapping.format_label(
			challenge.colour_mapping_id,
			challenge.colour_map,
		),
		"additions": (
			challenge.starting_state_additions.duplicate(true)
			if challenge.starting_state_additions is Array
			else []
		),
		"generators": int(totals.get("generators", 0)),
		"transformers": int(totals.get("transformers", 0)),
		"power_lines": int(totals.get("power_lines", 0)),
		"total": int(totals.get("total", 0)),
	}


static func analyze_challenge(challenge) -> Dictionary:
	var empty := _empty_row()
	if challenge == null:
		empty["error"] = "challenge_is_null"
		return empty
	var remapped_map = DailyColourMapping.map_for_challenge(challenge)
	var authored_map = _authored_map(challenge.map_id)
	var bootstrap = RunBootstrap.from_daily(challenge)
	var run_config = bootstrap.run_config if bootstrap != null else null
	var evaluation: Dictionary = DailyStartingStateReconciler.evaluate(challenge, remapped_map)
	var sources: Dictionary = _collect_sources(challenge, run_config)
	var sinks: Array = _collect_sinks(challenge, remapped_map, authored_map, sources)
	_overlay_evaluation(sinks, evaluation)
	var generators: Array = _collect_placed_generators(challenge, remapped_map)
	var hard_failures: Array = _collect_hard_failures(sinks, evaluation)
	var warnings: Array = _collect_warnings(
		run_config,
		sources,
		sinks,
		remapped_map,
		evaluation,
	)
	return {
		"date_key": String(challenge.date_key),
		"archetype_id": String(challenge.archetype_id),
		"display_name": String(challenge.display_name),
		"map_id": String(challenge.map_id),
		"variant_id": String(challenge.map_variant_id),
		"colour_mapping_id": String(challenge.colour_mapping_id),
		"colour_label": DailyColourMapping.format_label(
			challenge.colour_mapping_id,
			challenge.colour_map,
		),
		"sinks": sinks,
		"generators": generators,
		"inventory": _inventory_snapshot(run_config, sources),
		"all_sinks_compatible": _all_sinks_compatible(sinks),
		"all_sinks_physical": _all_sinks_physical(sinks),
		"additions": evaluation.get("additions", []),
		"hard_failures": hard_failures,
		"warnings": warnings,
		"error": "",
	}


static func _empty_row() -> Dictionary:
	return {
		"date_key": "",
		"archetype_id": "",
		"display_name": "",
		"map_id": "",
		"variant_id": "",
		"colour_mapping_id": "",
		"colour_label": "",
		"sinks": [],
		"generators": [],
		"inventory": {},
		"all_sinks_compatible": false,
		"all_sinks_physical": false,
		"additions": [],
		"hard_failures": [],
		"warnings": [],
		"error": "",
	}


static func _authored_map(map_id: StringName):
	var entry = MapCatalog.get_entry(map_id)
	if entry == null or entry.map_definition == null:
		return null
	return entry.map_definition.duplicate_map()


static func _collect_sources(challenge, run_config) -> Dictionary:
	var tokens: Array[int] = [0, 0, 0, 0, 0]
	if run_config != null:
		tokens[0] = maxi(0, int(run_config.starting_generator_tokens_t1))
		tokens[1] = maxi(0, int(run_config.starting_generator_tokens_t2))
		tokens[2] = maxi(0, int(run_config.starting_generator_tokens_t3))
		tokens[3] = maxi(0, int(run_config.starting_generator_tokens_t4))
		tokens[4] = maxi(0, int(run_config.starting_generator_tokens_t5))
	var inventory_universal: int = 0
	if run_config != null:
		inventory_universal = maxi(0, int(run_config.starting_universal_generator_tokens))
	var universal: int = inventory_universal
	var step_up: int = 0
	var step_down: int = 0
	if run_config != null:
		step_up = maxi(0, int(run_config.starting_step_up_transformer_tokens))
		step_down = maxi(0, int(run_config.starting_step_down_transformer_tokens))
	var placed: Array = []
	if challenge != null:
		for entity in challenge.starting_entities:
			if entity == null:
				continue
			if int(entity.entity_type) == StartingEntityPlacementScript.EntityType.GENERATOR:
				if bool(entity.is_universal):
					universal += 1
				placed.append(
					{
						"cell": Vector2i(int(entity.cell_x), int(entity.cell_y)),
						"tier": int(entity.tier),
						"universal": bool(entity.is_universal),
					}
				)
			elif int(entity.entity_type) == StartingEntityPlacementScript.EntityType.TRANSFORMER:
				if int(entity.transformer_direction) == TransformerRules.Direction.STEP_DOWN:
					step_down += 1
				else:
					step_up += 1
	return {
		"tokens": tokens,
		"universal": universal,
		"inventory_universal": inventory_universal,
		"step_up": step_up,
		"step_down": step_down,
		"placed": placed,
	}


static func _inventory_snapshot(run_config, sources: Dictionary) -> Dictionary:
	var tokens: Array = sources.get("tokens", [0, 0, 0, 0, 0])
	return {
		"t1": int(tokens[0]) if tokens.size() > 0 else 0,
		"t2": int(tokens[1]) if tokens.size() > 1 else 0,
		"t3": int(tokens[2]) if tokens.size() > 2 else 0,
		"t4": int(tokens[3]) if tokens.size() > 3 else 0,
		"t5": int(tokens[4]) if tokens.size() > 4 else 0,
		"universal": int(sources.get("inventory_universal", 0)),
		"step_up": int(sources.get("step_up", 0)),
		"step_down": int(sources.get("step_down", 0)),
		"power_lines": (
			maxi(0, int(run_config.starting_power_line_count)) if run_config != null else 0
		),
		"wires": (
			maxi(0, int(run_config.starting_standard_wire)) if run_config != null else 0
		),
		"removers": (
			maxi(0, int(run_config.starting_demolish_tokens)) if run_config != null else 0
		),
	}


static func _collect_placed_generators(challenge, remapped_map) -> Array:
	var generators: Array = []
	if challenge == null:
		return generators
	for entity in challenge.starting_entities:
		if entity == null:
			continue
		if int(entity.entity_type) != StartingEntityPlacementScript.EntityType.GENERATOR:
			continue
		var cell := Vector2i(int(entity.cell_x), int(entity.cell_y))
		generators.append(
			{
				"cell": cell,
				"tier": int(entity.tier),
				"universal": bool(entity.is_universal),
				"zone": _zone_tier(remapped_map, cell),
			}
		)
	return generators


static func _collect_sinks(
	challenge,
	remapped_map,
	authored_map,
	sources: Dictionary,
) -> Array:
	var sinks: Array = []
	if challenge == null:
		return sinks
	for entity in challenge.starting_entities:
		if entity == null:
			continue
		if int(entity.entity_type) != StartingEntityPlacementScript.EntityType.SINK:
			continue
		var cell := Vector2i(int(entity.cell_x), int(entity.cell_y))
		var tier: int = int(entity.tier)
		var zone: int = _zone_tier(remapped_map, cell)
		var authored_zone: int = _zone_tier(authored_map, cell)
		var min_steps: int = _min_conversion_steps(tier, sources)
		var nearest: Dictionary = _nearest_compatible_supply(cell, tier, sources, remapped_map)
		sinks.append(
			{
				"cell": cell,
				"tier": tier,
				"zone": zone,
				"authored_zone": authored_zone,
				"region": _authored_region_id(remapped_map, cell),
				"min_steps": min_steps,
				"compatible": min_steps >= 0,
				"nearest_supply": nearest,
			}
		)
	return sinks


static func _min_conversion_steps(sink_tier: int, sources: Dictionary) -> int:
	if int(sources.get("universal", 0)) > 0:
		return 0
	if _available_count_for_tier(sink_tier, sources) > 0:
		return 0
	var best: int = -1
	for gen_tier in range(EnergyTier.MIN_TIER, EnergyTier.MAX_TIER + 1):
		if _available_count_for_tier(gen_tier, sources) <= 0:
			continue
		var hops: int = TransformerRules.hop_count(gen_tier, sink_tier)
		if hops <= 0:
			return 0
		var tokens: int = (
			int(sources.get("step_up", 0))
			if sink_tier > gen_tier
			else int(sources.get("step_down", 0))
		)
		if tokens < hops:
			continue
		if best < 0 or hops < best:
			best = hops
	return best


static func _available_count_for_tier(tier: int, sources: Dictionary) -> int:
	if not EnergyTier.is_valid(tier):
		return 0
	var count: int = 0
	var tokens: Array = sources.get("tokens", [])
	var index: int = tier - 1
	if index >= 0 and index < tokens.size():
		count += maxi(0, int(tokens[index]))
	for placed in sources.get("placed", []):
		if bool(placed.get("universal", false)):
			continue
		if int(placed.get("tier", 0)) == tier:
			count += 1
	return count


static func _has_direct_match(sink_tier: int, sources: Dictionary) -> bool:
	if int(sources.get("universal", 0)) > 0:
		return true
	return _available_count_for_tier(sink_tier, sources) > 0


static func _nearest_compatible_supply(
	sink_cell: Vector2i,
	sink_tier: int,
	sources: Dictionary,
	map,
) -> Dictionary:
	var best: Dictionary = {}
	var best_distance: int = -1
	for placed in sources.get("placed", []):
		var steps: int = _placed_supply_steps(placed, sink_tier, sources)
		if steps < 0:
			continue
		var cell: Vector2i = placed.get("cell", Vector2i.ZERO)
		var distance: int = _manhattan(sink_cell, cell)
		if best.is_empty() or distance < best_distance or (
			distance == best_distance and steps < int(best.get("steps", 99))
		):
			best_distance = distance
			best = {
				"kind": "placed",
				"cell": cell,
				"tier": int(placed.get("tier", 0)),
				"universal": bool(placed.get("universal", false)),
				"steps": steps,
				"distance": distance,
				"region": _authored_region_id(map, cell),
				"different_region": _regions_differ(
					_authored_region_id(map, sink_cell),
					_authored_region_id(map, cell),
				),
				"across_barrier": not _has_land_path(map, sink_cell, cell),
			}
	if not best.is_empty():
		return best
	var inventory_tier: int = _best_inventory_supply_tier(sink_tier, sources)
	return {
		"kind": "inventory",
		"cell": Vector2i.ZERO,
		"tier": inventory_tier,
		"universal": int(sources.get("universal", 0)) > 0,
		"steps": _min_conversion_steps(sink_tier, sources),
		"distance": -1,
		"region": "",
		"different_region": false,
		"across_barrier": false,
	}


static func _placed_supply_steps(placed: Dictionary, sink_tier: int, sources: Dictionary) -> int:
	if bool(placed.get("universal", false)):
		return 0
	var gen_tier: int = int(placed.get("tier", 0))
	if gen_tier == sink_tier:
		return 0
	var hops: int = TransformerRules.hop_count(gen_tier, sink_tier)
	if hops <= 0:
		return -1
	var tokens: int = (
		int(sources.get("step_up", 0))
		if sink_tier > gen_tier
		else int(sources.get("step_down", 0))
	)
	if tokens < hops:
		return -1
	return hops


static func _best_inventory_supply_tier(sink_tier: int, sources: Dictionary) -> int:
	if int(sources.get("universal", 0)) > 0:
		return EnergyTier.UNIVERSAL_ZONE_TIER
	if _available_count_for_tier(sink_tier, sources) > 0:
		return sink_tier
	var best_tier: int = 0
	var best_hops: int = -1
	for gen_tier in range(EnergyTier.MIN_TIER, EnergyTier.MAX_TIER + 1):
		if _available_count_for_tier(gen_tier, sources) <= 0:
			continue
		var hops: int = TransformerRules.hop_count(gen_tier, sink_tier)
		var tokens: int = (
			int(sources.get("step_up", 0))
			if sink_tier > gen_tier
			else int(sources.get("step_down", 0))
		)
		if hops > 0 and tokens < hops:
			continue
		if best_hops < 0 or hops < best_hops:
			best_hops = hops
			best_tier = gen_tier
	return best_tier


static func _overlay_evaluation(sinks: Array, evaluation: Dictionary) -> void:
	var evaluated: Array = evaluation.get("sinks", [])
	for sink in sinks:
		var cell: Vector2i = sink.get("cell", Vector2i.ZERO)
		for row in evaluated:
			if row.get("cell", Vector2i.ZERO) != cell:
				continue
			sink["theoretically_supplied"] = bool(row.get("theoretically_supplied", false))
			sink["physically_reachable"] = bool(row.get("physically_reachable", false))
			sink["min_steps"] = int(row.get("min_steps", sink.get("min_steps", -1)))
			sink["compatible"] = bool(row.get("theoretically_supplied", false))
			break


static func _collect_hard_failures(sinks: Array, evaluation: Dictionary) -> Array:
	var failures: Array = []
	for sink in sinks:
		var tier: int = int(sink.get("tier", 0))
		var cell: Vector2i = sink.get("cell", Vector2i.ZERO)
		if not bool(sink.get("theoretically_supplied", sink.get("compatible", false))):
			failures.append(
				_warning(
					HARD_UNREACHABLE_SUPPLY,
					"starting sink T%d at %s has no theoretically reachable compatible supply"
					% [tier, str(cell)],
				)
			)
		if not bool(sink.get("physically_reachable", false)):
			failures.append(
				_warning(
					HARD_PHYSICALLY_UNREACHABLE,
					"starting sink T%d at %s is physically unreachable from every valid supply"
					% [tier, str(cell)],
				)
			)
	if bool(evaluation.get("missing_power_line_impossibility", false)):
		failures.append(
			_warning(
				HARD_MISSING_POWER_LINES,
				"separated starting regions need %d power line(s) but have %d"
				% [
					int(evaluation.get("power_lines_needed", 0)),
					int(evaluation.get("power_lines_have", 0)),
				],
			)
		)
	return failures


static func _all_sinks_physical(sinks: Array) -> bool:
	if sinks.is_empty():
		return true
	for sink in sinks:
		if not bool(sink.get("physically_reachable", false)):
			return false
	return true


static func _collect_warnings(
	run_config,
	sources: Dictionary,
	sinks: Array,
	map,
	evaluation: Dictionary,
) -> Array:
	var warnings: Array = []
	var inventory: Dictionary = _inventory_snapshot(run_config, sources)
	for sink in sinks:
		var tier: int = int(sink.get("tier", 0))
		if (
			tier >= 4
			and EnergyTier.is_valid(int(sink.get("authored_zone", 0)))
			and int(sink.get("authored_zone", 0)) < 4
		):
			warnings.append(
				_warning(
					WARN_T4_T5_COLOUR_REMAP,
					"starting T%d demand at %s comes from colour remapping (authored zone T%d -> resolved T%d)"
					% [
						tier,
						str(sink.get("cell", Vector2i.ZERO)),
						int(sink.get("authored_zone", 0)),
						int(sink.get("zone", tier)),
					],
				)
			)
	if sinks.size() >= 2:
		var separation: Dictionary = _starting_sink_separation(sinks, map)
		var wires: int = int(inventory.get("wires", 0))
		if bool(separation.get("separated", false)) or bool(evaluation.get("separated", false)):
			warnings.append(
				_warning(
					WARN_SEPARATED_REGIONS,
					"starting sinks are in separated regions / across a map barrier (%s); solvable with current supply/power lines"
					% String(separation.get("reason", "unknown")),
				)
			)
		if (
			wires <= LOW_WIRE_THRESHOLD
			and (
				bool(separation.get("separated", false))
				or int(separation.get("max_manhattan", 0)) > wires
			)
		):
			warnings.append(
				_warning(
					WARN_LOW_WIRE_SEPARATED,
					"very low wire inventory (%d) on geographically separated starting sinks (max span %d, %s)"
					% [
						wires,
						int(separation.get("max_manhattan", 0)),
						String(separation.get("reason", "span")),
					],
				)
			)
	return warnings


static func _warning(code: String, text: String) -> Dictionary:
	return {"code": code, "text": text}


static func _starting_sink_separation(sinks: Array, map) -> Dictionary:
	var separated := false
	var reasons: PackedStringArray = PackedStringArray()
	var max_manhattan: int = 0
	for i in range(sinks.size()):
		var a: Dictionary = sinks[i]
		var a_cell: Vector2i = a.get("cell", Vector2i.ZERO)
		for j in range(i + 1, sinks.size()):
			var b: Dictionary = sinks[j]
			var b_cell: Vector2i = b.get("cell", Vector2i.ZERO)
			max_manhattan = maxi(max_manhattan, _manhattan(a_cell, b_cell))
			var a_region := String(a.get("region", ""))
			var b_region := String(b.get("region", ""))
			if _regions_differ(a_region, b_region):
				separated = true
				_append_unique(reasons, "regions %s vs %s" % [a_region, b_region])
			if not _has_land_path(map, a_cell, b_cell):
				separated = true
				_append_unique(reasons, "no land path %s–%s" % [str(a_cell), str(b_cell)])
	return {
		"separated": separated,
		"max_manhattan": max_manhattan,
		"reason": " / ".join(reasons) if not reasons.is_empty() else "span %d" % max_manhattan,
	}


static func _append_unique(parts: PackedStringArray, value: String) -> void:
	if parts.has(value):
		return
	parts.append(value)


static func _all_sinks_compatible(sinks: Array) -> bool:
	if sinks.is_empty():
		return true
	for sink in sinks:
		if not bool(sink.get("compatible", false)):
			return false
	return true


static func _zone_tier(map, cell: Vector2i) -> int:
	if map == null or not map.has_method("get_zone_tier_at"):
		return 0
	return int(map.get_zone_tier_at(cell))


static func _authored_region_id(map, cell: Vector2i) -> String:
	if map == null:
		return ""
	for region in map.expansion_regions:
		if region == null:
			continue
		if cell in region.cells:
			return String(region.region_id)
	for zone in map.sink_spawn_zones:
		if zone == null:
			continue
		var zone_id := String(zone.zone_id)
		if zone_id.is_empty() or zone_id == "all":
			continue
		if cell in zone.cells:
			return zone_id
	return ""


static func _regions_differ(a: String, b: String) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	return a != b


static func _has_land_path(map, from: Vector2i, to: Vector2i) -> bool:
	if map == null:
		return true
	if from == to:
		return true
	if not map.is_land_cell(from) or not map.is_land_cell(to):
		return false
	var min_x: int = -int(map.grid_width) / 2
	var min_y: int = -int(map.grid_height) / 2
	var max_x: int = min_x + int(map.grid_width) - 1
	var max_y: int = min_y + int(map.grid_height) - 1
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = [from]
	visited[from] = true
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
	]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for dir in dirs:
			var next: Vector2i = cell + dir
			if visited.has(next):
				continue
			if next.x < min_x or next.x > max_x or next.y < min_y or next.y > max_y:
				continue
			if not map.is_land_cell(next):
				continue
			if next == to:
				return true
			visited[next] = true
			queue.append(next)
	return false


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func _last_date_key(rows: Array) -> String:
	if rows.is_empty():
		return ""
	return String(rows[rows.size() - 1].get("date_key", ""))


static func _append_day_block(lines: PackedStringArray, row: Dictionary) -> void:
	lines.append("=== %s ===" % String(row.get("date_key", "")))
	lines.append(
		"archetype: %s / %s"
		% [String(row.get("archetype_id", "")), String(row.get("display_name", ""))]
	)
	lines.append("map: %s" % String(row.get("map_id", "")))
	lines.append("variant: %s" % String(row.get("variant_id", "")))
	lines.append("colour mapping: %s" % String(row.get("colour_label", "")))
	var inventory: Dictionary = row.get("inventory", {})
	lines.append("sinks:")
	var sinks: Array = row.get("sinks", [])
	if sinks.is_empty():
		lines.append("  (none)")
	else:
		for sink in sinks:
			lines.append("  - %s" % _format_sink(sink))
	var generators: Array = row.get("generators", [])
	if generators.is_empty():
		lines.append("pre-placed generators: (none)")
	else:
		lines.append("pre-placed generators:")
		for generator in generators:
			lines.append("  - %s" % _format_generator(generator))
	lines.append(
		"generator inventory: T1=%d T2=%d T3=%d T4=%d T5=%d"
		% [
			int(inventory.get("t1", 0)),
			int(inventory.get("t2", 0)),
			int(inventory.get("t3", 0)),
			int(inventory.get("t4", 0)),
			int(inventory.get("t5", 0)),
		]
	)
	lines.append("universal generators: %d" % int(inventory.get("universal", 0)))
	lines.append(
		"transformers: step-up=%d step-down=%d"
		% [int(inventory.get("step_up", 0)), int(inventory.get("step_down", 0))]
	)
	lines.append(
		"power lines=%d wires=%d removers=%d"
		% [
			int(inventory.get("power_lines", 0)),
			int(inventory.get("wires", 0)),
			int(inventory.get("removers", 0)),
		]
	)
	lines.append(
		"all starting sinks have a theoretical supply path: %s"
		% ("yes" if bool(row.get("all_sinks_compatible", false)) else "NO")
	)
	lines.append(
		"all starting sinks are physically reachable: %s"
		% ("yes" if bool(row.get("all_sinks_physical", false)) else "NO")
	)
	var additions: Array = row.get("additions", [])
	if additions.is_empty():
		lines.append("reconciliation additions: (none)")
	else:
		lines.append("reconciliation additions:")
		for addition in additions:
			lines.append("  - %s" % _format_addition(addition))
	var hard_failures: Array = row.get("hard_failures", [])
	if hard_failures.is_empty():
		lines.append("hard failures: (none)")
	else:
		lines.append("hard failures:")
		for failure in hard_failures:
			lines.append(
				"  - [%s] %s"
				% [String(failure.get("code", "")), String(failure.get("text", ""))]
			)
	var warnings: Array = row.get("warnings", [])
	if warnings.is_empty():
		lines.append("warnings: (none)")
	else:
		lines.append("warnings:")
		for warning in warnings:
			lines.append(
				"  - [%s] %s"
				% [String(warning.get("code", "")), String(warning.get("text", ""))]
			)
	lines.append("")


static func _format_sink(sink: Dictionary) -> String:
	var nearest: Dictionary = sink.get("nearest_supply", {})
	return (
		"cell %s tier %s zone %s authored_zone %s region=%s compatible=%s physical=%s min_steps=%s nearest=%s"
		% [
			str(sink.get("cell", Vector2i.ZERO)),
			_tier_label(int(sink.get("tier", 0))),
			_tier_label(int(sink.get("zone", 0))),
			_tier_label(int(sink.get("authored_zone", 0))),
			_region_label(String(sink.get("region", ""))),
			"yes" if bool(sink.get("compatible", false)) else "NO",
			"yes" if bool(sink.get("physically_reachable", false)) else "NO",
			_steps_label(int(sink.get("min_steps", -1))),
			_format_nearest(nearest),
		]
	)


static func _format_generator(generator: Dictionary) -> String:
	if bool(generator.get("universal", false)):
		return "cell %s universal zone %s" % [
			str(generator.get("cell", Vector2i.ZERO)),
			_tier_label(int(generator.get("zone", 0))),
		]
	return "cell %s tier %s zone %s" % [
		str(generator.get("cell", Vector2i.ZERO)),
		_tier_label(int(generator.get("tier", 0))),
		_tier_label(int(generator.get("zone", 0))),
	]


static func _format_nearest(nearest: Dictionary) -> String:
	if nearest.is_empty():
		return "(none)"
	if String(nearest.get("kind", "")) == "inventory":
		var supply := "inventory"
		if bool(nearest.get("universal", false)):
			supply += " universal"
		elif int(nearest.get("tier", 0)) > 0:
			supply += " %s" % _tier_label(int(nearest.get("tier", 0)))
		return "%s steps=%s" % [supply, _steps_label(int(nearest.get("steps", -1)))]
	var extra: PackedStringArray = PackedStringArray()
	if bool(nearest.get("different_region", false)):
		extra.append("different region %s" % _region_label(String(nearest.get("region", ""))))
	if bool(nearest.get("across_barrier", false)):
		extra.append("across barrier")
	var suffix := ""
	if not extra.is_empty():
		suffix = " [%s]" % ", ".join(extra)
	return "placed %s at %s steps=%s dist=%d%s" % [
		"universal" if bool(nearest.get("universal", false)) else _tier_label(int(nearest.get("tier", 0))),
		str(nearest.get("cell", Vector2i.ZERO)),
		_steps_label(int(nearest.get("steps", -1))),
		int(nearest.get("distance", 0)),
		suffix,
	]


static func _tier_label(tier: int) -> String:
	if tier <= 0:
		return "T0 unzoned"
	return "T%d %s" % [tier, EnergyTier.debug_name(tier)]


static func _region_label(region: String) -> String:
	if region.is_empty():
		return "(none)"
	return region


static func _steps_label(steps: int) -> String:
	if steps < 0:
		return "unreachable"
	return str(steps)


static func _format_addition(addition: Dictionary) -> String:
	var kind := String(addition.get("type", "unknown"))
	var amount: int = int(addition.get("amount", 0))
	match kind:
		DailyStartingStateReconciler.ADD_GENERATOR:
			return "generator T%d x%d" % [int(addition.get("tier", 0)), amount]
		DailyStartingStateReconciler.ADD_TRANSFORMER:
			return "transformer %s x%d" % [String(addition.get("direction", "")), amount]
		DailyStartingStateReconciler.ADD_POWER_LINE:
			return "power line x%d" % amount
	return "%s x%d" % [kind, amount]


static func _append_hard_check_summary(lines: PackedStringArray, rows: Array) -> void:
	var missing_supply: int = 0
	var physically_unreachable: int = 0
	var missing_power_lines: int = 0
	var hard_days: int = 0
	for row in rows:
		var failures: Array = row.get("hard_failures", [])
		if not failures.is_empty():
			hard_days += 1
		for failure in failures:
			var code := String(failure.get("code", ""))
			match code:
				HARD_UNREACHABLE_SUPPLY:
					missing_supply += 1
				HARD_PHYSICALLY_UNREACHABLE:
					physically_unreachable += 1
				HARD_MISSING_POWER_LINES:
					missing_power_lines += 1
	lines.append("days with hard failures: %d / %d" % [hard_days, rows.size()])
	lines.append("starting sinks with no theoretical supply: %d (target 0)" % missing_supply)
	lines.append(
		"starting sinks physically unreachable from every valid supply: %d (target 0)"
		% physically_unreachable
	)
	lines.append(
		"separated-region impossibilities caused by missing power lines: %d (target 0)"
		% missing_power_lines
	)


static func _append_addition_summary(lines: PackedStringArray, rows: Array) -> void:
	var by_type: Dictionary = {
		DailyStartingStateReconciler.ADD_GENERATOR: 0,
		DailyStartingStateReconciler.ADD_TRANSFORMER: 0,
		DailyStartingStateReconciler.ADD_POWER_LINE: 0,
	}
	var days_with_additions: int = 0
	for row in rows:
		var additions: Array = row.get("additions", [])
		if additions.is_empty():
			continue
		days_with_additions += 1
		for addition in additions:
			var kind := String(addition.get("type", ""))
			by_type[kind] = int(by_type.get(kind, 0)) + int(addition.get("amount", 0))
	lines.append("days with reconciliation additions: %d / %d" % [days_with_additions, rows.size()])
	lines.append("generator tokens added: %d" % int(by_type.get(DailyStartingStateReconciler.ADD_GENERATOR, 0)))
	lines.append("transformer tokens added: %d" % int(by_type.get(DailyStartingStateReconciler.ADD_TRANSFORMER, 0)))
	lines.append("power lines added: %d" % int(by_type.get(DailyStartingStateReconciler.ADD_POWER_LINE, 0)))
	for row in rows:
		var additions: Array = row.get("additions", [])
		if additions.is_empty():
			continue
		var parts: PackedStringArray = PackedStringArray()
		for addition in additions:
			parts.append(_format_addition(addition))
		lines.append(
			"  %s %s/%s: %s"
			% [
				String(row.get("date_key", "")),
				String(row.get("archetype_id", "")),
				String(row.get("map_id", "")),
				", ".join(parts),
			]
		)


static func _append_warning_summary(lines: PackedStringArray, rows: Array) -> void:
	var total: int = 0
	var by_code: Dictionary = {}
	var by_archetype: Dictionary = {}
	var by_map: Dictionary = {}
	for row in rows:
		var warnings: Array = row.get("warnings", [])
		if warnings.is_empty():
			continue
		total += warnings.size()
		var archetype_id := String(row.get("archetype_id", ""))
		var map_id := String(row.get("map_id", ""))
		var date_key := String(row.get("date_key", ""))
		if not by_archetype.has(archetype_id):
			by_archetype[archetype_id] = {"count": 0, "codes": {}, "dates": []}
		if not by_map.has(map_id):
			by_map[map_id] = {"count": 0, "codes": {}, "dates": []}
		by_archetype[archetype_id]["count"] += warnings.size()
		by_map[map_id]["count"] += warnings.size()
		_append_unique_variant(by_archetype[archetype_id]["dates"], date_key)
		_append_unique_variant(by_map[map_id]["dates"], date_key)
		for warning in warnings:
			var code := String(warning.get("code", "unknown"))
			by_code[code] = int(by_code.get(code, 0)) + 1
			_bump_code(by_archetype[archetype_id]["codes"], code)
			_bump_code(by_map[map_id]["codes"], code)
	lines.append("warning events: %d across %d days" % [total, rows.size()])
	if by_code.is_empty():
		lines.append("No playability warnings in this window.")
		return
	lines.append("By warning type:")
	var code_keys: Array = by_code.keys()
	code_keys.sort()
	for code in code_keys:
		lines.append("  %s: %d" % [String(code), int(by_code[code])])
	lines.append("")
	lines.append("By archetype:")
	_append_grouped_warning_counts(lines, by_archetype)
	lines.append("")
	lines.append("By map:")
	_append_grouped_warning_counts(lines, by_map)


static func _bump_code(codes: Dictionary, code: String) -> void:
	codes[code] = int(codes.get(code, 0)) + 1


static func _append_unique_variant(values: Array, value: String) -> void:
	if values.has(value):
		return
	values.append(value)


static func _append_grouped_warning_counts(lines: PackedStringArray, grouped: Dictionary) -> void:
	var keys: Array = grouped.keys()
	keys.sort()
	for key in keys:
		var entry: Dictionary = grouped[key]
		var codes: Dictionary = entry.get("codes", {})
		var code_keys: Array = codes.keys()
		code_keys.sort()
		var parts: PackedStringArray = PackedStringArray()
		for code in code_keys:
			parts.append("%s=%d" % [String(code), int(codes[code])])
		var dates: Array = entry.get("dates", [])
		var date_parts: PackedStringArray = PackedStringArray()
		for date_key in dates:
			date_parts.append(String(date_key))
		lines.append(
			"  %s: %d warning(s) (%s) dates=%s"
			% [
				String(key),
				int(entry.get("count", 0)),
				", ".join(parts),
				", ".join(date_parts),
			]
		)


static func _tally_additions(additions) -> Dictionary:
	var generators: int = 0
	var transformers: int = 0
	var power_lines: int = 0
	if additions is Array:
		for addition in additions:
			var amount: int = maxi(0, int(addition.get("amount", 0)))
			match String(addition.get("type", "")):
				DailyStartingStateReconciler.ADD_GENERATOR:
					generators += amount
				DailyStartingStateReconciler.ADD_TRANSFORMER:
					transformers += amount
				DailyStartingStateReconciler.ADD_POWER_LINE:
					power_lines += amount
	return {
		"generators": generators,
		"transformers": transformers,
		"power_lines": power_lines,
		"total": generators + transformers + power_lines,
	}


static func _empty_reconciliation_group() -> Dictionary:
	return {
		"challenges": 0,
		"reconciled": 0,
		"generators": 0,
		"transformers": 0,
		"power_lines": 0,
		"max_total": 0,
		"days_with_generators": 0,
		"days_with_transformers": 0,
		"days_with_power_lines": 0,
		"days_with_supply_tier": 0,
		"label": "",
	}


static func _group_key_and_label(row: Dictionary, group_by: String) -> PackedStringArray:
	var archetype_id := String(row.get("archetype_id", ""))
	var display_name := String(row.get("display_name", ""))
	var map_id := String(row.get("map_id", ""))
	var colour_id := String(row.get("colour_mapping_id", ""))
	var colour_label := String(row.get("colour_label", colour_id))
	match group_by:
		"archetype":
			return PackedStringArray([archetype_id, "%s / %s" % [archetype_id, display_name]])
		"map":
			return PackedStringArray([map_id, map_id])
		"archetype_map":
			return PackedStringArray(
				["%s+%s" % [archetype_id, map_id], "%s / %s" % [archetype_id, map_id]]
			)
		"colour":
			return PackedStringArray([colour_id, colour_label])
	return PackedStringArray(["", ""])


static func _group_reconciliation_rows(rows: Array, group_by: String) -> Dictionary:
	var grouped: Dictionary = {}
	for row in rows:
		var key_label: PackedStringArray = _group_key_and_label(row, group_by)
		var key := String(key_label[0]) if key_label.size() > 0 else ""
		if key.is_empty():
			continue
		if not grouped.has(key):
			grouped[key] = _empty_reconciliation_group()
			grouped[key]["label"] = String(key_label[1]) if key_label.size() > 1 else key
		_accumulate_reconciliation_group(grouped[key], row)
	return grouped


static func _accumulate_reconciliation_group(group: Dictionary, row: Dictionary) -> void:
	var generators: int = int(row.get("generators", 0))
	var transformers: int = int(row.get("transformers", 0))
	var power_lines: int = int(row.get("power_lines", 0))
	var total: int = int(row.get("total", generators + transformers + power_lines))
	group["challenges"] = int(group.get("challenges", 0)) + 1
	if total > 0:
		group["reconciled"] = int(group.get("reconciled", 0)) + 1
	group["generators"] = int(group.get("generators", 0)) + generators
	group["transformers"] = int(group.get("transformers", 0)) + transformers
	group["power_lines"] = int(group.get("power_lines", 0)) + power_lines
	group["max_total"] = maxi(int(group.get("max_total", 0)), total)
	if generators > 0:
		group["days_with_generators"] = int(group.get("days_with_generators", 0)) + 1
	if transformers > 0:
		group["days_with_transformers"] = int(group.get("days_with_transformers", 0)) + 1
	if power_lines > 0:
		group["days_with_power_lines"] = int(group.get("days_with_power_lines", 0)) + 1
	if generators > 0 or transformers > 0:
		group["days_with_supply_tier"] = int(group.get("days_with_supply_tier", 0)) + 1


static func _append_overall_reconciliation_line(lines: PackedStringArray, rows: Array) -> void:
	var overall: Dictionary = _empty_reconciliation_group()
	overall["label"] = "all"
	for row in rows:
		_accumulate_reconciliation_group(overall, row)
	lines.append(_format_reconciliation_group_line(overall))


static func _append_reconciliation_group_table(lines: PackedStringArray, grouped: Dictionary) -> void:
	var keys: Array = grouped.keys()
	keys.sort()
	if keys.is_empty():
		lines.append("  (none)")
		return
	for key in keys:
		lines.append(_format_reconciliation_group_line(grouped[key]))


static func _format_reconciliation_group_line(group: Dictionary) -> String:
	var challenges: int = int(group.get("challenges", 0))
	var reconciled: int = int(group.get("reconciled", 0))
	var total_tokens: int = (
		int(group.get("generators", 0))
		+ int(group.get("transformers", 0))
		+ int(group.get("power_lines", 0))
	)
	var average: float = 0.0
	if challenges > 0:
		average = float(total_tokens) / float(challenges)
	return (
		"  %s: n=%d recon=%d (%s) gen=%d xf=%d pl=%d avg=%.2f max=%d"
		% [
			String(group.get("label", "")),
			challenges,
			reconciled,
			_percent_label(reconciled, challenges),
			int(group.get("generators", 0)),
			int(group.get("transformers", 0)),
			int(group.get("power_lines", 0)),
			average,
			int(group.get("max_total", 0)),
		]
	)


static func _percent_label(part: int, whole: int) -> String:
	if whole <= 0:
		return "0.0%"
	return "%.1f%%" % ((100.0 * float(part)) / float(whole))


static func _recon_rate(group: Dictionary) -> float:
	var challenges: int = int(group.get("challenges", 0))
	if challenges <= 0:
		return 0.0
	return float(group.get("reconciled", 0)) / float(challenges)


static func _average_total(group: Dictionary) -> float:
	var challenges: int = int(group.get("challenges", 0))
	if challenges <= 0:
		return 0.0
	return (
		float(
			int(group.get("generators", 0))
			+ int(group.get("transformers", 0))
			+ int(group.get("power_lines", 0))
		)
		/ float(challenges)
	)


static func _dominant_repeated_repair(group: Dictionary) -> String:
	var reconciled: int = int(group.get("reconciled", 0))
	if reconciled < 3:
		return ""
	var best_type := ""
	var best_days: int = 0
	var candidates: Array[PackedStringArray] = [
		PackedStringArray([DailyStartingStateReconciler.ADD_GENERATOR, "days_with_generators"]),
		PackedStringArray([DailyStartingStateReconciler.ADD_TRANSFORMER, "days_with_transformers"]),
		PackedStringArray([DailyStartingStateReconciler.ADD_POWER_LINE, "days_with_power_lines"]),
	]
	for candidate in candidates:
		var days: int = int(group.get(String(candidate[1]), 0))
		if days > best_days:
			best_days = days
			best_type = String(candidate[0])
	if best_days <= 0:
		return ""
	if float(best_days) / float(reconciled) + 0.0001 < REPEATED_REPAIR_SHARE:
		return ""
	return best_type


static func _append_reconciliation_highlights(lines: PackedStringArray, rows: Array) -> void:
	var overall: Dictionary = _empty_reconciliation_group()
	for row in rows:
		_accumulate_reconciliation_group(overall, row)
	var overall_avg: float = _average_total(overall)
	var by_archetype: Dictionary = _group_reconciliation_rows(rows, "archetype")
	var by_map: Dictionary = _group_reconciliation_rows(rows, "map")
	var by_pair: Dictionary = _group_reconciliation_rows(rows, "archetype_map")
	var by_colour: Dictionary = _group_reconciliation_rows(rows, "colour")
	var high_rate: PackedStringArray = PackedStringArray()
	_collect_high_recon_rate_highlights(high_rate, "archetype", by_archetype)
	_collect_high_recon_rate_highlights(high_rate, "map", by_map)
	_collect_high_recon_rate_highlights(high_rate, "archetype+map", by_pair)
	_collect_high_recon_rate_highlights(high_rate, "colour", by_colour)
	if high_rate.is_empty():
		lines.append("  No group exceeds 50% reconciliation.")
	else:
		lines.append("  More than 50% of challenges require reconciliation:")
		for line in high_rate:
			lines.append("    - %s" % line)
	var repeated: PackedStringArray = PackedStringArray()
	_collect_repeated_repair_highlights(repeated, "archetype", by_archetype)
	_collect_repeated_repair_highlights(repeated, "map", by_map)
	_collect_repeated_repair_highlights(repeated, "archetype+map", by_pair)
	_collect_repeated_repair_highlights(repeated, "colour", by_colour)
	if repeated.is_empty():
		lines.append("  No group repeats one repair type on >= 75% of reconciled challenges.")
	else:
		lines.append("  Same repair type repeatedly required:")
		for line in repeated:
			lines.append("    - %s" % line)
	var restrictive: PackedStringArray = PackedStringArray()
	for archetype_id in RESTRICTIVE_ARCHETYPE_IDS:
		if not by_archetype.has(archetype_id):
			continue
		var group: Dictionary = by_archetype[archetype_id]
		var avg: float = _average_total(group)
		var inventory: int = int(group.get("generators", 0)) + int(group.get("transformers", 0))
		var inventory_avg: float = (
			float(inventory) / float(int(group.get("challenges", 1)))
			if int(group.get("challenges", 0)) > 0
			else 0.0
		)
		if avg + 0.0001 < overall_avg * 1.25 and inventory_avg < 1.0:
			continue
		restrictive.append(
			"%s: recon %s, avg %.2f additions/challenge (global avg %.2f), extra inventory gen+xf=%d (%.2f/challenge)"
			% [
				String(group.get("label", archetype_id)),
				_percent_label(int(group.get("reconciled", 0)), int(group.get("challenges", 0))),
				avg,
				overall_avg,
				inventory,
				inventory_avg,
			]
		)
	if restrictive.is_empty():
		lines.append("  Restrictive archetypes do not receive substantial extra inventory vs the global average.")
	else:
		lines.append("  Restrictive archetypes with substantial extra inventory:")
		for line in restrictive:
			lines.append("    - %s" % line)
	var geo: PackedStringArray = PackedStringArray()
	var map_keys: Array = by_map.keys()
	map_keys.sort()
	for map_id in map_keys:
		var group: Dictionary = by_map[map_id]
		var challenges: int = int(group.get("challenges", 0))
		if challenges <= 0:
			continue
		var pl_days: int = int(group.get("days_with_power_lines", 0))
		var pl_rate: float = float(pl_days) / float(challenges)
		if pl_rate + 0.0001 < RECON_HIGHLIGHT_RATE and int(group.get("power_lines", 0)) < challenges:
			continue
		geo.append(
			"%s: %d/%d challenges (%s) received power-line repairs, %d lines total"
			% [
				String(group.get("label", map_id)),
				pl_days,
				challenges,
				_percent_label(pl_days, challenges),
				int(group.get("power_lines", 0)),
			]
		)
	if geo.is_empty():
		lines.append("  No map repeatedly requires power lines on more than 50% of its challenges.")
	else:
		lines.append("  Maps that repeatedly require power lines from authored geography:")
		for line in geo:
			lines.append("    - %s" % line)
	var colour_hits: PackedStringArray = PackedStringArray()
	var colour_keys: Array = by_colour.keys()
	colour_keys.sort()
	for colour_id in colour_keys:
		var group: Dictionary = by_colour[colour_id]
		var challenges: int = int(group.get("challenges", 0))
		if challenges <= 0:
			continue
		var supply_days: int = int(group.get("days_with_supply_tier", 0))
		var supply_tokens: int = int(group.get("generators", 0)) + int(group.get("transformers", 0))
		var supply_rate: float = float(supply_days) / float(challenges)
		if supply_rate + 0.0001 < RECON_HIGHLIGHT_RATE and supply_tokens < challenges:
			continue
		if String(colour_id) == "identity" and supply_rate + 0.0001 < 0.75:
			continue
		colour_hits.append(
			"%s: supply-tier repairs on %d/%d challenges (%s), gen=%d xf=%d"
			% [
				String(group.get("label", colour_id)),
				supply_days,
				challenges,
				_percent_label(supply_days, challenges),
				int(group.get("generators", 0)),
				int(group.get("transformers", 0)),
			]
		)
	if colour_hits.is_empty():
		lines.append("  No colour mapping repeatedly causes supply-tier repairs on more than 50% of its challenges.")
	else:
		lines.append("  Colour mappings that repeatedly cause supply-tier repairs:")
		for line in colour_hits:
			lines.append("    - %s" % line)


static func _collect_high_recon_rate_highlights(
	lines: PackedStringArray,
	kind: String,
	grouped: Dictionary,
) -> void:
	var keys: Array = grouped.keys()
	keys.sort()
	for key in keys:
		var group: Dictionary = grouped[key]
		if _recon_rate(group) <= RECON_HIGHLIGHT_RATE:
			continue
		lines.append(
			"%s %s: %s (%d/%d), avg %.2f, max %d"
			% [
				kind,
				String(group.get("label", key)),
				_percent_label(int(group.get("reconciled", 0)), int(group.get("challenges", 0))),
				int(group.get("reconciled", 0)),
				int(group.get("challenges", 0)),
				_average_total(group),
				int(group.get("max_total", 0)),
			]
		)


static func _collect_repeated_repair_highlights(
	lines: PackedStringArray,
	kind: String,
	grouped: Dictionary,
) -> void:
	var keys: Array = grouped.keys()
	keys.sort()
	for key in keys:
		var group: Dictionary = grouped[key]
		var repair := _dominant_repeated_repair(group)
		if repair.is_empty():
			continue
		var days_key := "days_with_generators"
		if repair == DailyStartingStateReconciler.ADD_TRANSFORMER:
			days_key = "days_with_transformers"
		elif repair == DailyStartingStateReconciler.ADD_POWER_LINE:
			days_key = "days_with_power_lines"
		var days: int = int(group.get(days_key, 0))
		var reconciled: int = int(group.get("reconciled", 0))
		lines.append(
			"%s %s: %s on %d/%d reconciled challenges (%s)"
			% [
				kind,
				String(group.get("label", key)),
				repair,
				days,
				reconciled,
				_percent_label(days, reconciled),
			]
		)


static func _append_top_reconciliation_challenges(
	lines: PackedStringArray,
	rows: Array,
	limit: int,
) -> void:
	var ranked: Array = rows.duplicate()
	ranked.sort_custom(func(a, b) -> bool:
		var total_a: int = int(a.get("total", 0))
		var total_b: int = int(b.get("total", 0))
		if total_a != total_b:
			return total_a > total_b
		return String(a.get("date_key", "")) < String(b.get("date_key", ""))
	)
	var shown: int = 0
	for row in ranked:
		if shown >= limit:
			break
		shown += 1
		var parts: PackedStringArray = PackedStringArray()
		for addition in row.get("additions", []):
			parts.append(_format_addition(addition))
		var detail := "(none)"
		if not parts.is_empty():
			detail = ", ".join(parts)
		lines.append(
			"  %d. %s %s/%s %s total=%d (%s)"
			% [
				shown,
				String(row.get("date_key", "")),
				String(row.get("archetype_id", "")),
				String(row.get("map_id", "")),
				String(row.get("colour_label", "")),
				int(row.get("total", 0)),
				detail,
			]
		)
	if shown == 0:
		lines.append("  (none)")
