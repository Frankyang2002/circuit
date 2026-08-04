extends Entity
class_name PowerSink

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")
const SinkState = preload("../../../scripts/sim/sink/sink_state.gd")
const PacketIndicatorScene = preload("res://scenes/ui/PacketIndicator/packet_indicator.tscn")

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
var _last_visual_sink_state: int = -1
var _is_defeated_visual: bool = false
var _is_critical_shaking: bool = false
var _critical_shake_base_position: Vector2 = Vector2.ZERO
var _critical_shake_timer: float = 0.0
var _critical_shake_phase: int = 0


func _ready() -> void:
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
	_critical_shake_timer -= delta
	if _critical_shake_timer > 0.0:
		return
	_critical_shake_timer = critical_shake_interval
	_critical_shake_phase = (_critical_shake_phase + 1) % 4
	var offset := Vector2.ZERO
	match _critical_shake_phase:
		0:
			offset = Vector2(critical_shake_strength, 0.0)
		1:
			offset = Vector2(-critical_shake_strength, 0.0)
		2:
			offset = Vector2(0.0, critical_shake_strength)
		3:
			offset = Vector2(0.0, -critical_shake_strength)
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
	if _sim != null and _sink_node_id > 0:
		var runtime = _sim.sinks.get_runtime_state(_sink_node_id)
		if runtime != null:
			state = runtime.state
			powered_ratio = _sim.sinks.get_powered_progress_ratio(_sink_node_id)
			failure_remaining_ratio = _sim.sinks.get_failure_remaining_ratio(_sink_node_id)
			awaiting_first_demand_delay = (
				runtime.awaiting_first_demand
				and runtime.grace_remaining > 0.0
			)
	for slot_index in range(_indicator_nodes.size()):
		var indicator: Control = _indicator_nodes[slot_index]
		indicator.configure(texture, light_colour, dark_colour)
		indicator.set_indicator_visible(true)
		match state:
			SinkState.State.FAILED:
				indicator.show_failed()
			SinkState.State.POWERED:
				indicator.show_powered(powered_ratio)
			SinkState.State.REQUESTING, SinkState.State.CRITICAL:
				var is_critical: bool = state == SinkState.State.CRITICAL
				indicator.show_demand_empty(failure_remaining_ratio, is_critical)
			SinkState.State.UNPOWERED:
				if awaiting_first_demand_delay:
					indicator.show_demand_empty(1.0)
				else:
					indicator.show_demand_unpowered_slot()
			SinkState.State.SPAWN_ANIMATING:
				indicator.show_demand_unpowered_slot()
			_:
				indicator.show_demand_unpowered_slot()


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
		demand_indicator_anchor.position = Vector2(0.0, -46.0)
		add_child(demand_indicator_anchor)
	if demand_indicators == null:
		demand_indicators = demand_indicator_anchor.get_node_or_null("DemandIndicators") as HBoxContainer
	if demand_indicators == null:
		demand_indicators = HBoxContainer.new()
		demand_indicators.name = "DemandIndicators"
		demand_indicators.add_theme_constant_override("separation", 4)
		demand_indicators.alignment = BoxContainer.ALIGNMENT_CENTER
		demand_indicator_anchor.add_child(demand_indicators)
	if demand_indicator_anchor != null:
		demand_indicator_anchor.modulate = Color.WHITE
	if demand_indicators != null:
		demand_indicators.modulate = Color.WHITE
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
