extends Node
class_name MenuDemoController

const PacketVisualScene = preload("res://scenes/Entities/packet/PacketVisual.tscn")
const PathInterpolator = preload("res://scripts/sim/packet/path_interpolator.gd")
const MenuDemoNetwork = preload("res://scripts/menu/menu_demo_network.gd")

const PRODUCTION_DURATION := 1.15
const PACKET_SPEED_CELLS := 2.25
const SINK_POWERED_HOLD := 1.35

var _grid_to_world: Callable = Callable()
var _packet_root: Node2D
var _generators: Dictionary = {}
var _sinks_by_route: Dictionary = {}
var _jobs: Array[Dictionary] = []
var _active_packets: Array[Dictionary] = []
var _sink_power_timers: Dictionary = {}


func setup(
	packet_root: Node2D,
	generators: Dictionary,
	sinks_by_route: Dictionary,
	grid_to_world: Callable,
) -> void:
	_packet_root = packet_root
	_generators = generators
	_sinks_by_route = sinks_by_route
	_grid_to_world = grid_to_world
	_jobs.clear()
	_active_packets.clear()
	_sink_power_timers.clear()
	for spec in MenuDemoNetwork.production_jobs():
		var generator_id: String = String(spec.get("generator", ""))
		var route_key: String = String(spec.get("route", ""))
		var tier: int = int(spec.get("tier", 1))
		if not MenuDemoNetwork.is_delivery_allowed(generator_id, tier, route_key):
			continue
		_jobs.append({
			"generator_id": generator_id,
			"tier": tier,
			"route": route_key,
			"interval": float(spec.get("interval", 6.0)),
			"phase": float(spec.get("phase", 0.0)),
			"state": "waiting",
			"timer": float(spec.get("phase", 0.0)),
			"elapsed": 0.0,
		})
	set_process(true)


func _process(delta: float) -> void:
	if not _grid_to_world.is_valid():
		return
	_update_jobs(delta)
	_update_packets(delta)
	_update_sink_timers(delta)


func _update_jobs(delta: float) -> void:
	for job in _jobs:
		var generator = _generators.get(job.get("generator_id", ""))
		if generator == null:
			continue
		match String(job.get("state", "waiting")):
			"waiting":
				job["timer"] = float(job.get("timer", 0.0)) - delta
				if float(job.get("timer", 0.0)) <= 0.0:
					job["state"] = "producing"
					job["elapsed"] = 0.0
					generator.show_menu_production(int(job.get("tier", 1)), 0.0)
			"producing":
				job["elapsed"] = float(job.get("elapsed", 0.0)) + delta
				var ratio: float = clampf(float(job.get("elapsed", 0.0)) / PRODUCTION_DURATION, 0.0, 1.0)
				generator.show_menu_production(int(job.get("tier", 1)), ratio)
				if float(job.get("elapsed", 0.0)) >= PRODUCTION_DURATION:
					generator.hide_menu_production()
					_spawn_packet(job)
					job["state"] = "waiting"
					job["timer"] = float(job.get("interval", 6.0))
					job["elapsed"] = 0.0


func _spawn_packet(job: Dictionary) -> void:
	if _packet_root == null:
		return
	var generator_id: String = String(job.get("generator_id", ""))
	var route_key: String = String(job.get("route", ""))
	var tier: int = int(job.get("tier", 1))
	if not MenuDemoNetwork.is_delivery_allowed(generator_id, tier, route_key):
		return
	var path: Array[Vector3i] = MenuDemoNetwork.compose_delivery_path(generator_id, route_key)
	if path.size() < 2:
		return
	var packet = PacketVisualScene.instantiate()
	_packet_root.add_child(packet)
	packet.configure(-1, -1, tier)
	packet.position = _grid_to_world.call(path[0])
	_active_packets.append({
		"packet": packet,
		"path": path,
		"distance": 0.0,
		"route": route_key,
		"tier": tier,
		"generator_id": generator_id,
	})


func _update_packets(delta: float) -> void:
	var finished: Array[int] = []
	for index in range(_active_packets.size()):
		var entry: Dictionary = _active_packets[index]
		var packet = entry.get("packet")
		if packet == null or not is_instance_valid(packet):
			finished.append(index)
			continue
		var path: Array[Vector3i] = entry.get("path", [] as Array[Vector3i])
		var distance: float = float(entry.get("distance", 0.0)) + PACKET_SPEED_CELLS * delta
		entry["distance"] = distance
		packet.position = PathInterpolator.position_along_path(
			path,
			distance,
			_grid_to_world,
		)
		var total: float = PathInterpolator.edge_length_cells(path)
		if distance >= total:
			_on_packet_delivered(entry)
			packet.queue_free()
			finished.append(index)
	finished.reverse()
	for index in finished:
		_active_packets.remove_at(index)


func _on_packet_delivered(entry: Dictionary) -> void:
	var route_key: String = String(entry.get("route", ""))
	var tier: int = int(entry.get("tier", 1))
	var generator_id: String = String(entry.get("generator_id", ""))
	if not MenuDemoNetwork.is_delivery_allowed(generator_id, tier, route_key):
		return
	var sink = _sinks_by_route.get(route_key)
	if sink == null:
		return
	sink.show_menu_demand_powered()
	_sink_power_timers[route_key] = SINK_POWERED_HOLD


func _update_sink_timers(delta: float) -> void:
	var expired: Array[String] = []
	for route_key in _sink_power_timers.keys():
		var remaining: float = float(_sink_power_timers[route_key]) - delta
		if remaining <= 0.0:
			expired.append(route_key)
		else:
			_sink_power_timers[route_key] = remaining
	for route_key in expired:
		_sink_power_timers.erase(route_key)
		var sink = _sinks_by_route.get(route_key)
		if sink != null:
			sink.show_menu_demand_unpowered()
