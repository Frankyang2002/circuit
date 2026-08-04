extends Node
class_name MenuTransitionController

const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const LevelCarouselCardScript = preload("res://scripts/menu/level_select/level_carousel_card.gd")

signal menu_state_changed(new_state: int)

@export var transition_speed_pixels_per_second: float = 1500.0
@export var power_drop_duration: float = 0.35
@export var card_expand_duration: float = 0.65
@export var level_load_delay: float = 0.05

var menu_state: int = MenuStateScript.State.MAIN_MENU

var _menu_root: Control
var _menu_camera: Camera2D
var _transition_power_layer: Node2D
var _transition_route: Node2D
var _transition_free_layer: Control
var _level_carousel: LevelCarousel
var _level_select_menu_item: MenuPowerItem
var _menu_items: Array[MenuPowerItem] = []
var _main_menu_camera_anchor: Marker2D
var _level_select_camera_anchor: Marker2D

var section_transition_tween: Tween
var _camera_transition_tween: Tween
var level_start_tween: Tween

var _section_width: float = 0.0
var _section_height: float = 0.0
var _level_select_circle: Sprite2D
var _last_forward_route: Array[Vector2] = []
var _route_animation_generation: int = 0
var _committed_card: LevelCarouselCard
var _committed_level_id: StringName = &""


func configure(context: Dictionary) -> void:
	_menu_root = context.get("menu_root")
	_menu_camera = context.get("menu_camera")
	_transition_power_layer = context.get("transition_power_layer")
	_transition_route = context.get("transition_route")
	_transition_free_layer = context.get("transition_free_layer")
	_level_carousel = context.get("level_carousel")
	_level_select_menu_item = context.get("level_select_menu_item")
	_menu_items = context.get("menu_items", [])
	_main_menu_camera_anchor = context.get("main_menu_camera_anchor")
	_level_select_camera_anchor = context.get("level_select_camera_anchor")
	_kill_all_transition_tweens()
	_kill_level_start_tween()
	_refresh_section_metrics()
	_sync_camera_to_main_menu()
	_restore_circle_to_menu_item()


func handle_viewport_resized() -> void:
	if _is_transition_state_active():
		return
	_refresh_section_metrics()
	_update_section_layout()
	match menu_state:
		MenuStateScript.State.MAIN_MENU:
			_sync_camera_to_main_menu()
			_restore_circle_to_menu_item()
		MenuStateScript.State.LEVEL_SELECT:
			_sync_camera_to_level_select()
			_place_circle_at_selected_card_anchor()


func is_transition_state_active() -> bool:
	return _is_transition_state_active()


func can_handle_main_menu_input() -> bool:
	return menu_state == MenuStateScript.State.MAIN_MENU


func can_handle_level_select_input() -> bool:
	return menu_state == MenuStateScript.State.LEVEL_SELECT


func open_level_select() -> void:
	if menu_state == MenuStateScript.State.MOVING_TO_LEVEL_SELECT:
		complete_open_level_select_immediately()
		return
	if menu_state != MenuStateScript.State.MAIN_MENU:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_TO_LEVEL_SELECT)
	var generation := _begin_route_animation()
	await _animate_to_level_select(generation)
	if generation != _route_animation_generation:
		return
	set_menu_state(MenuStateScript.State.LEVEL_SELECT)
	_place_circle_at_selected_card_anchor()
	set_menu_input_enabled(true)


func return_to_main_menu() -> void:
	if menu_state == MenuStateScript.State.MOVING_TO_MAIN_MENU:
		complete_return_to_main_menu_immediately()
		return
	if menu_state != MenuStateScript.State.LEVEL_SELECT:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_TO_MAIN_MENU)
	var generation := _begin_route_animation()
	await _animate_to_main_menu(generation)
	if generation != _route_animation_generation:
		return
	_restore_circle_to_menu_item()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func complete_open_level_select_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_TO_LEVEL_SELECT:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_circle()
	_place_circle_at_selected_card_anchor()
	_sync_camera_to_level_select()
	set_menu_state(MenuStateScript.State.LEVEL_SELECT)
	set_menu_input_enabled(true)


func complete_return_to_main_menu_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_TO_MAIN_MENU:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_circle()
	_restore_circle_to_menu_item()
	_sync_camera_to_main_menu()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func start_selected_level() -> void:
	if menu_state != MenuStateScript.State.LEVEL_SELECT:
		return
	_committed_card = _get_committed_selected_card()
	if _committed_card == null or _committed_card.level == null:
		return
	_committed_level_id = _committed_card.level.level_id
	if not SceneManager.prepare_campaign_level(_committed_card.level):
		set_menu_input_enabled(true)
		return
	set_menu_input_enabled(false)
	if _level_carousel != null:
		_level_carousel.stop_all_tweens()
		_level_carousel.commit_for_level_launch()
	set_menu_state(MenuStateScript.State.STARTING_LEVEL)
	await _run_level_start_sequence()


func set_menu_state(new_state: int) -> void:
	menu_state = new_state
	menu_state_changed.emit(new_state)


func set_menu_input_enabled(enabled: bool) -> void:
	if _level_carousel != null:
		_level_carousel.set_transition_input_blocked(not enabled)
	for item in _menu_items:
		if item != null:
			item.set_transition_input_blocked(not enabled)


func get_main_menu_power_anchor_global() -> Vector2:
	if _level_select_menu_item != null:
		return _level_select_menu_item.get_packet_global_position()
	return Vector2.ZERO


func get_level_card_power_anchor_global() -> Vector2:
	if _level_carousel != null:
		return _level_carousel.get_selected_card_circle_anchor_global_position()
	return Vector2.ZERO


func build_forward_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	if _transition_route != null and _transition_route.has_method("build_two_segment_route"):
		return _transition_route.build_two_segment_route(start_global, end_global, true)
	return [
		start_global,
		Vector2(end_global.x, start_global.y),
		end_global,
	]


func _animate_to_level_select(generation: int) -> void:
	_kill_all_transition_tweens()
	var circle := _detach_level_select_circle()
	if circle == null:
		return
	var start_global: Vector2 = circle.global_position
	var end_global: Vector2 = get_level_card_power_anchor_global()
	var route: Array[Vector2] = build_forward_route(start_global, end_global)
	_last_forward_route = route.duplicate()
	await _animate_circle_along_route(circle, route, false, generation)


func _animate_to_main_menu(generation: int) -> void:
	_kill_all_transition_tweens()
	var circle := _ensure_detached_circle()
	if circle == null or _last_forward_route.is_empty():
		_restore_circle_to_menu_item()
		return
	await _animate_circle_along_route(circle, _last_forward_route, true, generation)
	if generation != _route_animation_generation:
		return
	_restore_circle_to_menu_item()


func _animate_circle_along_route(
	circle: Node2D,
	route: Array[Vector2],
	reverse: bool,
	generation: int,
) -> void:
	if circle == null or route.size() < 2:
		return
	var points: Array[Vector2] = route.duplicate()
	if reverse:
		points.reverse()
	if _transition_route != null and _transition_route.has_method("validate_cardinal_route"):
		if not _transition_route.validate_cardinal_route(points):
			push_warning("MenuTransitionController: route is not strictly cardinal.")
	var camera_target: Vector2 = (
		_main_menu_camera_anchor.global_position
		if reverse
		else _level_select_camera_anchor.global_position
	)
	circle.global_position = points[0]
	var travel_duration: float = 0.0
	var segment_durations: Array[float] = []
	for index in range(1, points.size()):
		var segment_distance: float = points[index - 1].distance_to(points[index])
		var segment_duration: float = segment_distance / maxf(transition_speed_pixels_per_second, 1.0)
		segment_durations.append(segment_duration)
		travel_duration += segment_duration
	section_transition_tween = create_tween()
	for index in range(1, points.size()):
		(
			section_transition_tween
			.tween_property(circle, "global_position", points[index], segment_durations[index - 1])
			.set_trans(Tween.TRANS_LINEAR)
			.set_ease(Tween.EASE_IN_OUT)
		)
	_camera_transition_tween = create_tween()
	_camera_transition_tween.tween_property(
		_menu_camera,
		"global_position",
		camera_target,
		travel_duration,
	).set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	await section_transition_tween.finished
	if generation != _route_animation_generation:
		return
	await _camera_transition_tween.finished
	section_transition_tween = null
	_camera_transition_tween = null


func _run_level_start_sequence() -> void:
	_kill_level_start_tween()
	var card := _committed_card
	assert(card != null)
	assert(card.is_visible_in_tree())
	_level_carousel.hide_side_cards_for_launch()
	await _animate_circle_into_card(card)
	await _expand_selected_card(card)
	await get_tree().create_timer(level_load_delay).timeout
	SceneManager.launch_prepared_campaign_level()


func _animate_circle_into_card(card: LevelCarouselCard) -> void:
	var circle := _ensure_detached_circle()
	if circle == null or card == null:
		return
	_kill_level_start_tween()
	var intake: Node2D = card.get_node_or_null("PowerIntakeAnchor") as Node2D
	var target_global: Vector2
	if intake != null:
		target_global = intake.global_position
	else:
		var rect: Rect2 = card.get_global_rect()
		target_global = Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.18)
	target_global.x = circle.global_position.x
	level_start_tween = create_tween()
	level_start_tween.set_parallel(true)
	level_start_tween.set_trans(Tween.TRANS_QUAD)
	level_start_tween.set_ease(Tween.EASE_IN)
	level_start_tween.tween_property(circle, "global_position:y", target_global.y, power_drop_duration)
	level_start_tween.tween_property(circle, "modulate:a", 0.0, power_drop_duration)
	await level_start_tween.finished
	level_start_tween = null
	circle.visible = false


func _expand_selected_card(card: LevelCarouselCard) -> void:
	if card == null or _transition_free_layer == null:
		return
	_kill_level_start_tween()
	var start_global_rect: Rect2 = card.get_global_rect()
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.set_offsets_preset(Control.PRESET_TOP_LEFT)
	card.pivot_offset = Vector2.ZERO
	card.scale = Vector2.ONE
	card.rotation = 0.0
	var layer_transform: Transform2D = _transition_free_layer.get_global_transform_with_canvas()
	var local_start_position: Vector2 = layer_transform.affine_inverse() * start_global_rect.position
	card.reparent(_transition_free_layer, false)
	card.position = local_start_position
	card.size = start_global_rect.size
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.z_index = 40
	await get_tree().process_frame
	var restored_global_rect: Rect2 = card.get_global_rect()
	assert(absf(restored_global_rect.position.x - start_global_rect.position.x) < 1.0)
	assert(absf(restored_global_rect.position.y - start_global_rect.position.y) < 1.0)
	var target_size: Vector2 = _transition_free_layer.get_viewport_rect().size
	var target_position: Vector2 = Vector2.ZERO
	level_start_tween = create_tween()
	level_start_tween.set_trans(Tween.TRANS_QUAD)
	level_start_tween.set_ease(Tween.EASE_IN_OUT)
	level_start_tween.tween_property(card, "position", target_position, card_expand_duration)
	level_start_tween.parallel().tween_property(card, "size", target_size, card_expand_duration)
	await level_start_tween.finished
	level_start_tween = null


func _detach_level_select_circle() -> Sprite2D:
	if _level_select_menu_item == null or _transition_power_layer == null:
		return null
	_level_select_circle = _level_select_menu_item.detach_packet_for_transition(_transition_power_layer)
	return _level_select_circle


func _ensure_detached_circle() -> Sprite2D:
	if _level_select_circle != null and is_instance_valid(_level_select_circle):
		return _level_select_circle
	return _detach_level_select_circle()


func _restore_circle_to_menu_item() -> void:
	if _level_select_menu_item != null:
		_level_select_menu_item.reattach_packet_from_transition()
	_level_select_circle = null


func _place_circle_at_selected_card_anchor() -> void:
	var circle := _ensure_detached_circle()
	if circle == null:
		return
	circle.visible = true
	circle.modulate.a = 1.0
	circle.global_position = get_level_card_power_anchor_global()


func _get_committed_selected_card() -> LevelCarouselCard:
	if _level_carousel == null:
		return null
	var card: LevelCarouselCard = _level_carousel.get_selected_card()
	if card == null or not card.is_visible_in_tree():
		return null
	return card


func _begin_route_animation() -> int:
	_route_animation_generation += 1
	return _route_animation_generation


func _exit_tree() -> void:
	_kill_all_transition_tweens()
	_kill_level_start_tween()


func _is_transition_state_active() -> bool:
	return menu_state in [
		MenuStateScript.State.MOVING_TO_LEVEL_SELECT,
		MenuStateScript.State.MOVING_TO_MAIN_MENU,
		MenuStateScript.State.STARTING_LEVEL,
	]


func _refresh_section_metrics() -> void:
	if _menu_root == null:
		return
	var viewport_rect: Rect2 = _menu_root.get_viewport_rect()
	_section_width = viewport_rect.size.x
	_section_height = viewport_rect.size.y


func _update_section_layout() -> void:
	if _main_menu_camera_anchor != null:
		_main_menu_camera_anchor.global_position = Vector2(_section_width * 0.5, _section_height * 0.5)
	if _level_select_camera_anchor != null:
		_level_select_camera_anchor.global_position = Vector2(
			_section_width * 1.5,
			_section_height * 0.5,
		)


func _sync_camera_to_main_menu() -> void:
	if _menu_camera != null and _main_menu_camera_anchor != null:
		_menu_camera.global_position = _main_menu_camera_anchor.global_position


func _sync_camera_to_level_select() -> void:
	if _menu_camera != null and _level_select_camera_anchor != null:
		_menu_camera.global_position = _level_select_camera_anchor.global_position


func _kill_all_transition_tweens() -> void:
	_kill_section_transition_tween()
	if _camera_transition_tween != null and _camera_transition_tween.is_valid():
		_camera_transition_tween.kill()
	_camera_transition_tween = null


func _kill_section_transition_tween() -> void:
	if section_transition_tween != null and section_transition_tween.is_valid():
		section_transition_tween.kill()
	section_transition_tween = null


func _kill_level_start_tween() -> void:
	if level_start_tween != null and level_start_tween.is_valid():
		level_start_tween.kill()
	level_start_tween = null
