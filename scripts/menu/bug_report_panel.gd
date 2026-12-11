extends Control
## Overlay modal for writing a local bug report. Built in code to match Options styling.
class_name BugReportPanel

const BugReportManagerScript = preload("res://scripts/debug/bug_report_manager.gd")
const BugReportScreenshotScript = preload("res://scripts/debug/bug_report_screenshot.gd")
const BugReportLoggerScript = preload("res://scripts/debug/bug_report_logger.gd")
const BugReportUploaderScript = preload("res://scripts/debug/bug_report_uploader.gd")
const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const GlobalColoursScript = preload("res://autoloader/GlobalColours.gd")

const OVERLAY_NAME := "BugReportOverlay"
const OVERLAY_LAYER := 80

const _TEXT := Color(0.92, 0.92, 0.92)
const _MUTED := Color(0.58, 0.60, 0.68)
const _ACCENT := GlobalColoursScript.TIER_FILL[4]
const _DANGER := GlobalColoursScript.ACCENT_DANGER
const _PANEL_BG := GlobalColoursScript.BG_PANEL_SECONDARY
const _BORDER := GlobalColoursScript.BORDER
const _ROW_FOCUS := Color(1.0, 1.0, 1.0, 0.06)
const _TITLE_TO_SECTION := 16
const _LABEL_TO_FIELD := 10
const _SECTION_GAP := 16
const _FIELD_TO_CHECKBOX := 12
const _CHECKBOX_TO_BUTTONS := 12
const _BUTTON_GAP := 12
const _INPUT_PAD_H := 12
const _INPUT_PAD_V := 8
const _CHECK_ROW_PAD_LEFT := 16
const _CHECK_ROW_PAD_RIGHT := 12
const _CHECK_ROW_PAD_V := 6
const _CHECK_ROW_HEIGHT := 42
const _BUTTON_HEIGHT := 40

var _form_box: VBoxContainer
var _success_box: VBoxContainer
var _description_edit: TextEdit
var _steps_edit: TextEdit
var _include_screenshot: CheckBox
var _validation_label: Label
var _save_button: Button
var _cancel_button: Button
var _success_title: Label
var _success_id_label: Label
var _success_path_label: Label
var _saved_report_path: String = ""
var _saving: bool = false
var _submitted: bool = false


static func is_open(tree: SceneTree) -> bool:
	return tree != null and tree.root.get_node_or_null(OVERLAY_NAME) != null


static func present(tree: SceneTree) -> void:
	if tree == null or is_open(tree):
		return
	var overlay := CanvasLayer.new()
	overlay.name = OVERLAY_NAME
	overlay.layer = OVERLAY_LAYER
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := new()
	overlay.add_child(panel)
	tree.root.add_child(overlay)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("ui_scale_root")
	_build_ui()
	var settings = GameSettingsScript.get_settings()
	if settings != null:
		apply_ui_scale_factor(settings.ui_scale)
	set_process_input(true)
	if _description_edit != null:
		_description_edit.grab_focus()


func apply_ui_scale_factor(factor: float) -> void:
	var card := get_node_or_null("Center/Card") as Control
	if card != null:
		card.scale = Vector2(factor, factor)


func _input(event: InputEvent) -> void:
	if not visible or _saving:
		return
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	var overlay := get_parent()
	if overlay != null:
		overlay.queue_free()
	else:
		queue_free()


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.05, 0.06, 0.1, 0.92)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.name = "Card"
	card.custom_minimum_size = Vector2(640, 520)
	card.add_theme_stylebox_override("panel", _card_style(_PANEL_BG, _BORDER, 1.0))
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	card.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", _TITLE_TO_SECTION)
	margin.add_child(root)

	var title := _make_label("REPORT BUG", 28, _TEXT)
	root.add_child(title)

	_form_box = VBoxContainer.new()
	_form_box.name = "Form"
	_form_box.add_theme_constant_override("separation", 0)
	_form_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_form_box)

	_form_box.add_child(_make_label("WHAT HAPPENED?", 17, _MUTED))
	_form_box.add_child(_make_gap(_LABEL_TO_FIELD))
	_description_edit = _make_text_edit("Describe the bug…")
	_description_edit.custom_minimum_size = Vector2(0, 120)
	_form_box.add_child(_description_edit)

	_validation_label = _make_label("", 15, _DANGER)
	_validation_label.visible = false
	_form_box.add_child(_validation_label)

	_form_box.add_child(_make_gap(_SECTION_GAP))
	_form_box.add_child(_make_label("WHAT WERE YOU DOING?", 17, _MUTED))
	_form_box.add_child(_make_gap(_LABEL_TO_FIELD))
	_steps_edit = _make_text_edit("Optional — what were you doing when it happened?")
	_steps_edit.custom_minimum_size = Vector2(0, 88)
	_form_box.add_child(_steps_edit)

	_form_box.add_child(_make_gap(_FIELD_TO_CHECKBOX))
	_form_box.add_child(_make_screenshot_row())

	_form_box.add_child(_make_gap(_CHECKBOX_TO_BUTTONS))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", _BUTTON_GAP)
	buttons.custom_minimum_size = Vector2(0, _BUTTON_HEIGHT)
	_form_box.add_child(buttons)
	_cancel_button = _make_button("Cancel", false)
	_save_button = _make_button("Send Report", true)
	_cancel_button.pressed.connect(_close)
	_save_button.pressed.connect(_on_save_pressed)
	buttons.add_child(_cancel_button)
	buttons.add_child(_save_button)

	_success_box = VBoxContainer.new()
	_success_box.name = "Success"
	_success_box.visible = false
	_success_box.add_theme_constant_override("separation", 14)
	_success_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_success_box)

	_success_title = _make_label("Bug report sent. Thank you.", 22, _TEXT)
	_success_box.add_child(_success_title)
	_success_id_label = _make_label("", 15, _MUTED)
	_success_id_label.visible = false
	_success_id_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_success_box.add_child(_success_id_label)
	_success_path_label = _make_label("", 15, _MUTED)
	_success_path_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_success_box.add_child(_success_path_label)

	var success_buttons := HBoxContainer.new()
	success_buttons.alignment = BoxContainer.ALIGNMENT_END
	success_buttons.add_theme_constant_override("separation", 12)
	_success_box.add_child(success_buttons)
	var copy_button := _make_button("Copy Report Location", false)
	var close_button := _make_button("Close", true)
	copy_button.pressed.connect(_on_copy_path_pressed)
	close_button.pressed.connect(_close)
	success_buttons.add_child(copy_button)
	success_buttons.add_child(close_button)


func _make_text_edit(placeholder: String) -> TextEdit:
	var edit := TextEdit.new()
	edit.placeholder_text = placeholder
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.add_theme_font_size_override("font_size", 17)
	edit.add_theme_color_override("font_color", _TEXT)
	var normal := _input_style(Color(0.08, 0.1, 0.14, 1), _BORDER)
	var focus := _input_style(Color(0.1, 0.12, 0.18, 1), _ACCENT)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_stylebox_override("read_only", normal)
	return edit


func _make_screenshot_row() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(0, _CHECK_ROW_HEIGHT)
	panel.add_theme_stylebox_override("panel", _card_style(_ROW_FOCUS, Color(1, 1, 1, 0.0), 0.0))

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", _CHECK_ROW_PAD_LEFT)
	pad.add_theme_constant_override("margin_right", _CHECK_ROW_PAD_RIGHT)
	pad.add_theme_constant_override("margin_top", _CHECK_ROW_PAD_V)
	pad.add_theme_constant_override("margin_bottom", _CHECK_ROW_PAD_V)
	panel.add_child(pad)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 8)
	pad.add_child(row)

	_include_screenshot = CheckBox.new()
	_include_screenshot.text = "Include screenshot"
	_include_screenshot.button_pressed = true
	_include_screenshot.focus_mode = Control.FOCUS_ALL
	_include_screenshot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_include_screenshot.add_theme_font_size_override("font_size", 17)
	_include_screenshot.add_theme_color_override("font_color", _TEXT)
	_include_screenshot.add_theme_color_override("font_hover_color", _ACCENT)
	_include_screenshot.add_theme_constant_override("h_separation", 8)
	row.add_child(_include_screenshot)
	return panel


func _make_gap(height: int) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _input_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := _card_style(bg, border, 1.0)
	style.content_margin_left = _INPUT_PAD_H
	style.content_margin_right = _INPUT_PAD_H
	style.content_margin_top = _INPUT_PAD_V
	style.content_margin_bottom = _INPUT_PAD_V
	return style


func _make_button(text: String, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.custom_minimum_size = Vector2(0, _BUTTON_HEIGHT)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 18)
	var normal := _card_style(
		Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.85) if primary else Color(0.14, 0.16, 0.22, 0.95),
		_ACCENT if primary else Color(1, 1, 1, 0.08),
		1.0,
	)
	normal.content_margin_left = 16
	normal.content_margin_right = 16
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate()
	hover.bg_color = Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 1.0) if primary else Color(_ACCENT.r, _ACCENT.g, _ACCENT.b, 0.22)
	hover.border_color = _ACCENT
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", Color(0.12, 0.1, 0.08, 1) if primary else _TEXT)
	button.add_theme_color_override("font_hover_color", Color(0.12, 0.1, 0.08, 1) if primary else _TEXT)
	return button


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _card_style(bg: Color, border: Color, border_width: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	if border_width > 0.0:
		style.border_color = border
		style.set_border_width_all(int(border_width))
	style.set_corner_radius_all(8)
	return style


func _on_save_pressed() -> void:
	if _saving or _submitted:
		return
	var description := _description_edit.text if _description_edit != null else ""
	if not BugReportManagerScript.validate_description(description).is_empty():
		_validation_label.text = "Please describe what happened."
		_validation_label.show()
		if _description_edit != null:
			_description_edit.grab_focus()
		return
	_validation_label.hide()
	_saving = true
	_set_send_busy(true)
	var screenshot: Image = null
	var include_shot: bool = _include_screenshot != null and _include_screenshot.button_pressed
	if include_shot:
		screenshot = await _capture_screenshot()
	var steps := _steps_edit.text if _steps_edit != null else ""
	var result: Dictionary = BugReportManagerScript.save_report(description, steps, include_shot, screenshot)
	if not bool(result.get("ok", false)):
		BugReportLoggerScript.record_error("Save failed: %s" % String(result.get("error", "unknown")))
		_validation_label.text = "Could not save the report. Please try again."
		_validation_label.show()
		_saving = false
		_set_send_busy(false)
		return
	_submitted = true
	var upload: Dictionary = await BugReportUploaderScript.upload_saved_report(String(result.get("path", "")), self)
	_saving = false
	_show_result(result, upload)


func _capture_screenshot() -> Image:
	var snapshot: Dictionary = BugReportScreenshotScript.hide_obstructing_ui(self, get_tree())
	var image: Image = null
	var tree := get_tree()
	if tree != null:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	image = BugReportScreenshotScript.capture_viewport(get_viewport())
	BugReportScreenshotScript.restore_obstructing_ui(snapshot)
	return image


func _set_send_busy(busy: bool) -> void:
	if _save_button != null:
		_save_button.disabled = busy
		_save_button.text = "Sending..." if busy else "Send Report"
	if _cancel_button != null:
		_cancel_button.disabled = busy


func _show_result(saved: Dictionary, upload: Dictionary) -> void:
	_saved_report_path = String(saved.get("path", ""))
	var uploaded := bool(upload.get("ok", false))
	if _success_title != null:
		_success_title.text = (
			"Bug report sent. Thank you."
			if uploaded
			else "Could not send the report. A local copy was saved."
		)
	if _success_id_label != null:
		var report_id := String(upload.get("report_id", ""))
		if uploaded and OS.is_debug_build() and not report_id.is_empty():
			_success_id_label.text = "ID: %s" % report_id
			_success_id_label.visible = true
		else:
			_success_id_label.visible = false
	var display_path := ProjectSettings.globalize_path(_saved_report_path)
	if display_path.is_empty():
		display_path = _saved_report_path
	if _success_path_label != null:
		_success_path_label.text = display_path
	if _form_box != null:
		_form_box.hide()
	if _success_box != null:
		_success_box.show()


func _on_copy_path_pressed() -> void:
	var display_path := ProjectSettings.globalize_path(_saved_report_path)
	if display_path.is_empty():
		display_path = _saved_report_path
	if display_path.is_empty():
		return
	DisplayServer.clipboard_set(display_path)
