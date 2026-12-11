extends Resource
class_name StartingEntityPlacement

enum EntityType {
	GENERATOR,
	SINK,
	TRANSFORMER,
}

const TransformerRules = preload("../sim/transformer/transformer_rules.gd")

@export var entity_type: EntityType = EntityType.SINK
@export var tier: int = 1
@export var cell_x: int = 0
@export var cell_y: int = 0
@export var cell_layer: int = 0
@export var is_universal: bool = false
@export var initial_powered_duration: float = 15.0
## First demand-cycle deadline in seconds. Negative uses run fallback.
@export var initial_request_deadline: float = -1.0
## Seconds before the first demand cycle begins (staggered tutorial sinks).
@export var initial_demand_delay: float = 0.0
@export var transformer_direction: int = TransformerRules.Direction.STEP_UP
@export var is_fixed_infrastructure: bool = false


func get_cell() -> Vector3i:
	return Vector3i(cell_x, cell_y, cell_layer)
