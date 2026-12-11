extends Resource
class_name StartingTransformerConfig

const TransformerRules = preload("../sim/transformer/transformer_rules.gd")

@export var cell_x: int = 0
@export var cell_y: int = 0
@export var cell_layer: int = 0
@export var direction: int = TransformerRules.Direction.STEP_UP
@export var is_fixed: bool = true


func get_cell() -> Vector3i:
	return Vector3i(cell_x, cell_y, cell_layer)


func is_step_up() -> bool:
	return direction == TransformerRules.Direction.STEP_UP


func duplicate_config() -> StartingTransformerConfig:
	var copy: StartingTransformerConfig = StartingTransformerConfig.new()
	copy.cell_x = cell_x
	copy.cell_y = cell_y
	copy.cell_layer = cell_layer
	copy.direction = direction
	copy.is_fixed = is_fixed
	return copy
