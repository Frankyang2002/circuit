# GridDrawer.gd
extends Node2D

@export var line_color: Color = Color(1, 1, 1, 0.25)
@export var field_fill_color: Color = Color(0.06, 0.08, 0.12, 0.55)
@export var line_thickness := 1.0

func _draw():
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		print("No camera found")
		return
	
	var zoom := cam.zoom.x

	var draw_range := GridManager.draw_range
	var cell_size := GridManager.cell_size

	for x in draw_range.x:
		for y in draw_range.y:
			var middle = draw_range / 2.0
			var cell := Vector3i(x - middle.x, y - middle.y, 0)
			var world_pos := GridManager.grid_to_world(cell)
			var top_left := world_pos - cell_size * 0.5
			draw_rect(Rect2(top_left, cell_size), field_fill_color, true)
			draw_rect(Rect2(top_left, cell_size), line_color, false, line_thickness / zoom)

func _process(_delta):
	queue_redraw()
