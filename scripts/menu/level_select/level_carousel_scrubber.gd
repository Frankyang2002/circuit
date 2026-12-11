extends Control
class_name LevelCarouselScrubber

signal level_index_selected(index: int)

const LevelSelectLogic = preload("../level_select_logic.gd")
const GlobalColoursScript = preload("../../../autoloader/GlobalColours.gd")

const MAX_SCRUBBER_WIDTH := 1800.0
const SCRUBBER_WIDTH_FRACTION := 0.95
const SCRUBBER_FONT_SIZE := 24
const CHAPTER_TITLE_FONT_SIZE := 24
const CHAPTER_BAR_HEIGHT := 5.0
const _HOVER_GREEN := GlobalColoursScript.ACCENT_GREEN
const _HOVER_GREEN_BRIGHT := GlobalColoursScript.ACCENT_GREEN_BRIGHT

var _root: VBoxContainer
var _track: HBoxContainer
var _markers: Array[Control] = []
var _level_count: int = 0
var _selected_index: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0.0, 56.0)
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


func get_chapter_bar_colour(chapter_number: int) -> Color:
	return LevelSelectLogic.get_chapter_colour(chapter_number)


func _build_ui() -> void:
	_root = VBoxContainer.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 6)
	add_child(_root)

	_track = HBoxContainer.new()
	_track.alignment = BoxContainer.ALIGNMENT_CENTER
	_track.add_theme_constant_override("separation", 4)
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_child(_track)


func _rebuild_markers() -> void:
	if _track == null:
		return
	for marker in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()
	for child in _track.get_children():
		child.queue_free()
	for chapter_number in range(1, LevelSelectLogic.get_chapter_count() + 1):
		var level_range: Vector2i = LevelSelectLogic.get_chapter_level_range(chapter_number)
		var chapter_column := VBoxContainer.new()
		chapter_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chapter_column.size_flags_stretch_ratio = float(level_range.y - level_range.x + 1)
		chapter_column.add_theme_constant_override("separation", 4)
		var chapter_bar := ColorRect.new()
		chapter_bar.custom_minimum_size = Vector2(0.0, CHAPTER_BAR_HEIGHT)
		chapter_bar.color = LevelSelectLogic.get_chapter_colour(chapter_number)
		chapter_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chapter_column.add_child(chapter_bar)
		var number_row := HBoxContainer.new()
		number_row.add_theme_constant_override("separation", 4)
		number_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chapter_column.add_child(number_row)
		for level_number in range(level_range.x, level_range.y + 1):
			var index: int = level_number - 1
			if index >= _level_count:
				continue
			var marker := _make_marker(index)
			number_row.add_child(marker)
			_markers.append(marker)
		var chapter_title := Label.new()
		chapter_title.text = LevelSelectLogic.get_chapter_title(chapter_number).to_upper()
		chapter_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chapter_title.add_theme_font_size_override("font_size", CHAPTER_TITLE_FONT_SIZE)
		chapter_title.add_theme_color_override("font_color", LevelSelectLogic.get_chapter_colour(chapter_number))
		chapter_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chapter_column.add_child(chapter_title)
		_track.add_child(chapter_column)


func _make_marker(index: int) -> Control:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.flat = true
	button.text = "%02d" % (index + 1)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(28.0, 28.0)
	button.add_theme_font_size_override("font_size", SCRUBBER_FONT_SIZE)
	button.add_theme_stylebox_override("normal", _marker_style(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.06)))
	button.add_theme_stylebox_override(
		"hover",
		_marker_style(Color(_HOVER_GREEN.r, _HOVER_GREEN.g, _HOVER_GREEN.b, 0.22), _HOVER_GREEN_BRIGHT),
	)
	button.add_theme_stylebox_override(
		"pressed",
		_marker_style(Color(_HOVER_GREEN.r, _HOVER_GREEN.g, _HOVER_GREEN.b, 0.3), _HOVER_GREEN_BRIGHT),
	)
	button.pressed.connect(func() -> void:
		level_index_selected.emit(index)
	)
	return button


func _marker_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	return style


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
			button.add_theme_color_override("font_hover_color", _HOVER_GREEN_BRIGHT)
			button.add_theme_color_override("font_pressed_color", _HOVER_GREEN_BRIGHT)
			button.modulate.a = 1.0 if selected else 0.78
			if selected:
				button.add_theme_stylebox_override(
					"normal",
					_marker_style(Color(_HOVER_GREEN.r, _HOVER_GREEN.g, _HOVER_GREEN.b, 0.16), _HOVER_GREEN),
				)
			else:
				button.add_theme_stylebox_override(
					"normal",
					_marker_style(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.06)),
				)
