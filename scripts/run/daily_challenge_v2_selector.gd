extends RefCounted
class_name DailyChallengeV2Selector

## Deterministic v2 candidate orderings. Does not consume gameplay RNG streams.

const DailyMapVariantsScript = preload("daily_map_variants.gd")
const MapCatalog = preload("../map/map_catalog.gd")

const ARCHETYPE_RECENT_DAYS := 2
const MAP_RECENT_DAYS := 3
const MAP_VARIANT_RECENT_DAYS := 14
const CONFIG_RECENT_DAYS := 30
const BAG_LENGTH := 8


static func shuffled(items: Array, seed_value: int) -> Array:
	var copy: Array = items.duplicate()
	if copy.size() <= 1:
		return copy
	var state: int = maxi(1, seed_value)
	for index in range(copy.size() - 1, 0, -1):
		state = (state * 1103515245 + 12345) & 0x7fffffff
		var swap_index: int = posmod(state, index + 1)
		var tmp = copy[index]
		copy[index] = copy[swap_index]
		copy[swap_index] = tmp
	return copy


static func rotated(items: Array, start_index: int) -> Array:
	var copy: Array = []
	if items.is_empty():
		return copy
	var start: int = posmod(start_index, items.size())
	for offset in range(items.size()):
		copy.append(items[posmod(start + offset, items.size())])
	return copy


static func compatible_map_ids(archetype: Dictionary) -> Array[StringName]:
	var candidates: Array[StringName] = []
	var raw_ids = archetype.get("map_ids", [])
	var refuses: bool = bool(archetype.get("restricted_infrastructure", false))
	var max_power_lines: int = _range_max(archetype.get("power_lines", [0]))
	if raw_ids is Array:
		for map_id in raw_ids:
			var typed_id: StringName = map_id
			if not DailyMapVariantsScript.has_variants(typed_id):
				continue
			if MapCatalog.get_entry(typed_id) == null:
				continue
			if refuses and not DailyMapVariantsScript.has_variant_within_power_line_budget(
				typed_id,
				max_power_lines,
			):
				continue
			candidates.append(typed_id)
	return candidates


static func archetype_candidates(
	archetypes: Array,
	bag_seed: int,
	slot: int,
	used_in_block: Array,
	recent_ids: Array,
) -> Array:
	var bag: Array = shuffled(archetypes, bag_seed)
	var rotated_bag: Array = rotated(bag, slot)
	var unused: Array = []
	for archetype in rotated_bag:
		if archetype == null:
			continue
		var archetype_id: StringName = archetype.get("id", &"")
		if used_in_block.has(archetype_id):
			continue
		unused.append(archetype)
	if unused.is_empty():
		unused = rotated_bag
	var valid: Array = []
	for archetype in unused:
		var archetype_id: StringName = archetype.get("id", &"")
		if recent_ids.has(archetype_id):
			continue
		valid.append(archetype)
	return valid if not valid.is_empty() else unused


static func map_candidates(
	map_ids: Array[StringName],
	map_seed: int,
	last_used: Dictionary,
	recent_ids: Array,
) -> Array[StringName]:
	var ordered: Array[StringName] = _lru_order(map_ids, map_seed, last_used)
	var valid: Array[StringName] = []
	for map_id in ordered:
		if recent_ids.has(map_id):
			continue
		valid.append(map_id)
	return valid if not valid.is_empty() else ordered


static func variant_candidates(
	variants: Array,
	variant_seed: int,
	last_used: Dictionary,
	recent_keys: Array,
	map_id: StringName,
) -> Array:
	var ids: Array = []
	for variant in variants:
		if variant != null:
			ids.append(variant)
	var ordered: Array = _lru_order_variants(ids, variant_seed, last_used, map_id)
	var valid: Array = []
	for variant in ordered:
		var key := _map_variant_key(map_id, variant.variant_id)
		if recent_keys.has(key):
			continue
		valid.append(variant)
	return valid if not valid.is_empty() else ordered


static func recent_ids(history: Array, field: String, window_days: int) -> Array:
	var ids: Array = []
	var start: int = maxi(0, history.size() - maxi(0, window_days))
	for index in range(start, history.size()):
		var value = _history_field(history[index], field)
		if value == null:
			continue
		ids.append(value)
	return ids


static func recent_map_variant_keys(history: Array, window_days: int) -> Array:
	var keys: Array = []
	var start: int = maxi(0, history.size() - maxi(0, window_days))
	for index in range(start, history.size()):
		var challenge = history[index]
		if challenge == null:
			continue
		keys.append(_map_variant_key(challenge.map_id, challenge.map_variant_id))
	return keys


static func last_used_indices(history: Array, field: String) -> Dictionary:
	var last_used: Dictionary = {}
	for index in range(history.size()):
		var value = _history_field(history[index], field)
		if value == null:
			continue
		last_used[value] = index
	return last_used


static func last_used_map_variant_indices(history: Array) -> Dictionary:
	var last_used: Dictionary = {}
	for index in range(history.size()):
		var challenge = history[index]
		if challenge == null:
			continue
		last_used[_map_variant_key(challenge.map_id, challenge.map_variant_id)] = index
	return last_used


static func used_archetype_ids_in_block(history: Array, slot: int) -> Array:
	var used: Array = []
	var count: int = mini(slot, history.size())
	var start: int = history.size() - count
	for index in range(start, history.size()):
		var challenge = history[index]
		if challenge == null:
			continue
		used.append(challenge.archetype_id)
	return used


static func _map_variant_key(map_id: StringName, variant_id: StringName) -> String:
	return "%s/%s" % [String(map_id), String(variant_id)]


static func _range_max(values) -> int:
	var highest: int = 0
	if values is Array:
		for value in values:
			highest = maxi(highest, int(value))
	return highest


static func _history_field(challenge, field: String):
	if challenge == null:
		return null
	match field:
		"archetype_id":
			return challenge.archetype_id
		"map_id":
			return challenge.map_id
		"map_variant_id":
			return challenge.map_variant_id
		_:
			return null


static func _lru_order(
	map_ids: Array[StringName],
	map_seed: int,
	last_used: Dictionary,
) -> Array[StringName]:
	var tie_order: Array = shuffled(map_ids, map_seed)
	var rank: Dictionary = {}
	for index in range(tie_order.size()):
		rank[tie_order[index]] = index
	var decorated: Array = []
	for map_id in map_ids:
		decorated.append({
			"id": map_id,
			"last": int(last_used.get(map_id, -100000)),
			"rank": int(rank.get(map_id, 0)),
		})
	decorated.sort_custom(func(a, b) -> bool:
		if int(a["last"]) != int(b["last"]):
			return int(a["last"]) < int(b["last"])
		return int(a["rank"]) < int(b["rank"])
	)
	var ordered: Array[StringName] = []
	for entry in decorated:
		ordered.append(entry["id"])
	return ordered


static func _lru_order_variants(
	variants: Array,
	variant_seed: int,
	last_used: Dictionary,
	map_id: StringName,
) -> Array:
	var tie_order: Array = shuffled(variants, variant_seed)
	var rank: Dictionary = {}
	for index in range(tie_order.size()):
		if tie_order[index] == null:
			continue
		rank[tie_order[index].variant_id] = index
	var decorated: Array = []
	for variant in variants:
		if variant == null:
			continue
		var key := _map_variant_key(map_id, variant.variant_id)
		decorated.append({
			"variant": variant,
			"last": int(last_used.get(key, -100000)),
			"rank": int(rank.get(variant.variant_id, 0)),
		})
	decorated.sort_custom(func(a, b) -> bool:
		if int(a["last"]) != int(b["last"]):
			return int(a["last"]) < int(b["last"])
		return int(a["rank"]) < int(b["rank"])
	)
	var ordered: Array = []
	for entry in decorated:
		ordered.append(entry["variant"])
	return ordered
