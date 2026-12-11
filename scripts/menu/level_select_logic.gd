extends RefCounted
class_name LevelSelectLogic

const BuildConfigScript = preload("../build/build_config.gd")
const LevelPresets = preload("../level/level_presets.gd")
const LevelDefinitionScript = preload("../level/level_definition.gd")
const EnergyTier = preload("../sim/energy/energy_tier.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")


static func get_playable_levels() -> Array[LevelDefinition]:
	var levels: Array[LevelDefinition] = []
	for level in LevelPresets.get_all_levels():
		if level == null or not level.is_playable:
			continue
		if not BuildConfigScript.allows_campaign_level_number(level.level_number):
			continue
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
	if manager != null and manager.has_method("get_level_display_stars"):
		return int(manager.get_level_display_stars(level_id))
	if manager != null and manager.has_method("get_level_best_stars"):
		return manager.get_level_best_stars(level_id)
	return 0


## When total_capacitors >= 0, evaluates the consumer table (ignores DEV unlock-all).
## Chapter 1 is always unlocked. Later chapters use centralized capacitor thresholds.
static func is_chapter_unlocked(chapter_number: int, total_capacitors: int = -1) -> bool:
	if chapter_number <= 1:
		return true
	if total_capacitors < 0:
		if BuildConfigScript.unlocks_all_chapters():
			return true
		total_capacitors = _menu_total_capacitors()
	return BuildConfigScript.is_chapter_unlocked_by_capacitors(chapter_number, total_capacitors)


static func chapter_capacitor_requirement(chapter_number: int) -> int:
	return BuildConfigScript.chapter_capacitor_requirement(chapter_number)


static func is_campaign_level_unlocked(level_id: StringName) -> bool:
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("is_level_unlocked"):
		return bool(manager.is_level_unlocked(level_id))
	var level: LevelDefinition = LevelPresets.get_by_id(level_id)
	if level == null:
		return false
	if not BuildConfigScript.allows_campaign_level_number(level.level_number):
		return false
	if BuildConfigScript.unlocks_all_campaign_levels():
		return true
	if BuildConfigScript.is_demo():
		return true
	if level.unlocked_by_default:
		return true
	var chapter: int = get_chapter_number(level.level_number)
	return is_chapter_unlocked(chapter, _menu_total_capacitors())


static func _menu_total_capacitors() -> int:
	var manager := _menu_scene_manager()
	if manager != null and manager.has_method("get_total_capacitors"):
		return int(manager.get_total_capacitors())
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
	var next_number: int = current.level_number + 1
	var next := LevelPresets.get_playable_level_by_number(next_number)
	while next != null:
		if BuildConfigScript.allows_campaign_level_number(next.level_number):
			return next
		next_number += 1
		next = LevelPresets.get_playable_level_by_number(next_number)
	return null


static func has_next_playable_level(from_level_id: StringName) -> bool:
	return get_next_playable_level(from_level_id) != null


static func format_best_score(has_record: bool, best_score: int) -> String:
	if not has_record:
		return "—"
	return str(best_score)


static func format_high_score_label(has_record: bool, best_score: int) -> String:
	return "Score %s" % format_best_score(has_record, best_score)


static func get_chapter_count() -> int:
	return 5


static func get_chapter_number(level_number: int) -> int:
	if level_number <= 3:
		return 1
	if level_number <= 6:
		return 2
	if level_number <= 9:
		return 3
	if level_number <= 12:
		return 4
	return 5


static func get_chapter_level_range(chapter_number: int) -> Vector2i:
	match chapter_number:
		1:
			return Vector2i(1, 3)
		2:
			return Vector2i(4, 6)
		3:
			return Vector2i(7, 9)
		4:
			return Vector2i(10, 12)
		_:
			return Vector2i(13, 15)


static func get_chapter_title(chapter_number: int) -> String:
	match chapter_number:
		1:
			return "Basic Networks"
		2:
			return "Rivers and Power Lines"
		3:
			return "Zoning"
		4:
			return "Transformers"
		_:
			return "Challenge"


static func get_chapter_colour(chapter_number: int) -> Color:
	const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")
	match chapter_number:
		1:
			return GlobalColoursScript.TIER_FILL.get(1, Color.WHITE)
		2:
			return GlobalColoursScript.TIER_FILL.get(2, Color.WHITE)
		3:
			return GlobalColoursScript.TIER_FILL.get(3, Color.WHITE)
		4:
			return GlobalColoursScript.TIER_FILL.get(4, Color.WHITE)
		_:
			return GlobalColoursScript.TIER_FILL.get(5, Color.WHITE)


static func get_chapter_colour_for_level(level_number: int) -> Color:
	return get_chapter_colour(get_chapter_number(level_number))


const TRANSITION_POWER_Y_RATIO := 0.42


static func get_transition_power_y(viewport_height: float) -> float:
	return viewport_height * TRANSITION_POWER_Y_RATIO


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
		parts.append(
			"%d %s generator token(s)"
			% [level.starting_generator_tokens_t1, EnergyTier.debug_name(1)]
		)
	if level.starting_generator_tokens_t2 > 0:
		parts.append(
			"%d %s generator token(s)"
			% [level.starting_generator_tokens_t2, EnergyTier.debug_name(2)]
		)
	if level.starting_generator_tokens_t3 > 0:
		parts.append(
			"%d %s generator token(s)"
			% [level.starting_generator_tokens_t3, EnergyTier.debug_name(3)]
		)
	if level.starting_universal_generator_tokens > 0:
		parts.append("%d universal generator token(s)" % level.starting_universal_generator_tokens)
	return ", ".join(parts)
