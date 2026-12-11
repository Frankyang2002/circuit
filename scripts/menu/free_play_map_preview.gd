extends "map_preview.gd"
class_name FreePlayMapPreview

## Free Play map preview — thin specialization of shared MapPreview.


func _ready() -> void:
	super._ready()
	draw_border = false
	padding = 6.0
