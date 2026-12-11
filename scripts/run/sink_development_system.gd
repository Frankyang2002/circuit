extends RefCounted
class_name SinkDevelopmentSystem

const SinkAccessibilityValidator = preload("sink_accessibility_validator.gd")
const SinkDevelopmentRecord = preload("sink_development_record.gd")
const SinkDevelopmentPreview = preload("sink_development_preview.gd")

signal development_started(development_id: int, cell: Vector3i, tier: int)
signal development_cancelled(development_id: int, reason: String)
signal construction_completed(development_id: int, cell: Vector3i, tier: int)

var paused: bool = false

var _sim
var _config: RunConfig
var _validator: SinkAccessibilityValidator = SinkAccessibilityValidator.new()
var _next_id: int = 1
var _entries: Dictionary = {}
var _cell_to_id: Dictionary = {}
var _preview_nodes: Dictionary = {}
var _run_generation: int = 0


func configure(
	level_simulation,
	config: RunConfig,
	grid_half_width: int = 5,
	grid_half_height: int = 3,
) -> void:
	_sim = level_simulation
	_config = config
	_validator.configure(level_simulation, config, grid_half_width, grid_half_height)


func get_run_generation() -> int:
	return _run_generation


func is_run_generation_current(run_generation: int) -> bool:
	return run_generation == _run_generation


func get_reserved_cells() -> Dictionary:
	var reserved: Dictionary = {}
	for cell in _cell_to_id.keys():
		reserved[cell] = true
	return reserved


func get_reserved_cells_vector3() -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for development_id in _entries.keys():
		var record: SinkDevelopmentRecord = _entries[development_id]
		cells.append(record.cell)
	return cells


func begin_sink_development(
	cell: Vector3i,
	tier: int,
	duration: float = -1.0,
	allow_path_break: bool = false,
) -> int:
	if _cell_to_id.has(cell):
		return -1
	var resolved_duration: float = duration
	if resolved_duration < 0.0 and _config != null:
		resolved_duration = _config.sink_development_duration
	if resolved_duration <= 0.0:
		resolved_duration = 3.0
	if not _validator.is_in_bounds(cell):
		return -1
	var record := SinkDevelopmentRecord.new()
	record.development_id = _next_id
	_next_id += 1
	record.cell = cell
	record.tier = tier
	record.duration = resolved_duration
	record.remaining = resolved_duration
	record.run_generation = _run_generation
	record.allow_path_break = allow_path_break
	_entries[record.development_id] = record
	_cell_to_id[cell] = record.development_id
	_spawn_preview(record)
	development_started.emit(record.development_id, cell, tier)
	return record.development_id


func advance(delta: float) -> void:
	if paused or delta <= 0.0:
		return
	var completed_ids: Array[int] = []
	for development_id in _entries.keys():
		var record: SinkDevelopmentRecord = _entries[development_id]
		if record.run_generation != _run_generation:
			continue
		record.remaining -= delta
		if record.remaining <= 0.0:
			completed_ids.append(int(development_id))
	for development_id in completed_ids:
		complete_sink_development(development_id)


func complete_sink_development(development_id: int) -> bool:
	var record: SinkDevelopmentRecord = _entries.get(development_id)
	if record == null:
		return false
	if record.run_generation != _run_generation:
		cancel_sink_development(development_id, "stale_generation")
		return false
	_dismantle_overlapping_wires(record.cell)
	_remove_preview(development_id)
	_entries.erase(development_id)
	_cell_to_id.erase(record.cell)
	construction_completed.emit(development_id, record.cell, record.tier)
	return true


func cancel_sink_development(development_id: int, reason: String = "cancelled") -> void:
	var record: SinkDevelopmentRecord = _entries.get(development_id)
	if record == null:
		return
	_remove_preview(development_id)
	_entries.erase(development_id)
	_cell_to_id.erase(record.cell)
	development_cancelled.emit(development_id, reason)


func reset_for_run(run_generation: int = -1) -> void:
	for development_id in _entries.keys():
		_remove_preview(int(development_id), true)
	_entries.clear()
	_cell_to_id.clear()
	_preview_nodes.clear()
	_next_id = 1
	paused = false
	if run_generation >= 0:
		_run_generation = run_generation


func to_dictionary() -> Dictionary:
	var entries: Array = []
	for development_id in _entries.keys():
		var record: SinkDevelopmentRecord = _entries[development_id]
		entries.append(record.to_dictionary())
	return {
		"next_id": _next_id,
		"paused": paused,
		"run_generation": _run_generation,
		"entries": entries,
	}


func load_from_dictionary(data: Dictionary) -> void:
	var generation: int = int(data.get("run_generation", _run_generation))
	reset_for_run(generation)
	_next_id = int(data.get("next_id", 1))
	paused = bool(data.get("paused", false))
	for entry_data in data.get("entries", []):
		if not (entry_data is Dictionary):
			continue
		var record = _record_from_dictionary(entry_data)
		if record.development_id < 0:
			continue
		record.run_generation = _run_generation
		_entries[record.development_id] = record
		_cell_to_id[record.cell] = record.development_id
		_next_id = maxi(_next_id, record.development_id + 1)
		_spawn_preview(record)


func _reserved_without(cell: Vector3i) -> Dictionary:
	var reserved: Dictionary = get_reserved_cells()
	reserved.erase(cell)
	return reserved


func _dismantle_overlapping_wires(cell: Vector3i) -> void:
	if _sim == null or _sim.placement == null:
		return
	_sim.placement.dismantle_wire_routes_at_cell(cell, "sink_construction")
	if _sim.placement.has_method("purge_stale_wire_occupancy_at_cell"):
		_sim.placement.purge_stale_wire_occupancy_at_cell(cell)


func _spawn_preview(record: SinkDevelopmentRecord) -> void:
	var grid = _grid_manager()
	if grid == null:
		return
	var preview := SinkDevelopmentPreview.new()
	preview.configure(record.tier)
	preview.position = grid.grid_to_world(record.cell)
	var parent = grid.get_parent()
	if parent != null:
		parent.add_child(preview)
	else:
		grid.add_child(preview)
	_preview_nodes[record.development_id] = preview


func _remove_preview(development_id: int, immediate: bool = false) -> void:
	var preview = _preview_nodes.get(development_id)
	if preview != null and is_instance_valid(preview):
		if immediate:
			preview.free()
		else:
			preview.queue_free()
	_preview_nodes.erase(development_id)


func _record_from_dictionary(data: Dictionary) -> SinkDevelopmentRecord:
	var record := SinkDevelopmentRecord.new()
	record.development_id = int(data.get("development_id", -1))
	record.cell = Vector3i(
		int(data.get("cell_x", 0)),
		int(data.get("cell_y", 0)),
		int(data.get("cell_z", 0)),
	)
	record.tier = int(data.get("tier", 1))
	record.remaining = float(data.get("remaining", 0.0))
	record.duration = float(data.get("duration", 0.0))
	record.run_generation = int(data.get("run_generation", _run_generation))
	record.allow_path_break = bool(data.get("allow_path_break", false))
	return record


func _grid_manager():
	var tree = Engine.get_main_loop()
	if tree is SceneTree and tree.root != null:
		return tree.root.get_node_or_null("GridManager")
	return null
