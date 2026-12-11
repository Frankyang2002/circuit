extends RefCounted
class_name SinkDevelopmentRecord

var development_id: int = -1
var cell: Vector3i = Vector3i.ZERO
var tier: int = 1
var remaining: float = 0.0
var duration: float = 0.0
var run_generation: int = 0
var allow_path_break: bool = false


func to_dictionary() -> Dictionary:
	return {
		"development_id": development_id,
		"cell_x": cell.x,
		"cell_y": cell.y,
		"cell_z": cell.z,
		"tier": tier,
		"remaining": remaining,
		"duration": duration,
		"run_generation": run_generation,
		"allow_path_break": allow_path_break,
	}
