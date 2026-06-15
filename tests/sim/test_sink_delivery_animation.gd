extends RefCounted

const TestSuiteRunner = preload("res://sim/test_suite_runner.gd")

var _runner: TestSuiteRunner
var PowerSinkScript


func run_all() -> Dictionary:
	_load_scripts()
	_runner = TestSuiteRunner.new()
	_run_animation_tests()
	_runner.summary("Sink delivery animation tests")
	return _result()


func _result() -> Dictionary:
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _load_scripts() -> void:
	var tests_dir := ProjectSettings.globalize_path("res://")
	var root_dir := tests_dir.path_join("../")
	PowerSinkScript = load(root_dir.path_join("scenes/Entities/PowerSink/power_sink.gd"))
	load(root_dir.path_join("scenes/Entities/entity.gd"))


func _run_animation_tests() -> void:
	_runner.run_case("sink_animation", func() -> void:
		if PowerSinkScript == null:
			_runner.assert_true(false, "A0 sink script loads")
			return
		var sink = Node2D.new()
		sink.set_script(PowerSinkScript)
		_runner.assert_not_null(sink, "A1 sink script instantiates")
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			tree.root.add_child(sink)

		sink.play_receive_power_animation()
		var visual_root: Node2D = sink.get_node_or_null("VisualRoot") as Node2D
		_runner.assert_not_null(visual_root, "A2 visual root exists")
		var sprite: Sprite2D = visual_root.get_node_or_null("Sprite2D") as Sprite2D
		_runner.assert_not_null(sprite, "A3 sprite under visual root")

		var root_pos: Vector2 = sink.global_position
		var root_z: int = sink.z_index
		_runner.assert_eq(visual_root.scale, Vector2.ONE, "A4 starts from unit scale")
		_runner.assert_eq(sink.global_position, root_pos, "A5 position unchanged")
		_runner.assert_eq(sink.z_index, root_z, "A6 z-index unchanged")

		visual_root.scale = Vector2(1.5, 1.5)
		sink.play_receive_power_animation()
		_runner.assert_eq(visual_root.scale, Vector2.ONE, "A7 restart resets scale")

		sink.set("_sink_node_id", 42)
		sink.play_receive_power_animation()
		sink._on_request_delivered(1, 99)
		_runner.assert_eq(visual_root.scale, Vector2.ONE, "A8 other sink ignored")

		sink._on_request_delivered(1, 42)
		var tween = sink.get("_receive_tween")
		_runner.assert_true(tween != null, "A9 matching sink starts tween")

		if tree != null and is_instance_valid(sink):
			sink.queue_free()
	)
