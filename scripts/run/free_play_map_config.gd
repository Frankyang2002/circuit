extends Resource
class_name FreePlayMapConfig

const MapDefinitionScript = preload("../map/map_definition.gd")
const StartingEntityPlacementScript = preload("../map/starting_entity_placement.gd")

@export var map_id: StringName = &""
@export var display_name: String = ""
@export var map_definition: MapDefinition
@export var starting_entities: Array[StartingEntityPlacement] = []
## Negative values inherit from FreePlayConfig. Used by Daily templates; no catalog map sets this.
@export var override_starting_wire: int = -1


func get_display_name() -> String:
	if not display_name.is_empty():
		return display_name
	if map_definition != null and not map_definition.display_name.is_empty():
		return map_definition.display_name
	return String(map_id)


func duplicate_config() -> FreePlayMapConfig:
	var copy := FreePlayMapConfig.new()
	copy.map_id = map_id
	copy.display_name = display_name
	if map_definition != null:
		copy.map_definition = map_definition.duplicate_map()
	copy.override_starting_wire = override_starting_wire
	for entity in starting_entities:
		if entity == null:
			continue
		var entity_copy := StartingEntityPlacementScript.new()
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
		copy.starting_entities.append(entity_copy)
	return copy
