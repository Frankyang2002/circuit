extends Control
class_name LevelCarousel

signal back_requested
signal level_launch_requested(level: LevelDefinition)

const LevelCarouselCardScript = preload("level_carousel_card.gd")
const LevelCarouselScrubberScript = preload("level_carousel_scrubber.gd")
const LevelSelectLogic = preload("../level_select_logic.gd")

const SIDE_OFFSET_RATIO := 0.84
const SIDE_OFFSET_EXTRA := 48.0
const SLIDE_DURATION := 0.18
const OUTGOING_FADE_DURATION := 0.12
const INCOMING_FADE_DURATION := 0.15
const NAV_BUTTON_WIDTH := 40.0
const NAV_BUTTON_GAP := 24.0
const SIDE_SCALE := 0.76
const SIDE_ALPHA := 0.65
const TOP_CHROME_INSET := 52.0
const BOTTOM_CHROME_INSET := 100.0
const CARD_ASPECT := 520.0 / 760.0
const MAX_CARD_WIDTH := 520.0
const MAX_CARD_HEIGHT := 760.0

var _levels: Array[LevelDefinition] = []
var _selected_index: int = 0
var _slide_active: bool = false
var _active_tween: Tween = null
var _incoming_fade_tween: Tween = null
var _layout_initialized: bool = false

var _stage: Control
var _left_card: LevelCarouselCard
var _center_card: LevelCarouselCard
var _right_card: LevelCarouselCard
var _left_button: Button
var _right_button: Button
var _position_label: Label
var _scrubber_area: Control
var _level_scrubber: Control
var _back_button: Button
var _play_button: Button
var _nav_blocked_until_msec: int = 0
var _transition_input_blocked: bool = false
var _launch_locked: bool = false
var _selected_card_circle_anchor: Marker2D


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	rebuild()
	resized.connect(_on_carousel_resized)


func _on_carousel_resized() -> void:
	if _layout_initialized and not _slide_active and not _launch_locked:
		_apply_slot_layout()
	_layout_scrubber()


func _layout_scrubber() -> void:
	if _scrubber_area == null or _level_scrubber == null:
		return
	_scrubber_area.size = Vector2(size.x, 36.0)
	if _level_scrubber.has_method("layout_for_viewport"):
		_level_scrubber.layout_for_viewport(_scrubber_area.size.x)


func rebuild() -> void:
	if _launch_locked:
		return
	_levels = LevelSelectLogic.get_playable_levels()
	if _levels.is_empty():
		return
	var preferred_id: StringName = LevelSelectLogic.get_last_selected_level_id()
	_selected_index = LevelSelectLogic.initial_selection_index(_levels, preferred_id)
	_refresh_card_content()
	if _level_scrubber != null:
		_level_scrubber.configure(_levels.size(), _selected_index)
	_apply_slot_layout()
	_layout_scrubber()
	_layout_initialized = true
	_set_nav_enabled(true)


func get_selected_level() -> LevelDefinition:
	if _levels.is_empty():
		return null
	return _levels[_selected_index]


func get_selected_level_id() -> StringName:
	var level := get_selected_level()
	return level.level_id if level != null else &""


func is_animating() -> bool:
	return _slide_active


func is_slide_active() -> bool:
	return _slide_active


func launch_selected_level() -> bool:
	if _slide_active or _transition_input_blocked or _launch_locked:
		return false
	var level := get_selected_level()
	if level == null:
		return false
	LevelSelectLogic.set_last_selected_level_id(level.level_id)
	level_launch_requested.emit(level)
	return true


func navigate(delta: int) -> void:
	if _slide_active or _transition_input_blocked or _launch_locked or _levels.is_empty() or not _layout_initialized:
		return
	_kill_incoming_fade()
	_nav_blocked_until_msec = Time.get_ticks_msec() + int(SLIDE_DURATION * 1000.0) + 20
	_animate_step(delta)


func select_level_index(index: int) -> void:
	if _slide_active or _transition_input_blocked or _launch_locked or _levels.is_empty() or not _layout_initialized:
		return
	var wrapped: int = LevelSelectLogic.wrap_index(index, _levels.size())
	if wrapped == _selected_index:
		return
	_kill_incoming_fade()
	_kill_active_tween()
	_slide_active = false
	_selected_index = wrapped
	_refresh_card_content()
	_apply_slot_layout()
	_update_scrubber()
	_set_nav_enabled(true)


func set_transition_input_blocked(blocked: bool) -> void:
	_transition_input_blocked = blocked
	_set_nav_enabled(not blocked and not _slide_active)
	if _back_button != null:
		_back_button.disabled = blocked or _slide_active


func get_selected_card() -> LevelCarouselCard:
	return _center_card


func get_center_card() -> LevelCarouselCard:
	return _center_card


func get_center_card_global_rect() -> Rect2:
	if _center_card == null:
		return Rect2()
	return _center_card.get_global_rect()


func get_selected_card_circle_anchor_global_position() -> Vector2:
	_update_selected_card_circle_anchor()
	if _selected_card_circle_anchor != null:
		return _selected_card_circle_anchor.global_position
	return get_power_hover_global_position()


func get_power_hover_global_position() -> Vector2:
	var rect := get_center_card_global_rect()
	if rect.size == Vector2.ZERO:
		return Vector2.ZERO
	return Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y - 24.0)


func get_center_card_intake_global_position() -> Vector2:
	var rect := get_center_card_global_rect()
	if rect.size == Vector2.ZERO:
		return Vector2.ZERO
	return Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.32)


func commit_for_level_launch() -> void:
	_launch_locked = true
	stop_all_tweens()
	set_transition_input_blocked(true)


func stop_all_tweens() -> void:
	_kill_active_tween()
	_kill_incoming_fade()
	_slide_active = false


func hide_side_cards_for_launch() -> void:
	if _left_card != null:
		_left_card.visible = false
	if _right_card != null:
		_right_card.visible = false
	if _left_button != null:
		_left_button.visible = false
	if _right_button != null:
		_right_button.visible = false
	if _play_button != null:
		_play_button.visible = false
	if _back_button != null:
		_back_button.visible = false


func handle_input(event: InputEvent) -> bool:
	if _transition_input_blocked or _slide_active or not _layout_initialized:
		return false
	if event.is_action_pressed("ui_cancel"):
		back_requested.emit()
		return true
	if event.is_action_pressed("ui_accept"):
		return launch_selected_level()
	if event.is_action_pressed("ui_left"):
		navigate(-1)
		return true
	if event.is_action_pressed("ui_right"):
		navigate(1)
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_A:
				navigate(-1)
				return true
			KEY_D:
				navigate(1)
				return true
			KEY_SPACE:
				return launch_selected_level()
	if event is InputEventMouseButton and event.pressed:
		if Time.get_ticks_msec() < _nav_blocked_until_msec:
			return false
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			navigate(-1)
			return true
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			navigate(1)
			return true
	return false


func _build_ui() -> void:
	_back_button = _make_button("Back")
	_back_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_back_button.offset_left = 16.0
	_back_button.offset_top = 16.0
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	add_child(_back_button)

	_stage = Control.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stage.offset_top = TOP_CHROME_INSET
	_stage.offset_bottom = -BOTTOM_CHROME_INSET
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.resized.connect(_on_stage_resized)
	add_child(_stage)

	_left_card = _make_card(-1)
	_left_card.side_clicked.connect(func(_dir: int) -> void: navigate(-1))
	_stage.add_child(_left_card)

	_center_card = _make_card(0)
	_center_card.center_double_clicked.connect(func() -> void: launch_selected_level())
	_stage.add_child(_center_card)

	_right_card = _make_card(1)
	_right_card.side_clicked.connect(func(_dir: int) -> void: navigate(1))
	_stage.add_child(_right_card)

	_left_button = _make_button("◀")
	_left_button.pressed.connect(func() -> void: navigate(-1))
	_stage.add_child(_left_button)

	_right_button = _make_button("▶")
	_right_button.pressed.connect(func() -> void: navigate(1))
	_stage.add_child(_right_button)

	_position_label = Label.new()
	_position_label.visible = false
	add_child(_position_label)

	_scrubber_area = Control.new()
	_scrubber_area.name = "ScrubberArea"
	_scrubber_area.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_scrubber_area.offset_top = -72.0
	_scrubber_area.offset_bottom = -36.0
	add_child(_scrubber_area)

	_level_scrubber = LevelCarouselScrubberScript.new()
	_level_scrubber.position = Vector2.ZERO
	_level_scrubber.level_index_selected.connect(_on_scrubber_level_selected)
	_scrubber_area.add_child(_level_scrubber)

	_play_button = _make_button("Play")
	_play_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_play_button.offset_top = -34.0
	_play_button.offset_bottom = -6.0
	_play_button.offset_left = -48.0
	_play_button.offset_right = 48.0
	_play_button.pressed.connect(func() -> void: launch_selected_level())
	add_child(_play_button)

	_selected_card_circle_anchor = Marker2D.new()
	_selected_card_circle_anchor.name = "SelectedCardCircleAnchor"
	add_child(_selected_card_circle_anchor)


func _make_card(direction: int) -> LevelCarouselCard:
	var card: LevelCarouselCard = LevelCarouselCardScript.new()
	card.slot_direction = direction
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return card


func _on_stage_resized() -> void:
	if _layout_initialized and not _slide_active and not _launch_locked:
		_apply_slot_layout()


func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	return button


func _card_size() -> Vector2:
	return _base_card_size()


func _base_card_size() -> Vector2:
	var stage_size := _usable_stage_size()
	var max_card_width := minf(stage_size.x * 0.30, MAX_CARD_WIDTH)
	var max_card_height := minf(stage_size.y * 0.72, MAX_CARD_HEIGHT)
	var width := max_card_width
	var height := width / CARD_ASPECT
	if height > max_card_height:
		height = max_card_height
		width = height * CARD_ASPECT
	return Vector2(width, height)


func _side_offset() -> float:
	var card_size := _base_card_size()
	return card_size.x * SIDE_OFFSET_RATIO + SIDE_OFFSET_EXTRA


func _usable_stage_size() -> Vector2:
	if _stage.size.x > 0.0 and _stage.size.y > 0.0:
		return _stage.size
	return Vector2(
		maxf(size.x, 0.0),
		maxf(size.y - TOP_CHROME_INSET - BOTTOM_CHROME_INSET, 0.0),
	)


func _apply_card_sizes() -> void:
	var card_size := _base_card_size()
	for card in [_left_card, _center_card, _right_card]:
		if card != null:
			card.apply_base_size(card_size)


func _slot_positions() -> Dictionary:
	var card_size := _card_size()
	var stage_size := _usable_stage_size()
	var usable_top := 0.0
	var usable_bottom := stage_size.y
	var usable_height := usable_bottom - usable_top
	var card_y := usable_top + (usable_height - card_size.y) * 0.5
	var stage_center_x := stage_size.x * 0.5
	var center_pos := Vector2(
		stage_center_x - card_size.x * 0.5,
		card_y,
	)
	return {
		"left": center_pos + Vector2(-_side_offset(), 0.0),
		"center": center_pos,
		"right": center_pos + Vector2(_side_offset(), 0.0),
	}


func _layout_static() -> void:
	if _stage == null or _center_card == null:
		return
	if _slide_active:
		_cancel_active_transition()
	_apply_slot_layout()
	_slide_active = false
	_layout_initialized = true
	_set_nav_enabled(true)


func _cancel_active_transition() -> void:
	_kill_active_tween()
	_kill_incoming_fade()
	_slide_active = false
	_refresh_card_content()


func _apply_slot_layout() -> void:
	if _launch_locked:
		return
	_apply_card_sizes()
	var slots := _slot_positions()
	_place_card_at_slot(_left_card, slots.left, LevelCarouselCard.VisualState.SIDE, SIDE_ALPHA)
	_place_card_at_slot(_center_card, slots.center, LevelCarouselCard.VisualState.CENTER, 1.0)
	_place_card_at_slot(_right_card, slots.right, LevelCarouselCard.VisualState.SIDE, SIDE_ALPHA)
	_set_side_cards_input_enabled(true)
	_layout_nav_buttons(slots.center)
	_update_selected_card_circle_anchor()


func _layout_nav_buttons(center_slot: Vector2) -> void:
	var card_size := _card_size()
	var card_center_y := center_slot.y + card_size.y * 0.5
	var btn_y := card_center_y - 16.0
	var stage_center_x := _usable_stage_size().x * 0.5
	var half_card := card_size.x * 0.5
	if _left_button != null:
		_left_button.position = Vector2(
			stage_center_x - half_card - NAV_BUTTON_GAP - NAV_BUTTON_WIDTH,
			btn_y,
		)
	if _right_button != null:
		_right_button.position = Vector2(
			stage_center_x + half_card + NAV_BUTTON_GAP,
			btn_y,
		)


func _update_selected_card_circle_anchor() -> void:
	if _selected_card_circle_anchor == null or _center_card == null or _stage == null:
		return
	var card_rect: Rect2 = _center_card.get_global_rect()
	if card_rect.size == Vector2.ZERO:
		return
	_selected_card_circle_anchor.global_position = Vector2(
		card_rect.position.x + card_rect.size.x * 0.5,
		card_rect.position.y - 24.0,
	)


func _place_card_at_slot(
	card: LevelCarouselCard,
	position: Vector2,
	state: LevelCarouselCard.VisualState,
	alpha: float = 1.0,
	input_enabled: bool = true,
) -> void:
	if card == null:
		return
	card.position = position
	card.set_visual_state(state)
	card.modulate.a = alpha
	card.set_input_enabled(input_enabled)


func _set_side_cards_input_enabled(enabled: bool) -> void:
	if _left_card != null:
		_left_card.set_input_enabled(enabled and _left_card.modulate.a > 0.01)
	if _right_card != null:
		_right_card.set_input_enabled(enabled and _right_card.modulate.a > 0.01)
	if _center_card != null:
		_center_card.set_input_enabled(enabled)


func _refresh_card_content() -> void:
	if _levels.is_empty():
		return
	var count: int = _levels.size()
	var left_index: int = LevelSelectLogic.wrap_index(_selected_index - 1, count)
	var right_index: int = LevelSelectLogic.wrap_index(_selected_index + 1, count)
	_bind_card(_left_card, _levels[left_index], -1)
	_bind_card(_center_card, _levels[_selected_index], 0)
	_bind_card(_right_card, _levels[right_index], 1)


func _bind_card(card: LevelCarouselCard, level: LevelDefinition, direction: int) -> void:
	if card == null or level == null:
		return
	var has_record: bool = LevelSelectLogic.menu_has_record(level.level_id)
	card.configure(
		level,
		LevelSelectLogic.format_best_score(has_record, LevelSelectLogic.menu_best_score(level.level_id)),
		LevelSelectLogic.clamp_star_count(LevelSelectLogic.menu_best_stars(level.level_id)),
		direction,
	)


func _incoming_level_index_after_transition(delta: int) -> int:
	return LevelSelectLogic.wrap_index(_selected_index + delta, _levels.size())


func _kill_active_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null


func _kill_incoming_fade() -> void:
	if _incoming_fade_tween != null and _incoming_fade_tween.is_valid():
		_incoming_fade_tween.kill()
	_incoming_fade_tween = null


func _animate_step(delta: int) -> void:
	if _levels.is_empty():
		return
	_kill_active_tween()
	_kill_incoming_fade()
	_slide_active = true
	_set_nav_enabled(false)
	_set_side_cards_input_enabled(false)

	var slots := _slot_positions()
	var outgoing_card: LevelCarouselCard = _left_card if delta > 0 else _right_card
	var slide_tween := create_tween()
	slide_tween.set_parallel(true)
	slide_tween.set_ease(Tween.EASE_OUT)
	slide_tween.set_trans(Tween.TRANS_CUBIC)
	_active_tween = slide_tween

	if delta > 0:
		_tween_card_to_slot(slide_tween, _center_card, slots.left, SIDE_SCALE, SIDE_ALPHA, SLIDE_DURATION)
		_tween_card_to_slot(slide_tween, _right_card, slots.center, 1.0, 1.0, SLIDE_DURATION)
		slide_tween.tween_property(outgoing_card, "modulate:a", 0.0, OUTGOING_FADE_DURATION)
	else:
		_tween_card_to_slot(slide_tween, _center_card, slots.right, SIDE_SCALE, SIDE_ALPHA, SLIDE_DURATION)
		_tween_card_to_slot(slide_tween, _left_card, slots.center, 1.0, 1.0, SLIDE_DURATION)
		slide_tween.tween_property(outgoing_card, "modulate:a", 0.0, OUTGOING_FADE_DURATION)

	await slide_tween.finished
	if not _slide_active:
		return

	_active_tween = null
	_apply_transition_roles(delta)
	var incoming_card := _prepare_incoming_side_card(delta, slots)

	_slide_active = false
	_set_nav_enabled(true)
	_update_scrubber()
	_set_side_cards_input_enabled(true)
	if incoming_card != null:
		incoming_card.set_input_enabled(false)

	_start_incoming_fade(incoming_card)


func _start_incoming_fade(incoming_card: LevelCarouselCard) -> void:
	if incoming_card == null:
		return
	_kill_incoming_fade()
	var fade_tween := create_tween()
	_incoming_fade_tween = fade_tween
	fade_tween.tween_property(incoming_card, "modulate:a", SIDE_ALPHA, INCOMING_FADE_DURATION)
	fade_tween.finished.connect(func() -> void:
		if _incoming_fade_tween == fade_tween and is_instance_valid(incoming_card):
			incoming_card.set_input_enabled(incoming_card.modulate.a > 0.01)
			_incoming_fade_tween = null
	)


func _apply_transition_roles(delta: int) -> void:
	var count: int = _levels.size()
	_selected_index = LevelSelectLogic.wrap_index(_selected_index + delta, count)
	_rotate_card_roles(delta)
	_update_position_label()


func _prepare_incoming_side_card(delta: int, slots: Dictionary) -> LevelCarouselCard:
	var incoming_card: LevelCarouselCard = _right_card if delta > 0 else _left_card
	var direction: int = 1 if delta > 0 else -1
	var slot: Vector2 = slots.right if delta > 0 else slots.left
	var level_index: int = _incoming_level_index_after_transition(delta)
	_bind_card(incoming_card, _levels[level_index], direction)
	_place_card_at_slot(
		incoming_card,
		slot,
		LevelCarouselCard.VisualState.SIDE,
		0.0,
		false,
	)
	return incoming_card


func debug_simulate_incoming_side_setup(delta: int) -> Dictionary:
	var slots := _slot_positions()
	var outgoing_card: LevelCarouselCard = _left_card if delta > 0 else _right_card
	var outgoing_id: int = outgoing_card.get_instance_id()
	_apply_transition_roles(delta)
	var incoming_card := _prepare_incoming_side_card(delta, slots)
	return {
		"incoming_card": incoming_card,
		"outgoing_reused": incoming_card.get_instance_id() == outgoing_id,
		"incoming_alpha": incoming_card.modulate.a,
		"incoming_input_enabled": incoming_card.is_input_enabled(),
		"incoming_level_id": incoming_card.level.level_id if incoming_card.level != null else &"",
	}


func debug_center_slot_x() -> float:
	return _slot_positions().center.x


func _tween_card_to_slot(
	tween: Tween,
	card: LevelCarouselCard,
	target_position: Vector2,
	target_scale: float,
	target_alpha: float,
	duration: float,
) -> void:
	if card == null:
		return
	tween.tween_property(card, "position", target_position, duration)
	tween.tween_property(card, "scale", Vector2(target_scale, target_scale), duration)
	tween.tween_property(card, "modulate:a", target_alpha, duration)


func _rotate_card_roles(delta: int) -> void:
	if delta > 0:
		var outgoing := _left_card
		_left_card = _center_card
		_center_card = _right_card
		_right_card = outgoing
	else:
		var outgoing := _right_card
		_right_card = _center_card
		_center_card = _left_card
		_left_card = outgoing


	_update_scrubber()


func _on_scrubber_level_selected(index: int) -> void:
	select_level_index(index)


func _update_scrubber() -> void:
	if _level_scrubber != null and not _levels.is_empty():
		_level_scrubber.set_selected_index(_selected_index)


func _update_position_label() -> void:
	_update_scrubber()


func _set_nav_enabled(enabled: bool) -> void:
	if _left_button != null:
		_left_button.disabled = not enabled
	if _right_button != null:
		_right_button.disabled = not enabled
	if _play_button != null:
		_play_button.disabled = not enabled
