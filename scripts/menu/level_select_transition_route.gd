extends Node2D
class_name LevelSelectTransitionRoute

## Builds a single horizontal route for the green Play power transition.


func build_horizontal_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	var aligned_end := Vector2(end_global.x, start_global.y)
	return [start_global, aligned_end]


func build_two_segment_route(
	start_global: Vector2,
	end_global: Vector2,
	_horizontal_first: bool = true,
) -> Array[Vector2]:
	return build_horizontal_route(start_global, end_global)


## Free Play triangle route: left, down, left to the setup Start anchor.
func build_free_play_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	var left_first: float = maxf(120.0, (start_global.x - end_global.x) * 0.34)
	var corner_x: float = start_global.x - left_first
	if corner_x <= end_global.x:
		corner_x = end_global.x - maxf(96.0, left_first * 0.35)
	var first_corner := Vector2(corner_x, start_global.y)
	var second_corner := Vector2(corner_x, end_global.y)
	return [start_global, first_corner, second_corner, end_global]


## Options pentagon route: left to the center corridor, then down to Options bottom-middle.
func build_options_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	var corner := Vector2(end_global.x, start_global.y)
	if is_equal_approx(corner.x, start_global.x) and is_equal_approx(corner.y, end_global.y):
		return [start_global, end_global]
	return [start_global, corner, end_global]


## Daily diamond route: left to the center corridor, then up to Daily top-middle.
func build_daily_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	var corner := Vector2(end_global.x, start_global.y)
	if is_equal_approx(corner.x, start_global.x) and is_equal_approx(corner.y, end_global.y):
		return [start_global, end_global]
	return [start_global, corner, end_global]


## Quit confirm hexagon: move LEFT/horizontal to center X, then vertical into viewport center.
func build_quit_confirm_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	var corner := Vector2(end_global.x, start_global.y)
	if is_equal_approx(corner.x, start_global.x) and is_equal_approx(corner.y, end_global.y):
		return [start_global, end_global]
	if is_equal_approx(corner.x, start_global.x) or is_equal_approx(corner.y, end_global.y):
		return [start_global, end_global]
	return [start_global, corner, end_global]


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


func is_horizontal_route(points: Array[Vector2]) -> bool:
	if points.size() != 2:
		return false
	return is_equal_approx(points[0].y, points[1].y)
