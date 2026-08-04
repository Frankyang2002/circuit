extends PanelContainer
class_name LevelCarouselCard

signal side_clicked(direction: int)
signal center_double_clicked

const LevelSelectLogic = preload("../level_select_logic.gd")
const LevelPreviewScript = preload("level_preview.gd")
const GlobalColoursScript = preload("../../../autoloader/GlobalColours.gd")

enum VisualState {
	SIDE,
	CENTER,
}

const REFERENCE_SIZE := Vector2(520.0, 760.0)

var level: LevelDefinition = null
var slot_direction: int = 0
var _visual_state: VisualState = VisualState.CENTER
var _input_enabled: bool = true
var _base_size: Vector2 = REFERENCE_SIZE

var _chapter_label: Label
var _number_label: Label
var _title_label: Label
var _preview: LevelPreview
var _description_label: Label
var _mechanic_label: Label
var _tiers_label: Label
var _tools_label: Label
var _score_label: Label
var _stars_label: Label
var _accent_bar: ColorRect
var _content_root: VBoxContainer


func _init() -> void:
	clip_contents = true
	custom_minimum_size = REFERENCE_SIZE
	size = REFERENCE_SIZE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_layout()


func _ready() -> void:
	gui_input.connect(_on_gui_input)
	apply_base_size(REFERENCE_SIZE)
	_apply_style()


func configure(
	level_def: LevelDefinition,
	best_score_text: String,
	best_stars: int,
	direction: int = 0,
) -> void:
	level = level_def
	slot_direction = direction
	if level == null:
		return
	if _chapter_label != null:
		_chapter_label.text = "CHAPTER %d — %s" % [
			_chapter_number(),
			level.chapter_title.to_upper(),
		]
	if _number_label != null:
		_number_label.text = "LEVEL %02d" % level.level_number
	if _title_label != null:
		_title_label.text = level.display_name.to_upper()
	if _preview != null:
		_preview.configure(level)
	if _description_label != null:
		_description_label.text = level.menu_description
	if _mechanic_label != null:
		_mechanic_label.text = "Mechanic: %s" % level.mechanic_label
	if _tiers_label != null:
		_tiers_label.text = "Tiers: %s" % LevelSelectLogic.active_tier_labels(level)
	if _tools_label != null:
		_tools_label.text = "Tools: %s" % LevelSelectLogic.starting_tools_label(level)
	if _score_label != null:
		_score_label.text = "Best %s" % best_score_text
	if _stars_label != null:
		_stars_label.text = LevelSelectLogic.format_stars(best_stars)
	_apply_style()


func set_visual_state(state: VisualState) -> void:
	_visual_state = state
	_apply_style()


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE


func is_input_enabled() -> bool:
	return _input_enabled


func get_layout_size() -> Vector2:
	return _base_size


func apply_base_size(card_size: Vector2) -> void:
	if _content_root == null:
		return
	_base_size = card_size
	custom_minimum_size = card_size
	size = card_size
	refresh_pivot()

	var scale := card_size / REFERENCE_SIZE
	var inner_width: float = maxf(card_size.x - 32.0, 240.0)
	var preview_height: float = maxf(card_size.y * 0.29, 140.0)
	_content_root.add_theme_constant_override("separation", int(round(10.0 * scale.y)))
	if _preview != null:
		_preview.custom_minimum_size = Vector2(inner_width, preview_height)
		_preview.size = _preview.custom_minimum_size
		_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_set_label_size(_chapter_label, int(round(12.0 * scale.x)))
	_set_label_size(_number_label, int(round(13.0 * scale.x)))
	_set_label_size(_title_label, int(round(24.0 * scale.x)))
	_set_label_size(_description_label, int(round(14.0 * scale.x)))
	_set_label_size(_mechanic_label, int(round(13.0 * scale.x)))
	_set_label_size(_tiers_label, int(round(13.0 * scale.x)))
	_set_label_size(_tools_label, int(round(13.0 * scale.x)))
	_set_label_size(_score_label, int(round(13.0 * scale.x)))
	_set_label_size(_stars_label, int(round(16.0 * scale.x)))
	if _description_label != null:
		_description_label.max_lines_visible = 3 if card_size.y < 640.0 else 0
	if _tools_label != null:
		_tools_label.max_lines_visible = 2 if card_size.y < 640.0 else 0
	var intake_anchor := get_node_or_null("PowerIntakeAnchor") as Marker2D
	if intake_anchor != null:
		intake_anchor.position = Vector2(card_size.x * 0.5, card_size.y * 0.18)


func refresh_pivot() -> void:
	pivot_offset = _base_size * 0.5


func _set_label_size(label: Label, size: int) -> void:
	if label != null:
		label.add_theme_font_size_override("font_size", maxi(size, 10))


func _chapter_number() -> int:
	if level == null:
		return 1
	if level.level_number <= 3:
		return 1
	if level.level_number <= 6:
		return 2
	if level.level_number <= 9:
		return 3
	return 4


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	margin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root := VBoxContainer.new()
	_content_root = root
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	_accent_bar = ColorRect.new()
	_accent_bar.custom_minimum_size = Vector2(48, 3)
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_accent_bar)

	_chapter_label = _label(12, Color(0.58, 0.64, 0.74))
	root.add_child(_chapter_label)
	_number_label = _label(13, Color(0.62, 0.68, 0.78))
	root.add_child(_number_label)
	_title_label = _label(24, Color(0.94, 0.96, 0.99))
	root.add_child(_title_label)

	_preview = LevelPreviewScript.new()
	_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview.custom_minimum_size = Vector2(320, 220)
	root.add_child(_preview)

	_description_label = _label(14, Color(0.72, 0.76, 0.84))
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_description_label)
	_mechanic_label = _label(13, Color(0.58, 0.66, 0.78))
	root.add_child(_mechanic_label)
	_tiers_label = _label(13, Color(0.58, 0.66, 0.78))
	root.add_child(_tiers_label)
	_tools_label = _label(13, Color(0.58, 0.66, 0.78))
	_tools_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_tools_label)

	var bottom := HBoxContainer.new()
	root.add_child(bottom)
	_score_label = _label(13, Color(0.58, 0.64, 0.74))
	bottom.add_child(_score_label)
	_stars_label = _label(16, Color(0.88, 0.78, 0.28))
	bottom.add_child(_stars_label)

	var intake_anchor := Marker2D.new()
	intake_anchor.name = "PowerIntakeAnchor"
	intake_anchor.position = Vector2(REFERENCE_SIZE.x * 0.5, REFERENCE_SIZE.y * 0.18)
	add_child(intake_anchor)


func _label(size: int, colour: Color) -> Label:
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _on_gui_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index != MOUSE_BUTTON_LEFT:
			return
		if _visual_state == VisualState.CENTER:
			if mouse_event.double_click and mouse_event.pressed:
				center_double_clicked.emit()
				accept_event()
			return
		if mouse_event.pressed and slot_direction != 0:
			side_clicked.emit(slot_direction)
			accept_event()


func _apply_style() -> void:
	var style := StyleBoxFlat.new()
	var accent := _accent_colour()
	if _accent_bar != null:
		_accent_bar.color = accent
	match _visual_state:
		VisualState.CENTER:
			scale = Vector2.ONE
			style.bg_color = Color(0.12, 0.11, 0.18, 0.98)
			style.border_color = accent.lightened(0.12)
			style.set_border_width_all(2)
		VisualState.SIDE:
			scale = Vector2(0.76, 0.76)
			style.bg_color = Color(0.1, 0.09, 0.15, 0.88)
			style.border_color = Color(0.28, 0.3, 0.38, 0.7)
			style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	add_theme_stylebox_override("panel", style)
	refresh_pivot()


func _accent_colour() -> Color:
	match _chapter_number():
		1:
			return GlobalColoursScript.TIER_FILL.get(1, Color.WHITE)
		2:
			return GlobalColoursScript.TIER_FILL.get(3, Color.WHITE)
		3:
			return GlobalColoursScript.TIER_FILL.get(2, Color.WHITE)
		_:
			return GlobalColoursScript.TIER_FILL.get(4, Color.WHITE)
