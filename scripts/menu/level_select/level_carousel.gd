extends Control
class_name LevelCarousel

signal back_requested
signal level_launch_requested(level: LevelDefinition)
signal level_resume_requested(level: LevelDefinition)

const LevelCarouselCardScript = preload("level_carousel_card.gd")
const LevelCarouselScrubberScript = preload("level_carousel_scrubber.gd")
const LevelSelectLogic = preload("../level_select_logic.gd")
const GlobalColoursScript = preload("../../../autoloader/GlobalColours.gd")
const GameBalanceScript = preload("../../balance/game_balance.gd")
const CampaignAutosaveStore = preload("../../run/campaign_autosave_store.gd")

const SIDE_OFFSET_RATIO := 0.84
const SIDE_OFFSET_EXTRA := 48.0
const SLIDE_DURATION := 0.07 	
const OUTGOING_FADE_DURATION := 0.10
const INCOMING_FADE_DURATION := 0.05
const SCRUBBER_SWEEP_MAX_DURATION := 0.2
const SCRUBBER_MIN_STEP_DURATION := 0.045
const HOLD_INITIAL_DELAY := 0.28
const HOLD_REPEAT_INTERVAL := 0.11
const NAV_BUTTON_WIDTH := 40.0
const NAV_BUTTON_GAP := 24.0
const SIDE_SCALE := 0.76
const SIDE_ALPHA := 0.65
const TOP_CHROME_INSET := 52.0
const SCRUBBER_BOTTOM_MARGIN := 36.0
const SCRUBBER_HEIGHT := 56.0
const PLAY_SCRUBBER_GAP := 10.0
const PLAY_BUTTON_HEIGHT := 40.0
const PLAY_BUTTON_WIDTH := 120.0
const CARD_PLAY_GAP := 14.0
const BOTTOM_CHROME_INSET := SCRUBBER_BOTTOM_MARGIN + SCRUBBER_HEIGHT + 16.0
const CARD_ASPECT := 520.0 / 760.0
const MAX_CARD_WIDTH := 520.0
const MAX_CARD_HEIGHT := 760.0
const CHROME_BUTTON_FONT_SIZE := 30

@export var carousel_input_cooldown: float = 0.16

var _levels: Array[LevelDefinition] = []
var _selected_index: int = 0
var _slide_active: bool = false
var _active_tween: Tween = null
var _incoming_fade_tween: Tween = null
var _layout_initialized: bool = false
var _transition_power_y: float = -1.0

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
var _keyboard_nav_blocked_until_msec: int = 0
var _transition_input_blocked: bool = false
var _launch_locked: bool = false
var _layout_frozen: bool = false
var debug_layout_recalc_attempts_after_freeze: int = 0
var _selected_card_circle_anchor: Marker2D
var _scrubber_sweep_active: bool = false
var _scrubber_target_index: int = -1
var _mouse_hold_direction: int = 0
var _hold_direction: int = 0
var _hold_timer: float = 0.0
var _hold_used_initial_delay: bool = false
var _progress_snapshot: Dictionary = {}
var _autosave_meta: Dictionary = {}
var debug_card_bind_count: int = 0
var debug_overwrite_warning_visible: bool = false
var _overwrite_root: Control = null
var _overwrite_label: Label = null
var _pending_overwrite_level: LevelDefinition = null
var _screen_active: bool = false


func _ready() -> void:
	var balance = GameBalanceScript.load_default()
	if balance != null:
		balance.apply_to_carousel(self)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	set_process(true)
	_build_ui()
	rebuild()
	resized.connect(_on_carousel_resized)
	set_screen_active(false)


func _on_carousel_resized() -> void:
	if _layout_initialized and not _slide_active and not _layout_frozen:
		_apply_slot_layout()
	_layout_bottom_chrome()


func _layout_bottom_chrome() -> void:
	if _scrubber_area == null or _play_button == null:
		return
	var scrubber_top: float = size.y - SCRUBBER_BOTTOM_MARGIN - SCRUBBER_HEIGHT
	_scrubber_area.position = Vector2(0.0, scrubber_top)
	_scrubber_area.size = Vector2(size.x, SCRUBBER_HEIGHT)
	_layout_scrubber()

	var play_bottom: float = scrubber_top - PLAY_SCRUBBER_GAP
	var play_top: float = play_bottom - PLAY_BUTTON_HEIGHT
	_play_button.position = Vector2((size.x - PLAY_BUTTON_WIDTH) * 0.5, play_top)
	_play_button.size = Vector2(PLAY_BUTTON_WIDTH, PLAY_BUTTON_HEIGHT)
	_play_button.custom_minimum_size = Vector2(PLAY_BUTTON_WIDTH, PLAY_BUTTON_HEIGHT)


func _layout_scrubber() -> void:
	if _scrubber_area == null or _level_scrubber == null:
		return
	if _level_scrubber.has_method("layout_for_viewport"):
		_level_scrubber.layout_for_viewport(_scrubber_area.size.x)


func set_transition_power_y(y: float) -> void:
	_transition_power_y = y
	_update_selected_card_circle_anchor()


func rebuild() -> void:
	if _layout_frozen:
		return
	_levels = LevelSelectLogic.get_playable_levels()
	if _levels.is_empty():
		return
	_snapshot_progress()
	_snapshot_autosave()
	_prefetch_level_previews()
	var preferred_id: StringName = LevelSelectLogic.get_last_selected_level_id()
	if bool(_autosave_meta.get("has_active_run", false)):
		var saved_id := StringName(String(_autosave_meta.get("level_id", "")))
		if saved_id != &"":
			preferred_id = saved_id
	_selected_index = LevelSelectLogic.initial_selection_index(_levels, preferred_id)
	_refresh_card_content()
	if _level_scrubber != null:
		_level_scrubber.configure(_levels.size(), _selected_index)
	_apply_slot_layout()
	_layout_bottom_chrome()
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
	return _slide_active or _scrubber_sweep_active


func is_slide_active() -> bool:
	return _slide_active or _scrubber_sweep_active


func launch_selected_level() -> bool:
	if _slide_active or _scrubber_sweep_active or _transition_input_blocked or _layout_frozen or _levels.is_empty() or not _layout_initialized:
		return false
	if _overwrite_root != null and _overwrite_root.visible:
		return false
	var level := get_selected_level()
	if level == null:
		return false
	if not LevelSelectLogic.is_campaign_level_unlocked(level.level_id):
		return false
	LevelSelectLogic.set_last_selected_level_id(level.level_id)
	if _is_selected_saved_level():
		level_resume_requested.emit(level)
		return true
	if bool(_autosave_meta.get("has_active_run", false)):
		_show_overwrite_warning(level)
		return false
	level_launch_requested.emit(level)
	return true


func navigate(delta: int) -> void:
	if _slide_active or _scrubber_sweep_active or _transition_input_blocked or _layout_frozen or _levels.is_empty() or not _layout_initialized:
		return
	if is_overwrite_warning_visible():
		return
	_kill_incoming_fade()
	_nav_blocked_until_msec = Time.get_ticks_msec() + int(SLIDE_DURATION * 1000.0) + 20
	_animate_step(delta)


func navigate_from_input(delta: int) -> void:
	if Time.get_ticks_msec() < _keyboard_nav_blocked_until_msec:
		return
	_keyboard_nav_blocked_until_msec = Time.get_ticks_msec() + int(carousel_input_cooldown * 1000.0)
	navigate(delta)


func select_previous() -> void:
	navigate_from_input(-1)


func select_next() -> void:
	navigate_from_input(1)


func select_level_index(index: int) -> void:
	if _slide_active or _scrubber_sweep_active or _transition_input_blocked or _layout_frozen or _levels.is_empty() or not _layout_initialized:
		return
	if is_overwrite_warning_visible():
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


func animate_to_level(target_index: int) -> void:
	if _transition_input_blocked or _layout_frozen or _levels.is_empty() or not _layout_initialized:
		return
	if is_overwrite_warning_visible():
		return
	var wrapped: int = LevelSelectLogic.wrap_index(target_index, _levels.size())
	if wrapped == _selected_index and not _scrubber_sweep_active:
		return
	_scrubber_target_index = wrapped
	if _scrubber_sweep_active:
		return
	_scrubber_sweep_loop()


func get_scrubber_target_index() -> int:
	return _scrubber_target_index


func is_scrubber_sweep_active() -> bool:
	return _scrubber_sweep_active


func set_transition_input_blocked(blocked: bool) -> void:
	_transition_input_blocked = blocked
	_refresh_nav_enabled()
	if _back_button != null:
		_back_button.disabled = blocked or _slide_active or _scrubber_sweep_active


func set_screen_active(active: bool) -> void:
	_screen_active = active
	set_process_input(active)
	if not active:
		_mouse_hold_direction = 0
		_hold_direction = 0
		_hold_timer = 0.0
		_hold_used_initial_delay = false
	_refresh_nav_enabled()


func is_screen_active() -> bool:
	return _screen_active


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
	freeze_current_layout()


func freeze_current_layout() -> void:
	if _layout_frozen:
		return
	_layout_frozen = true
	_launch_locked = true
	stop_all_tweens()
	set_transition_input_blocked(true)
	_set_nav_enabled(false)
	_set_side_cards_input_enabled(false)


func release_committed_card(card: Control) -> void:
	if card == null or not is_instance_valid(card):
		_reset_launch_state()
		return
	if card.get_parent() != _stage and _stage != null:
		var preserved_global: Transform2D = card.global_transform
		card.get_parent().remove_child(card)
		_stage.add_child(card)
		card.global_transform = preserved_global
	_reset_launch_state()


func is_layout_frozen() -> bool:
	return _layout_frozen


func _reset_launch_state() -> void:
	_layout_frozen = false
	_launch_locked = false
	set_transition_input_blocked(false)
	_set_nav_enabled(true)
	_set_side_cards_input_enabled(true)


func stop_all_tweens() -> void:
	_kill_active_tween()
	_kill_incoming_fade()
	_slide_active = false
	_scrubber_sweep_active = false
	_scrubber_target_index = -1
	_mouse_hold_direction = 0
	_hold_direction = 0
	_hold_timer = 0.0
	_hold_used_initial_delay = false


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
	if _transition_input_blocked or _slide_active or _scrubber_sweep_active or not _layout_initialized:
		return false
	if event.is_action_pressed("ui_cancel"):
		back_requested.emit()
		return true
	if event.is_action_pressed("ui_accept"):
		return launch_selected_level()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				return launch_selected_level()
	if event is InputEventMouseButton and event.pressed:
		if Time.get_ticks_msec() < _nav_blocked_until_msec:
			return false
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			navigate_from_input(-1)
			return true
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			navigate_from_input(1)
			return true
	return false


func _input(event: InputEvent) -> void:
	if not _can_consume_directional_input():
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_A or event.keycode == KEY_D:
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var direction: int = _get_hold_direction()
	if direction != _hold_direction:
		_hold_direction = direction
		_hold_timer = 0.0
		_hold_used_initial_delay = false
	if direction == 0:
		return
	if not _can_consume_directional_input():
		return
	_hold_timer -= delta
	if _hold_timer > 0.0:
		return
	navigate(direction)
	_hold_timer = HOLD_INITIAL_DELAY if not _hold_used_initial_delay else HOLD_REPEAT_INTERVAL
	_hold_used_initial_delay = true


func _get_hold_direction() -> int:
	if _mouse_hold_direction != 0:
		return _mouse_hold_direction
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		return -1
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		return 1
	return 0


func _begin_mouse_hold(direction: int) -> void:
	_mouse_hold_direction = direction


func _end_mouse_hold(direction: int) -> void:
	if _mouse_hold_direction == direction:
		_mouse_hold_direction = 0


func _can_consume_directional_input() -> bool:
	return (
		_screen_active
		and not is_overwrite_warning_visible()
		and not _transition_input_blocked
		and not _slide_active
		and not _scrubber_sweep_active
		and _layout_initialized
		and not _levels.is_empty()
	)


func _on_center_card_clicked() -> void:
	launch_selected_level()


func _build_ui() -> void:
	_back_button = _make_button("< Back")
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
	_left_card.z_index = 8
	_stage.add_child(_left_card)

	_right_card = _make_card(1)
	_right_card.z_index = 8
	_stage.add_child(_right_card)

	_center_card = _make_card(0)
	_center_card.z_index = 12
	_stage.add_child(_center_card)

	_left_button = _make_button("◀")
	_left_button.z_index = 20
	_left_button.custom_minimum_size = Vector2(48.0, 48.0)
	_left_button.button_down.connect(func() -> void: _begin_mouse_hold(-1))
	_left_button.button_up.connect(func() -> void: _end_mouse_hold(-1))
	_stage.add_child(_left_button)

	_right_button = _make_button("▶")
	_right_button.z_index = 20
	_right_button.custom_minimum_size = Vector2(48.0, 48.0)
	_right_button.button_down.connect(func() -> void: _begin_mouse_hold(1))
	_right_button.button_up.connect(func() -> void: _end_mouse_hold(1))
	_stage.add_child(_right_button)

	_position_label = Label.new()
	_position_label.visible = false
	add_child(_position_label)

	_scrubber_area = Control.new()
	_scrubber_area.name = "ScrubberArea"
	add_child(_scrubber_area)

	_level_scrubber = LevelCarouselScrubberScript.new()
	_level_scrubber.position = Vector2.ZERO
	_level_scrubber.level_index_selected.connect(_on_scrubber_level_selected)
	_scrubber_area.add_child(_level_scrubber)

	_play_button = _make_button("Play")
	_play_button.pressed.connect(func() -> void: launch_selected_level())
	add_child(_play_button)

	_selected_card_circle_anchor = Marker2D.new()
	_selected_card_circle_anchor.name = "SelectedCardCircleAnchor"
	add_child(_selected_card_circle_anchor)
	_build_overwrite_warning()
	_layout_bottom_chrome()


func _make_card(direction: int) -> LevelCarouselCard:
	var card: LevelCarouselCard = LevelCarouselCardScript.new()
	card.slot_direction = direction
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.center_clicked.connect(_on_center_card_clicked)
	card.side_clicked.connect(_on_card_side_clicked)
	return card


func _on_card_side_clicked(direction: int) -> void:
	navigate(direction)


func _on_stage_resized() -> void:
	if _layout_initialized and not _slide_active and not _layout_frozen:
		_apply_slot_layout()


func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", CHROME_BUTTON_FONT_SIZE)
	var green: Color = GlobalColoursScript.ACCENT_GREEN
	var green_bright: Color = GlobalColoursScript.ACCENT_GREEN_BRIGHT
	button.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
	button.add_theme_color_override("font_hover_color", green_bright)
	button.add_theme_color_override("font_pressed_color", green_bright)
	button.add_theme_stylebox_override("normal", _chrome_button_style(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.08), 1.0))
	button.add_theme_stylebox_override("hover", _chrome_button_style(Color(green.r, green.g, green.b, 0.22), green_bright, 1.5))
	button.add_theme_stylebox_override("pressed", _chrome_button_style(Color(green.r, green.g, green.b, 0.32), green_bright, 1.5))
	button.add_theme_stylebox_override("focus", _chrome_button_style(Color(green.r, green.g, green.b, 0.12), green, 1.0))
	button.add_theme_stylebox_override("disabled", _chrome_button_style(Color(1, 1, 1, 0.015), Color(1, 1, 1, 0.04), 1.0))
	return button


func _chrome_button_style(bg: Color, border: Color, border_width: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(int(ceil(border_width)))
	style.set_corner_radius_all(4)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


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
	if _slide_active or _scrubber_sweep_active:
		stop_all_tweens()
		_refresh_card_content()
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
	if _layout_frozen or _launch_locked:
		if _layout_frozen:
			debug_layout_recalc_attempts_after_freeze += 1
		return
	_apply_card_sizes()
	var slots := _slot_positions()
	_place_card_at_slot(_left_card, slots.left, LevelCarouselCard.VisualState.SIDE, SIDE_ALPHA)
	_place_card_at_slot(_center_card, slots.center, LevelCarouselCard.VisualState.CENTER, 1.0)
	_place_card_at_slot(_right_card, slots.right, LevelCarouselCard.VisualState.SIDE, SIDE_ALPHA)
	_sync_card_slot_roles()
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
	var anchor_y: float = _transition_power_y
	if anchor_y < 0.0:
		anchor_y = card_rect.position.y - 24.0
	_selected_card_circle_anchor.global_position = Vector2(
		card_rect.position.x + card_rect.size.x * 0.5,
		anchor_y,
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
	if _layout_frozen:
		return
	if _levels.is_empty():
		return
	var count: int = _levels.size()
	var left_index: int = LevelSelectLogic.wrap_index(_selected_index - 1, count)
	var right_index: int = LevelSelectLogic.wrap_index(_selected_index + 1, count)
	_bind_card(_left_card, _levels[left_index], -1)
	_bind_card(_center_card, _levels[_selected_index], 0)
	_bind_card(_right_card, _levels[right_index], 1)
	_refresh_nav_enabled()


func _snapshot_progress() -> void:
	_progress_snapshot.clear()
	for level in _levels:
		if level == null:
			continue
		_progress_snapshot[level.level_id] = {
			"has_record": LevelSelectLogic.menu_has_record(level.level_id),
			"best_score": LevelSelectLogic.menu_best_score(level.level_id),
			"best_stars": LevelSelectLogic.clamp_star_count(LevelSelectLogic.menu_best_stars(level.level_id)),
			"unlocked": LevelSelectLogic.is_campaign_level_unlocked(level.level_id),
		}


func _prefetch_level_previews() -> void:
	var MapPreviewScript = preload("res://scripts/menu/map_preview.gd")
	for level in _levels:
		if level == null or level.map_definition == null:
			continue
		MapPreviewScript.warm_stage_set(level.map_definition)


func _progress_for(level: LevelDefinition) -> Dictionary:
	if level == null:
		return {}
	return _progress_snapshot.get(level.level_id, {})


func _bind_card(card: LevelCarouselCard, level: LevelDefinition, direction: int) -> void:
	if card == null or level == null:
		return
	debug_card_bind_count += 1
	var progress: Dictionary = _progress_for(level)
	var has_record: bool = bool(progress.get("has_record", LevelSelectLogic.menu_has_record(level.level_id)))
	var best_score: int = int(progress.get("best_score", LevelSelectLogic.menu_best_score(level.level_id)))
	var best_stars: int = int(progress.get("best_stars", LevelSelectLogic.clamp_star_count(LevelSelectLogic.menu_best_stars(level.level_id))))
	card.configure(
		level,
		LevelSelectLogic.format_high_score_label(has_record, best_score),
		best_stars,
		direction,
		_saved_phase_for_level(level),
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


func _animate_step(delta: int, slide_duration: float = SLIDE_DURATION) -> void:
	if _levels.is_empty():
		return
	_kill_active_tween()
	_kill_incoming_fade()
	_slide_active = true
	_set_nav_enabled(false)
	_set_side_cards_input_enabled(false)

	var slots := _slot_positions()
	var outgoing_card: LevelCarouselCard = _left_card if delta > 0 else _right_card
	var outgoing_duration: float = minf(OUTGOING_FADE_DURATION, slide_duration)
	var slide_tween := create_tween()
	slide_tween.set_parallel(true)
	slide_tween.set_ease(Tween.EASE_OUT)
	slide_tween.set_trans(Tween.TRANS_CUBIC)
	_active_tween = slide_tween

	if delta > 0:
		_tween_card_to_slot(slide_tween, _center_card, slots.left, SIDE_SCALE, SIDE_ALPHA, slide_duration)
		_tween_card_to_slot(slide_tween, _right_card, slots.center, 1.0, 1.0, slide_duration)
		slide_tween.tween_property(outgoing_card, "modulate:a", 0.0, outgoing_duration)
	else:
		_tween_card_to_slot(slide_tween, _center_card, slots.right, SIDE_SCALE, SIDE_ALPHA, slide_duration)
		_tween_card_to_slot(slide_tween, _left_card, slots.center, 1.0, 1.0, slide_duration)
		slide_tween.tween_property(outgoing_card, "modulate:a", 0.0, outgoing_duration)

	await slide_tween.finished
	if not _slide_active:
		return

	_active_tween = null
	_apply_transition_roles(delta)
	var incoming_card := _prepare_incoming_side_card(delta, slots)

	_slide_active = false
	_refresh_nav_enabled()
	_update_scrubber()
	var allow_side_input: bool = not _scrubber_sweep_active
	_set_side_cards_input_enabled(allow_side_input)
	if incoming_card != null:
		incoming_card.set_input_enabled(false)
		var more_scrubber_steps: bool = (
			_scrubber_sweep_active and _selected_index != _scrubber_target_index
		)
		if more_scrubber_steps:
			incoming_card.modulate.a = SIDE_ALPHA
		else:
			_start_incoming_fade(incoming_card, slide_duration)


func _start_incoming_fade(incoming_card: LevelCarouselCard, slide_duration: float = SLIDE_DURATION) -> void:
	if incoming_card == null:
		return
	_kill_incoming_fade()
	var fade_duration: float = minf(INCOMING_FADE_DURATION, slide_duration * 0.5)
	var fade_tween := create_tween()
	_incoming_fade_tween = fade_tween
	fade_tween.tween_property(incoming_card, "modulate:a", SIDE_ALPHA, fade_duration)
	fade_tween.finished.connect(func() -> void:
		if _incoming_fade_tween == fade_tween and is_instance_valid(incoming_card):
			incoming_card.set_input_enabled(incoming_card.modulate.a > 0.01)
			_incoming_fade_tween = null
	)


func _apply_transition_roles(delta: int) -> void:
	var count: int = _levels.size()
	_selected_index = LevelSelectLogic.wrap_index(_selected_index + delta, count)
	_rotate_card_roles(delta)
	_sync_card_slot_roles()
	_update_position_label()


func _sync_card_slot_roles() -> void:
	if _left_card != null:
		_left_card.slot_direction = -1
		_left_card.set_visual_state(LevelCarouselCard.VisualState.SIDE)
		_left_card.z_index = 8
	if _center_card != null:
		_center_card.slot_direction = 0
		_center_card.set_visual_state(LevelCarouselCard.VisualState.CENTER)
		_center_card.z_index = 12
	if _right_card != null:
		_right_card.slot_direction = 1
		_right_card.set_visual_state(LevelCarouselCard.VisualState.SIDE)
		_right_card.z_index = 8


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
	animate_to_level(index)


func _scrubber_sweep_loop() -> void:
	_scrubber_sweep_active = true
	_kill_incoming_fade()
	_refresh_nav_enabled()
	while _selected_index != _scrubber_target_index:
		var delta: int = _scrubber_step_delta(_selected_index, _scrubber_target_index)
		if delta == 0:
			break
		var duration: float = _scrubber_step_duration(_selected_index, _scrubber_target_index)
		await _animate_step(delta, duration)
	_scrubber_sweep_active = false
	_scrubber_target_index = -1
	_refresh_nav_enabled()
	_set_side_cards_input_enabled(true)
	_update_scrubber()


func _scrubber_step_delta(from_index: int, to_index: int) -> int:
	var count: int = _levels.size()
	if count <= 0:
		return 0
	var forward: int = (to_index - from_index + count) % count
	var backward: int = (from_index - to_index + count) % count
	if forward == 0:
		return 0
	return 1 if forward <= backward else -1


func _scrubber_remaining_steps(from_index: int, to_index: int) -> int:
	var count: int = _levels.size()
	if count <= 0:
		return 0
	var forward: int = (to_index - from_index + count) % count
	var backward: int = (from_index - to_index + count) % count
	return mini(forward, backward)


func _scrubber_step_duration(from_index: int, to_index: int) -> float:
	var steps: int = _scrubber_remaining_steps(from_index, to_index)
	if steps <= 1:
		return SLIDE_DURATION
	return maxf(
		SCRUBBER_MIN_STEP_DURATION,
		minf(SLIDE_DURATION, SCRUBBER_SWEEP_MAX_DURATION / float(steps)),
	)


func debug_scrubber_step_delta(from_index: int, to_index: int) -> int:
	return _scrubber_step_delta(from_index, to_index)


func debug_scrubber_remaining_steps(from_index: int, to_index: int) -> int:
	return _scrubber_remaining_steps(from_index, to_index)


func debug_simulate_animate_to_level(target_index: int) -> void:
	if _levels.is_empty():
		return
	_scrubber_target_index = LevelSelectLogic.wrap_index(target_index, _levels.size())
	while _selected_index != _scrubber_target_index:
		var delta: int = _scrubber_step_delta(_selected_index, _scrubber_target_index)
		if delta == 0:
			break
		debug_simulate_incoming_side_setup(delta)
		_update_scrubber()
	_scrubber_target_index = -1


func _update_scrubber() -> void:
	if _level_scrubber != null and not _levels.is_empty():
		_level_scrubber.set_selected_index(_selected_index)


func _update_position_label() -> void:
	_update_scrubber()


func _set_nav_enabled(enabled: bool) -> void:
	var nav_enabled: bool = enabled and not _scrubber_sweep_active and not _transition_input_blocked
	if _left_button != null:
		_left_button.disabled = not nav_enabled
	if _right_button != null:
		_right_button.disabled = not nav_enabled
	if _play_button != null:
		var level := get_selected_level()
		var unlocked: bool = true
		if level != null:
			var progress: Dictionary = _progress_for(level)
			if progress.has("unlocked"):
				unlocked = bool(progress["unlocked"])
			else:
				unlocked = LevelSelectLogic.is_campaign_level_unlocked(level.level_id)
		_play_button.disabled = not nav_enabled or not unlocked
		_play_button.text = "Resume" if _is_selected_saved_level() else "Play"


func _snapshot_autosave() -> void:
	_autosave_meta = CampaignAutosaveStore.get_metadata()


func _saved_phase_for_level(level: LevelDefinition) -> int:
	if level == null:
		return -1
	if not bool(_autosave_meta.get("has_active_run", false)):
		return -1
	if String(_autosave_meta.get("level_id", "")) != String(level.level_id):
		return -1
	return int(_autosave_meta.get("phase", 0))


func _is_selected_saved_level() -> bool:
	var level := get_selected_level()
	return _saved_phase_for_level(level) >= 0


func get_play_button_text() -> String:
	return _play_button.text if _play_button != null else ""


func is_overwrite_warning_visible() -> bool:
	return _overwrite_root != null and _overwrite_root.visible


func cancel_overwrite_warning() -> void:
	_pending_overwrite_level = null
	debug_overwrite_warning_visible = false
	if _overwrite_root != null:
		_overwrite_root.hide()
	_refresh_nav_enabled()


func confirm_overwrite_new_run() -> bool:
	var level := _pending_overwrite_level
	cancel_overwrite_warning()
	if level == null:
		return false
	LevelSelectLogic.set_last_selected_level_id(level.level_id)
	level_launch_requested.emit(level)
	return true


func _show_overwrite_warning(level: LevelDefinition) -> void:
	_pending_overwrite_level = level
	debug_overwrite_warning_visible = true
	if _overwrite_root != null:
		_overwrite_root.show()
		_overwrite_root.move_to_front()
	_mouse_hold_direction = 0
	_hold_direction = 0
	_hold_timer = 0.0
	_hold_used_initial_delay = false
	_refresh_nav_enabled()


func _build_overwrite_warning() -> void:
	_overwrite_root = Control.new()
	_overwrite_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overwrite_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_overwrite_root.visible = false
	_overwrite_root.z_index = 80
	add_child(_overwrite_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.05, 0.08, 0.78)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overwrite_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -220
	panel.offset_right = 220
	panel.offset_top = -90
	panel.offset_bottom = 90
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.2, 0.98)
	style.set_corner_radius_all(8)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 18
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	_overwrite_root.add_child(panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)

	_overwrite_label = Label.new()
	_overwrite_label.text = "You have a saved campaign run.\nStarting a new level will remove it.\n\nStart a new run?"
	_overwrite_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overwrite_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_overwrite_label)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	stack.add_child(row)

	var cancel_button := _make_button("Cancel")
	cancel_button.custom_minimum_size = Vector2(130, 40)
	cancel_button.pressed.connect(cancel_overwrite_warning)
	row.add_child(cancel_button)

	var confirm_button := _make_button("Start New Run")
	confirm_button.custom_minimum_size = Vector2(170, 40)
	confirm_button.pressed.connect(func() -> void: confirm_overwrite_new_run())
	row.add_child(confirm_button)


func _refresh_nav_enabled() -> void:
	_set_nav_enabled(not _slide_active and not is_overwrite_warning_visible())
	if _back_button != null:
		_back_button.disabled = _transition_input_blocked or _slide_active or _scrubber_sweep_active
