extends Resource
class_name MapObstacleCell

@export var cell_x: int = 0
@export var cell_y: int = 0
@export var rules: MapCellRules


func get_cell() -> Vector2i:
	return Vector2i(cell_x, cell_y)
