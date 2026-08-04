extends Node2D


func _enter_tree() -> void:
	var sim = get_node_or_null("LevelSimulation")
	if sim == null:
		return
	var scene_manager = get_node_or_null("/root/SceneManager")
	sim.autostart_run = scene_manager == null or scene_manager.pending_bootstrap == null
