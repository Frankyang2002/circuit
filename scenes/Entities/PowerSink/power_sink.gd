extends Entity
class_name PowerSink

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const SinkState = preload("../../../scripts/sim/sink/sink_state.gd")
const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")
const DEMAND_INDICATOR_ANCHOR_Y: float = -41.0
const ROUTE_WARNING_COLOUR := Color("#E8726C")
const ROUTE_WARNING_OUTLINE := Color(0.07, 0.09, 0.13, 0.95)
const ROUTE_WARNING_ALPHA_MIN: float = 0.68
const ROUTE_WARNING_ALPHA_MAX: float = 1.0
const ROUTE_WARNING_FADE_IN_DURATION: float = 0.16
const ROUTE_WARNING_FADE_OUT_DURATION: float = 0.18
const ROUTE_WARNING_PULSE_RADIANS_PER_SEC: float = 2.6
const ROUTE_WARNING_GAP_PX: float = 4.0
const ROUTE_WARNING_MARK_WIDTH: float = 14.0
const ROUTE_WARNING_Y_OFFSET_PX: float = -8.0
const ROUTE_WARNING_FONT_SIZE: int = 20

var demand_tier: int = 1
var visual_tier: int = 1

var configured_initial_powered_duration: float = -1.0
var configured_grace_period: float = -1.0
var configured_initial_request_deadline: float = -1.0
var configured_initial_demand_delay: float = 0.0
var is_starting_sink: bool = false
var awaiting_spawn_activation: bool = false

@export_range(0.0, 1.0) var defeated_visual_brightness: float = 0.65
@export var critical_shake_strength: float = 2.0
@export var critical_shake_interval: float = 0.04

const GameBalanceScript = preload("../../../scripts/balance/game_balance.gd")

@onready var visual_root: Node2D = get_node_or_null("VisualRoot") as Node2D
@onready var sprite: Sprite2D = _resolve_sprite()
@onready var demand_indicator_anchor: Control = get_node_or_null("DemandIndicatorAnchor") as Control
@onready var demand_indicators: HBoxContainer = (
	get_node_or_null("DemandIndicatorAnchor/DemandIndicators") as HBoxContainer
)

var _sim = null
var _sink_node_id: int = -1
var _signals_connected: bool = false
var _receive_tween: Tween = null
var _spawn_tween: Tween = null
var _upgrade_tween: Tween = null
var _normal_visual_position: Vector2 = Vector2.ZERO
var _normal_visual_scale: Vector2 = Vector2.ONE
var _normal_building_modulate: Color = Color.WHITE
var _indicator_nodes: Array[Control] = []
var _slot_display_modes: Array[String] = []
var _route_warning: Label = null
var _route_warning_left: Label = null
var _route_warning_right: Label = null
var _route_warning_visible: bool = false
var _route_warning_desired: bool = false
var _route_warning_alpha: float = 0.0
var _route_warning_pulse_active: bool = false
var _route_warning_pulse_time: float = 0.0
var _last_visual_sink_state: int = -1
var _is_defeated_visual: bool = false
var _is_critical_shaking: bool = false
var _critical_shake_base_position: Vector2 = Vector2.ZERO
var _critical_shake_timer: float = 0.0
var _critical_shake_phase: int = 0


func _apply_game_balance() -> void:
	var balance = GameBalanceScript.load_default()
	if balance != null:
		balance.apply_to_power_sink(self)


func _ready() -> void:
	_apply_game_balance()
	_ensure_visual_hierarchy()
	entity_sprite = sprite
	VisualLayers.apply_building_root(self)
	_cache_normal_building_modulate()
	_update_sprite()
	_rebuild_indicators()
	_refresh_indicators()


func _exit_tree() -> void:
	exit_critical_state()
	exit_defeated_state()
	_kill_receive_tween()
	_kill_spawn_tween()
	_kill_upgrade_tween()
	if _sim != null and _sim.sinks != null and _signals_connected:
		if _sim.sinks.request_delivered.is_connected(_on_request_delivered):
			_sim.sinks.request_delivered.disconnect(_on_request_delivered)
		if _sim.sinks.sink_runtime_changed.is_connected(_on_sink_runtime_changed):
			_sim.sinks.sink_runtime_changed.disconnect(_on_sink_runtime_changed)
		if _sim.sinks.sink_state_changed.is_connected(_on_sink_state_changed):
			_sim.sinks.sink_state_changed.disconnect(_on_sink_state_changed)
		if _sim.sinks.sink_visual_tier_upgraded.is_connected(_on_visual_tier_upgraded):
			_sim.sinks.sink_visual_tier_upgraded.disconnect(_on_visual_tier_upgraded)
	_signals_connected = false


func _process(delta: float) -> void:
	if _sim == null or _sink_node_id <= 0:
		return
	_refresh_indicators()
	_update_route_warning(delta)
	_update_critical_shake(delta)


func set_tier(value: int) -> void:
	demand_tier = maxi(1, mini(5, value))
	_update_sprite()
	_refresh_indicators()


func play_receive_power_animation() -> void:
	_ensure_visual_hierarchy()
	if visual_root == null:
		return
	_kill_receive_tween()
	visual_root.scale = _normal_visual_scale
	_receive_tween = create_tween()
	_receive_tween.set_trans(Tween.TRANS_LINEAR)
	_receive_tween.tween_property(visual_root, "scale", Vector2(1.18, 1.18), 0.08)
	_receive_tween.tween_property(visual_root, "scale", Vector2(0.94, 0.94), 0.08)
	_receive_tween.tween_property(visual_root, "scale", _normal_visual_scale, 0.10)


func prepare_spawn_animation() -> void:
	_ensure_visual_hierarchy()
	if visual_root == null:
		return
	_normal_visual_position = visual_root.position
	_normal_visual_scale = Vector2.ONE
	visual_root.position = _normal_visual_position + Vector2(0.0, 10.0)
	visual_root.scale = Vector2(0.01, 0.01)


func play_spawn_animation(on_complete: Callable = Callable()) -> void:
	_ensure_visual_hierarchy()
	if visual_root == null:
		if on_complete.is_valid():
			on_complete.call()
		return
	_kill_spawn_tween()
	if _normal_visual_scale.length_squared() < 0.25:
		_normal_visual_scale = Vector2.ONE
	visual_root.position = _normal_visual_position + Vector2(0.0, 10.0)
	visual_root.scale = Vector2(0.01, 0.01)
	_spawn_tween = create_tween()
	_spawn_tween.set_trans(Tween.TRANS_QUAD)
	_spawn_tween.set_ease(Tween.EASE_OUT)
	_spawn_tween.tween_property(
		visual_root,
		"position",
		_normal_visual_position + Vector2(0.0, -3.0),
		0.28,
	)
	_spawn_tween.parallel().tween_property(visual_root, "scale", Vector2(1.08, 1.08), 0.28)
	_spawn_tween.tween_property(visual_root, "position", _normal_visual_position, 0.12)
	_spawn_tween.parallel().tween_property(visual_root, "scale", _normal_visual_scale, 0.12)
	_spawn_tween.tween_callback(func() -> void:
		visual_root.position = _normal_visual_position
		visual_root.scale = _normal_visual_scale
		if on_complete.is_valid():
			on_complete.call()
	)


func play_visual_tier_upgrade_animation(new_visual_tier: int) -> void:
	_ensure_visual_hierarchy()
	if visual_root == null:
		visual_tier = new_visual_tier
		_update_sprite()
		_rebuild_indicators()
		_refresh_indicators()
		return
	_kill_upgrade_tween()
	_cache_normal_visual_transform()
	visual_tier = new_visual_tier
	_upgrade_tween = create_tween()
	_upgrade_tween.set_trans(Tween.TRANS_QUAD)
	_upgrade_tween.set_ease(Tween.EASE_IN)
	_upgrade_tween.tween_property(visual_root, "scale", Vector2(0.01, 0.01), 0.14)
	_upgrade_tween.tween_callback(func() -> void:
		_update_sprite()
		_rebuild_indicators()
		_refresh_indicators()
	)
	_upgrade_tween.tween_property(
		visual_root,
		"position",
		_normal_visual_position + Vector2(0.0, -3.0),
		0.26,
	)
	_upgrade_tween.parallel().tween_property(visual_root, "scale", Vector2(1.10, 1.10), 0.26)
	_upgrade_tween.set_ease(Tween.EASE_OUT)
	_upgrade_tween.tween_property(visual_root, "position", _normal_visual_position, 0.12)
	_upgrade_tween.parallel().tween_property(visual_root, "scale", _normal_visual_scale, 0.12)
	_upgrade_tween.tween_callback(func() -> void:
		if visual_root != null:
			visual_root.position = _normal_visual_position
			visual_root.scale = _normal_visual_scale
	)


func _update_sprite() -> void:
	if sprite == null:
		return
	sprite.modulate = _normal_building_modulate
	TierVisuals.apply_sink_sprite(sprite, demand_tier, visual_tier)
	if _is_defeated_visual:
		_apply_defeated_building_modulate()


func bind_simulation_proxy(simulation, node_id: int) -> void:
	if simulation == null:
		return
	if node_id <= 0:
		return
	if simulation.sinks == null:
		return

	_sim = simulation
	_sink_node_id = node_id
	set_process(true)
	_connect_sink_signals()
	_sync_visual_tier_from_runtime()
	_rebuild_indicators()
	_sync_visual_state_from_runtime()
	_refresh_indicators()


func _connect_sink_signals() -> void:
	if _signals_connected or _sim == null or _sim.sinks == null or _sink_node_id <= 0:
		return
	if not _sim.sinks.sink_runtime_changed.is_connected(_on_sink_runtime_changed):
		_sim.sinks.sink_runtime_changed.connect(_on_sink_runtime_changed)
	if not _sim.sinks.sink_state_changed.is_connected(_on_sink_state_changed):
		_sim.sinks.sink_state_changed.connect(_on_sink_state_changed)
	if not _sim.sinks.request_delivered.is_connected(_on_request_delivered):
		_sim.sinks.request_delivered.connect(_on_request_delivered)
	if not _sim.sinks.sink_visual_tier_upgraded.is_connected(_on_visual_tier_upgraded):
		_sim.sinks.sink_visual_tier_upgraded.connect(_on_visual_tier_upgraded)
	_signals_connected = true


func _on_request_delivered(_request_id: int, sink_node_id: int) -> void:
	if sink_node_id != _sink_node_id:
		return
	play_receive_power_animation()
	_refresh_indicators()


func _on_sink_runtime_changed(sink_node_id: int) -> void:
	if sink_node_id != _sink_node_id:
		return
	_sync_visual_tier_from_runtime()
	_refresh_indicators()


func _on_sink_state_changed(sink_node_id: int, old_state: int, new_state: int) -> void:
	if sink_node_id != _sink_node_id:
		return
	_apply_sink_state_transition(old_state, new_state)
	_last_visual_sink_state = new_state
	_refresh_indicators()


func _on_visual_tier_upgraded(sink_node_id: int, _old_tier: int, new_tier: int) -> void:
	if sink_node_id != _sink_node_id:
		return
	play_visual_tier_upgrade_animation(new_tier)


func _sync_visual_tier_from_runtime() -> void:
	if _sim == null or _sink_node_id <= 0:
		return
	var runtime = _sim.sinks.get_runtime_state(_sink_node_id)
	if runtime == null:
		return
	if runtime.visual_tier != visual_tier:
		visual_tier = runtime.visual_tier
		_update_sprite()
		_rebuild_indicators()


func get_demand_patience_ratio() -> float:
	if _sim == null or _sink_node_id <= 0:
		return 1.0
	return _sim.sinks.get_failure_remaining_ratio(_sink_node_id)


func has_disconnected_route_warning() -> bool:
	return _route_warning_visible


func has_patience_route_warning_visual() -> bool:
	return _route_warning_alpha > 0.001 and (
		(_route_warning_left != null and _route_warning_left.visible)
		or (_route_warning_right != null and _route_warning_right.visible)
	)


func get_route_warning_outline_alpha() -> float:
	if _route_warning_alpha <= 0.001:
		return 0.0
	return _route_warning_alpha


func advance_route_warning_visuals(delta: float) -> void:
	_advance_route_warning_visuals(delta)


func get_slot_display_modes() -> Array[String]:
	return _slot_display_modes.duplicate()


func _critical_window_fraction() -> float:
	if _sim == null or _sim.sinks == null or _sim.sinks.timing == null:
		return 0.33
	var timing = _sim.sinks.timing
	if timing.critical_threshold_fraction > 0.0:
		return clampf(timing.critical_threshold_fraction, 0.0001, 1.0)
	if timing.failure_countdown > 0.0:
		return clampf(timing.critical_threshold / timing.failure_countdown, 0.0001, 1.0)
	return 0.33


func enter_critical_state() -> void:
	if _is_critical_shaking:
		return
	_is_critical_shaking = true
	_critical_shake_timer = 0.0
	_critical_shake_phase = 0
	if demand_indicators != null:
		_critical_shake_base_position = demand_indicators.position


func exit_critical_state() -> void:
	if not _is_critical_shaking:
		return
	_is_critical_shaking = false
	_critical_shake_timer = 0.0
	if demand_indicators != null:
		demand_indicators.position = _critical_shake_base_position


func enter_defeated_state() -> void:
	exit_critical_state()
	if _is_defeated_visual:
		return
	_is_defeated_visual = true
	_apply_defeated_building_modulate()


func exit_defeated_state() -> void:
	if not _is_defeated_visual:
		return
	_is_defeated_visual = false
	_restore_normal_building_modulate()


func _apply_sink_state_transition(old_state: int, new_state: int) -> void:
	if old_state == SinkState.State.CRITICAL and new_state != SinkState.State.CRITICAL:
		exit_critical_state()
	if new_state == SinkState.State.CRITICAL and old_state != SinkState.State.CRITICAL:
		enter_critical_state()
	if new_state == SinkState.State.FAILED and old_state != SinkState.State.FAILED:
		enter_defeated_state()
	elif old_state == SinkState.State.FAILED and new_state != SinkState.State.FAILED:
		exit_defeated_state()


func _sync_visual_state_from_runtime() -> void:
	if _sim == null or _sink_node_id <= 0:
		return
	var runtime = _sim.sinks.get_runtime_state(_sink_node_id)
	if runtime == null:
		return
	var current_state: int = runtime.state
	if _last_visual_sink_state == current_state:
		return
	var previous_state: int = _last_visual_sink_state
	_last_visual_sink_state = current_state
	if previous_state >= 0:
		_apply_sink_state_transition(previous_state, current_state)
	else:
		if current_state == SinkState.State.CRITICAL:
			enter_critical_state()
		elif current_state == SinkState.State.FAILED:
			enter_defeated_state()


func _update_critical_shake(delta: float) -> void:
	if not _is_critical_shaking or demand_indicators == null:
		return
	if _is_simulation_paused():
		return
	var GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
	var shake_mult: float = GameSettingsScript.get_settings().get_screen_shake_multiplier()
	if shake_mult <= 0.0:
		demand_indicators.position = _critical_shake_base_position
		return
	_critical_shake_timer -= delta
	if _critical_shake_timer > 0.0:
		return
	_critical_shake_timer = critical_shake_interval
	_critical_shake_phase = (_critical_shake_phase + 1) % 4
	var strength: float = critical_shake_strength * shake_mult
	var offset := Vector2.ZERO
	match _critical_shake_phase:
		0:
			offset = Vector2(strength, 0.0)
		1:
			offset = Vector2(-strength, 0.0)
		2:
			offset = Vector2(0.0, strength)
		3:
			offset = Vector2(0.0, -strength)
	demand_indicators.position = _critical_shake_base_position + offset


func _is_simulation_paused() -> bool:
	if _sim == null:
		return false
	if _sim.sinks != null:
		return bool(_sim.sinks.paused)
	return false


func _cache_normal_building_modulate() -> void:
	_normal_building_modulate = Color.WHITE
	if visual_root != null:
		_normal_building_modulate = visual_root.modulate
	if sprite != null and not _is_defeated_visual:
		_normal_building_modulate = sprite.modulate


func _defeated_modulate_colour() -> Color:
	var brightness: float = clampf(defeated_visual_brightness, 0.0, 1.0)
	return Color(brightness, brightness, brightness, _normal_building_modulate.a)


func _apply_defeated_building_modulate() -> void:
	var defeated_colour: Color = _defeated_modulate_colour()
	if visual_root != null:
		visual_root.modulate = defeated_colour
	if sprite != null:
		sprite.modulate = defeated_colour


func _restore_normal_building_modulate() -> void:
	if visual_root != null:
		visual_root.modulate = _normal_building_modulate
	if sprite != null:
		sprite.modulate = _normal_building_modulate


func _refresh_indicators() -> void:
	if _indicator_nodes.is_empty():
		return
	var texture: Texture2D = TierVisuals.get_packet_texture(demand_tier)
	var light_colour: Color = TierVisuals.get_light_colour(demand_tier)
	var dark_colour: Color = TierVisuals.get_dark_colour(demand_tier)
	var state: int = SinkState.State.UNPOWERED
	var powered_ratio: float = 0.0
	var failure_remaining_ratio: float = 1.0
	var awaiting_first_demand_delay: bool = false
	var received_power: int = 0
	if _sim != null and _sink_node_id > 0:
		var runtime = _sim.sinks.get_runtime_state(_sink_node_id)
		if runtime != null:
			state = runtime.state
			powered_ratio = _sim.sinks.get_powered_progress_ratio(_sink_node_id)
			failure_remaining_ratio = _sim.sinks.get_failure_remaining_ratio(_sink_node_id)
			received_power = runtime.received_power
			awaiting_first_demand_delay = (
				runtime.awaiting_first_demand
				and runtime.grace_remaining > 0.0
			)
	_slot_display_modes.clear()
	for slot_index in range(_indicator_nodes.size()):
		var indicator: Control = _indicator_nodes[slot_index]
		indicator.configure(texture, light_colour, dark_colour)
		indicator.set_indicator_visible(true)
		var mode := _display_mode_for_slot(
			state,
			slot_index,
			received_power,
			awaiting_first_demand_delay,
		)
		_slot_display_modes.append(mode)
		match mode:
			"failed":
				indicator.show_failed()
			"powered":
				indicator.show_powered(powered_ratio if state == SinkState.State.POWERED else 1.0)
			"empty":
				indicator.show_demand_empty(
					failure_remaining_ratio,
					state == SinkState.State.CRITICAL,
					_critical_window_fraction(),
				)
			_:
				indicator.show_demand_unpowered_slot()


func _display_mode_for_slot(
	state: int,
	slot_index: int,
	received_power: int,
	awaiting_first_demand_delay: bool,
) -> String:
	match state:
		SinkState.State.FAILED:
			return "failed"
		SinkState.State.POWERED:
			return "powered"
		SinkState.State.REQUESTING, SinkState.State.CRITICAL:
			if slot_index < received_power:
				return "powered"
			return "empty"
		SinkState.State.UNPOWERED:
			if awaiting_first_demand_delay:
				return "empty"
			return "unpowered"
		_:
			return "unpowered"


func _should_show_route_warning() -> bool:
	if _sim == null or _sink_node_id <= 0 or _sim.sinks == null:
		return false
	var runtime = _sim.sinks.get_runtime_state(_sink_node_id)
	if runtime == null:
		return false
	if runtime.state != SinkState.State.REQUESTING and runtime.state != SinkState.State.CRITICAL:
		return false
	var dispatcher = null
	if _sim is Dictionary:
		dispatcher = _sim.get("dispatcher")
	elif _sim != null:
		dispatcher = _sim.dispatcher
	if dispatcher == null or not dispatcher.has_method("has_valid_supply_route"):
		return false
	return not dispatcher.has_valid_supply_route(_sink_node_id)


func _update_route_warning(delta: float) -> void:
	_hide_legacy_route_warning_nodes()
	_ensure_route_warning_marks()
	_route_warning_desired = _should_show_route_warning()
	_route_warning_visible = _route_warning_desired
	if not _route_warning_desired:
		_route_warning_pulse_active = false
	_advance_route_warning_visuals(delta)
	_layout_route_warning_marks()


func _advance_route_warning_visuals(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)
	if _route_warning_desired:
		if not _route_warning_pulse_active:
			var fade_speed: float = ROUTE_WARNING_ALPHA_MAX / ROUTE_WARNING_FADE_IN_DURATION
			_route_warning_alpha = move_toward(
				_route_warning_alpha,
				ROUTE_WARNING_ALPHA_MAX,
				dt * fade_speed
			)
			if _route_warning_alpha >= ROUTE_WARNING_ALPHA_MAX - 0.001:
				_route_warning_alpha = ROUTE_WARNING_ALPHA_MAX
				_route_warning_pulse_active = true
				_route_warning_pulse_time = PI * 0.5
		else:
			_route_warning_pulse_time += dt * ROUTE_WARNING_PULSE_RADIANS_PER_SEC
			var wave: float = 0.5 + 0.5 * sin(_route_warning_pulse_time)
			_route_warning_alpha = lerpf(
				ROUTE_WARNING_ALPHA_MIN,
				ROUTE_WARNING_ALPHA_MAX,
				wave
			)
	else:
		_route_warning_pulse_active = false
		if _route_warning_alpha > 0.0:
			var fade_speed: float = ROUTE_WARNING_ALPHA_MAX / ROUTE_WARNING_FADE_OUT_DURATION
			_route_warning_alpha = move_toward(_route_warning_alpha, 0.0, dt * fade_speed)
	_apply_route_warning_alpha()


func _apply_route_warning_alpha() -> void:
	var show_marks: bool = _route_warning_alpha > 0.001
	for mark in [_route_warning_left, _route_warning_right]:
		if mark == null:
			continue
		mark.visible = show_marks
		mark.modulate = Color(1.0, 1.0, 1.0, _route_warning_alpha)


func _ensure_route_warning_marks() -> void:
	if demand_indicator_anchor == null:
		return
	if _route_warning_left == null or not is_instance_valid(_route_warning_left):
		_route_warning_left = _make_route_warning_mark("RouteWarningLeft")
		demand_indicator_anchor.add_child(_route_warning_left)
	if _route_warning_right == null or not is_instance_valid(_route_warning_right):
		_route_warning_right = _make_route_warning_mark("RouteWarningRight")
		demand_indicator_anchor.add_child(_route_warning_right)


func _make_route_warning_mark(node_name: String) -> Label:
	var existing := demand_indicator_anchor.get_node_or_null(node_name) as Label
	if existing != null:
		_style_route_warning_mark(existing)
		return existing
	var mark := Label.new()
	mark.name = node_name
	_style_route_warning_mark(mark)
	return mark


func _style_route_warning_mark(mark: Label) -> void:
	mark.text = "!"
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.custom_minimum_size = Vector2(ROUTE_WARNING_MARK_WIDTH, 22.0)
	mark.add_theme_font_size_override("font_size", ROUTE_WARNING_FONT_SIZE)
	mark.add_theme_color_override("font_color", ROUTE_WARNING_COLOUR)
	mark.add_theme_constant_override("outline_size", 4)
	mark.add_theme_color_override("font_outline_color", ROUTE_WARNING_OUTLINE)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.z_index = 21
	mark.visible = false


func _layout_route_warning_marks() -> void:
	if demand_indicators == null:
		return
	var group_width: float = demand_indicators.size.x
	if group_width < 1.0:
		group_width = demand_indicators.custom_minimum_size.x
	var left_x: float = demand_indicators.position.x - ROUTE_WARNING_GAP_PX - ROUTE_WARNING_MARK_WIDTH
	var right_x: float = demand_indicators.position.x + group_width + ROUTE_WARNING_GAP_PX
	if _route_warning_left != null:
		_route_warning_left.position = Vector2(left_x, ROUTE_WARNING_Y_OFFSET_PX)
	if _route_warning_right != null:
		_route_warning_right.position = Vector2(right_x, ROUTE_WARNING_Y_OFFSET_PX)


func _hide_legacy_route_warning_nodes() -> void:
	if demand_indicator_anchor == null:
		return
	_route_warning = demand_indicator_anchor.get_node_or_null("RouteWarning") as Label
	if _route_warning != null:
		_route_warning.visible = false
		_route_warning.text = ""
	var old_glow := demand_indicator_anchor.get_node_or_null("RouteWarningGlow")
	if old_glow != null and old_glow is ColorRect:
		old_glow.visible = false


func _rebuild_indicators() -> void:
	_ensure_visual_hierarchy()
	var required: int = clampi(visual_tier, 1, 3)
	while _indicator_nodes.size() > required:
		var removed: Control = _indicator_nodes.pop_back()
		if is_instance_valid(removed):
			removed.queue_free()
	while _indicator_nodes.size() < required:
		var indicator: Control = PacketIndicatorScene.instantiate() as Control
		indicator.modulate = Color.WHITE
		demand_indicators.add_child(indicator)
		_indicator_nodes.append(indicator)
	call_deferred("_recenter_indicators")


func _recenter_indicators() -> void:
	if demand_indicators == null:
		return
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree == null:
		return
	await tree.process_frame
	if not is_instance_valid(demand_indicators):
		return
	var group_width: float = demand_indicators.size.x
	demand_indicators.position.x = -group_width * 0.5
	demand_indicators.position.y = 0.0
	_layout_route_warning_marks()
	if _is_critical_shaking:
		_critical_shake_base_position = demand_indicators.position


func _ensure_visual_hierarchy() -> void:
	if visual_root == null:
		visual_root = get_node_or_null("VisualRoot") as Node2D
	if visual_root == null:
		visual_root = Node2D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
	if demand_indicator_anchor == null:
		demand_indicator_anchor = get_node_or_null("DemandIndicatorAnchor") as Control
	if demand_indicator_anchor == null:
		demand_indicator_anchor = Control.new()
		demand_indicator_anchor.name = "DemandIndicatorAnchor"
		add_child(demand_indicator_anchor)
	demand_indicator_anchor.position = Vector2(0.0, DEMAND_INDICATOR_ANCHOR_Y)
	demand_indicator_anchor.z_index = 20
	demand_indicator_anchor.z_as_relative = true
	demand_indicator_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	demand_indicator_anchor.clip_contents = false
	demand_indicator_anchor.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	if demand_indicators == null:
		demand_indicators = demand_indicator_anchor.get_node_or_null("DemandIndicators") as HBoxContainer
	if demand_indicators == null:
		demand_indicators = HBoxContainer.new()
		demand_indicators.name = "DemandIndicators"
		demand_indicators.add_theme_constant_override("separation", 4)
		demand_indicators.alignment = BoxContainer.ALIGNMENT_CENTER
		demand_indicator_anchor.add_child(demand_indicators)
	if demand_indicators != null:
		demand_indicators.clip_contents = false
		demand_indicators.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
		demand_indicators.mouse_filter = Control.MOUSE_FILTER_IGNORE
		demand_indicators.z_index = 1
	_hide_legacy_route_warning_nodes()
	if demand_indicator_anchor != null:
		demand_indicator_anchor.modulate = Color.WHITE
	if demand_indicators != null:
		demand_indicators.modulate = Color.WHITE
	_ensure_route_warning_marks()
	_layout_route_warning_marks()
	sprite = _resolve_sprite()
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		visual_root.add_child(sprite)


func _resolve_sprite() -> Sprite2D:
	var root := get_node_or_null("VisualRoot") as Node2D
	if root != null:
		return root.get_node_or_null("Sprite2D") as Sprite2D
	return get_node_or_null("Sprite2D") as Sprite2D


func show_menu_demand_unpowered() -> void:
	exit_critical_state()
	exit_defeated_state()
	_ensure_visual_hierarchy()
	_rebuild_indicators()
	if demand_indicator_anchor != null:
		demand_indicator_anchor.visible = true
	var texture: Texture2D = TierVisuals.get_packet_texture(demand_tier)
	var light_colour: Color = TierVisuals.get_light_colour(demand_tier)
	var dark_colour: Color = TierVisuals.get_dark_colour(demand_tier)
	for indicator in _indicator_nodes:
		indicator.configure(texture, light_colour, dark_colour)
		indicator.show_demand_unpowered_slot()
	if sprite != null:
		sprite.modulate = Color(0.72, 0.74, 0.82, 1.0)


func show_menu_demand_powered() -> void:
	exit_critical_state()
	_ensure_visual_hierarchy()
	_rebuild_indicators()
	if demand_indicator_anchor != null:
		demand_indicator_anchor.visible = true
	var texture: Texture2D = TierVisuals.get_packet_texture(demand_tier)
	var light_colour: Color = TierVisuals.get_light_colour(demand_tier)
	var dark_colour: Color = TierVisuals.get_dark_colour(demand_tier)
	for indicator in _indicator_nodes:
		indicator.configure(texture, light_colour, dark_colour)
		indicator.show_powered(1.0)
	if sprite != null:
		sprite.modulate = Color.WHITE
	play_receive_power_animation()


## Tutorial-only patience drive (no SinkSystem). ratio is remaining 0..1.
func show_tutorial_patience(ratio: float, is_critical: bool = false) -> void:
	exit_defeated_state()
	_ensure_visual_hierarchy()
	_rebuild_indicators()
	if demand_indicator_anchor != null:
		demand_indicator_anchor.visible = true
	var clamped: float = clampf(ratio, 0.0, 1.0)
	var texture: Texture2D = TierVisuals.get_packet_texture(demand_tier)
	var light_colour: Color = TierVisuals.get_light_colour(demand_tier)
	var dark_colour: Color = TierVisuals.get_dark_colour(demand_tier)
	for indicator in _indicator_nodes:
		indicator.configure(texture, light_colour, dark_colour)
		if clamped <= 0.0:
			indicator.show_failed()
		else:
			indicator.show_demand_empty(clamped, is_critical)
	if clamped <= 0.0:
		enter_defeated_state()
		exit_critical_state()
	elif is_critical:
		enter_critical_state()
		if sprite != null:
			sprite.modulate = Color.WHITE
	else:
		exit_critical_state()
		if sprite != null:
			sprite.modulate = Color.WHITE


func _kill_receive_tween() -> void:
	if _receive_tween != null and is_instance_valid(_receive_tween):
		_receive_tween.kill()
	_receive_tween = null


func _kill_spawn_tween() -> void:
	if _spawn_tween != null and is_instance_valid(_spawn_tween):
		_spawn_tween.kill()
	_spawn_tween = null


func _kill_upgrade_tween() -> void:
	if _upgrade_tween != null and is_instance_valid(_upgrade_tween):
		_upgrade_tween.kill()
	_upgrade_tween = null


func prepare_for_removal() -> void:
	exit_critical_state()
	exit_defeated_state()
	_kill_upgrade_tween()
	if _spawn_tween != null and is_instance_valid(_spawn_tween):
		_spawn_tween.kill()
	_spawn_tween = null
	set_process(false)


func _cache_normal_visual_transform() -> void:
	if visual_root == null:
		return
	_normal_visual_position = visual_root.position
	var scale: Vector2 = visual_root.scale
	_normal_visual_scale = Vector2.ONE if scale.length_squared() < 0.25 else scale
