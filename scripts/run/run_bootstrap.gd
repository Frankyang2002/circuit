extends RefCounted
class_name RunBootstrap

enum Mode {
	CAMPAIGN,
	FREE_PLAY,
}

const LevelDefinitionScript = preload("res://scripts/level/level_definition.gd")
const MapDefinitionScript = preload("res://scripts/map/map_definition.gd")
const LevelRunBuilder = preload("res://scripts/level/level_run_builder.gd")
const LevelValidator = preload("res://scripts/level/level_validator.gd")
const RunConfig = preload("res://scripts/run/run_config.gd")
const LevelPhaseDefinitionScript = preload("res://scripts/level/level_phase_definition.gd")

var mode: Mode = Mode.CAMPAIGN
var level_definition: LevelDefinition = null
var map_definition: MapDefinition = null
## Immutable authored map bounds; runtime expansion must never mutate this copy.
var authored_map_definition: MapDefinition = null
var run_config: RunConfig = null
var authored_run_seed: int = 0
var validation_ok: bool = false
var validation_error: String = ""
var current_phase_index: int = 0
var allowed_upgrade_ids: Array[StringName] = []
var active_zone_ids: Array[StringName] = []


static func from_level(level: LevelDefinition) -> RunBootstrap:
	var bootstrap := RunBootstrap.new()
	bootstrap.mode = Mode.CAMPAIGN
	bootstrap.level_definition = level
	if level == null:
		bootstrap.validation_error = "level_is_null"
		return bootstrap
	if level.map_definition != null:
		bootstrap.authored_map_definition = level.map_definition.duplicate_map()
		bootstrap.map_definition = bootstrap.authored_map_definition
	var validation: Dictionary = LevelValidator.validate(level)
	if not validation.get("ok", false):
		bootstrap.validation_error = String(validation.get("reason", "invalid_level"))
		return bootstrap
	bootstrap.run_config = LevelRunBuilder.build_run_config(level)
	bootstrap.authored_run_seed = bootstrap.run_config.run_seed
	bootstrap.validation_ok = true
	bootstrap.apply_phase(0)
	return bootstrap


static func from_free_play(map_def: MapDefinition) -> RunBootstrap:
	var bootstrap := RunBootstrap.new()
	bootstrap.mode = Mode.FREE_PLAY
	if map_def != null:
		bootstrap.authored_map_definition = map_def.duplicate_map()
		bootstrap.map_definition = bootstrap.authored_map_definition
	if map_def == null:
		bootstrap.validation_error = "map_is_null"
		return bootstrap
	bootstrap.run_config = LevelRunBuilder.build_free_play_config(map_def)
	bootstrap.authored_run_seed = bootstrap.run_config.run_seed
	bootstrap.validation_ok = true
	bootstrap.allowed_upgrade_ids.clear()
	bootstrap.active_zone_ids.clear()
	return bootstrap


func apply_phase(phase_index: int) -> void:
	var clamped_index: int = phase_index
	if level_definition != null and not level_definition.phases.is_empty():
		clamped_index = clampi(phase_index, 0, level_definition.phases.size() - 1)
	current_phase_index = clamped_index
	allowed_upgrade_ids.clear()
	active_zone_ids.clear()
	if level_definition == null:
		return
	if clamped_index < 0 or clamped_index >= level_definition.phases.size():
		return
	var phase: LevelPhaseDefinition = level_definition.phases[clamped_index]
	allowed_upgrade_ids = phase.allowed_upgrade_ids.duplicate()
	active_zone_ids = phase.active_zone_ids.duplicate()


func is_campaign() -> bool:
	return mode == Mode.CAMPAIGN


func duplicate_authored_map() -> MapDefinition:
	if authored_map_definition != null:
		return authored_map_definition.duplicate_map()
	if map_definition != null:
		return map_definition.duplicate_map()
	return null


func get_phase_definition(phase_index: int) -> LevelPhaseDefinition:
	if level_definition == null:
		return null
	if phase_index < 0 or phase_index >= level_definition.phases.size():
		return null
	return level_definition.phases[phase_index]
