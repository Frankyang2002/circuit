extends Node
## Commits routes for unassigned demands and revalidates on topology revision changes.
## Owns _routes and _request_to_route; does not continuously reroute for speed upgrades.
## Collaborates with RouteFinder, GeneratorSystem, and SinkSystem.
class_name DemandDispatcher

const CommittedRoute = preload("../route/committed_route.gd")
const RouteReservationRecord = preload("../route/route_reservation_record.gd")
const RouteStep = preload("../route/route_step.gd")
const RouteFinder = preload("../route/route_finder.gd")
const RouteValidator = preload("../route/route_validator.gd")
const DispatchLog = preload("dispatch_log.gd")
const ProductionLog = preload("../generator/production_log.gd")
const DemandRequestState = preload("../demand/demand_request_state.gd")

signal dispatch_tick_completed()

const NO_ROUTE_TOPOLOGY := "NO_TOPOLOGY_PATH"
const NO_ROUTE_CAPABILITY := "NO_COMPATIBLE_GENERATOR"

var dispatch_interval: float = 0.5
var paused: bool = false

var _sim
var _next_route_id: int = 1
var _routes: Dictionary = {}
var _request_to_route: Dictionary = {}
var _dispatch_accumulator: float = 0.0
var _last_processed_graph_revision: int = -1
var _last_processed_generator_revision: int = -1
var _last_processed_availability_revision: int = -1
var _last_processed_transformer_revision: int = -1
var _topology_dirty: bool = true
var _generators_dirty: bool = true
var _transformers_dirty: bool = true
var _attempts: Dictionary = {}
var _route_finder
var _supply_route_cache: Dictionary = {}


func configure(level_simulation) -> void:
	_sim = level_simulation
	_route_finder = RouteFinder.new()
	if _sim != null and _sim.sinks != null:
		if not _sim.sinks.request_created.is_connected(_on_request_created):
			_sim.sinks.request_created.connect(_on_request_created)
		if not _sim.sinks.request_became_terminal.is_connected(_on_request_became_terminal):
			_sim.sinks.request_became_terminal.connect(_on_request_became_terminal)
		if not _sim.sinks.request_unassigned.is_connected(_on_request_unassigned):
			_sim.sinks.request_unassigned.connect(_on_request_unassigned)


func advance(raw_delta: float) -> void:
	if paused or raw_delta <= 0.0:
		return
	_dispatch_accumulator += raw_delta
	while _dispatch_accumulator >= dispatch_interval:
		_dispatch_accumulator -= dispatch_interval
		_dispatch_tick()


func mark_topology_dirty() -> void:
	_topology_dirty = true


func mark_generators_dirty() -> void:
	_generators_dirty = true


func mark_transformers_dirty() -> void:
	_transformers_dirty = true


func get_route(route_id: int) -> CommittedRoute:
	var record: RouteReservationRecord = _routes.get(route_id)
	if record == null:
		return null
	return record.route


func get_route_for_request(request_id: int) -> CommittedRoute:
	var route_id: int = _request_to_route.get(request_id, -1)
	if route_id <= 0:
		return null
	return get_route(route_id)


func get_committed_routes_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for route_id_key in _routes.keys():
		var record: RouteReservationRecord = _routes.get(route_id_key)
		if record == null or record.route == null:
			continue
		var route: CommittedRoute = record.route
		snapshot[int(route_id_key)] = CommittedRoute.new(
			route.get_route_id(),
			route.get_request_id(),
			route.get_generator_node_id(),
			route.get_sink_node_id(),
			route.get_node_ids(),
			route.get_edge_ids(),
			route.get_steps(),
			route.get_estimated_cost(),
		)
	return snapshot


## Replaces committed route topology after edge splits; preserves route_id and request binding.
func apply_route_replacements(replacements: Dictionary) -> void:
	for route_id_key in replacements.keys():
		var route_id: int = int(route_id_key)
		var replacement: CommittedRoute = replacements[route_id]
		var record: RouteReservationRecord = _routes.get(route_id)
		if record == null or replacement == null:
			continue
		record.route.replace_topology(
			replacement.get_node_ids(),
			replacement.get_edge_ids(),
			replacement.get_steps(),
		)
		if _sim != null and _sim.graph != null:
			record.last_validated_graph_revision = _sim.graph.get_topology_revision()
		if _sim != null and _sim.generators != null:
			record.last_validated_generator_revision = _sim.generators.get_revision()


func get_last_no_route_reason(request_id: int) -> String:
	var attempt = _get_attempt(request_id)
	return String(attempt.get("last_no_route_reason", ""))


## True when RouteFinder can currently reach a generator that can supply this sink.
func has_valid_supply_route(sink_node_id: int) -> bool:
	if _sim == null or _route_finder == null or sink_node_id <= 0:
		return false
	if _sim.sinks == null or _sim.graph == null or _sim.generators == null:
		return false
	var rev_key := _supply_route_revision_key()
	var cached: Dictionary = _supply_route_cache.get(sink_node_id, {})
	if not cached.is_empty() and String(cached.get("rev", "")) == rev_key:
		return bool(cached.get("ok", false))
	var ok := _compute_has_valid_supply_route(sink_node_id)
	_supply_route_cache[sink_node_id] = {"rev": rev_key, "ok": ok}
	return ok


func release_committed_request(request_id: int, reason: String) -> void:
	var request = _sim.sinks.get_request(request_id) if _sim != null else null
	if request != null and request.state == DemandRequestState.State.IN_TRANSIT:
		if _sim.packet_system != null:
			_sim.packet_system.destroy_packet_for_request(request_id, reason)
	if _request_to_route.has(request_id):
		_remove_route_for_request(request_id, false)
	if request != null and request.state in [
		DemandRequestState.State.RESERVED,
		DemandRequestState.State.PRODUCING,
		DemandRequestState.State.IN_TRANSIT,
	]:
		_sim.sinks.release_to_unassigned(request_id, reason)
	var attempt = _get_attempt(request_id)
	attempt["dirty"] = true


func _dispatch_tick() -> void:
	var graph_revision: int = _sim.graph.get_topology_revision()
	var generator_revision: int = _sim.generators.get_revision()
	var availability_revision: int = (
		_sim.generator_system.get_availability_revision()
		if _sim.generator_system != null
		else 0
	)
	var transformer_revision: int = (
		_sim.transformers.get_revision()
		if _sim != null and "transformers" in _sim and _sim.transformers != null
		else 0
	)
	if (
		_topology_dirty
		or _generators_dirty
		or _transformers_dirty
		or graph_revision != _last_processed_graph_revision
		or generator_revision != _last_processed_generator_revision
		or transformer_revision != _last_processed_transformer_revision
	):
		_revalidate_committed_routes(graph_revision, generator_revision)

	_last_processed_graph_revision = graph_revision
	_last_processed_generator_revision = generator_revision
	_last_processed_availability_revision = availability_revision
	_last_processed_transformer_revision = transformer_revision
	_topology_dirty = false
	_generators_dirty = false
	_transformers_dirty = false

	for request_id in _sim.sinks.get_unassigned_request_ids():
		if not _should_attempt_request(request_id, graph_revision, generator_revision, availability_revision):
			continue
		_attempt_dispatch_request(request_id, graph_revision, generator_revision)

	dispatch_tick_completed.emit()


func _should_attempt_request(
	request_id: int,
	graph_revision: int,
	generator_revision: int,
	_availability_revision: int,
) -> bool:
	var attempt = _get_attempt(request_id)
	if attempt.get("dirty", true):
		return true
	if attempt.get("last_attempt_graph_revision", -1) == -1:
		return true
	var category: String = String(attempt.get("no_route_category", ""))
	if category == NO_ROUTE_TOPOLOGY:
		return graph_revision != attempt.get("last_attempt_graph_revision", -1)
	if category == NO_ROUTE_CAPABILITY:
		return generator_revision != attempt.get("last_attempt_generator_revision", -1)
	return false


func _attempt_dispatch_request(
	request_id: int,
	graph_revision: int,
	generator_revision: int,
) -> void:
	var request = _sim.sinks.get_request(request_id)
	if request == null or not _sim.sinks.can_dispatch_request(request_id):
		return
	var result: Dictionary = _route_finder.find_best_route(
		_sim.graph,
		_sim.generators,
		_sim.generator_system,
		_sim.sinks,
		_sim.transformers if _sim != null and "transformers" in _sim else null,
		_sim.transformer_system if _sim != null and "transformer_system" in _sim else null,
		request_id,
		request.sink_node_id,
		request.required_energy_tier,
		_get_upgrade_modifiers(),
	)
	var attempt = _get_attempt(request_id)
	attempt["last_attempt_graph_revision"] = graph_revision
	attempt["last_attempt_generator_revision"] = generator_revision
	attempt["dirty"] = false
	if not result.get("ok", false):
		var reason: String = result.get("reason", "no_generator_path")
		attempt["last_no_route_reason"] = reason
		attempt["no_route_category"] = _categorize_no_route_reason(reason)
		_maybe_log_no_route(request, reason, graph_revision, generator_revision)
		return

	var route := CommittedRoute.new(
		_next_route_id,
		request_id,
		result["generator_node_id"],
		request.sink_node_id,
		result["node_ids"],
		result["edge_ids"],
		result["steps"],
		result["score"],
	)
	_next_route_id += 1
	if not _sim.sinks.reserve_request(request_id, route.get_route_id(), route.get_generator_node_id()):
		return
	var record := RouteReservationRecord.new(
		route,
		graph_revision,
		generator_revision,
	)
	_routes[route.get_route_id()] = record
	_request_to_route[request_id] = route.get_route_id()
	var production_tier: int = route.get_production_tier()
	if not _sim.generator_system.enqueue_for_request(
		request_id,
		route.get_route_id(),
		route.get_generator_node_id(),
		production_tier,
	):
		ProductionLog.production_handoff_failed(
			request_id,
			route.get_route_id(),
			route.get_generator_node_id(),
			"enqueue_failed",
		)
		_remove_route_for_request(request_id, false)
		_sim.sinks.release_to_unassigned(request_id, "production_handoff_failed")
		attempt["dirty"] = true
		return
	_attempts.erase(request_id)
	DispatchLog.dispatch_reserved(
		request_id,
		route.get_generator_node_id(),
		route.get_route_id(),
		route.get_estimated_cost(),
		route.get_edge_ids(),
	)


func _revalidate_committed_routes(graph_revision: int, generator_revision: int) -> void:
	# Routes stay committed until invalid; packet-speed upgrades do not trigger reroute here.
	for request_id in _get_committed_request_ids():
		var route_id: int = _request_to_route.get(request_id, -1)
		if route_id <= 0:
			continue
		var record: RouteReservationRecord = _routes.get(route_id)
		if record == null:
			continue
		if (
			record.last_validated_graph_revision == graph_revision
			and record.last_validated_generator_revision == generator_revision
		):
			continue
		var request = _sim.sinks.get_request(request_id)
		var validation: Dictionary = RouteValidator.validate(
			_sim.graph,
			_sim.generators,
			_sim.sinks,
			request,
			record.route,
			_sim.transformers if _sim != null and "transformers" in _sim else null,
		)
		record.last_validated_graph_revision = graph_revision
		record.last_validated_generator_revision = generator_revision
		if validation.get("ok", false):
			continue
		var reason: String = validation.get("reason", "invalid")
		var detail: String = ""
		if validation.has("edge_id"):
			detail = "edge=%d" % validation["edge_id"]
		elif validation.has("node_id"):
			detail = "node=%d" % validation["node_id"]
		var deadline: float = 0.0
		if request != null:
			deadline = request.failure_deadline_sim_time
		DispatchLog.route_invalidated(request_id, route_id, reason, detail, deadline)
		if request != null and request.state == DemandRequestState.State.IN_TRANSIT:
			if _sim.packet_system != null:
				_sim.packet_system.destroy_packet_for_request(request_id, reason)
		else:
			_sim.generator_system.cancel_job_for_request(request_id, reason)
		_remove_route_for_request(request_id, false)
		if request != null and request.state in [
			DemandRequestState.State.RESERVED,
			DemandRequestState.State.PRODUCING,
			DemandRequestState.State.IN_TRANSIT,
		]:
			_sim.sinks.release_to_unassigned(request_id, reason)
		var attempt = _get_attempt(request_id)
		attempt["dirty"] = true


func _get_committed_request_ids() -> Array[int]:
	var ids: Array[int] = []
	for request_id in _sim.sinks.get_reserved_request_ids():
		ids.append(request_id)
	for request_id in _sim.sinks.get_producing_request_ids():
		if request_id not in ids:
			ids.append(request_id)
	for request_id in _sim.sinks.get_in_transit_request_ids():
		if request_id not in ids:
			ids.append(request_id)
	ids.sort()
	return ids


func _remove_route_for_request(request_id: int, log_terminal: bool, final_state: String = "") -> void:
	var route_id: int = _request_to_route.get(request_id, -1)
	if route_id <= 0:
		_attempts.erase(request_id)
		return
	_routes.erase(route_id)
	_request_to_route.erase(request_id)
	_attempts.erase(request_id)
	if log_terminal:
		DispatchLog.route_cleaned(request_id, route_id, final_state)


func _categorize_no_route_reason(reason: String) -> String:
	match reason:
		"invalid_sink", "no_generator_path":
			return NO_ROUTE_TOPOLOGY
		_:
			return NO_ROUTE_CAPABILITY


func _maybe_log_no_route(
	request,
	reason: String,
	graph_revision: int,
	generator_revision: int,
) -> void:
	var attempt = _get_attempt(request.request_id)
	if (
		attempt.get("last_logged_graph_revision", -2) == graph_revision
		and attempt.get("last_logged_generator_revision", -2) == generator_revision
		and attempt.get("last_logged_reason", "") == reason
	):
		return
	attempt["last_logged_graph_revision"] = graph_revision
	attempt["last_logged_generator_revision"] = generator_revision
	attempt["last_logged_reason"] = reason
	DispatchLog.dispatch_no_route(
		request.request_id,
		request.sink_node_id,
		request.required_energy_tier,
		reason,
	)


func _get_attempt(request_id: int) -> Dictionary:
	if not _attempts.has(request_id):
		_attempts[request_id] = {
			"dirty": true,
			"last_attempt_graph_revision": -1,
			"last_attempt_generator_revision": -1,
			"last_no_route_reason": "",
			"no_route_category": "",
			"last_logged_graph_revision": -2,
			"last_logged_generator_revision": -2,
			"last_logged_reason": "",
		}
	return _attempts[request_id]


func _on_request_created(request_id: int, _sink_node_id: int) -> void:
	var attempt = _get_attempt(request_id)
	attempt["dirty"] = true


func _on_request_unassigned(request_id: int, _reason: String) -> void:
	var attempt = _get_attempt(request_id)
	attempt["dirty"] = true


func _on_request_became_terminal(request_id: int, final_state: int) -> void:
	var state_name: String = DemandRequestState.State.keys()[final_state]
	_remove_route_for_request(request_id, true, state_name)


func _get_upgrade_modifiers():
	if _sim == null:
		return null
	if not ("upgrade_service" in _sim):
		return null
	var service = _sim.upgrade_service
	if service == null:
		return null
	return service.modifiers


func _supply_route_revision_key() -> String:
	var graph_revision: int = _sim.graph.get_topology_revision() if _sim.graph != null else -1
	var generator_revision: int = _sim.generators.get_revision() if _sim.generators != null else -1
	var transformer_revision: int = 0
	if "transformers" in _sim and _sim.transformers != null:
		transformer_revision = _sim.transformers.get_revision()
	return "%d:%d:%d" % [graph_revision, generator_revision, transformer_revision]


func _compute_has_valid_supply_route(sink_node_id: int) -> bool:
	for request_id in _sim.sinks.get_pending_request_ids(sink_node_id):
		if get_route_for_request(request_id) != null:
			return true
	var runtime = _sim.sinks.get_runtime_state(sink_node_id)
	if runtime == null:
		return false
	var request_id: int = _sim.sinks.get_active_request_id(sink_node_id)
	var result: Dictionary = _route_finder.find_best_route(
		_sim.graph,
		_sim.generators,
		_sim.generator_system if "generator_system" in _sim else null,
		_sim.sinks,
		_sim.transformers if "transformers" in _sim else null,
		_sim.transformer_system if "transformer_system" in _sim else null,
		request_id,
		sink_node_id,
		runtime.required_energy_tier,
		_get_upgrade_modifiers(),
	)
	return bool(result.get("ok", false))


func reset_for_run() -> void:
	_next_route_id = 1
	_routes.clear()
	_request_to_route.clear()
	_dispatch_accumulator = 0.0
	_last_processed_graph_revision = -1
	_last_processed_generator_revision = -1
	_last_processed_availability_revision = -1
	_last_processed_transformer_revision = -1
	_topology_dirty = true
	_generators_dirty = true
	_transformers_dirty = true
	_attempts.clear()
	_supply_route_cache.clear()
	paused = false


func capture_snapshot() -> Dictionary:
	var routes: Array = []
	for route_id_key in _routes.keys():
		var record: RouteReservationRecord = _routes.get(route_id_key)
		if record == null or record.route == null:
			continue
		var route: CommittedRoute = record.route
		var steps: Array = []
		for step in route.get_steps():
			if step == null:
				continue
			steps.append({
				"node_id": step.get_node_id(),
				"incoming_edge_id": step.get_incoming_edge_id(),
				"energy_tier": step.get_energy_tier(),
				"step_kind": int(step.get_step_kind()),
				"transformer_node_id": step.get_transformer_node_id(),
				"tier_before": step.get_tier_before(),
				"tier_after": step.get_tier_after(),
			})
		routes.append({
			"route_id": route.get_route_id(),
			"request_id": route.get_request_id(),
			"generator_node_id": route.get_generator_node_id(),
			"sink_node_id": route.get_sink_node_id(),
			"node_ids": route.get_node_ids(),
			"edge_ids": route.get_edge_ids(),
			"steps": steps,
			"estimated_cost": route.get_estimated_cost(),
			"last_validated_graph_revision": record.last_validated_graph_revision,
			"last_validated_generator_revision": record.last_validated_generator_revision,
		})
	return {
		"next_route_id": _next_route_id,
		"dispatch_accumulator": _dispatch_accumulator,
		"last_processed_graph_revision": _last_processed_graph_revision,
		"last_processed_generator_revision": _last_processed_generator_revision,
		"last_processed_availability_revision": _last_processed_availability_revision,
		"last_processed_transformer_revision": _last_processed_transformer_revision,
		"topology_dirty": _topology_dirty,
		"generators_dirty": _generators_dirty,
		"transformers_dirty": _transformers_dirty,
		"routes": routes,
	}


func restore_snapshot(data: Dictionary) -> void:
	reset_for_run()
	_next_route_id = maxi(1, int(data.get("next_route_id", 1)))
	_dispatch_accumulator = float(data.get("dispatch_accumulator", 0.0))
	_last_processed_graph_revision = int(data.get("last_processed_graph_revision", -1))
	_last_processed_generator_revision = int(data.get("last_processed_generator_revision", -1))
	_last_processed_availability_revision = int(data.get("last_processed_availability_revision", -1))
	_last_processed_transformer_revision = int(data.get("last_processed_transformer_revision", -1))
	_topology_dirty = bool(data.get("topology_dirty", false))
	_generators_dirty = bool(data.get("generators_dirty", false))
	_transformers_dirty = bool(data.get("transformers_dirty", false))
	for route_data in data.get("routes", []):
		if typeof(route_data) != TYPE_DICTIONARY:
			continue
		var node_ids: Array[int] = []
		for node_id in route_data.get("node_ids", []):
			node_ids.append(int(node_id))
		var edge_ids: Array[int] = []
		for edge_id in route_data.get("edge_ids", []):
			edge_ids.append(int(edge_id))
		var steps: Array = []
		for step_data in route_data.get("steps", []):
			if typeof(step_data) != TYPE_DICTIONARY:
				continue
			steps.append(RouteStep.new(
				int(step_data.get("node_id", -1)),
				int(step_data.get("incoming_edge_id", -1)),
				int(step_data.get("energy_tier", 1)),
				int(step_data.get("step_kind", RouteStep.StepKind.WIRE_NODE)),
				int(step_data.get("transformer_node_id", -1)),
				int(step_data.get("tier_before", -1)),
				int(step_data.get("tier_after", -1)),
			))
		var route := CommittedRoute.new(
			int(route_data.get("route_id", -1)),
			int(route_data.get("request_id", -1)),
			int(route_data.get("generator_node_id", -1)),
			int(route_data.get("sink_node_id", -1)),
			node_ids,
			edge_ids,
			steps,
			float(route_data.get("estimated_cost", 0.0)),
		)
		if route.get_route_id() <= 0:
			continue
		var record := RouteReservationRecord.new(
			route,
			int(route_data.get("last_validated_graph_revision", -1)),
			int(route_data.get("last_validated_generator_revision", -1)),
		)
		_routes[route.get_route_id()] = record
		_request_to_route[route.get_request_id()] = route.get_route_id()
		_next_route_id = maxi(_next_route_id, route.get_route_id() + 1)
