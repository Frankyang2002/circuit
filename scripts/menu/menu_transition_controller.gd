extends Node
class_name MenuTransitionController

const MenuStateScript = preload("res://scripts/menu/menu_state.gd")
const LevelCarouselCardScript = preload("res://scripts/menu/level_select/level_carousel_card.gd")
const GameBalanceScript = preload("res://scripts/balance/game_balance.gd")

signal menu_state_changed(new_state: int)

@export var transition_speed_pixels_per_second: float = 8000.0
@export var power_drop_duration: float = 0.35
@export var card_expand_duration: float = 0.65
@export var level_load_delay: float = 0.05

var menu_state: int = MenuStateScript.State.MAIN_MENU

var _menu_root: Control
var _menu_camera: Camera2D
var _transition_power_layer: Node2D
var _quit_hexagon_host: Node2D
var _transition_route: Node2D
var _card_expansion_layer: Control
var _level_carousel: LevelCarousel
var _level_select_menu_item: MenuPowerItem
var _free_play_menu_item: MenuPowerItem
var _options_menu_item: MenuPowerItem
var _daily_menu_item: MenuPowerItem
var _quit_menu_item: MenuPowerItem
var _free_play_setup_panel: FreePlaySetupPanel
var _options_setup_panel
var _daily_setup_panel
var _menu_items: Array[MenuPowerItem] = []
var _main_menu_camera_anchor: Marker2D
var _level_select_camera_anchor: Marker2D
var _free_play_camera_anchor: Marker2D
var _options_camera_anchor: Marker2D
var _daily_camera_anchor: Marker2D

var section_transition_tween: Tween
var _camera_transition_tween: Tween
var level_start_tween: Tween

var _section_width: float = 0.0
var _section_height: float = 0.0
var _level_select_circle: Sprite2D
var _free_play_triangle: Sprite2D
var _options_pentagon: Sprite2D
var _daily_diamond: Sprite2D
var _quit_hexagon: Sprite2D
var _last_forward_route: Array[Vector2] = []
var _last_free_play_forward_route: Array[Vector2] = []
var _last_options_forward_route: Array[Vector2] = []
var _last_daily_forward_route: Array[Vector2] = []
var _last_quit_forward_route: Array[Vector2] = []
var _route_animation_generation: int = 0
var _committed_card: LevelCarouselCard
var _committed_level_id: StringName = &""


func configure(context: Dictionary) -> void:
	var balance = GameBalanceScript.load_default()
	if balance != null:
		balance.apply_to_menu_transition(self)
	_menu_root = context.get("menu_root")
	_menu_camera = context.get("menu_camera")
	_transition_power_layer = context.get("transition_power_layer")
	_quit_hexagon_host = context.get("quit_hexagon_host")
	_transition_route = context.get("transition_route")
	_card_expansion_layer = context.get("card_expansion_layer")
	if _card_expansion_layer == null:
		_card_expansion_layer = context.get("transition_free_layer")
	_level_carousel = context.get("level_carousel")
	_level_select_menu_item = context.get("level_select_menu_item")
	_free_play_menu_item = context.get("free_play_menu_item")
	_options_menu_item = context.get("options_menu_item")
	_daily_menu_item = context.get("daily_menu_item")
	_quit_menu_item = context.get("quit_menu_item")
	_free_play_setup_panel = context.get("free_play_setup_panel")
	_options_setup_panel = context.get("options_setup_panel")
	_daily_setup_panel = context.get("daily_setup_panel")
	_menu_items = context.get("menu_items", [])
	_main_menu_camera_anchor = context.get("main_menu_camera_anchor")
	_level_select_camera_anchor = context.get("level_select_camera_anchor")
	_free_play_camera_anchor = context.get("free_play_camera_anchor")
	_options_camera_anchor = context.get("options_camera_anchor")
	_daily_camera_anchor = context.get("daily_camera_anchor")
	_kill_all_transition_tweens()
	_kill_level_start_tween()
	_refresh_section_metrics()
	_sync_camera_to_main_menu()
	_restore_circle_to_menu_item()
	_restore_triangle_to_menu_item()
	_restore_pentagon_to_menu_item()
	_restore_diamond_to_menu_item()
	_restore_hexagon_to_menu_item()


func handle_viewport_resized() -> void:
	if _is_transition_state_active():
		return
	_refresh_section_metrics()
	_update_section_layout()
	match menu_state:
		MenuStateScript.State.MAIN_MENU:
			_sync_camera_to_main_menu()
			_restore_circle_to_menu_item()
			_restore_triangle_to_menu_item()
			_restore_pentagon_to_menu_item()
			_restore_diamond_to_menu_item()
			_restore_hexagon_to_menu_item()
		MenuStateScript.State.LEVEL_SELECT:
			_sync_camera_to_level_select()
			_place_circle_at_selected_card_anchor()
		MenuStateScript.State.FREE_PLAY:
			_sync_camera_to_free_play()
			_place_triangle_at_setup_anchor()
		MenuStateScript.State.OPTIONS:
			_sync_camera_to_options()
			_place_pentagon_at_setup_anchor()
		MenuStateScript.State.DAILY:
			_sync_camera_to_daily()
			_place_diamond_at_setup_anchor()
		MenuStateScript.State.QUIT_CONFIRM:
			_sync_camera_to_main_menu()
			_place_hexagon_at_quit_confirm_anchor()


func is_transition_state_active() -> bool:
	return _is_transition_state_active()


func can_handle_main_menu_input() -> bool:
	return menu_state == MenuStateScript.State.MAIN_MENU


func can_handle_level_select_input() -> bool:
	return menu_state == MenuStateScript.State.LEVEL_SELECT


func can_handle_free_play_input() -> bool:
	return menu_state == MenuStateScript.State.FREE_PLAY


func can_handle_options_input() -> bool:
	return menu_state == MenuStateScript.State.OPTIONS


func can_handle_daily_input() -> bool:
	return menu_state == MenuStateScript.State.DAILY


func can_handle_quit_confirm_input() -> bool:
	return menu_state == MenuStateScript.State.QUIT_CONFIRM


func is_quit_flow_active() -> bool:
	return menu_state in [
		MenuStateScript.State.QUIT_ENTERING,
		MenuStateScript.State.QUIT_CONFIRM,
		MenuStateScript.State.QUIT_EXITING,
		MenuStateScript.State.QUIT_COMMITTED,
	]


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
	if menu_state == MenuStateScript.State.MOVING_FROM_FREE_PLAY:
		complete_return_from_free_play_immediately()
		return
	if menu_state == MenuStateScript.State.MOVING_FROM_OPTIONS:
		complete_return_from_options_immediately()
		return
	if menu_state == MenuStateScript.State.FREE_PLAY:
		return_from_free_play()
		return
	if menu_state == MenuStateScript.State.OPTIONS:
		return_from_options()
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


func open_free_play() -> void:
	if menu_state == MenuStateScript.State.MOVING_TO_FREE_PLAY:
		complete_open_free_play_immediately()
		return
	if menu_state != MenuStateScript.State.MAIN_MENU:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_TO_FREE_PLAY)
	var generation := _begin_route_animation()
	await _animate_to_free_play(generation)
	if generation != _route_animation_generation:
		return
	set_menu_state(MenuStateScript.State.FREE_PLAY)
	_place_triangle_at_setup_anchor()
	if _free_play_setup_panel != null:
		_free_play_setup_panel.reset_to_defaults()
	set_menu_input_enabled(true)


func return_from_free_play() -> void:
	if menu_state == MenuStateScript.State.MOVING_FROM_FREE_PLAY:
		complete_return_from_free_play_immediately()
		return
	if menu_state != MenuStateScript.State.FREE_PLAY:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_FROM_FREE_PLAY)
	var generation := _begin_route_animation()
	await _animate_from_free_play(generation)
	if generation != _route_animation_generation:
		return
	_restore_triangle_to_menu_item()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func complete_open_free_play_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_TO_FREE_PLAY:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_triangle()
	_place_triangle_at_setup_anchor()
	_sync_camera_to_free_play()
	set_menu_state(MenuStateScript.State.FREE_PLAY)
	if _free_play_setup_panel != null:
		_free_play_setup_panel.reset_to_defaults()
	set_menu_input_enabled(true)


func complete_return_from_free_play_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_FROM_FREE_PLAY:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_triangle()
	_restore_triangle_to_menu_item()
	_sync_camera_to_main_menu()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func open_options() -> void:
	if menu_state == MenuStateScript.State.MOVING_TO_OPTIONS:
		complete_open_options_immediately()
		return
	if menu_state != MenuStateScript.State.MAIN_MENU:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_TO_OPTIONS)
	var generation := _begin_route_animation()
	await _animate_to_options(generation)
	if generation != _route_animation_generation:
		return
	set_menu_state(MenuStateScript.State.OPTIONS)
	_place_pentagon_at_setup_anchor()
	if _options_setup_panel != null:
		_options_setup_panel.reload_from_disk()
	set_menu_input_enabled(true)


func return_from_options() -> void:
	if menu_state == MenuStateScript.State.MOVING_FROM_OPTIONS:
		complete_return_from_options_immediately()
		return
	if menu_state != MenuStateScript.State.OPTIONS:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_FROM_OPTIONS)
	var generation := _begin_route_animation()
	await _animate_from_options(generation)
	if generation != _route_animation_generation:
		return
	_restore_pentagon_to_menu_item()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func complete_open_options_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_TO_OPTIONS:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_pentagon()
	_place_pentagon_at_setup_anchor()
	_sync_camera_to_options()
	set_menu_state(MenuStateScript.State.OPTIONS)
	if _options_setup_panel != null:
		_options_setup_panel.reload_from_disk()
	set_menu_input_enabled(true)


func complete_return_from_options_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_FROM_OPTIONS:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_pentagon()
	_restore_pentagon_to_menu_item()
	_sync_camera_to_main_menu()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func open_daily() -> void:
	if menu_state == MenuStateScript.State.MOVING_TO_DAILY:
		complete_open_daily_immediately()
		return
	if menu_state != MenuStateScript.State.MAIN_MENU:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_TO_DAILY)
	var generation := _begin_route_animation()
	await _animate_to_daily(generation)
	if generation != _route_animation_generation:
		return
	set_menu_state(MenuStateScript.State.DAILY)
	_place_diamond_at_setup_anchor()
	if _daily_setup_panel != null and _daily_setup_panel.has_method("reload_challenge"):
		_daily_setup_panel.reload_challenge()
	set_menu_input_enabled(true)


func return_from_daily() -> void:
	if menu_state == MenuStateScript.State.MOVING_FROM_DAILY:
		complete_return_from_daily_immediately()
		return
	if menu_state != MenuStateScript.State.DAILY:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.MOVING_FROM_DAILY)
	var generation := _begin_route_animation()
	await _animate_from_daily(generation)
	if generation != _route_animation_generation:
		return
	_restore_diamond_to_menu_item()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func complete_open_daily_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_TO_DAILY:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_diamond()
	_place_diamond_at_setup_anchor()
	_sync_camera_to_daily()
	set_menu_state(MenuStateScript.State.DAILY)
	if _daily_setup_panel != null and _daily_setup_panel.has_method("reload_challenge"):
		_daily_setup_panel.reload_challenge()
	set_menu_input_enabled(true)


func complete_return_from_daily_immediately() -> void:
	if menu_state != MenuStateScript.State.MOVING_FROM_DAILY:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_diamond()
	_restore_diamond_to_menu_item()
	_sync_camera_to_main_menu()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func start_daily_run(challenge_config) -> void:
	if menu_state != MenuStateScript.State.DAILY or challenge_config == null:
		return
	set_menu_state(MenuStateScript.State.STARTING_DAILY)
	set_menu_input_enabled(false)
	await animate_diamond_into_start_button()
	if menu_state != MenuStateScript.State.STARTING_DAILY:
		return
	SceneManager.start_daily_challenge(challenge_config)


func animate_diamond_into_start_button() -> void:
	var diamond := _ensure_detached_diamond()
	if diamond == null:
		return
	_kill_level_start_tween()
	var target_global: Vector2 = get_daily_power_drop_target_global()
	target_global.x = diamond.global_position.x
	level_start_tween = create_tween()
	level_start_tween.set_parallel(true)
	level_start_tween.set_trans(Tween.TRANS_QUAD)
	level_start_tween.set_ease(Tween.EASE_IN)
	level_start_tween.tween_property(diamond, "global_position:y", target_global.y, power_drop_duration)
	level_start_tween.tween_property(diamond, "modulate:a", 0.0, power_drop_duration)
	await level_start_tween.finished
	level_start_tween = null
	diamond.visible = false


func open_quit_confirm() -> void:
	if menu_state == MenuStateScript.State.QUIT_ENTERING:
		complete_open_quit_confirm_immediately()
		return
	if menu_state != MenuStateScript.State.MAIN_MENU:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.QUIT_ENTERING)
	var generation := _begin_route_animation()
	await _animate_to_quit_confirm(generation)
	if generation != _route_animation_generation:
		return
	_place_hexagon_at_quit_confirm_anchor()
	await _pulse_quit_hexagon_once()
	if generation != _route_animation_generation:
		return
	set_menu_state(MenuStateScript.State.QUIT_CONFIRM)
	set_menu_input_enabled(true)


func cancel_quit_confirm() -> void:
	if menu_state == MenuStateScript.State.QUIT_EXITING:
		complete_cancel_quit_confirm_immediately()
		return
	if menu_state != MenuStateScript.State.QUIT_CONFIRM and menu_state != MenuStateScript.State.QUIT_ENTERING:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.QUIT_EXITING)
	var generation := _begin_route_animation()
	await _animate_from_quit_confirm(generation)
	if generation != _route_animation_generation:
		return
	_restore_hexagon_to_menu_item()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func commit_quit_confirm() -> void:
	if menu_state != MenuStateScript.State.QUIT_CONFIRM:
		return
	set_menu_input_enabled(false)
	set_menu_state(MenuStateScript.State.QUIT_COMMITTED)
	await _animate_quit_commit()


func complete_commit_quit_immediately() -> void:
	if menu_state != MenuStateScript.State.QUIT_CONFIRM:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	var hexagon := _ensure_detached_hexagon()
	if hexagon != null:
		hexagon.scale = Vector2.ONE * 0.35
		hexagon.modulate.a = 0.0
	set_menu_state(MenuStateScript.State.QUIT_COMMITTED)
	set_menu_input_enabled(false)


func set_quit_confirm_hover(hovered: bool) -> void:
	if _quit_hexagon == null or not is_instance_valid(_quit_hexagon):
		return
	if menu_state != MenuStateScript.State.QUIT_CONFIRM:
		return
	_quit_hexagon.scale = Vector2.ONE * (1.18 if hovered else 1.1)
	keep_quit_hexagon_bright()


func keep_quit_hexagon_bright() -> void:
	if _quit_hexagon != null and is_instance_valid(_quit_hexagon):
		_quit_hexagon.modulate.a = 1.0
		_quit_hexagon.visible = true
		return
	if _quit_menu_item != null and _quit_menu_item.packet_visual != null:
		_quit_menu_item.packet_visual.modulate.a = 1.0


func is_point_over_quit_hexagon(global_point: Vector2) -> bool:
	if _quit_hexagon == null or not is_instance_valid(_quit_hexagon) or not _quit_hexagon.visible:
		return false
	var local_point: Vector2 = _quit_hexagon.to_local(global_point)
	var hit_rect: Rect2 = _quit_hexagon.get_rect().grow(12.0)
	return hit_rect.has_point(local_point)


func complete_open_quit_confirm_immediately() -> void:
	if menu_state != MenuStateScript.State.QUIT_ENTERING:
		return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_hexagon()
	_place_hexagon_at_quit_confirm_anchor()
	_sync_camera_to_main_menu()
	set_menu_state(MenuStateScript.State.QUIT_CONFIRM)
	set_menu_input_enabled(true)


func complete_cancel_quit_confirm_immediately() -> void:
	if menu_state != MenuStateScript.State.QUIT_EXITING and menu_state != MenuStateScript.State.QUIT_ENTERING:
		if menu_state != MenuStateScript.State.QUIT_CONFIRM:
			return
	_begin_route_animation()
	_kill_all_transition_tweens()
	_ensure_detached_hexagon()
	_restore_hexagon_to_menu_item()
	_sync_camera_to_main_menu()
	set_menu_state(MenuStateScript.State.MAIN_MENU)
	set_menu_input_enabled(true)


func get_quit_confirm_anchor_global() -> Vector2:
	if _main_menu_camera_anchor != null:
		return _main_menu_camera_anchor.global_position
	if _menu_root != null:
		return _menu_root.get_viewport_rect().size * 0.5
	return Vector2.ZERO


func get_quit_hexagon_global() -> Vector2:
	if _quit_hexagon != null and is_instance_valid(_quit_hexagon):
		return _quit_hexagon.global_position
	return get_quit_confirm_anchor_global()


func _animate_to_quit_confirm(generation: int) -> void:
	_kill_all_transition_tweens()
	var hexagon := _detach_quit_hexagon()
	if hexagon == null:
		return
	var start_global: Vector2 = hexagon.global_position
	var end_global: Vector2 = get_quit_confirm_anchor_global()
	var route: Array[Vector2] = build_quit_confirm_route(start_global, end_global)
	_last_quit_forward_route = route.duplicate()
	await _animate_shape_along_route(
		hexagon,
		route,
		false,
		generation,
		_main_menu_camera_anchor.global_position if _main_menu_camera_anchor != null else end_global,
	)


func _animate_from_quit_confirm(generation: int) -> void:
	_kill_all_transition_tweens()
	var hexagon := _ensure_detached_hexagon()
	if hexagon == null or _last_quit_forward_route.is_empty():
		_restore_hexagon_to_menu_item()
		return
	await _animate_shape_along_route(
		hexagon,
		_last_quit_forward_route,
		true,
		generation,
		_main_menu_camera_anchor.global_position if _main_menu_camera_anchor != null else hexagon.global_position,
	)
	if generation != _route_animation_generation:
		return
	_restore_hexagon_to_menu_item()


func _pulse_quit_hexagon_once() -> void:
	var hexagon := _ensure_detached_hexagon()
	if hexagon == null:
		return
	var base_scale: Vector2 = hexagon.scale
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(hexagon, "scale", base_scale * 1.18, 0.12)
	tween.tween_property(hexagon, "scale", base_scale * 1.1, 0.14)
	await tween.finished


func _animate_quit_commit() -> void:
	var hexagon := _ensure_detached_hexagon()
	if hexagon == null:
		return
	_kill_level_start_tween()
	level_start_tween = create_tween()
	level_start_tween.set_parallel(true)
	level_start_tween.set_trans(Tween.TRANS_QUAD)
	level_start_tween.set_ease(Tween.EASE_IN)
	level_start_tween.tween_property(hexagon, "scale", hexagon.scale * 0.35, 0.28)
	level_start_tween.tween_property(hexagon, "modulate:a", 0.0, 0.28)
	await level_start_tween.finished
	level_start_tween = null


func start_selected_level(resume: bool = false) -> void:
	if menu_state != MenuStateScript.State.LEVEL_SELECT:
		return
	set_menu_state(MenuStateScript.State.STARTING_LEVEL)
	set_menu_input_enabled(false)
	if _level_carousel != null:
		_level_carousel.stop_all_tweens()
		_level_carousel.freeze_current_layout()
	_committed_card = _get_committed_selected_card()
	if _committed_card == null or _committed_card.level == null:
		push_error("MenuTransitionController: No selected level card")
		SceneManager.pending_campaign_resume = false
		restore_level_select_after_failed_launch()
		return
	_committed_level_id = _committed_card.level.level_id
	if not SceneManager.prepare_campaign_level(_committed_card.level):
		SceneManager.pending_campaign_resume = false
		restore_level_select_after_failed_launch()
		return
	SceneManager.pending_campaign_resume = resume
	await get_tree().process_frame
	await get_tree().process_frame
	await _run_level_start_sequence()


func restore_level_select_after_failed_launch() -> void:
	if _level_carousel != null and _committed_card != null:
		_level_carousel.release_committed_card(_committed_card)
	_committed_card = null
	_committed_level_id = &""
	set_menu_state(MenuStateScript.State.LEVEL_SELECT)
	set_menu_input_enabled(true)


func set_menu_state(new_state: int) -> void:
	menu_state = new_state
	menu_state_changed.emit(new_state)


func set_menu_input_enabled(enabled: bool) -> void:
	if _level_carousel != null:
		_level_carousel.set_transition_input_blocked(not enabled)


func get_main_menu_power_anchor_global() -> Vector2:
	if _level_select_menu_item != null:
		return _level_select_menu_item.get_packet_global_position()
	return Vector2.ZERO


func get_level_card_power_anchor_global() -> Vector2:
	if _level_carousel != null:
		return _level_carousel.get_selected_card_circle_anchor_global_position()
	return Vector2.ZERO


func build_forward_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	if _transition_route != null and _transition_route.has_method("build_horizontal_route"):
		return _transition_route.build_horizontal_route(start_global, end_global)
	var aligned_end := Vector2(end_global.x, start_global.y)
	return [start_global, aligned_end]


func build_free_play_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	if _transition_route != null and _transition_route.has_method("build_free_play_route"):
		return _transition_route.build_free_play_route(start_global, end_global)
	var left_first: float = maxf(120.0, (start_global.x - end_global.x) * 0.34)
	var corner_x: float = start_global.x - left_first
	if corner_x <= end_global.x:
		corner_x = end_global.x - maxf(96.0, left_first * 0.35)
	var first_corner := Vector2(corner_x, start_global.y)
	var second_corner := Vector2(corner_x, end_global.y)
	return [start_global, first_corner, second_corner, end_global]


func build_options_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	if _transition_route != null and _transition_route.has_method("build_options_route"):
		return _transition_route.build_options_route(start_global, end_global)
	var corner := Vector2(end_global.x, start_global.y)
	return [start_global, corner, end_global]


func build_daily_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	if _transition_route != null and _transition_route.has_method("build_daily_route"):
		return _transition_route.build_daily_route(start_global, end_global)
	var corner := Vector2(end_global.x, start_global.y)
	return [start_global, corner, end_global]


func build_quit_confirm_route(start_global: Vector2, end_global: Vector2) -> Array[Vector2]:
	if _transition_route != null and _transition_route.has_method("build_quit_confirm_route"):
		return _transition_route.build_quit_confirm_route(start_global, end_global)
	var corner := Vector2(end_global.x, start_global.y)
	return [start_global, corner, end_global]


func debug_prepare_card_reparent(card: LevelCarouselCard) -> Dictionary:
	if card == null or _card_expansion_layer == null:
		return {}
	var before_confirm_rect: Rect2 = card.get_global_rect()
	_apply_card_reparent_for_expansion(card, before_confirm_rect)
	var before_expand_rect: Rect2 = card.get_global_rect()
	if _level_carousel != null:
		_level_carousel.release_committed_card(card)
	return {
		"before_confirm_rect": before_confirm_rect,
		"before_expand_rect": before_expand_rect,
	}


func _animate_to_level_select(generation: int) -> void:
	_kill_all_transition_tweens()
	var circle := _detach_level_select_circle()
	if circle == null:
		return
	var start_global: Vector2 = circle.global_position
	var end_global: Vector2 = get_level_card_power_anchor_global()
	var route: Array[Vector2] = build_forward_route(start_global, end_global)
	_last_forward_route = route.duplicate()
	await _animate_shape_along_route(
		circle,
		route,
		false,
		generation,
		_level_select_camera_anchor.global_position if _level_select_camera_anchor != null else end_global,
	)


func _animate_to_main_menu(generation: int) -> void:
	_kill_all_transition_tweens()
	var circle := _ensure_detached_circle()
	if circle == null or _last_forward_route.is_empty():
		_restore_circle_to_menu_item()
		return
	await _animate_shape_along_route(
		circle,
		_last_forward_route,
		true,
		generation,
		_main_menu_camera_anchor.global_position if _main_menu_camera_anchor != null else circle.global_position,
	)
	if generation != _route_animation_generation:
		return
	_restore_circle_to_menu_item()


func _animate_shape_along_route(
	shape: Node2D,
	route: Array[Vector2],
	reverse: bool,
	generation: int,
	camera_target: Vector2,
) -> void:
	if shape == null or route.size() < 2:
		return
	var points: Array[Vector2] = route.duplicate()
	if reverse:
		points.reverse()
	if _transition_route != null and _transition_route.has_method("validate_cardinal_route"):
		if not _transition_route.validate_cardinal_route(points):
			push_warning("MenuTransitionController: route is not strictly cardinal.")
	shape.global_position = points[0]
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
			.tween_property(shape, "global_position", points[index], segment_durations[index - 1])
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


func _animate_to_free_play(generation: int) -> void:
	_kill_all_transition_tweens()
	var triangle := _detach_free_play_triangle()
	if triangle == null:
		return
	var start_global: Vector2 = triangle.global_position
	var end_global: Vector2 = get_free_play_start_anchor_global()
	var route: Array[Vector2] = build_free_play_route(start_global, end_global)
	_last_free_play_forward_route = route.duplicate()
	await _animate_shape_along_route(
		triangle,
		route,
		false,
		generation,
		_free_play_camera_anchor.global_position if _free_play_camera_anchor != null else end_global,
	)


func _animate_from_free_play(generation: int) -> void:
	_kill_all_transition_tweens()
	var triangle := _ensure_detached_triangle()
	if triangle == null or _last_free_play_forward_route.is_empty():
		_restore_triangle_to_menu_item()
		return
	await _animate_shape_along_route(
		triangle,
		_last_free_play_forward_route,
		true,
		generation,
		_main_menu_camera_anchor.global_position if _main_menu_camera_anchor != null else triangle.global_position,
	)
	if generation != _route_animation_generation:
		return
	_restore_triangle_to_menu_item()


func get_free_play_start_anchor_global() -> Vector2:
	if _free_play_setup_panel != null:
		return _free_play_setup_panel.get_power_anchor_global()
	if _free_play_menu_item != null:
		return _free_play_menu_item.get_packet_global_position()
	return Vector2.ZERO


func get_free_play_power_drop_target_global() -> Vector2:
	if _free_play_setup_panel != null:
		return _free_play_setup_panel.get_power_drop_target_global()
	return get_free_play_start_anchor_global()


func _animate_to_options(generation: int) -> void:
	_kill_all_transition_tweens()
	var pentagon := _detach_options_pentagon()
	if pentagon == null:
		return
	var start_global: Vector2 = pentagon.global_position
	var end_global: Vector2 = get_options_power_anchor_global()
	var route: Array[Vector2] = build_options_route(start_global, end_global)
	_last_options_forward_route = route.duplicate()
	await _animate_shape_along_route(
		pentagon,
		route,
		false,
		generation,
		_options_camera_anchor.global_position if _options_camera_anchor != null else end_global,
	)


func _animate_from_options(generation: int) -> void:
	_kill_all_transition_tweens()
	var pentagon := _ensure_detached_pentagon()
	if pentagon == null or _last_options_forward_route.is_empty():
		_restore_pentagon_to_menu_item()
		return
	await _animate_shape_along_route(
		pentagon,
		_last_options_forward_route,
		true,
		generation,
		_main_menu_camera_anchor.global_position if _main_menu_camera_anchor != null else pentagon.global_position,
	)
	if generation != _route_animation_generation:
		return
	_restore_pentagon_to_menu_item()


func get_options_power_anchor_global() -> Vector2:
	if _options_setup_panel != null:
		return _options_setup_panel.get_power_anchor_global()
	if _options_menu_item != null:
		return _options_menu_item.get_packet_global_position()
	return Vector2.ZERO


func _animate_to_daily(generation: int) -> void:
	_kill_all_transition_tweens()
	var diamond := _detach_daily_diamond()
	if diamond == null:
		return
	var start_global: Vector2 = diamond.global_position
	var end_global: Vector2 = get_daily_power_anchor_global()
	var route: Array[Vector2] = build_daily_route(start_global, end_global)
	_last_daily_forward_route = route.duplicate()
	await _animate_shape_along_route(
		diamond,
		route,
		false,
		generation,
		_daily_camera_anchor.global_position if _daily_camera_anchor != null else end_global,
	)


func _animate_from_daily(generation: int) -> void:
	_kill_all_transition_tweens()
	var diamond := _ensure_detached_diamond()
	if diamond == null or _last_daily_forward_route.is_empty():
		_restore_diamond_to_menu_item()
		return
	await _animate_shape_along_route(
		diamond,
		_last_daily_forward_route,
		true,
		generation,
		_main_menu_camera_anchor.global_position if _main_menu_camera_anchor != null else diamond.global_position,
	)
	if generation != _route_animation_generation:
		return
	_restore_diamond_to_menu_item()


func get_daily_power_anchor_global() -> Vector2:
	if _daily_setup_panel != null and _daily_setup_panel.has_method("get_power_anchor_global"):
		return _daily_setup_panel.get_power_anchor_global()
	if _daily_menu_item != null:
		return _daily_menu_item.get_packet_global_position()
	return Vector2.ZERO


func get_daily_power_drop_target_global() -> Vector2:
	if _daily_setup_panel != null and _daily_setup_panel.has_method("get_power_drop_target_global"):
		return _daily_setup_panel.get_power_drop_target_global()
	return get_daily_power_anchor_global()


func start_free_play_run(settings: FreePlaySettings) -> void:
	if menu_state != MenuStateScript.State.FREE_PLAY or settings == null:
		return
	set_menu_state(MenuStateScript.State.STARTING_FREE_PLAY)
	set_menu_input_enabled(false)
	await animate_triangle_into_start_button()
	if menu_state != MenuStateScript.State.STARTING_FREE_PLAY:
		return
	SceneManager.start_free_play_with_settings(settings)


func animate_triangle_into_start_button() -> void:
	var triangle := _ensure_detached_triangle()
	if triangle == null:
		return
	_kill_level_start_tween()
	var target_global: Vector2 = get_free_play_power_drop_target_global()
	target_global.x = triangle.global_position.x
	level_start_tween = create_tween()
	level_start_tween.set_parallel(true)
	level_start_tween.set_trans(Tween.TRANS_QUAD)
	level_start_tween.set_ease(Tween.EASE_IN)
	level_start_tween.tween_property(triangle, "global_position:y", target_global.y, power_drop_duration)
	level_start_tween.tween_property(triangle, "modulate:a", 0.0, power_drop_duration)
	await level_start_tween.finished
	level_start_tween = null
	triangle.visible = false


func _run_level_start_sequence() -> void:
	_kill_level_start_tween()
	var card := _committed_card
	assert(card != null)
	assert(card.is_visible_in_tree())
	var committed_rect: Rect2 = card.get_global_rect()
	_level_carousel.hide_side_cards_for_launch()
	await animate_circle_into_selected_card(card)
	await expand_committed_card_in_place(card, committed_rect)
	await get_tree().create_timer(level_load_delay).timeout
	SceneManager.launch_prepared_campaign_level()
	_committed_card = null
	_committed_level_id = &""


func animate_circle_into_selected_card(card: LevelCarouselCard) -> void:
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


func expand_committed_card_in_place(card: LevelCarouselCard, start_global_rect: Rect2) -> void:
	if card == null or _card_expansion_layer == null:
		return
	_kill_level_start_tween()
	_apply_card_reparent_for_expansion(card, start_global_rect)
	await get_tree().process_frame
	var restored_rect: Rect2 = card.get_global_rect()
	assert(restored_rect.position.distance_to(start_global_rect.position) < 1.0)
	assert(restored_rect.size.distance_to(start_global_rect.size) < 1.0)
	var target_rect: Rect2 = _card_expansion_layer.get_viewport_rect()
	var target_local_position: Vector2 = (
		_card_expansion_layer.get_global_transform().affine_inverse() * target_rect.position
	)
	level_start_tween = create_tween()
	level_start_tween.set_trans(Tween.TRANS_QUAD)
	level_start_tween.set_ease(Tween.EASE_IN_OUT)
	level_start_tween.tween_property(card, "position", target_local_position, card_expand_duration)
	level_start_tween.parallel().tween_property(card, "size", target_rect.size, card_expand_duration)
	await level_start_tween.finished
	level_start_tween = null


func _apply_card_reparent_for_expansion(card: LevelCarouselCard, start_global_rect: Rect2) -> void:
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.set_offsets_preset(Control.PRESET_TOP_LEFT)
	card.pivot_offset = Vector2.ZERO
	card.scale = Vector2.ONE
	card.rotation = 0.0
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.reparent(_card_expansion_layer, true)
	var local_top_left: Vector2 = (
		_card_expansion_layer.get_global_transform().affine_inverse() * start_global_rect.position
	)
	card.position = local_top_left
	card.size = start_global_rect.size
	card.offset_left = card.position.x
	card.offset_top = card.position.y
	card.offset_right = card.position.x + card.size.x
	card.offset_bottom = card.position.y + card.size.y
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.z_index = 40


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


func _detach_free_play_triangle() -> Sprite2D:
	if _free_play_menu_item == null or _transition_power_layer == null:
		return null
	_free_play_triangle = _free_play_menu_item.detach_packet_for_transition(_transition_power_layer)
	return _free_play_triangle


func _ensure_detached_triangle() -> Sprite2D:
	if _free_play_triangle != null and is_instance_valid(_free_play_triangle):
		return _free_play_triangle
	return _detach_free_play_triangle()


func _restore_triangle_to_menu_item() -> void:
	if _free_play_menu_item != null:
		_free_play_menu_item.reattach_packet_from_transition()
	_free_play_triangle = null


func _place_triangle_at_setup_anchor() -> void:
	var triangle := _ensure_detached_triangle()
	if triangle == null:
		return
	triangle.visible = true
	triangle.modulate.a = 1.0
	triangle.global_position = get_free_play_start_anchor_global()


func _detach_options_pentagon() -> Sprite2D:
	if _options_menu_item == null or _transition_power_layer == null:
		return null
	_options_pentagon = _options_menu_item.detach_packet_for_transition(_transition_power_layer)
	return _options_pentagon


func _ensure_detached_pentagon() -> Sprite2D:
	if _options_pentagon != null and is_instance_valid(_options_pentagon):
		return _options_pentagon
	return _detach_options_pentagon()


func _restore_pentagon_to_menu_item() -> void:
	if _options_menu_item != null:
		_options_menu_item.reattach_packet_from_transition()
	_options_pentagon = null


func _place_pentagon_at_setup_anchor() -> void:
	var pentagon := _ensure_detached_pentagon()
	if pentagon == null:
		return
	pentagon.visible = true
	pentagon.modulate.a = 1.0
	pentagon.global_position = get_options_power_anchor_global()


func _detach_daily_diamond() -> Sprite2D:
	if _daily_menu_item == null or _transition_power_layer == null:
		return null
	_daily_diamond = _daily_menu_item.detach_packet_for_transition(_transition_power_layer)
	return _daily_diamond


func _ensure_detached_diamond() -> Sprite2D:
	if _daily_diamond != null and is_instance_valid(_daily_diamond):
		return _daily_diamond
	return _detach_daily_diamond()


func _restore_diamond_to_menu_item() -> void:
	if _daily_menu_item != null:
		_daily_menu_item.reattach_packet_from_transition()
	_daily_diamond = null


func _place_diamond_at_setup_anchor() -> void:
	var diamond := _ensure_detached_diamond()
	if diamond == null:
		return
	diamond.visible = true
	diamond.modulate.a = 1.0
	diamond.global_position = get_daily_power_anchor_global()


func _quit_hexagon_parent() -> Node2D:
	if _quit_hexagon_host != null:
		return _quit_hexagon_host
	return _transition_power_layer


func _detach_quit_hexagon() -> Sprite2D:
	var host: Node2D = _quit_hexagon_parent()
	if _quit_menu_item == null or host == null:
		return null
	_quit_hexagon = _quit_menu_item.detach_packet_for_transition(host)
	if _quit_hexagon != null:
		_quit_hexagon.z_index = 0
	return _quit_hexagon


func _ensure_detached_hexagon() -> Sprite2D:
	if _quit_hexagon != null and is_instance_valid(_quit_hexagon):
		return _quit_hexagon
	return _detach_quit_hexagon()


func _restore_hexagon_to_menu_item() -> void:
	if _quit_menu_item != null:
		_quit_menu_item.reattach_packet_from_transition()
	_quit_hexagon = null


func _place_hexagon_at_quit_confirm_anchor() -> void:
	var hexagon := _ensure_detached_hexagon()
	if hexagon == null:
		return
	hexagon.visible = true
	hexagon.modulate.a = 1.0
	hexagon.scale = Vector2.ONE * 1.1
	hexagon.global_position = get_quit_confirm_anchor_global()
	keep_quit_hexagon_bright()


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
		MenuStateScript.State.MOVING_TO_FREE_PLAY,
		MenuStateScript.State.MOVING_FROM_FREE_PLAY,
		MenuStateScript.State.MOVING_TO_OPTIONS,
		MenuStateScript.State.MOVING_FROM_OPTIONS,
		MenuStateScript.State.MOVING_TO_DAILY,
		MenuStateScript.State.MOVING_FROM_DAILY,
		MenuStateScript.State.STARTING_LEVEL,
		MenuStateScript.State.STARTING_DAILY,
		MenuStateScript.State.QUIT_ENTERING,
		MenuStateScript.State.QUIT_EXITING,
		MenuStateScript.State.QUIT_COMMITTED,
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
	if _free_play_camera_anchor != null:
		_free_play_camera_anchor.global_position = Vector2(
			-_section_width * 0.5,
			_section_height * 0.5,
		)
	if _options_camera_anchor != null:
		_options_camera_anchor.global_position = Vector2(
			_section_width * 0.5,
			_section_height * 1.5,
		)
	if _daily_camera_anchor != null:
		_daily_camera_anchor.global_position = Vector2(
			_section_width * 0.5,
			-_section_height * 0.5,
		)


func _sync_camera_to_main_menu() -> void:
	if _menu_camera != null and _main_menu_camera_anchor != null:
		_menu_camera.global_position = _main_menu_camera_anchor.global_position


func _sync_camera_to_level_select() -> void:
	if _menu_camera != null and _level_select_camera_anchor != null:
		_menu_camera.global_position = _level_select_camera_anchor.global_position


func _sync_camera_to_free_play() -> void:
	if _menu_camera != null and _free_play_camera_anchor != null:
		_menu_camera.global_position = _free_play_camera_anchor.global_position


func _sync_camera_to_options() -> void:
	if _menu_camera != null and _options_camera_anchor != null:
		_menu_camera.global_position = _options_camera_anchor.global_position


func _sync_camera_to_daily() -> void:
	if _menu_camera != null and _daily_camera_anchor != null:
		_menu_camera.global_position = _daily_camera_anchor.global_position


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
