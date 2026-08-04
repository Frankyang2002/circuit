extends RefCounted
class_name LevelSelectLogic

const LevelRegistry = preload("../level/level_registry.gd")
const LevelPresets = preload("../level/level_presets.gd")
const LevelDefinitionScript = preload("../level/level_definition.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")


static func get_playable_levels() -> Array[LevelDefinition]:
	var levels: Array[LevelDefinition] = []
	for level in LevelRegistry.get_all_levels():
		if level != null and level.is_playable:
			levels.append(level)
	return levels


static var _last_selected_level_id: StringName = &"first_connection"


static func _menu_scene_manager() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("SceneManager")


static func get_last_selected_level_id() -> StringName:
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("get_last_campaign_level_id"):
		return manager.get_last_campaign_level_id()
	return _last_selected_level_id


static func set_last_selected_level_id(level_id: StringName) -> void:
	if level_id != &"":
		_last_selected_level_id = level_id
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("set_last_campaign_level_id"):
		manager.set_last_campaign_level_id(level_id)


static func menu_has_record(level_id: StringName) -> bool:
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("has_level_record"):
		return manager.has_level_record(level_id)
	return false


static func menu_best_score(level_id: StringName) -> int:
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("get_level_best_score"):
		return manager.get_level_best_score(level_id)
	return 0


static func menu_best_stars(level_id: StringName) -> int:
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("get_level_best_stars"):
		return manager.get_level_best_stars(level_id)
	return 0


static func wrap_index(index: int, count: int) -> int:
	if count <= 0:
		return 0
	return ((index % count) + count) % count


static func index_for_level_id(levels: Array, level_id: StringName) -> int:
	for index in range(levels.size()):
		var level: LevelDefinition = levels[index]
		if level != null and level.level_id == level_id:
			return index
	return -1


static func initial_selection_index(levels: Array, preferred_id: StringName) -> int:
	if levels.is_empty():
		return 0
	if preferred_id != &"":
		var preferred_index: int = index_for_level_id(levels, preferred_id)
		if preferred_index >= 0:
			return preferred_index
	return 0


static func get_next_playable_level(from_level_id: StringName) -> LevelDefinition:
	var current := LevelPresets.get_by_id(from_level_id)
	if current == null:
		return null
	return LevelPresets.get_playable_level_by_number(current.level_number + 1)


static func has_next_playable_level(from_level_id: StringName) -> bool:
	return get_next_playable_level(from_level_id) != null


static func format_best_score(has_record: bool, best_score: int) -> String:
	if not has_record:
		return "—"
	return str(best_score)


static func clamp_star_count(stars: int) -> int:
	return clampi(stars, 0, 3)


static func format_stars(stars: int) -> String:
	var filled: int = clamp_star_count(stars)
	var text := ""
	for index in range(3):
		text += "★" if index < filled else "☆"
	return text


static func active_tier_labels(level: LevelDefinition) -> String:
	if level == null:
		return ""
	var tiers: Dictionary = {}
	for entity in level.starting_entities:
		if entity == null:
			continue
		if entity.entity_type == StartingEntityPlacementScript.EntityType.SINK:
			tiers[entity.tier] = true
		elif entity.entity_type == StartingEntityPlacementScript.EntityType.GENERATOR and not entity.is_universal:
			tiers[entity.tier] = true
	if level.phases.size() > 0 and level.phases[0] != null:
		var phase = level.phases[0]
		if phase.tier_1_weight > 0.0:
			tiers[1] = true
		if phase.tier_2_weight > 0.0:
			tiers[2] = true
		if phase.tier_3_weight > 0.0:
			tiers[3] = true
		if phase.tier_4_weight > 0.0:
			tiers[4] = true
		if phase.tier_5_weight > 0.0:
			tiers[5] = true
	for token_tier in range(1, 6):
		var token_count: int = int(level.get("starting_generator_tokens_t%d" % token_tier))
		if token_count > 0:
			tiers[token_tier] = true
	var labels: Array[String] = []
	for tier in tiers.keys():
		labels.append(EnergyTier.debug_name(int(tier)))
	labels.sort()
	return ", ".join(labels)


static func starting_tools_label(level: LevelDefinition) -> String:
	if level == null:
		return ""
	var parts: Array[String] = []
	parts.append("%d standard wires" % level.starting_wire_count)
	if level.starting_power_line_count > 0:
		parts.append("%d power lines" % level.starting_power_line_count)
	if level.starting_generator_tokens_t1 > 0:
		parts.append("%d green generator token(s)" % level.starting_generator_tokens_t1)
	if level.starting_generator_tokens_t2 > 0:
		parts.append("%d blue generator token(s)" % level.starting_generator_tokens_t2)
	if level.starting_generator_tokens_t3 > 0:
		parts.append("%d cyan generator token(s)" % level.starting_generator_tokens_t3)
	if level.starting_universal_generator_tokens > 0:
		parts.append("%d universal generator token(s)" % level.starting_universal_generator_tokens)
	return ", ".join(parts)
