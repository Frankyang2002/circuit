extends Node2D
class_name LevelSelectTransitionRoute

## Builds a two-segment cardinal route: horizontal then vertical (right, then up).


func build_two_segment_route(
	start_global: Vector2,
	end_global: Vector2,
	horizontal_first: bool = true,
) -> Array[Vector2]:
	if horizontal_first:
		return [
			start_global,
			Vector2(end_global.x, start_global.y),
			end_global,
		]
	return [
		start_global,
		Vector2(start_global.x, end_global.y),
		end_global,
	]


func validate_cardinal_route(points: Array[Vector2]) -> bool:
	if points.size() < 2:
		return true
	for index in range(1, points.size()):
		var previous: Vector2 = points[index - 1]
		var current: Vector2 = points[index]
		var same_x: bool = is_equal_approx(previous.x, current.x)
		var same_y: bool = is_equal_approx(previous.y, current.y)
		if not same_x and not same_y:
			return false
	return true
