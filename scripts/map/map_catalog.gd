extends RefCounted
class_name MapCatalog

## Shared catalogue of map identity and metadata for Campaign, Free Play, and Daily.
## Geometry stays in MapPresets. This catalog owns map IDs, display names, Free Play
## availability, preview entities, and wraps a map into FreePlayMapConfig for a run.

const MapCatalogEntryScript = preload("map_catalog_entry.gd")
const LevelPresets = preload("../level/level_presets.gd")
const MapPresets = preload("map_presets.gd")
const StartingEntityPlacementScript = preload("starting_entity_placement.gd")
const FreePlayMapConfigScript = preload("../run/free_play_map_config.gd")

static var _entries_by_id: Dictionary = {}
static var _order: Array[StringName] = []
static var _ready: bool = false


static func reset() -> void:
	_entries_by_id.clear()
	_order.clear()
	_ready = false


static func ensure_built() -> void:
	if _ready:
		return
	_ready = true
	_register_campaign_maps()
	_register_free_play_only_defaults()


static func register_map(
	map_definition,
	source: int = MapCatalogEntryScript.Source.FREE_PLAY_ONLY,
	available_in_free_play: bool = true,
	display_name: String = "",
	preview_entities: Array = [],
	campaign_level_id: StringName = &"",
	campaign_level_number: int = 0,
	replace_existing: bool = false,
):
	ensure_built()
	if map_definition == null or map_definition.map_id == &"":
		return null
	var map_id: StringName = map_definition.map_id
	if _entries_by_id.has(map_id) and not replace_existing:
		var existing = _entries_by_id[map_id]
		if available_in_free_play and not existing.available_in_free_play:
			existing.available_in_free_play = true
		return existing
	var entry = MapCatalogEntryScript.new()
	entry.map_id = map_id
	entry.map_definition = map_definition
	entry.source = source
	entry.available_in_free_play = available_in_free_play
	entry.display_name = display_name if not display_name.is_empty() else map_definition.display_name
	entry.campaign_level_id = campaign_level_id
	entry.campaign_level_number = campaign_level_number
	entry.preview_entities = _copy_entities(preview_entities)
	if not _entries_by_id.has(map_id):
		_order.append(map_id)
	_entries_by_id[map_id] = entry
	return entry


## Convenience for future Daily Challenge maps.
static func register_daily_map(
	map_definition,
	available_in_free_play: bool = false,
	display_name: String = "",
):
	return register_map(
		map_definition,
		MapCatalogEntryScript.Source.DAILY,
		available_in_free_play,
		display_name,
		[],
		&"",
		0,
		true,
	)


static func get_entry(map_id: StringName):
	ensure_built()
	return _entries_by_id.get(map_id, null)


static func get_all_entries() -> Array:
	ensure_built()
	var result: Array = []
	for map_id in _order:
		var entry = _entries_by_id.get(map_id, null)
		if entry != null:
			result.append(entry)
	return result


## Free Play pool: catalogue maps marked available_in_free_play (existence filter only).
static func get_free_play_entries() -> Array:
	ensure_built()
	var result: Array = []
	for map_id in _order:
		var entry = _entries_by_id.get(map_id, null)
		if entry == null or not entry.available_in_free_play:
			continue
		result.append(entry)
	return result


## Free Play run wrapper. Null if the map is missing or not in the Free Play pool.
static func free_play_map_config(map_id: StringName) -> FreePlayMapConfig:
	var entry = get_entry(map_id)
	if entry == null or not entry.available_in_free_play:
		return null
	return config_from_entry(entry)


## Any catalog map (Daily, catalog-only). Does not require Free Play availability.
static func config_from_entry(entry) -> FreePlayMapConfig:
	if entry == null or entry.map_definition == null:
		return null
	var config := FreePlayMapConfigScript.new()
	config.map_id = entry.map_id
	config.display_name = entry.get_display_name()
	config.map_definition = entry.map_definition
	config.starting_entities = default_free_play_starting_entities()
	return config


static func default_free_play_starting_entities() -> Array[StartingEntityPlacement]:
	var sink_a := StartingEntityPlacementScript.new()
	sink_a.entity_type = StartingEntityPlacementScript.EntityType.SINK
	sink_a.tier = 1
	sink_a.cell_x = -3
	sink_a.cell_y = 0
	sink_a.initial_request_deadline = 35.0
	var sink_b := StartingEntityPlacementScript.new()
	sink_b.entity_type = StartingEntityPlacementScript.EntityType.SINK
	sink_b.tier = 1
	sink_b.cell_x = 3
	sink_b.cell_y = 0
	sink_b.initial_request_deadline = 35.0
	var entities: Array[StartingEntityPlacement] = [sink_a, sink_b]
	return entities


static func is_entry_unlocked(entry, scene_manager: Object = null) -> bool:
	if entry == null:
		return false
	if not entry.available_in_free_play:
		return false
	match int(entry.source):
		MapCatalogEntryScript.Source.FREE_PLAY_ONLY:
			return true
		MapCatalogEntryScript.Source.DAILY:
			return true
		_:
			if entry.campaign_level_id == &"":
				return true
			if scene_manager != null and scene_manager.has_method("is_level_unlocked"):
				return bool(scene_manager.call("is_level_unlocked", entry.campaign_level_id))
			return true


static func _register_campaign_maps() -> void:
	for level in LevelPresets.get_all_levels():
		if level == null or not level.is_playable:
			continue
		if level.map_definition == null or level.map_definition.map_id == &"":
			continue
		var map_id: StringName = level.map_definition.map_id
		if _entries_by_id.has(map_id):
			continue
		var entry = MapCatalogEntryScript.new()
		entry.map_id = map_id
		entry.map_definition = level.map_definition
		entry.display_name = level.map_definition.display_name
		entry.source = MapCatalogEntryScript.Source.CAMPAIGN
		entry.available_in_free_play = true
		entry.campaign_level_id = level.level_id
		entry.campaign_level_number = level.level_number
		entry.preview_entities = _copy_entities(level.starting_entities)
		_entries_by_id[map_id] = entry
		_order.append(map_id)


static func _register_free_play_only_defaults() -> void:
	## Preserve legacy Free Play IDs / geographies not used as campaign levels.
	_register_preset_if_missing(
		MapPresets.shared_load(),
		MapCatalogEntryScript.Source.FREE_PLAY_ONLY,
	)
	_register_preset_if_missing(
		MapPresets.river_divide(),
		MapCatalogEntryScript.Source.FREE_PLAY_ONLY,
	)
	_register_preset_if_missing(
		MapPresets.patchwork(),
		MapCatalogEntryScript.Source.FREE_PLAY_ONLY,
	)


static func _register_preset_if_missing(map_def, source: int) -> void:
	if map_def == null or map_def.map_id == &"":
		return
	if _entries_by_id.has(map_def.map_id):
		return
	var entry = MapCatalogEntryScript.new()
	entry.map_id = map_def.map_id
	entry.map_definition = map_def
	entry.display_name = map_def.display_name
	entry.source = source
	entry.available_in_free_play = true
	_entries_by_id[map_def.map_id] = entry
	_order.append(map_def.map_id)


static func _copy_entities(entities: Array) -> Array:
	var copies: Array = []
	for entity in entities:
		if entity == null:
			continue
		var entity_copy = StartingEntityPlacementScript.new()
		entity_copy.entity_type = entity.entity_type
		entity_copy.tier = entity.tier
		entity_copy.cell_x = entity.cell_x
		entity_copy.cell_y = entity.cell_y
		entity_copy.cell_layer = entity.cell_layer
		entity_copy.is_universal = entity.is_universal
		entity_copy.initial_powered_duration = entity.initial_powered_duration
		entity_copy.initial_request_deadline = entity.initial_request_deadline
		entity_copy.initial_demand_delay = entity.initial_demand_delay
		entity_copy.transformer_direction = entity.transformer_direction
		entity_copy.is_fixed_infrastructure = entity.is_fixed_infrastructure
		copies.append(entity_copy)
	return copies
