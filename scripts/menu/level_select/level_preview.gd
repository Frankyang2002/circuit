extends Control
class_name LevelPreview

## Campaign Level Select wrapper around the shared MapPreview.

const MapPreviewScript = preload("../map_preview.gd")
const _INSET := 10

var level = null
var _preview = null
var _margin = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size = Vector2(400, 280)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ensure_preview()


func configure(level_def) -> void:
	level = level_def
	_ensure_preview()
	if level == null:
		_preview.configure(null, [])
	else:
		_preview.configure_from_level(level)


func _ensure_preview() -> void:
	if _preview != null:
		return
	_margin = MarginContainer.new()
	_margin.name = "PreviewMargin"
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", _INSET)
	_margin.add_theme_constant_override("margin_top", _INSET)
	_margin.add_theme_constant_override("margin_right", _INSET)
	_margin.add_theme_constant_override("margin_bottom", _INSET)
	add_child(_margin)

	_preview = MapPreviewScript.new()
	_preview.name = "MapPreview"
	_preview.custom_minimum_size = Vector2.ZERO
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.draw_border = true
	_preview.padding = 6.0
	_margin.add_child(_preview)
