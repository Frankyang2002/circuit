extends Control
class_name OptionsSetupPanel

signal back_requested

const GameSettingsScript = preload("../settings/game_settings.gd")
const GlobalColoursScript = preload("../../autoloader/GlobalColours.gd")
const BugReportPanelScript = preload("bug_report_panel.gd")

const _TEXT := Color(0.92, 0.92, 0.92)
const _MUTED := Color(0.58, 0.60, 0.68)
## Options uses orange hover/accent (not the shared cyan button theme).
const _ACCENT := GlobalColoursScript.TIER_FILL[4]
const _ACCENT_DIM := Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.22)
const _ROW_FOCUS := Color(1.0, 1.0, 1.0, 0.06)
const _DISABLED := Color(0.40, 0.42, 0.48)
const _LABEL_WIDTH := 188.0
const _VALUE_MIN_WIDTH := 140.0
const _OPTION_ROW_PAD_H := 12
const _OPTION_ROW_PAD_V := 4
const _ROW_HEIGHT := 42.0
const _SIDE_PAD_RATIO := 0.03
const _CORRIDOR_RATIO := 0.16
const _CORRIDOR_MIN := 240.0
const _CORRIDOR_MAX := 300.0
const _COLUMN_MIN := 380.0
const _LEFT_KEYS: Array[String] = [
	"master",
	"music",
	"sfx",
	"default_speed",
	"grid_visibility",
	"flow_animations",
	"pause_focus",
]
const _RIGHT_KEYS: Array[String] = [
	"window_mode",
	"resolution",
	"vsync",
	"fps_limit",
	"ui_scale",
	"shake",
	"high_contrast",
]

var settings = null
var embedded_in_pause: bool = false
var _value_labels: Dictionary = {}
var _option_rows: Dictionary = {}
var _row_arrow_buttons: Dictionary = {}
var _focused_row_key: String = "master"
var _back_button: Button
var _power_anchor: Control
var _reset_button: Button
var _reset_tutorials_button: Button
var _report_bug_button: Button
var _reset_armed: bool = false
var _columns_host: Control
var _left_col: VBoxContainer
var _corridor: Control
var _right_scroll: ScrollContainer
var _right_col: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("ui_scale_root")
	settings = GameSettingsScript.get_settings()
	_build_ui()
	_refresh_all()
	apply_ui_scale_factor(settings.ui_scale)


func apply_ui_scale_factor(factor: float) -> void:
	scale = Vector2(factor, factor)


func get_power_anchor_global() -> Vector2:
	if _power_anchor != null:
		return _power_anchor.get_global_rect().get_center()
	return global_position + Vector2(size.x * 0.5, size.y * 0.88)


func compute_column_geometry(content_width: float) -> Dictionary:
	var corridor := clampf(content_width * _CORRIDOR_RATIO, _CORRIDOR_MIN, _CORRIDOR_MAX)
	var side_pad := content_width * _SIDE_PAD_RATIO
	var remaining := content_width - corridor - side_pad * 2.0
	if remaining < _COLUMN_MIN * 2.0:
		side_pad = maxf(0.0, (content_width - corridor - _COLUMN_MIN * 2.0) * 0.5)
		remaining = content_width - corridor - side_pad * 2.0
	var slot := remaining * 0.5
	return {
		"left_x": side_pad,
		"left_width": slot,
		"corridor_x": side_pad + slot,
		"corridor_width": corridor,
		"right_x": side_pad + slot + corridor,
		"right_slot_width": slot,
		"right_inner_width": slot,
	}


func apply_column_layout() -> void:
	_apply_column_layout()


func get_column_layout() -> Dictionary:
	if _left_col == null or _corridor == null or _right_col == null:
		return {}
	return {
		"left_x": _left_col.position.x,
		"left_width": _left_col.size.x,
		"corridor_width": _corridor.size.x,
		"right_inner_width": _right_col.size.x,
		"left_rect": _left_col.get_rect(),
		"corridor_rect": _corridor.get_rect(),
		"right_rect": _right_scroll.get_rect() if _right_scroll != null else _right_col.get_rect(),
	}


func get_center_corridor_global_rect() -> Rect2:
	if _corridor != null:
		return _corridor.get_global_rect()
	return Rect2()


func reload_from_disk() -> void:
	GameSettingsScript.reset_cache()
	settings = GameSettingsScript.get_settings()
	_reset_armed = false
	_refresh_all()
	apply_ui_scale_factor(settings.ui_scale)


func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_left"):
		_cycle_focused(-1)
		return true
	if event.is_action_pressed("ui_right"):
		_cycle_focused(1)
		return true
	if event.is_action_pressed("ui_up"):
		_move_focus_vertical(-1)
		return true
	if event.is_action_pressed("ui_down"):
		_move_focus_vertical(1)
		return true
	if event.is_action_pressed("ui_focus_next"):
		_switch_column(1)
		return true
	if event.is_action_pressed("ui_focus_prev"):
		_switch_column(-1)
		return true
	return false


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_value_labels.clear()
	_option_rows.clear()
	_row_arrow_buttons.clear()
	_columns_host = null
	_left_col = null
	_corridor = null
	_right_scroll = null
	_right_col = null

	var margin := MarginContainer.new()
	margin.name = "Root"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin_h: int = _horizontal_margin()
	var margin_top: int = 12 if embedded_in_pause else 20
	var margin_bottom: int = 16 if embedded_in_pause else 28
	margin.add_theme_constant_override("margin_left", margin_h)
	margin.add_theme_constant_override("margin_top", margin_top)
	margin.add_theme_constant_override("margin_right", margin_h)
	margin.add_theme_constant_override("margin_bottom", margin_bottom)
	add_child(margin)

	var root_column := VBoxContainer.new()
	root_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_column.add_theme_constant_override("separation", 10 if embedded_in_pause else 12)
	margin.add_child(root_column)

	var top_bar := Control.new()
	top_bar.custom_minimum_size = Vector2(0, 48 if embedded_in_pause else 64)
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_column.add_child(top_bar)

	var title := _make_label("OPTIONS", 28 if embedded_in_pause else 36, _TEXT)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	title.position = Vector2(0, 6)
	top_bar.add_child(title)

	_back_button = Button.new()
	_back_button.text = "BACK" if embedded_in_pause else "△\nBACK"
	_back_button.flat = true
	_back_button.focus_mode = Control.FOCUS_ALL
	_back_button.add_theme_font_size_override("font_size", 18 if embedded_in_pause else 20)
	_back_button.add_theme_color_override("font_color", _MUTED)
	_back_button.add_theme_color_override("font_hover_color", _ACCENT)
	_apply_flat_button_hover(_back_button)
	_back_button.custom_minimum_size = Vector2(110, 44 if embedded_in_pause else 56)
	_back_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_back_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_back_button.offset_left = -55
	_back_button.offset_right = 55
	_back_button.offset_top = 0
	_back_button.offset_bottom = 44 if embedded_in_pause else 56
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	top_bar.add_child(_back_button)

	_columns_host = Control.new()
	_columns_host.name = "Columns"
	_columns_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns_host.resized.connect(_apply_column_layout)
	root_column.add_child(_columns_host)

	_left_col = VBoxContainer.new()
	_left_col.name = "LeftColumn"
	_left_col.mouse_filter = Control.MOUSE_FILTER_STOP
	_left_col.clip_contents = true
	_left_col.add_theme_constant_override("separation", 6)
	_columns_host.add_child(_left_col)

	_corridor = Control.new()
	_corridor.name = "CenterCorridor"
	_corridor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns_host.add_child(_corridor)

	_right_scroll = ScrollContainer.new()
	_right_scroll.name = "RightColumnScroll"
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_right_scroll.clip_contents = true
	_columns_host.add_child(_right_scroll)

	_right_col = VBoxContainer.new()
	_right_col.name = "RightColumn"
	_right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_col.add_theme_constant_override("separation", 6)
	_right_scroll.add_child(_right_col)

	_left_col.add_child(_make_section_label("AUDIO"))
	_left_col.add_child(_make_option_row("Master Volume", "master"))
	_left_col.add_child(_make_option_row("Music Volume", "music"))
	_left_col.add_child(_make_option_row("SFX Volume", "sfx"))

	_left_col.add_child(_make_section_label("GAMEPLAY"))
	_left_col.add_child(_make_option_row("Default Game Speed", "default_speed"))
	_left_col.add_child(_make_option_row("Grid Visibility", "grid_visibility"))
	_left_col.add_child(_make_option_row("Flow Animations", "flow_animations"))
	_left_col.add_child(_make_option_row("Pause On Focus Loss", "pause_focus"))

	_right_col.add_child(_make_section_label("GAME / DISPLAY"))
	_right_col.add_child(_make_option_row("Window Mode", "window_mode"))
	_right_col.add_child(_make_option_row("Resolution", "resolution"))
	_right_col.add_child(_make_option_row("VSync", "vsync"))
	_right_col.add_child(_make_option_row("FPS Limit", "fps_limit"))
	_right_col.add_child(_make_option_row("UI Scale", "ui_scale"))
	_right_col.add_child(_make_option_row("Screen Shake", "shake"))

	_right_col.add_child(_make_section_label("ACCESSIBILITY"))
	_right_col.add_child(_make_option_row("High Contrast Grid", "high_contrast"))

	var reset_gap := Control.new()
	reset_gap.custom_minimum_size = Vector2(0, 10)
	_right_col.add_child(reset_gap)

	_reset_button = _make_outlined_reset_button()
	_reset_button.pressed.connect(_on_reset_pressed)
	_right_col.add_child(_reset_button)

	_reset_tutorials_button = _make_outlined_reset_button()
	_reset_tutorials_button.text = "RESET TUTORIALS"
	_reset_tutorials_button.pressed.connect(_on_reset_tutorials_pressed)
	_right_col.add_child(_reset_tutorials_button)

	_report_bug_button = _make_outlined_reset_button()
	_report_bug_button.text = "REPORT BUG"
	_report_bug_button.pressed.connect(_on_report_bug_pressed)
	_right_col.add_child(_report_bug_button)

	_apply_column_layout()

	var bottom := Control.new()
	bottom.custom_minimum_size = Vector2(0, 28 if embedded_in_pause else 72)
	bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_column.add_child(bottom)

	_power_anchor = Control.new()
	_power_anchor.name = "PowerAnchor"
	_power_anchor.custom_minimum_size = Vector2(48, 48)
	_power_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_power_anchor.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_power_anchor.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_power_anchor.offset_left = -24
	_power_anchor.offset_right = 24
	_power_anchor.offset_top = -64
	_power_anchor.offset_bottom = -16
	_power_anchor.visible = not embedded_in_pause
	bottom.add_child(_power_anchor)


func _make_section_label(text: String) -> Label:
	var label := _make_label(text, 18, _MUTED)
	label.add_theme_constant_override("margin_top", 4)
	return label


func _horizontal_margin() -> int:
	return 28 if embedded_in_pause else 48


func _apply_column_layout() -> void:
	if _columns_host == null or _left_col == null or _corridor == null or _right_scroll == null:
		return
	var host_size: Vector2 = _columns_host.size
	if host_size.x <= 1.0:
		host_size.x = maxf(1.0, size.x - float(_horizontal_margin()) * 2.0)
	if host_size.y <= 1.0:
		host_size.y = maxf(200.0, size.y - 160.0)
	var geo := compute_column_geometry(host_size.x)
	var left_x: float = float(geo["left_x"])
	var left_w: float = float(geo["left_width"])
	var corridor_x: float = float(geo["corridor_x"])
	var corridor_w: float = float(geo["corridor_width"])
	var right_x: float = float(geo["right_x"])
	var right_slot: float = float(geo["right_slot_width"])
	_left_col.position = Vector2(left_x, 0.0)
	_left_col.size = Vector2(left_w, host_size.y)
	_corridor.position = Vector2(corridor_x, 0.0)
	_corridor.size = Vector2(corridor_w, host_size.y)
	_right_scroll.position = Vector2(right_x, 0.0)
	_right_scroll.size = Vector2(right_slot, host_size.y)


func _make_option_row(label_text: String, key: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, _ROW_HEIGHT)
	panel.add_theme_stylebox_override("panel", _card_style(_ROW_FOCUS, Color(1, 1, 1, 0.0), 0.0))

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", _OPTION_ROW_PAD_H)
	pad.add_theme_constant_override("margin_right", _OPTION_ROW_PAD_H)
	pad.add_theme_constant_override("margin_top", _OPTION_ROW_PAD_V)
	pad.add_theme_constant_override("margin_bottom", _OPTION_ROW_PAD_V)
	panel.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	pad.add_child(row)

	var label := _make_label(label_text.to_upper(), 17, _MUTED)
	label.custom_minimum_size = Vector2(_LABEL_WIDTH, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	row.add_child(label)

	var prev_btn := _make_arrow_button("<", func() -> void: _on_cycle(key, -1))
	row.add_child(prev_btn)

	var value_panel := PanelContainer.new()
	value_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_panel.custom_minimum_size = Vector2(_VALUE_MIN_WIDTH, 0)
	var value_style := _card_style(_ACCENT_DIM, _ACCENT, 1.0)
	value_style.content_margin_left = 10
	value_style.content_margin_right = 10
	value_style.content_margin_top = 3
	value_style.content_margin_bottom = 3
	value_panel.add_theme_stylebox_override("panel", value_style)
	row.add_child(value_panel)

	var value_label := _make_label("—", 18, _TEXT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_panel.add_child(value_label)

	var next_btn := _make_arrow_button(">", func() -> void: _on_cycle(key, 1))
	row.add_child(next_btn)

	_value_labels[key] = value_label
	_option_rows[key] = panel
	_row_arrow_buttons[key] = [prev_btn, next_btn]
	panel.gui_input.connect(_on_row_gui_input.bind(key))
	return panel


func _make_outlined_reset_button() -> Button:
	var button := Button.new()
	button.text = "RESET DEFAULTS"
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, 40)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", _MUTED)
	button.add_theme_color_override("font_hover_color", _ACCENT)
	var normal := _card_style(Color(0, 0, 0, 0), _MUTED, 1.0)
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := _card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.18), _ACCENT, 1.5)
	hover.content_margin_left = 12
	hover.content_margin_right = 12
	hover.content_margin_top = 8
	hover.content_margin_bottom = 8
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)
	return button


func _on_row_gui_input(event: InputEvent, key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_focused_row_key = key
		_refresh_row_highlights()


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _make_text_button(text: String, font_size: int, colour: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", colour)
	button.add_theme_color_override("font_hover_color", _ACCENT)
	_apply_flat_button_hover(button)
	return button


func _apply_flat_button_hover(button: Button) -> void:
	if button == null:
		return
	button.add_theme_color_override("font_hover_color", _ACCENT)
	button.add_theme_color_override("font_pressed_color", _ACCENT)
	button.add_theme_stylebox_override(
		"normal",
		_card_style(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.08), 1.0),
	)
	button.add_theme_stylebox_override(
		"hover",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.22), _ACCENT, 1.5),
	)
	button.add_theme_stylebox_override(
		"pressed",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.32), _ACCENT, 1.5),
	)
	button.add_theme_stylebox_override(
		"focus",
		_card_style(Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.12), Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.8), 1.0),
	)


func _make_arrow_button(text: String, callback: Callable) -> Button:
	var button := _make_text_button(text, 22, _ACCENT)
	button.custom_minimum_size = Vector2(36, 36)
	button.pressed.connect(callback)
	return button


func _card_style(bg: Color, border: Color, border_width: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if border_width > 0.0:
		style.border_color = border
		style.set_border_width_all(int(border_width))
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style


func _refresh_all() -> void:
	if settings == null:
		settings = GameSettingsScript.get_settings()
	_set_value("master", GameSettingsScript.volume_label(settings.master_volume))
	_set_value("music", GameSettingsScript.volume_label(settings.music_volume))
	_set_value("sfx", GameSettingsScript.volume_label(settings.sfx_volume))
	_set_value("window_mode", GameSettingsScript.window_mode_label(settings.window_mode))
	_set_value("resolution", GameSettingsScript.resolution_label(settings.resolution_index))
	_set_value("vsync", GameSettingsScript.on_off_label(settings.vsync))
	_set_value("fps_limit", GameSettingsScript.fps_limit_label(settings.fps_limit))
	_set_value("ui_scale", GameSettingsScript.ui_scale_label(settings.ui_scale))
	_set_value("shake", GameSettingsScript.screen_shake_label(settings.screen_shake))
	_set_value("default_speed", GameSettingsScript.default_game_speed_label(settings.default_game_speed))
	_set_value("grid_visibility", GameSettingsScript.grid_visibility_label(settings.grid_visibility))
	_set_value("flow_animations", GameSettingsScript.flow_animations_label(settings.flow_animations))
	_set_value("pause_focus", GameSettingsScript.on_off_label(settings.pause_on_focus_loss))
	_set_value("high_contrast", GameSettingsScript.on_off_label(settings.high_contrast_grid))
	_set_row_enabled("resolution", settings.is_resolution_editable())
	if _reset_button != null:
		_reset_button.text = "CONFIRM RESET?" if _reset_armed else "RESET DEFAULTS"
		_reset_button.add_theme_color_override(
			"font_color",
			_ACCENT if _reset_armed else _MUTED,
		)
	_refresh_row_highlights()


func _set_value(key: String, text: String) -> void:
	if _value_labels.has(key):
		_value_labels[key].text = text


func _set_row_enabled(key: String, enabled: bool) -> void:
	if not _option_rows.has(key):
		return
	var panel: PanelContainer = _option_rows[key]
	panel.modulate = Color(1, 1, 1, 1) if enabled else Color(1, 1, 1, 0.45)
	if _value_labels.has(key):
		_value_labels[key].add_theme_color_override("font_color", _TEXT if enabled else _DISABLED)
	if _row_arrow_buttons.has(key):
		for button in _row_arrow_buttons[key]:
			button.disabled = not enabled
			button.modulate = Color(1, 1, 1, 1) if enabled else Color(1, 1, 1, 0.35)


func _refresh_row_highlights() -> void:
	for key in _option_rows.keys():
		var panel: PanelContainer = _option_rows[key]
		var focused: bool = key == _focused_row_key
		panel.add_theme_stylebox_override(
			"panel",
			_card_style(
				Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.14 if focused else 0.04),
				_ACCENT if focused else Color(1, 1, 1, 0.0),
				1.0 if focused else 0.0,
			),
		)


func _on_cycle(key: String, step: int) -> void:
	_focused_row_key = key
	if key == "resolution" and settings != null and not settings.is_resolution_editable():
		_refresh_all()
		return
	_apply_cycle(key, step)
	_reset_armed = false
	_refresh_all()


func _apply_cycle(key: String, step: int) -> void:
	if settings == null:
		return
	match key:
		"master":
			settings.cycle_master_volume(step)
		"music":
			settings.cycle_music_volume(step)
		"sfx":
			settings.cycle_sfx_volume(step)
		"window_mode":
			settings.cycle_window_mode(step)
		"resolution":
			settings.cycle_resolution(step)
		"vsync":
			settings.cycle_vsync(step)
		"fps_limit":
			settings.cycle_fps_limit(step)
		"ui_scale":
			settings.cycle_ui_scale(step)
			apply_ui_scale_factor(settings.ui_scale)
		"shake":
			settings.cycle_screen_shake(step)
		"default_speed":
			settings.cycle_default_game_speed(step)
		"grid_visibility":
			settings.cycle_grid_visibility(step)
		"flow_animations":
			settings.cycle_flow_animations(step)
		"pause_focus":
			settings.cycle_pause_on_focus_loss(step)
		"high_contrast":
			settings.cycle_high_contrast_grid(step)


func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		_refresh_all()
		return
	settings.reset_to_defaults()
	settings.apply_all()
	settings.save()
	apply_ui_scale_factor(settings.ui_scale)
	_reset_armed = false
	_refresh_all()


func _on_report_bug_pressed() -> void:
	BugReportPanelScript.present(get_tree())


func _on_reset_tutorials_pressed() -> void:
	var TutorialServiceScript = preload("../tutorial/tutorial_service.gd")
	TutorialServiceScript.clear_all_seen_tutorials()
	if _reset_tutorials_button != null:
		_reset_tutorials_button.text = "TUTORIALS CLEARED"
		get_tree().create_timer(1.2).timeout.connect(func() -> void:
			if _reset_tutorials_button != null and is_instance_valid(_reset_tutorials_button):
				_reset_tutorials_button.text = "RESET TUTORIALS"
		)


func _cycle_focused(step: int) -> void:
	_on_cycle(_focused_row_key, step)


func _move_focus_vertical(vertical_step: int) -> void:
	var column: Array[String] = _column_for_key(_focused_row_key)
	var index: int = column.find(_focused_row_key)
	if index < 0:
		_focused_row_key = _LEFT_KEYS[0]
		_refresh_row_highlights()
		return
	var next: int = index + vertical_step
	if next < 0:
		if _back_button != null:
			_back_button.grab_focus()
		return
	if next >= column.size():
		if column == _RIGHT_KEYS and _reset_button != null:
			_reset_button.grab_focus()
		return
	_focused_row_key = column[next]
	_refresh_row_highlights()


func _switch_column(direction: int) -> void:
	var left_index: int = _LEFT_KEYS.find(_focused_row_key)
	var right_index: int = _RIGHT_KEYS.find(_focused_row_key)
	if direction > 0 and left_index >= 0:
		_focused_row_key = _RIGHT_KEYS[mini(left_index, _RIGHT_KEYS.size() - 1)]
	elif direction < 0 and right_index >= 0:
		_focused_row_key = _LEFT_KEYS[mini(right_index, _LEFT_KEYS.size() - 1)]
	else:
		return
	_refresh_row_highlights()


func _column_for_key(key: String) -> Array[String]:
	if _RIGHT_KEYS.find(key) >= 0:
		return _RIGHT_KEYS
	return _LEFT_KEYS
