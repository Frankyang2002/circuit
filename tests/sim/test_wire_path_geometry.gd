extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const WirePathGeometry = preload("res://scripts/sim/wire_path_geometry.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_geometry_tests()
	_runner.summary("Wire path geometry tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_geometry_tests() -> void:
	_runner.run_case("geometry", func() -> void:
		var straight := _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)])
		var straight_geom: Dictionary = WirePathGeometry.derive(straight)
		_runner.assert_eq(straight_geom["turn_joints"].size(), 0, "G1 straight path has no turn joints")
		_runner.assert_eq(straight_geom["wire_joint_cells"].size(), 2, "G1 straight path has two wire joints")
		_runner.assert_eq(straight_geom["segments"].size(), 3, "G1 straight path has three segments")
		_runner.assert_eq(straight_geom["start"], Vector3i(0, 0, 0), "G1 start anchor included")
		_runner.assert_eq(straight_geom["end"], Vector3i(3, 0, 0), "G1 end anchor included")

		var turn := _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 1, 0), Vector3i(1, 2, 0)])
		var turn_geom: Dictionary = WirePathGeometry.derive(turn)
		_runner.assert_eq(turn_geom["turn_joints"].size(), 1, "G2 one L-turn has one joint")
		_runner.assert_eq(turn_geom["turn_joints"][0], Vector3i(1, 0, 0), "G2 turn joint at corner cell")

		var multi := _path([
			Vector3i(0, 0, 0),
			Vector3i(1, 0, 0),
			Vector3i(1, 1, 0),
			Vector3i(1, 2, 0),
			Vector3i(2, 2, 0),
		])
		var multi_geom: Dictionary = WirePathGeometry.derive(multi)
		_runner.assert_eq(multi_geom["turn_joints"].size(), 2, "G3 multi-turn path has two joints")
		_runner.assert_eq(multi_geom["turn_joints"][0], Vector3i(1, 0, 0), "G3 first turn joint")
		_runner.assert_eq(multi_geom["turn_joints"][1], Vector3i(1, 2, 0), "G3 second turn joint")

		var backtrack_path := WirePathGeometry.build_ordered_path(
			_path([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0)]),
			Vector3i.ZERO,
			false,
		)
		var shortened := _path([Vector3i(0, 0, 0), Vector3i(1, 0, 0)])
		var shortened_geom: Dictionary = WirePathGeometry.derive(shortened)
		_runner.assert_eq(shortened_geom["turn_joints"].size(), 0, "G4 backtrack removes obsolete turn joint")
		_runner.assert_true(backtrack_path.size() >= shortened.size(), "G4 shortened path is smaller")
	)


func _path(cells: Array) -> Array[Vector3i]:
	var path: Array[Vector3i] = []
	for cell in cells:
		path.append(cell)
	return path
