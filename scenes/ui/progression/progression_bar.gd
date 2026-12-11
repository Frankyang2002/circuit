extends Control
class_name ProgressionBar

const ProgressionBarMath = preload("../../../scripts/progression/progression_bar_math.gd")
const MilestoneTickScene = preload("res://scenes/ui/progression/milestone_tick.tscn")

@onready var title_label: Label = $VBox/HeaderRow/TitleLabel
@onready var progress_text: Label = $VBox/HeaderRow/ProgressText
@onready var bar_container: Control = $VBox/BarContainer
@onready var progress_bar: ProgressBar = $VBox/BarContainer/ProgressBar
@onready var tick_overlay: Control = $VBox/BarContainer/TickOverlay

const TWEEN_DURATION: float = 0.35
const TICK_WIDTH: float = 8.0

var _displayed_ratio: float = 0.0
var _displayed_max: int = 100
var _displayed_start: int = 0
var _displayed_total: int = 0
var _active_tween: Tween = null
var _tick_nodes: Array = []
var _last_milestones: Array = []
var _bar_mode: String = "cycle"
var _campaign_stars_earned: int = 0
var _embedded: bool = false
var _endpoint_label: Label = null
var _endpoint_label_text: String = "MAJOR"


func _ready() -> void:
	if not _embedded:
		_apply_anchor_top_center()
	_ensure_endpoint_label()
	if progress_bar != null:
		progress_bar.min_value = 0.0
		progress_bar.max_value = 1.0
		progress_bar.value = 0.0
		progress_bar.show_percentage = false
		_style_progress_bar()
	resized.connect(_on_resized)
	if bar_container != null:
		bar_container.resized.connect(_on_resized)


func configure_embedded() -> void:
	_embedded = true
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(160, 40)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _apply_anchor_top_center() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	offset_left = -280.0
	offset_right = 280.0
	offset_top = 12.0
	offset_bottom = 72.0


func _style_progress_bar() -> void:
	if progress_bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#202B3A")
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#91AE68")
	fill.set_corner_radius_all(3)
	progress_bar.add_theme_stylebox_override("background", bg)
	progress_bar.add_theme_stylebox_override("fill", fill)


func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	_ensure_endpoint_label()
	var total: int = int(snapshot.get("total_progress", 0))
	var target: int = int(snapshot.get("current_super_target", 1))
	var start: int = int(snapshot.get("display_start", 0))
	var ratio: float = float(snapshot.get("display_ratio", 0.0))
	_bar_mode = String(snapshot.get("bar_mode", "cycle"))
	_campaign_stars_earned = int(snapshot.get("campaign_stars_earned", 0))
	_endpoint_label_text = String(snapshot.get("endpoint_label", "MAJOR"))
	var milestones: Array = _visible_ticks(snapshot.get("milestones", []))
	_last_milestones = milestones

	if title_label != null:
		title_label.text = "GRID DEVELOPMENT"
	_update_endpoint_label()

	_rebuild_ticks(milestones)
	_tween_to_ratio(total, start, target, ratio)


func _tween_to_ratio(total: int, start: int, target: int, ratio: float) -> void:
	var zoom_out: bool = target > _displayed_max and total == _displayed_total
	var range_shift: bool = start != _displayed_start
	_kill_tween()
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_CUBIC)
	_active_tween.set_ease(Tween.EASE_OUT)

	if zoom_out or range_shift:
		var start_ratio: float = _displayed_ratio
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(value, _displayed_start, _displayed_max, total),
			start_ratio,
			1.0,
			TWEEN_DURATION * 0.35,
		)
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(1.0, start, int(value), total),
			float(_displayed_max),
			float(target),
			TWEEN_DURATION * 0.65,
		)
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(value, start, target, total),
			1.0,
			ratio,
			TWEEN_DURATION * 0.35,
		)
	else:
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(value, start, target, total),
			_displayed_ratio,
			ratio,
			TWEEN_DURATION,
		)

	_active_tween.finished.connect(func() -> void:
		_displayed_ratio = ratio
		_displayed_max = target
		_displayed_start = start
		_displayed_total = total
		_set_bar_visual(ratio, start, target, total)
	)


func _set_bar_visual(ratio: float, start: int, target: int, total: int) -> void:
	_displayed_ratio = ratio
	if progress_bar != null:
		progress_bar.value = clampf(ratio, 0.0, 1.0)
	if progress_text != null:
		var span: int = maxi(1, target - start)
		var current: int = clampi(total - start, 0, span)
		progress_text.text = "%d / %d" % [current, span]


func _rebuild_ticks(milestones: Array) -> void:
	for node in _tick_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_tick_nodes.clear()
	if tick_overlay == null:
		return
	for raw in milestones:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = raw
		var tick = MilestoneTickScene.instantiate()
		tick_overlay.add_child(tick)
		tick.configure(
			int(data.get("reward_type", 0)),
			String(data.get("state", "UPCOMING")),
			String(data.get("marker_kind", "reward")),
		)
		_tick_nodes.append(tick)
	_position_ticks(milestones)


func _position_ticks(milestones: Array) -> void:
	if tick_overlay == null or bar_container == null:
		return
	var usable_width: float = maxf(1.0, tick_overlay.size.x)
	if usable_width <= 1.0:
		usable_width = maxf(1.0, bar_container.size.x - 16.0)
	for i in range(mini(_tick_nodes.size(), milestones.size())):
		var tick: Control = _tick_nodes[i] as Control
		var data: Dictionary = milestones[i]
		if tick == null:
			continue
		var normalized: float = float(data.get("bar_normalized_position", data.get("normalized_position", 0.0)))
		var x: float = ProgressionBarMath.tick_position_x(
			normalized,
			usable_width,
			TICK_WIDTH,
		)
		tick.position = Vector2(x, maxf(0.0, tick_overlay.size.y - 4.0))


func _on_resized() -> void:
	if not _last_milestones.is_empty():
		_position_ticks(_last_milestones)


func _kill_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null


func _ensure_endpoint_label() -> void:
	if _endpoint_label != null or bar_container == null:
		return
	var vbox: VBoxContainer = $VBox as VBoxContainer
	if vbox == null:
		return
	var bar_index: int = bar_container.get_index()
	var bar_row := HBoxContainer.new()
	bar_row.name = "BarRow"
	bar_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_row.add_theme_constant_override("separation", 8)
	vbox.remove_child(bar_container)
	bar_row.add_child(bar_container)
	bar_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_endpoint_label = Label.new()
	_endpoint_label.name = "EndpointLabel"
	_endpoint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_endpoint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_endpoint_label.custom_minimum_size = Vector2(60, 0)
	_endpoint_label.add_theme_font_size_override("font_size", 15)
	bar_row.add_child(_endpoint_label)
	vbox.add_child(bar_row)
	vbox.move_child(bar_row, bar_index)
	_update_endpoint_label()


func _update_endpoint_label() -> void:
	if _endpoint_label == null:
		return
	_endpoint_label.visible = true
	_endpoint_label.text = _endpoint_label_text
	if _endpoint_label_text == "SUPER":
		_endpoint_label.add_theme_color_override("font_color", Color("#C44A4A"))
	else:
		_endpoint_label.add_theme_color_override("font_color", Color("#E0C65A"))


func _visible_ticks(milestones: Array) -> Array:
	var visible: Array = []
	for raw in milestones:
		if not (raw is Dictionary):
			continue
		var data: Dictionary = (raw as Dictionary).duplicate(true)
		var kind: String = String(data.get("marker_kind", "reward"))
		if kind == "star":
			continue
		visible.append(data)
	return visible
