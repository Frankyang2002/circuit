extends RefCounted
class_name DailyColourMapping

## Curated bijective remaps of packet tiers 1–5 for Daily v2.
## Yellow (6), purple (7), and unzoned (0) are never packet colours.

const EnergyTier = preload("../sim/energy/energy_tier.gd")
const MapCatalog = preload("../map/map_catalog.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")

const IDENTITY_ID := &"identity"
const STREAM_NAME := "colour"

## Named curated table. Not the 120-permutation set.
## Compatibility metadata:
## - preserve_t1_generator: remapping moves T1 away; keep a T1 generator token.
## - min_step_down / min_step_up: inventory floors after remap.
## Restricted archetypes exclude mappings that need extra infrastructure.
const _MAPPINGS: Array[Dictionary] = [
	{"id": IDENTITY_ID, "display_name": "Identity", "tiers": [1, 2, 3, 4, 5]},
	{
		"id": &"rotate_early",
		"display_name": "Early rotate",
		"tiers": [2, 3, 1, 4, 5],
		"min_step_down": 1,
	},
	{
		"id": &"swap_12",
		"display_name": "Swap green/blue",
		"tiers": [2, 1, 3, 4, 5],
		"min_step_down": 1,
	},
	{"id": &"swap_23", "display_name": "Swap blue/cyan", "tiers": [1, 3, 2, 4, 5]},
	{"id": &"swap_45", "display_name": "Swap orange/red", "tiers": [1, 2, 3, 5, 4]},
	{"id": &"rotate_late", "display_name": "Late rotate", "tiers": [1, 2, 4, 5, 3]},
	{
		"id": &"cycle",
		"display_name": "Full cycle",
		"tiers": [2, 3, 4, 5, 1],
		"min_step_down": 1,
	},
	{
		"id": &"cycle_rev",
		"display_name": "Reverse cycle",
		"tiers": [5, 1, 2, 3, 4],
		"preserve_t1_generator": true,
	},
]

## Maps whose authored colours are a progression / teaching layout.
## Missing map ids allow the full table.
const _MAP_ALLOWED: Dictionary = {
	&"colour_cycle": [IDENTITY_ID, &"rotate_early", &"swap_12", &"swap_23"],
	&"converter_ring": [IDENTITY_ID, &"rotate_early", &"swap_12"],
	&"five_demands": [IDENTITY_ID, &"swap_12", &"swap_23", &"swap_45"],
	&"river_delta": [IDENTITY_ID, &"swap_12", &"swap_45"],
	&"concentric_moats": [IDENTITY_ID, &"swap_12", &"swap_23", &"swap_45", &"rotate_early"],
	&"island_planner": [IDENTITY_ID, &"swap_12", &"swap_23", &"swap_45", &"rotate_early"],
	&"four_districts": [IDENTITY_ID, &"rotate_early", &"swap_12", &"swap_23", &"swap_45"],
	&"patchwork": [IDENTITY_ID, &"rotate_early", &"swap_12", &"swap_23", &"swap_45"],
}


static func identity_tiers() -> Array[int]:
	return [1, 2, 3, 4, 5]


static func all_mappings() -> Array[Dictionary]:
	return _MAPPINGS.duplicate()


static func mapping_by_id(mapping_id: StringName) -> Dictionary:
	for mapping in _MAPPINGS:
		if mapping.get("id", IDENTITY_ID) == mapping_id:
			return mapping
	return _MAPPINGS[0]


static func copy_tiers(raw) -> Array[int]:
	var tiers: Array[int] = identity_tiers()
	if raw is Array and raw.size() >= 5:
		for index in range(5):
			tiers[index] = int(raw[index])
	return tiers


static func is_identity(tiers: Array) -> bool:
	var identity: Array[int] = identity_tiers()
	if tiers.size() < 5:
		return true
	for index in range(5):
		if int(tiers[index]) != identity[index]:
			return false
	return true


static func is_coloured_generator_zone(zone_tier: int) -> bool:
	return EnergyTier.is_valid(zone_tier)


static func remap_packet_tier(tier: int, tiers: Array) -> int:
	if not EnergyTier.is_valid(tier):
		return tier
	if tiers.size() < 5:
		return tier
	var mapped: int = int(tiers[tier - 1])
	if not EnergyTier.is_valid(mapped):
		return tier
	return mapped


static func invert_tiers(tiers: Array) -> Array[int]:
	var inverted: Array[int] = identity_tiers()
	for source in range(1, 6):
		var mapped: int = remap_packet_tier(source, tiers)
		inverted[mapped - 1] = source
	return inverted


static func format_label(mapping_id: StringName, tiers: Array) -> String:
	var mapping: Dictionary = mapping_by_id(mapping_id)
	var name := String(mapping.get("display_name", String(mapping_id)))
	if is_identity(tiers):
		return name
	var parts: PackedStringArray = PackedStringArray()
	for source in range(1, 6):
		var mapped: int = remap_packet_tier(source, tiers)
		if mapped == source:
			continue
		parts.append(
			"%s→%s" % [EnergyTier.debug_name(source), EnergyTier.debug_name(mapped)]
		)
	if parts.is_empty():
		return name
	return "%s (%s)" % [name, " ".join(parts)]


static func mapping_needs_extra_infrastructure(mapping: Dictionary) -> bool:
	return (
		bool(mapping.get("preserve_t1_generator", false))
		or int(mapping.get("min_step_down", 0)) > 0
		or int(mapping.get("min_step_up", 0)) > 0
	)


static func allowed_ids_for(map_id: StringName, archetype: Dictionary = {}) -> Array[StringName]:
	var allowed: Array[StringName] = []
	var map_filter = _MAP_ALLOWED.get(map_id, null)
	var archetype_filter = archetype.get("colour_mapping_ids", null)
	var restricted: bool = bool(archetype.get("restricted_infrastructure", false))
	for mapping in _MAPPINGS:
		var mapping_id: StringName = mapping.get("id", IDENTITY_ID)
		if map_filter is Array and not map_filter.has(mapping_id):
			continue
		if archetype_filter is Array and not archetype_filter.has(mapping_id):
			continue
		if restricted and mapping_needs_extra_infrastructure(mapping):
			continue
		allowed.append(mapping_id)
	if allowed.is_empty():
		allowed.append(IDENTITY_ID)
	return allowed


static func pick(colour_seed: int, map_id: StringName, archetype: Dictionary = {}) -> Dictionary:
	var allowed: Array[StringName] = allowed_ids_for(map_id, archetype)
	var mapping_id: StringName = allowed[posmod(colour_seed, allowed.size())]
	var mapping: Dictionary = mapping_by_id(mapping_id)
	return {
		"id": mapping.get("id", IDENTITY_ID),
		"display_name": String(mapping.get("display_name", "Identity")),
		"tiers": copy_tiers(mapping.get("tiers", identity_tiers())),
	}


static func apply_to_map(map_def, tiers: Array) -> void:
	if map_def == null:
		return
	if not is_identity(tiers):
		for zone in map_def.tier_zone_cells:
			if zone == null:
				continue
			zone.tier = remap_packet_tier(int(zone.tier), tiers)
	if map_def.has_method("rebuild_zone_index"):
		map_def.rebuild_zone_index()


static func map_for_challenge(challenge):
	if challenge == null:
		return null
	var entry = MapCatalog.get_entry(challenge.map_id)
	if entry == null or entry.map_definition == null:
		return null
	var map = entry.map_definition.duplicate_map()
	apply_to_map(map, copy_tiers(challenge.colour_map))
	return map


static func apply_to_entities(entities: Array, map_def, tiers: Array) -> void:
	if entities.is_empty():
		return
	for entity in entities:
		if entity == null:
			continue
		match int(entity.entity_type):
			StartingEntityPlacementScript.EntityType.GENERATOR:
				if bool(entity.is_universal):
					continue
				entity.tier = remap_packet_tier(int(entity.tier), tiers)
			StartingEntityPlacementScript.EntityType.SINK:
				_align_sink_to_zone(entity, map_def)
			_:
				pass


static func apply_to_inventory(config, tiers: Array) -> void:
	if config == null or is_identity(tiers):
		return
	var remapped: Array[int] = remap_token_counts(
		[
			int(config.starting_generator_tokens_t1),
			int(config.starting_generator_tokens_t2),
			int(config.starting_generator_tokens_t3),
			int(config.starting_generator_tokens_t4),
			int(config.starting_generator_tokens_t5),
		],
		tiers,
	)
	config.starting_generator_tokens_t1 = remapped[0]
	config.starting_generator_tokens_t2 = remapped[1]
	config.starting_generator_tokens_t3 = remapped[2]
	config.starting_generator_tokens_t4 = remapped[3]
	config.starting_generator_tokens_t5 = remapped[4]


static func apply_declared_inventory_requirements(config, mapping_id: StringName) -> void:
	if config == null:
		return
	var mapping: Dictionary = mapping_by_id(mapping_id)
	if bool(mapping.get("preserve_t1_generator", false)):
		config.starting_generator_tokens_t1 = maxi(int(config.starting_generator_tokens_t1), 1)
	var min_step_down: int = int(mapping.get("min_step_down", 0))
	if min_step_down > 0:
		config.starting_step_down_transformer_tokens = maxi(
			int(config.starting_step_down_transformer_tokens),
			min_step_down,
		)
	var min_step_up: int = int(mapping.get("min_step_up", 0))
	if min_step_up > 0:
		config.starting_step_up_transformer_tokens = maxi(
			int(config.starting_step_up_transformer_tokens),
			min_step_up,
		)


static func remap_token_counts(counts: Array, tiers: Array) -> Array[int]:
	var remapped: Array[int] = [0, 0, 0, 0, 0]
	for source in range(5):
		var amount: int = int(counts[source]) if source < counts.size() else 0
		if amount < 0:
			amount = 0
		var mapped: int = remap_packet_tier(source + 1, tiers)
		remapped[mapped - 1] += amount
	return remapped


static func _align_sink_to_zone(entity, map_def) -> void:
	if map_def == null or not map_def.has_method("get_zone_tier_at"):
		return
	var zone_tier: int = int(map_def.get_zone_tier_at(Vector2i(int(entity.cell_x), int(entity.cell_y))))
	if is_coloured_generator_zone(zone_tier):
		entity.tier = zone_tier
