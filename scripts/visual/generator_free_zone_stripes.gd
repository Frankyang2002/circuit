extends RefCounted
class_name GeneratorFreeZoneStripes

const MapTerrainColoursScript = preload("res://autoloader/MapTerrainColours.gd")


static func draw_in_rect(
	canvas: CanvasItem,
	rect: Rect2,
	stripe_colour: Color = MapTerrainColoursScript.GENERATOR_FREE_STRIPE_COLOUR,
	spacing: float = MapTerrainColoursScript.GENERATOR_FREE_STRIPE_SPACING,
	width: float = MapTerrainColoursScript.GENERATOR_FREE_STRIPE_WIDTH,
) -> void:
	canvas.draw_rect(rect, MapTerrainColoursScript.GENERATOR_FREE_TINT_COLOUR, true)
	var min_x: float = rect.position.x
	var max_x: float = rect.position.x + rect.size.x
	var min_y: float = rect.position.y
	var max_y: float = rect.position.y + rect.size.y
	var start_c: float = min_x - max_y
	var end_c: float = max_x - min_y
	var c: float = start_c
	while c <= end_c + spacing:
		var segment := _diagonal_segment_in_rect(rect, c)
		if segment.size() >= 2:
			canvas.draw_polyline(segment, stripe_colour, width, false)
		c += spacing


static func _diagonal_segment_in_rect(rect: Rect2, c: float) -> PackedVector2Array:
	var min_x: float = rect.position.x
	var max_x: float = rect.position.x + rect.size.x
	var min_y: float = rect.position.y
	var max_y: float = rect.position.y + rect.size.y
	var hits: Array[Vector2] = []
	var y_at_left: float = min_x - c
	if y_at_left >= min_y and y_at_left <= max_y:
		hits.append(Vector2(min_x, y_at_left))
	var y_at_right: float = max_x - c
	if y_at_right >= min_y and y_at_right <= max_y:
		hits.append(Vector2(max_x, y_at_right))
	var x_at_top: float = min_y + c
	if x_at_top >= min_x and x_at_top <= max_x:
		hits.append(Vector2(x_at_top, min_y))
	var x_at_bottom: float = max_y + c
	if x_at_bottom >= min_x and x_at_bottom <= max_x:
		hits.append(Vector2(x_at_bottom, max_y))
	if hits.size() < 2:
		return PackedVector2Array()
	var best_a: Vector2 = hits[0]
	var best_b: Vector2 = hits[1]
	var best_dist: float = best_a.distance_squared_to(best_b)
	for i in range(hits.size()):
		for j in range(i + 1, hits.size()):
			var dist: float = hits[i].distance_squared_to(hits[j])
			if dist > best_dist:
				best_dist = dist
				best_a = hits[i]
				best_b = hits[j]
	return PackedVector2Array([best_a, best_b])
