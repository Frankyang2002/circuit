extends Control
class_name LevelCarouselScrubber

signal level_index_selected(index: int)

const LevelSelectLogic = preload("../level_select_logic.gd")

const MAX_SCRUBBER_WIDTH := 1000.0
const SCRUBBER_WIDTH_FRACTION := 0.65

var _track: HBoxContainer
var _markers: Array[Control] = []
var _level_count: int = 0
var _selected_index: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0.0, 28.0)
	_build_ui()


func configure(level_count: int, selected_index: int = 0) -> void:
	_level_count = maxi(level_count, 0)
	_selected_index = LevelSelectLogic.wrap_index(selected_index, maxi(_level_count, 1))
	if _markers.size() != _level_count:
		_rebuild_markers()
	_refresh_selection()


func layout_for_viewport(viewport_width: float) -> void:
	var scrubber_width: float = minf(viewport_width * SCRUBBER_WIDTH_FRACTION, MAX_SCRUBBER_WIDTH)
	custom_minimum_size.x = scrubber_width
	size.x = scrubber_width
	position.x = (viewport_width - scrubber_width) * 0.5
	if _track != null and _level_count > 1:
		var inner_width: float = maxf(scrubber_width - float(_level_count - 1) * 4.0, 0.0)
		var slot_width: float = inner_width / float(_level_count)
		for marker in _markers:
			if marker != null:
				marker.custom_minimum_size.x = maxf(slot_width, 28.0)


func get_level_count() -> int:
	return _level_count


func set_selected_index(index: int) -> void:
	if _level_count <= 0:
		return
	var wrapped: int = LevelSelectLogic.wrap_index(index, _level_count)
	if wrapped == _selected_index:
		return
	_selected_index = wrapped
	_refresh_selection()


func get_selected_index() -> int:
	return _selected_index


func _build_ui() -> void:
	_track = HBoxContainer.new()
	_track.alignment = BoxContainer.ALIGNMENT_CENTER
	_track.add_theme_constant_override("separation", 4)
	_track.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_track)


func _rebuild_markers() -> void:
	if _track == null:
		return
	for marker in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()
	for index in range(_level_count):
		var marker := _make_marker(index)
		_track.add_child(marker)
		_markers.append(marker)


func _make_marker(index: int) -> Control:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	button.text = "%02d" % (index + 1)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(28.0, 24.0)
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(func() -> void:
		level_index_selected.emit(index)
	)
	return button


func _refresh_selection() -> void:
	for index in range(_markers.size()):
		var marker := _markers[index]
		if marker == null:
			continue
		var selected: bool = index == _selected_index
		var colour: Color = Color(0.94, 0.96, 0.99) if selected else Color(0.52, 0.56, 0.66)
		if marker is Button:
			var button := marker as Button
			button.add_theme_color_override("font_color", colour)
			button.add_theme_color_override("font_hover_color", colour.lightened(0.08))
			button.add_theme_color_override("font_pressed_color", colour)
			button.modulate.a = 1.0 if selected else 0.78
