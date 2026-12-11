extends RefCounted
class_name FreePlaySettings

const RunModifier = preload("run_modifier.gd")

enum DemandPreset {
	RELAXED,
	NORMAL,
	FAST,
}

enum ResourcePreset {
	SCARCE,
	NORMAL,
	GENEROUS,
}

enum LivesMode {
	ONE = 1,
	THREE = 3,
	FIVE = 5,
	UNLIMITED = 9999,
}

enum GridMode {
	PROGRESSIVE,
	FULLY_OPEN,
}

enum QuickPreset {
	STANDARD,
	RELAXED,
	CHAOS,
	CUSTOM,
}

var map_id: StringName = &"small_open"
var demand_preset: int = DemandPreset.NORMAL
var resource_preset: int = ResourcePreset.NORMAL
var lives_mode: int = LivesMode.FIVE
var grid_mode: int = GridMode.PROGRESSIVE
var modifiers: Array[int] = []


static func standard_defaults() -> FreePlaySettings:
	return FreePlaySettings.new()


func duplicate_settings() -> FreePlaySettings:
	var copy := FreePlaySettings.new()
	copy.map_id = map_id
	copy.demand_preset = demand_preset
	copy.resource_preset = resource_preset
	copy.lives_mode = lives_mode
	copy.grid_mode = grid_mode
	copy.modifiers = modifiers.duplicate()
	return copy


func reset_to_standard() -> void:
	demand_preset = DemandPreset.NORMAL
	resource_preset = ResourcePreset.NORMAL
	lives_mode = LivesMode.FIVE
	grid_mode = GridMode.PROGRESSIVE
	modifiers.clear()


func apply_quick_preset(preset: int) -> void:
	match preset:
		QuickPreset.STANDARD:
			reset_to_standard()
		QuickPreset.RELAXED:
			reset_to_standard()
			demand_preset = DemandPreset.RELAXED
			resource_preset = ResourcePreset.GENEROUS
			lives_mode = LivesMode.FIVE
		QuickPreset.CHAOS:
			reset_to_standard()
			demand_preset = DemandPreset.FAST
			resource_preset = ResourcePreset.SCARCE
			lives_mode = LivesMode.THREE
			modifiers.clear()
		_:
			pass


func detect_quick_preset() -> int:
	if demand_preset == DemandPreset.NORMAL \
		and resource_preset == ResourcePreset.NORMAL \
		and lives_mode == LivesMode.FIVE \
		and grid_mode == GridMode.PROGRESSIVE \
		and modifiers.is_empty():
		return QuickPreset.STANDARD
	if demand_preset == DemandPreset.RELAXED \
		and resource_preset == ResourcePreset.GENEROUS \
		and lives_mode == LivesMode.FIVE \
		and grid_mode == GridMode.PROGRESSIVE \
		and modifiers.is_empty():
		return QuickPreset.RELAXED
	if demand_preset == DemandPreset.FAST \
		and resource_preset == ResourcePreset.SCARCE \
		and lives_mode == LivesMode.THREE \
		and grid_mode == GridMode.PROGRESSIVE \
		and modifiers.is_empty():
		return QuickPreset.CHAOS
	return QuickPreset.CUSTOM


static func demand_label(preset: int) -> String:
	match preset:
		DemandPreset.RELAXED:
			return "Relaxed"
		DemandPreset.FAST:
			return "Fast"
		_:
			return "Normal"


static func resource_label(preset: int) -> String:
	match preset:
		ResourcePreset.SCARCE:
			return "Scarce"
		ResourcePreset.GENEROUS:
			return "Generous"
		_:
			return "Normal"


static func lives_label(mode: int) -> String:
	if mode == LivesMode.UNLIMITED:
		return "Unlimited"
	return str(mode)


static func grid_label(mode: int) -> String:
	match mode:
		GridMode.FULLY_OPEN:
			return "Fully Open"
		_:
			return "Progressive"


static func quick_preset_label(preset: int) -> String:
	match preset:
		QuickPreset.STANDARD:
			return "Standard"
		QuickPreset.RELAXED:
			return "Relaxed"
		QuickPreset.CHAOS:
			return "Chaos"
		_:
			return "Custom"


func cycle_demand(step: int) -> void:
	demand_preset = _cycle_enum(demand_preset, DemandPreset.RELAXED, DemandPreset.FAST, step)


func cycle_resource(step: int) -> void:
	resource_preset = _cycle_enum(resource_preset, ResourcePreset.SCARCE, ResourcePreset.GENEROUS, step)


func cycle_lives(step: int) -> void:
	var options: Array[int] = [LivesMode.ONE, LivesMode.THREE, LivesMode.FIVE, LivesMode.UNLIMITED]
	var index: int = options.find(lives_mode)
	if index < 0:
		index = 0
	index = posmod(index + step, options.size())
	lives_mode = options[index]


func cycle_grid(step: int) -> void:
	grid_mode = GridMode.PROGRESSIVE if grid_mode == GridMode.FULLY_OPEN else GridMode.FULLY_OPEN


func toggle_modifier(modifier_type: int) -> void:
	if not RunModifier.is_selectable(modifier_type):
		return
	if modifiers.has(modifier_type):
		modifiers.erase(modifier_type)
	else:
		modifiers.append(modifier_type)


func has_modifier(modifier_type: int) -> bool:
	return modifiers.has(modifier_type)


func is_unlimited_lives() -> bool:
	return lives_mode == LivesMode.UNLIMITED


func to_dictionary() -> Dictionary:
	return {
		"map_id": String(map_id),
		"demand_preset": demand_preset,
		"resource_preset": resource_preset,
		"lives_mode": lives_mode,
		"grid_mode": grid_mode,
		"modifiers": modifiers.duplicate(),
		"quick_preset": detect_quick_preset(),
	}


static func _cycle_enum(current: int, min_value: int, max_value: int, step: int) -> int:
	var next: int = current + step
	if next < min_value:
		return max_value
	if next > max_value:
		return min_value
	return next
