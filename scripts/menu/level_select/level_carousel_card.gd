extends PanelContainer
class_name LevelCarouselCard

signal side_clicked(direction: int)
signal center_clicked

const LevelSelectLogic = preload("../level_select_logic.gd")
const LevelPreviewScript = preload("level_preview.gd")
const CampaignStarIcons = preload("../../ui/campaign_star_icons.gd")

enum VisualState {
	SIDE,
	CENTER,
}

const REFERENCE_SIZE := Vector2(520.0, 760.0)
const PREVIEW_MIN_WIDTH := 400.0
const PREVIEW_MIN_HEIGHT := 280.0
const PREVIEW_HEIGHT_RATIO := 0.38
const CENTER_FONT_CHAPTER := 24
const CHAPTER_LINE_HEIGHT := 3.0
const CHAPTER_LINE_GAP := 8.0
const CENTER_FONT_NUMBER := 22
const CENTER_FONT_TITLE := 36
const CENTER_FONT_DETAIL := 24
const CENTER_FONT_BEST := 22
const CENTER_FONT_STARS := 46
const SIDE_FONT_SCALE := 0.88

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
var _score_label: Label
var _stars_row: HBoxContainer
var _stars_earned: int = 0
var _bound_level_id: StringName = &""
var _bound_score_text: String = ""
var _bound_stars: int = -1
var _bound_saved_phase: int = -2
var _style_center: StyleBoxFlat = null
var _style_side: StyleBoxFlat = null
var _style_accent: Color = Color(0, 0, 0, 0)
var _reserved_label: Label
var _chapter_header: VBoxContainer
var _accent_bar: ColorRect
var _content_root: VBoxContainer
var _chapter_font: FontVariation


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
	saved_phase: int = -1,
) -> void:
	level = level_def
	slot_direction = direction
	if level == null:
		_bound_level_id = &""
		return
	var same_level: bool = level.level_id == _bound_level_id
	var same_progress: bool = best_score_text == _bound_score_text and best_stars == _bound_stars
	var same_saved: bool = saved_phase == _bound_saved_phase
	if same_level and same_progress and same_saved:
		return
	_bound_level_id = level.level_id
	_bound_score_text = best_score_text
	_bound_stars = best_stars
	_bound_saved_phase = saved_phase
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
	if _score_label != null:
		_score_label.text = best_score_text
	if _stars_row != null:
		_stars_earned = LevelSelectLogic.clamp_star_count(best_stars)
		_refresh_star_icons()
	if _reserved_label != null:
		if saved_phase >= 0:
			_reserved_label.text = "SAVED RUN\nPHASE %d" % (saved_phase + 1)
			_reserved_label.add_theme_color_override("font_color", Color(0.92, 0.78, 0.32))
			_reserved_label.autowrap_mode = TextServer.AUTOWRAP_OFF
			_reserved_label.max_lines_visible = 2
		else:
			_reserved_label.text = ""
			_reserved_label.add_theme_color_override("font_color", Color(0.45, 0.5, 0.58))
	_apply_style()


func get_saved_run_text() -> String:
	return _reserved_label.text if _reserved_label != null else ""


func set_visual_state(state: VisualState) -> void:
	if _visual_state == state and _style_center != null:
		return
	_visual_state = state
	_apply_typography()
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
	var inner_width: float = maxf(card_size.x - 32.0, 200.0)
	var max_preview_height: float = card_size.y * 0.40
	var preview_height: float = clampf(
		card_size.y * PREVIEW_HEIGHT_RATIO,
		minf(PREVIEW_MIN_HEIGHT, max_preview_height),
		max_preview_height,
	)
	var separation := 12 if _visual_state == VisualState.CENTER else 10
	_content_root.add_theme_constant_override("separation", int(round(float(separation) * scale.y)))
	if _preview != null:
		_preview.custom_minimum_size = Vector2(inner_width, preview_height)
		_preview.size = _preview.custom_minimum_size
		_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_apply_label_widths(inner_width)
	_apply_header_layout(inner_width)
	_apply_typography()
	var compact: bool = card_size.y < 580.0
	if _description_label != null:
		_description_label.visible = true
		_description_label.max_lines_visible = 2 if compact else 3
	if _mechanic_label != null:
		_mechanic_label.visible = not compact
	if _tiers_label != null:
		_tiers_label.visible = not compact
	var intake_anchor := get_node_or_null("PowerIntakeAnchor") as Marker2D
	if intake_anchor != null:
		intake_anchor.position = Vector2(card_size.x * 0.5, card_size.y * 0.18)


func _apply_label_widths(inner_width: float) -> void:
	for label in [_description_label, _mechanic_label, _tiers_label]:
		if label == null:
			continue
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size.x = inner_width


func _apply_header_layout(inner_width: float) -> void:
	if _chapter_header != null:
		_chapter_header.custom_minimum_size.x = inner_width
	if _chapter_label != null:
		_chapter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_chapter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_chapter_label.custom_minimum_size = Vector2.ZERO
	if _accent_bar != null:
		_accent_bar.custom_minimum_size = Vector2(inner_width, CHAPTER_LINE_HEIGHT)
		_accent_bar.size = Vector2(inner_width, CHAPTER_LINE_HEIGHT)
	if _number_label != null:
		_number_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_number_label.custom_minimum_size = Vector2.ZERO
	if _title_label != null:
		_title_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var title_height := float(_font_size(CENTER_FONT_TITLE)) * 1.35
		_title_label.custom_minimum_size = Vector2(inner_width, title_height)


func refresh_pivot() -> void:
	pivot_offset = _base_size * 0.5


func _font_size(base: int) -> int:
	var scale := SIDE_FONT_SCALE if _visual_state == VisualState.SIDE else 1.0
	return maxi(int(round(float(base) * scale)), 10)


func _apply_typography() -> void:
	_apply_chapter_font()
	_set_label_size(_chapter_label, _font_size(CENTER_FONT_CHAPTER))
	_set_label_size(_number_label, _font_size(CENTER_FONT_NUMBER))
	_set_label_size(_title_label, _font_size(CENTER_FONT_TITLE))
	_set_label_size(_description_label, _font_size(CENTER_FONT_DETAIL))
	_set_label_size(_mechanic_label, _font_size(CENTER_FONT_DETAIL))
	_set_label_size(_tiers_label, _font_size(CENTER_FONT_DETAIL))
	_set_label_size(_score_label, _font_size(CENTER_FONT_BEST))
	_refresh_star_icons()
	_set_label_size(_reserved_label, _font_size(CENTER_FONT_BEST))


func _star_icon_size() -> float:
	return float(_font_size(CENTER_FONT_STARS))


func _refresh_star_icons() -> void:
	if _stars_row == null:
		return
	CampaignStarIcons.apply_earned_slots(_stars_row, _stars_earned, _star_icon_size())


func _set_label_size(label: Label, size: int) -> void:
	if label != null:
		label.add_theme_font_size_override("font_size", maxi(size, 10))


func _apply_chapter_font() -> void:
	if _chapter_label == null:
		return
	if _chapter_font == null:
		_chapter_font = FontVariation.new()
		_chapter_font.base_font = ThemeDB.fallback_font
		_chapter_font.spacing_glyph = 3
	_chapter_label.add_theme_font_override("font", _chapter_font)


func _chapter_number() -> int:
	if level == null:
		return 1
	return LevelSelectLogic.get_chapter_number(level.level_number)


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	margin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root := VBoxContainer.new()
	_content_root = root
	root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	_chapter_header = VBoxContainer.new()
	_chapter_header.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_chapter_header.add_theme_constant_override("separation", int(CHAPTER_LINE_GAP))
	root.add_child(_chapter_header)

	_chapter_label = _header_label(CENTER_FONT_CHAPTER, Color(0.58, 0.64, 0.74))
	_chapter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chapter_header.add_child(_chapter_label)

	_accent_bar = ColorRect.new()
	_accent_bar.custom_minimum_size = Vector2(48, CHAPTER_LINE_HEIGHT)
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_header.add_child(_accent_bar)

	_number_label = _header_label(CENTER_FONT_NUMBER, Color(0.62, 0.68, 0.78))
	root.add_child(_number_label)
	_title_label = _header_label(CENTER_FONT_TITLE, Color(0.94, 0.96, 0.99))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_title_label)

	_preview = LevelPreviewScript.new()
	_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview.custom_minimum_size = Vector2(PREVIEW_MIN_WIDTH, PREVIEW_MIN_HEIGHT)
	root.add_child(_preview)

	_description_label = _detail_label(CENTER_FONT_DETAIL, Color(0.72, 0.76, 0.84))
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_description_label)
	_mechanic_label = _detail_label(CENTER_FONT_DETAIL, Color(0.58, 0.66, 0.78))
	root.add_child(_mechanic_label)
	_tiers_label = _detail_label(CENTER_FONT_DETAIL, Color(0.58, 0.66, 0.78))
	root.add_child(_tiers_label)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	bottom.custom_minimum_size = Vector2(0.0, 56.0)
	root.add_child(bottom)

	_score_label = _detail_label(CENTER_FONT_BEST, Color(0.58, 0.64, 0.74))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_score_label)

	var stars_center := CenterContainer.new()
	stars_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(stars_center)
	_stars_row = HBoxContainer.new()
	_stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_stars_row.add_theme_constant_override("separation", 8)
	_stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars_center.add_child(_stars_row)
	_refresh_star_icons()

	_reserved_label = _detail_label(CENTER_FONT_BEST, Color(0.45, 0.5, 0.58))
	_reserved_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reserved_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_reserved_label)

	var intake_anchor := Marker2D.new()
	intake_anchor.name = "PowerIntakeAnchor"
	intake_anchor.position = Vector2(REFERENCE_SIZE.x * 0.5, REFERENCE_SIZE.y * 0.18)
	add_child(intake_anchor)


func _header_label(size: int, colour: Color) -> Label:
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _detail_label(size: int, colour: Color) -> Label:
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
			return
		if slot_direction == 0:
			center_clicked.emit()
		else:
			side_clicked.emit(slot_direction)
		accept_event()


func _apply_style() -> void:
	var accent := _accent_colour()
	if _accent_bar != null:
		_accent_bar.color = accent
	if _chapter_label != null:
		_chapter_label.add_theme_color_override("font_color", accent.lightened(0.18))
	if accent != _style_accent or _style_center == null or _style_side == null:
		_style_accent = accent
		_style_center = _make_card_style(Color(0.12, 0.11, 0.18, 0.98), accent.lightened(0.12), 2)
		_style_side = _make_card_style(Color(0.1, 0.09, 0.15, 0.88), Color(0.28, 0.3, 0.38, 0.7), 1)
	match _visual_state:
		VisualState.CENTER:
			scale = Vector2.ONE
			add_theme_stylebox_override("panel", _style_center)
		VisualState.SIDE:
			scale = Vector2(0.76, 0.76)
			add_theme_stylebox_override("panel", _style_side)
	refresh_pivot()


func _make_card_style(bg: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(10)
	return style


func _accent_colour() -> Color:
	return LevelSelectLogic.get_chapter_colour(_chapter_number())
