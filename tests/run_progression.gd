extends SceneTree

const TestHarness = preload("res://tests/test_harness.gd")
const TestSuites = preload("res://tests/test_suites.gd")


func _init() -> void:
	TestHarness.prepare(self)
	call_deferred("_run_and_quit")


func _run_and_quit() -> void:
	TestHarness.finish(self, TestHarness.run_suites(self, TestSuites.progression_suites()))
