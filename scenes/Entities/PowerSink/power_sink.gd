extends Entity
class_name PowerSink

const VisualLayers = preload("../../../scripts/visual/visual_layers.gd")
const TierVisuals = preload("../../../scripts/visual/tier_visuals.gd")

var demand_tier: int = 1

var configured_initial_powered_duration: float = -1.0
var configured_grace_period: float = -1.0
var is_starting_sink: bool = false
var awaiting_spawn_activation: bool = false

@onready var visual_root: Node2D = get_node_or_null("VisualRoot") as Node2D
@onready var sprite: Sprite2D = _resolve_sprite()
@onready var label: Label = get_node_or_null("Label")

var _sim = null
var _sink_node_id: int = -1
var _debug_refresh_accum: float = 0.0
var _signals_connected: bool = false
var _receive_tween: Tween = null
var _spawn_tween: Tween = null
var _normal_visual_position: Vector2 = Vector2.ZERO
var _normal_visual_scale: Vector2 = Vector2.ONE

const DEBUG_REFRESH_INTERVAL: float = 0.25


func _ready() -> void:
	_ensure_visual_hierarchy()
	entity_sprite = sprite
	VisualLayers.apply_building_root(self)
	_update_sprite()
	if label != null:
		VisualLayers.apply_debug_label(label)
		label.add_theme_font_size_override("font_size", 10)
	_refresh_debug_label()


func _exit_tree() -> void:
	_kill_receive_tween()
	_kill_spawn_tween()
	if _sim != null and _sim.sinks != null and _signals_connected:
		if _sim.sinks.request_delivered.is_connected(_on_request_delivered):
			_sim.sinks.request_delivered.disconnect(_on_request_delivered)
		if _sim.sinks.sink_runtime_changed.is_connected(_on_sink_runtime_changed):
			_sim.sinks.sink_runtime_changed.disconnect(_on_sink_runtime_changed)
		if _sim.sinks.request_reserved.is_connected(_on_request_dispatch_changed):
			_sim.sinks.request_reserved.disconnect(_on_request_dispatch_changed)
		if _sim.sinks.request_unassigned.is_connected(_on_request_dispatch_changed):
			_sim.sinks.request_unassigned.disconnect(_on_request_dispatch_changed)
	_signals_connected = false


func _process(delta: float) -> void:
	_debug_refresh_accum += delta
	if _debug_refresh_accum < DEBUG_REFRESH_INTERVAL:
		return
	_debug_refresh_accum = 0.0
	_refresh_debug_label()


func set_tier(value: int) -> void:
	demand_tier = maxi(1, mini(5, value))
	_update_sprite()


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


func _update_sprite() -> void:
	if sprite == null:
		return
	TierVisuals.apply_sink_sprite(sprite, demand_tier)


func cycle_pass() -> void:
	pass


func prepare_demand() -> void:
	pass


func recieve_power(_power: Power) -> void:
	pass


func bind_simulation_proxy(simulation, node_id: int) -> void:
	if simulation == null:
		return
	if node_id <= 0:
		return
	if simulation.sinks == null:
		return

	_sim = simulation
	_sink_node_id = node_id
	_connect_sink_signals()
	_refresh_debug_label()


func _connect_sink_signals() -> void:
	if _signals_connected or _sim == null or _sim.sinks == null or _sink_node_id <= 0:
		return
	if not _sim.sinks.sink_runtime_changed.is_connected(_on_sink_runtime_changed):
		_sim.sinks.sink_runtime_changed.connect(_on_sink_runtime_changed)
	if not _sim.sinks.request_reserved.is_connected(_on_request_dispatch_changed):
		_sim.sinks.request_reserved.connect(_on_request_dispatch_changed)
	if not _sim.sinks.request_unassigned.is_connected(_on_request_dispatch_changed):
		_sim.sinks.request_unassigned.connect(_on_request_dispatch_changed)
	if not _sim.sinks.request_delivered.is_connected(_on_request_delivered):
		_sim.sinks.request_delivered.connect(_on_request_delivered)
	_signals_connected = true


func _on_request_delivered(_request_id: int, sink_node_id: int) -> void:
	if sink_node_id != _sink_node_id:
		return
	play_receive_power_animation()


func _on_request_dispatch_changed(_a = null, _b = null, _c = null) -> void:
	_refresh_debug_label()


func _on_sink_runtime_changed(sink_node_id: int) -> void:
	if sink_node_id != _sink_node_id:
		return
	_refresh_debug_label()


func _ensure_visual_hierarchy() -> void:
	if visual_root == null:
		visual_root = get_node_or_null("VisualRoot") as Node2D
	if visual_root == null:
		visual_root = Node2D.new()
		visual_root.name = "VisualRoot"
		add_child(visual_root)
	sprite = _resolve_sprite()
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		visual_root.add_child(sprite)
	if label == null:
		label = get_node_or_null("Label") as Label


func _resolve_sprite() -> Sprite2D:
	var root := get_node_or_null("VisualRoot") as Node2D
	if root != null:
		return root.get_node_or_null("Sprite2D") as Sprite2D
	return get_node_or_null("Sprite2D") as Sprite2D


func _kill_receive_tween() -> void:
	if _receive_tween != null and is_instance_valid(_receive_tween):
		_receive_tween.kill()
	_receive_tween = null


func _kill_spawn_tween() -> void:
	if _spawn_tween != null and is_instance_valid(_spawn_tween):
		_spawn_tween.kill()
	_spawn_tween = null


func _cache_normal_visual_transform() -> void:
	if visual_root == null:
		return
	_normal_visual_position = visual_root.position
	var scale: Vector2 = visual_root.scale
	_normal_visual_scale = Vector2.ONE if scale.length_squared() < 0.25 else scale


func _refresh_debug_label() -> void:
	if label == null:
		return
	if _sim == null or _sink_node_id <= 0:
		label.text = "sink"
		return
	var runtime = _sim.sinks.get_runtime_state(_sink_node_id)
	if runtime == null:
		label.text = "sink"
		return
	var state_name := _sink_state_name(runtime.state)
	var timer_text := ""
	match runtime.state:
		0:
			timer_text = "pwr=%.1f" % runtime.powered_remaining
		4:
			timer_text = "grace=%.1f" % runtime.grace_remaining
		5:
			timer_text = "SPAWN"
		1, 2:
			var request = _sim.sinks.get_request(runtime.active_request_id)
			if request != null:
				timer_text = "fail=%.1f" % request.get_failure_remaining(_sim.sinks.get_sim_time())
		3:
			timer_text = "FAILED"
	var request_state := ""
	var route_text := ""
	if runtime.active_request_id > 0:
		var request = _sim.sinks.get_request(runtime.active_request_id)
		if request != null:
			match request.state:
				0:
					request_state = "UNASSIGNED"
					if _sim.dispatcher != null:
						var reason: String = _sim.dispatcher.get_last_no_route_reason(request.request_id)
						if not reason.is_empty():
							route_text = " nr=%s" % reason
				1:
					request_state = "RESERVED"
				2:
					request_state = "PRODUCING"
					if _sim.generator_system != null:
						var job = _sim.generator_system.get_job_for_request(request.request_id)
						if job != null:
							route_text = " rem=%.1f" % job.get_production_remaining()
				3:
					request_state = "IN_TRANSIT"
				_:
					request_state = str(request.state)
			if request.state == 1 and _sim.dispatcher != null:
				var route = _sim.dispatcher.get_route_for_request(request.request_id)
				if route != null:
					route_text = " r=%d g=%d s=%.1f" % [
						route.get_route_id(),
						route.get_generator_node_id(),
						route.get_estimated_cost(),
					]
	label.text = "%s %s T%d %s #%d%s" % [
		state_name,
		request_state,
		runtime.required_energy_tier,
		timer_text,
		runtime.active_request_id,
		route_text,
	]
	_update_debug_tint(runtime.state)


func _update_debug_tint(state: int) -> void:
	if sprite == null:
		return
	match state:
		2:
			sprite.modulate = Color(1.0, 0.85, 0.4)
		3:
			sprite.modulate = Color(0.55, 0.55, 0.55)
		4:
			sprite.modulate = Color(0.85, 0.9, 1.0)
		5:
			sprite.modulate = Color(0.75, 0.85, 1.0)
		_:
			sprite.modulate = Color.WHITE


func _sink_state_name(state: int) -> String:
	match state:
		0:
			return "PWR"
		1:
			return "REQ"
		2:
			return "CRT"
		3:
			return "FAIL"
		4:
			return "OFF"
		5:
			return "SPN"
		_:
			return "?"
