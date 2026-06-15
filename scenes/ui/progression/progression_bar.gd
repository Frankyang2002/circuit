extends Control
class_name ProgressionBar

const ProgressionBarMath = preload("../../../scripts/progression/progression_bar_math.gd")
const MilestoneTickScene = preload("res://scenes/ui/progression/milestone_tick.tscn")

@onready var title_label: Label = $TitleLabel
@onready var progress_text: Label = $ProgressText
@onready var bar_container: Control = $BarContainer
@onready var progress_bar: ProgressBar = $BarContainer/ProgressBar
@onready var tick_overlay: Control = $BarContainer/TickOverlay

const TWEEN_DURATION: float = 0.35
const TICK_WIDTH: float = 8.0

var _displayed_ratio: float = 0.0
var _displayed_max: int = 100
var _displayed_total: int = 0
var _active_tween: Tween = null
var _tick_nodes: Array = []
var _last_milestones: Array = []


func _ready() -> void:
	_apply_anchor_top_center()
	if progress_bar != null:
		progress_bar.min_value = 0.0
		progress_bar.max_value = 1.0
		progress_bar.value = 0.0
		progress_bar.show_percentage = false
	resized.connect(_on_resized)


func _apply_anchor_top_center() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	offset_left = -280.0
	offset_right = 280.0
	offset_top = 12.0
	offset_bottom = 72.0


func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var total: int = int(snapshot.get("total_progress", 0))
	var target: int = int(snapshot.get("current_super_target", 1))
	var ratio: float = float(snapshot.get("display_ratio", 0.0))
	var milestones: Array = snapshot.get("milestones", [])
	_last_milestones = milestones.duplicate(true)

	if title_label != null:
		title_label.text = "GRID DEVELOPMENT"
	if progress_text != null:
		progress_text.text = "%d / %d" % [total, target]

	_rebuild_ticks(milestones)
	_tween_to_ratio(total, target, ratio)


func _tween_to_ratio(total: int, target: int, ratio: float) -> void:
	var zoom_out: bool = target > _displayed_max and total == _displayed_total
	_kill_tween()
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_CUBIC)
	_active_tween.set_ease(Tween.EASE_OUT)

	if zoom_out:
		var start_ratio: float = _displayed_ratio
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(value, _displayed_max, total),
			start_ratio,
			1.0,
			TWEEN_DURATION * 0.35,
		)
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(1.0, int(value), total),
			float(_displayed_max),
			float(target),
			TWEEN_DURATION * 0.65,
		)
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(value, target, total),
			1.0,
			ratio,
			TWEEN_DURATION * 0.35,
		)
	else:
		_active_tween.tween_method(
			func(value: float) -> void:
				_set_bar_visual(value, target, total),
			_displayed_ratio,
			ratio,
			TWEEN_DURATION,
		)

	_active_tween.finished.connect(func() -> void:
		_displayed_ratio = ratio
		_displayed_max = target
		_displayed_total = total
		_set_bar_visual(ratio, target, total)
	)


func _set_bar_visual(ratio: float, target: int, total: int) -> void:
	_displayed_ratio = ratio
	if progress_bar != null:
		progress_bar.value = clampf(ratio, 0.0, 1.0)
	if progress_text != null:
		progress_text.text = "%d / %d" % [total, target]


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
		var normalized: float = float(data.get("normalized_position", 0.0))
		var x: float = ProgressionBarMath.tick_position_x(
			normalized,
			usable_width,
			TICK_WIDTH,
		)
		tick.position = Vector2(x, tick_overlay.size.y)


func _on_resized() -> void:
	if not _last_milestones.is_empty():
		_position_ticks(_last_milestones)


func _kill_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
