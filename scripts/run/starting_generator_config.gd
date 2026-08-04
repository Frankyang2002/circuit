extends Resource

@export var tier: int = 1
@export var cell_x: int = 0
@export var cell_y: int = 0
@export var cell_layer: int = 0
@export var is_universal: bool = false


func get_cell() -> Vector3i:
	return Vector3i(cell_x, cell_y, cell_layer)


func duplicate_config():
	var copy = get_script().new()
	copy.tier = tier
	copy.cell_x = cell_x
	copy.cell_y = cell_y
	copy.cell_layer = cell_layer
	copy.is_universal = is_universal
	return copy
