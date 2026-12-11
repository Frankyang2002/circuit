extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const MapPreview = preload("res://scripts/menu/map_preview.gd")
const TransformerRules = preload("res://scripts/sim/transformer/transformer_rules.gd")


func run_all() -> Dictionary:
	var runner := TestSuiteRunner.new()
	runner.run_case("transformer_preview_uses_purple", func() -> void:
		var colour: Color = MapPreview.transformer_preview_colour()
		runner.assert_eq(colour, MapPreview.TRANSFORMER_PREVIEW_COLOUR, "MP1 shared preview colour")
		runner.assert_eq(
			MapPreview.transformer_preview_colour(TransformerRules.Direction.STEP_UP),
			colour,
			"MP1 step-up uses purple",
		)
		runner.assert_eq(
			MapPreview.transformer_preview_colour(TransformerRules.Direction.STEP_DOWN),
			colour,
			"MP1 step-down uses purple",
		)
		runner.assert_true(colour.b > colour.r, "MP1 purple has more blue than red")
		runner.assert_true(colour.r > colour.g, "MP1 purple has more red than green")
		runner.assert_true(colour.v > 0.25 and colour.v < 0.75, "MP1 muted value")
	)
	runner.summary("Map preview tests")
	return {
		"failures": runner.failures,
		"tests_started": runner.tests_started,
		"tests_completed": runner.tests_completed,
	}
