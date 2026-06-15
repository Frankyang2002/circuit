extends CanvasLayer

const PlacementRejection = preload("placement_rejection.gd")

@onready var _label: Label = $Label


func _ready() -> void:
	layer = 100
	if _label == null:
		_label = Label.new()
		_label.name = "Label"
		add_child(_label)
	_label.position = Vector2(8, 8)
	_label.add_theme_font_size_override("font_size", 14)


func _process(_delta: float) -> void:
	var sim = _get_sim()
	var inventory := 0
	if GameState != null:
		inventory = GameState.wire_inventory[GameState.BASE]

	var node_count := 0
	var edge_count := 0
	var draft_state := "idle"
	var rejection_code := "OK"
	if sim != null:
		if sim.graph != null:
			node_count = sim.graph.get_all_node_ids().size()
			edge_count = sim.graph.get_all_edge_ids().size()
		if sim.placement != null:
			draft_state = sim.placement.last_draft_state
			rejection_code = PlacementRejection.code_name(sim.placement.last_rejection_code)

	_label.text = (
		"[PlacementDebug]\n"
		+ "BASE wire inventory: %d\n" % inventory
		+ "graph nodes: %d\n" % node_count
		+ "graph edges: %d\n" % edge_count
		+ "draft state: %s\n" % draft_state
		+ "last rejection: %s"
		% rejection_code
	)


func _get_sim():
	var tree := get_tree()
	if tree == null:
		return null
	var main = tree.root.get_node_or_null("Main")
	if main == null:
		return null
	return main.get_node_or_null("LevelSimulation")
