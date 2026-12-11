extends RefCounted
class_name ProgressionBarMath


static func display_ratio(total_progress: int, current_super_target: int) -> float:
	if current_super_target <= 0:
		return 0.0
	return clampf(float(total_progress) / float(current_super_target), 0.0, 1.0)


static func display_ratio_in_range(total_progress: int, range_start: int, range_end: int) -> float:
	if range_end <= range_start:
		return 0.0
	return clampf(
		float(total_progress - range_start) / float(range_end - range_start),
		0.0,
		1.0,
	)


static func tick_position_x(
	normalized_position: float,
	usable_bar_width: float,
	tick_width: float,
) -> float:
	var raw: float = normalized_position * usable_bar_width
	return clampf(raw - tick_width * 0.5, 0.0, maxf(0.0, usable_bar_width - tick_width))
