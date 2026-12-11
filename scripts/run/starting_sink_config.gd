extends Resource
class_name StartingSinkConfig

@export var tier: int = 1
@export var cell_x: int = 0
@export var cell_y: int = 0
@export var cell_layer: int = 0
@export var initial_powered_duration: float = 15.0
@export var initial_request_deadline: float = -1.0
@export var initial_demand_delay: float = 0.0


func get_cell() -> Vector3i:
	return Vector3i(cell_x, cell_y, cell_layer)


func duplicate_config() -> StartingSinkConfig:
	var copy := StartingSinkConfig.new()
	copy.tier = tier
	copy.cell_x = cell_x
	copy.cell_y = cell_y
	copy.cell_layer = cell_layer
	copy.initial_powered_duration = initial_powered_duration
	copy.initial_request_deadline = initial_request_deadline
	copy.initial_demand_delay = initial_demand_delay
	return copy
