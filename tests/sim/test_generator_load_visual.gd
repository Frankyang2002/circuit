extends RefCounted

const TestSuiteRunner = preload("res://tests/sim/test_suite_runner.gd")
const GeneratorLoadState = preload("res://scripts/sim/generator/generator_load_state.gd")
const PowerSourceScene = preload("res://scenes/Entities/PowerSource/PowerSource.tscn")
const RunTestContext = preload("res://tests/sim/run_test_context.gd")

var _runner: TestSuiteRunner


func run_all() -> Dictionary:
	_runner = TestSuiteRunner.new()
	_run_load_tests()
	_runner.summary("Generator load visual tests")
	return {
		"failures": _runner.failures,
		"tests_started": _runner.tests_started,
		"tests_completed": _runner.tests_completed,
	}


func _run_load_tests() -> void:
	_runner.run_case("idle_stays_normal", func() -> void:
		var state := GeneratorLoadState.new()
		for _i in range(30):
			state.advance(0.25, false)
		_runner.assert_eq(state.get_band(), GeneratorLoadState.Band.NORMAL, "idle stays normal")
		_runner.assert_true(state.get_utilisation() < 0.08, "idle activity near zero")
		var params: Dictionary = state.get_pulse_params()
		_runner.assert_true(float(params.get("period", 0.0)) > 1.8, "normal pulse is slow")
		_runner.assert_true(float(params.get("alpha", 1.0)) < 0.16, "normal pulse is faint")
		_runner.assert_true(float(params.get("glow_alpha", 1.0)) <= 0.0, "normal has no glow")
		_runner.assert_false(params.has("label"), "no gameplay text on pulse params")
	)

	_runner.run_case("short_burst_does_not_reach_high_load", func() -> void:
		var state := GeneratorLoadState.new()
		state.advance(2.0, true)
		_runner.assert_true(state.get_utilisation() < 0.20, "GLV-BURST utilisation stays low")
		_runner.assert_eq(state.get_band(), GeneratorLoadState.Band.NORMAL, "GLV-BURST stays normal")
		var params: Dictionary = state.get_smoothed_pulse_params(state.get_utilisation())
		_runner.assert_true(float(params.get("period", 0.0)) > 1.7, "GLV-BURST pulse stays slow")
	)

	_runner.run_case("sustained_production_raises_utilisation", func() -> void:
		var state := GeneratorLoadState.new()
		state.advance(8.0, true)
		var early: float = state.get_utilisation()
		state.advance(20.0, true)
		_runner.assert_true(state.get_utilisation() > early, "GLV-SUSTAIN utilisation rises over time")
		_runner.assert_true(state.get_utilisation() > 0.70, "GLV-SUSTAIN reaches high utilisation")
		_runner.assert_eq(state.get_band(), GeneratorLoadState.Band.HIGH, "GLV-SUSTAIN high band")
	)

	_runner.run_case("sustained_idle_lowers_utilisation", func() -> void:
		var state := GeneratorLoadState.new()
		state.advance(40.0, true)
		var loaded: float = state.get_utilisation()
		state.advance(8.0, false)
		_runner.assert_true(state.get_utilisation() < loaded, "GLV-IDLE starts falling")
		state.advance(40.0, false)
		_runner.assert_eq(state.get_band(), GeneratorLoadState.Band.NORMAL, "GLV-IDLE returns to normal")
		_runner.assert_true(state.get_utilisation() < 0.20, "GLV-IDLE faded")
	)

	_runner.run_case("utilisation_stays_in_unit_range", func() -> void:
		var state := GeneratorLoadState.new()
		state.advance(120.0, true)
		_runner.assert_true(state.get_utilisation() <= 1.0, "GLV-CLAMP high <= 1")
		_runner.assert_true(state.get_utilisation() >= 0.0, "GLV-CLAMP high >= 0")
		state.advance(120.0, false)
		_runner.assert_true(state.get_utilisation() <= 1.0, "GLV-CLAMP idle <= 1")
		_runner.assert_true(state.get_utilisation() >= 0.0, "GLV-CLAMP idle >= 0")
	)

	_runner.run_case("hysteresis_avoids_flicker", func() -> void:
		var state := GeneratorLoadState.new()
		state.advance(12.0, true)
		_runner.assert_eq(state.get_band(), GeneratorLoadState.Band.MEDIUM, "entered medium")
		var entered_activity: float = state.get_activity()
		state.advance(0.4, false)
		_runner.assert_eq(state.get_band(), GeneratorLoadState.Band.MEDIUM, "brief idle keeps medium")
		_runner.assert_true(state.get_activity() < entered_activity, "activity still smoothed")
	)

	_runner.run_case("visual_follows_smoothed_utilisation_not_instant_job", func() -> void:
		var state := GeneratorLoadState.new()
		state.advance(1.0, true)
		var producing_params: Dictionary = state.get_smoothed_pulse_params(state.get_utilisation())
		_runner.assert_true(float(producing_params.get("period", 0.0)) > 1.7, "GLV-SMOOTH instant job is not high load")
		_runner.assert_true(int(producing_params.get("beats", 1)) == 1, "GLV-SMOOTH no triple beat on burst")
		state.advance(50.0, true)
		var sustained_params: Dictionary = state.get_smoothed_pulse_params(state.get_utilisation())
		_runner.assert_true(
			float(sustained_params.get("period", 10.0)) < float(producing_params.get("period", 0.0)),
			"GLV-SMOOTH sustained is faster",
		)
		_runner.assert_eq(int(sustained_params.get("beats", 1)), 3, "GLV-SMOOTH max uses triple beat")
	)

	_runner.run_case("smoothed_params_interpolate_with_activity", func() -> void:
		var state := GeneratorLoadState.new()
		var white: Dictionary = state.get_smoothed_pulse_params(0.05)
		var yellow: Dictionary = state.get_smoothed_pulse_params(0.40)
		var orange: Dictionary = state.get_smoothed_pulse_params(0.70)
		var red: Dictionary = state.get_smoothed_pulse_params(0.95)
		_runner.assert_true(float(white.get("alpha", 1.0)) < float(yellow.get("alpha", 0.0)), "GLV5 white faint")
		_runner.assert_true(float(yellow.get("alpha", 0.0)) < float(orange.get("alpha", 0.0)), "GLV5 orange stronger")
		_runner.assert_true(float(orange.get("alpha", 0.0)) < float(red.get("alpha", 0.0)), "GLV5 red strongest")
		_runner.assert_true(float(red.get("period", 10.0)) < float(orange.get("period", 10.0)), "GLV5 red fastest")
		_runner.assert_true(float(orange.get("period", 10.0)) < float(yellow.get("period", 0.0)), "GLV5 orange faster than yellow")
		_runner.assert_true(float(yellow.get("period", 10.0)) < float(white.get("period", 0.0)), "GLV5 yellow faster than white")
	)

	_runner.run_case("pulse_colour_four_stage_progression", func() -> void:
		var gen: PowerSource = PowerSourceScene.instantiate() as PowerSource
		gen.configure_generator_visual(false, 1)
		RunTestContext.scene_tree.root.add_child(gen)
		gen.set_tutorial_load_override(0.05)
		var white: Color = gen.get_load_pulse_colour_for_tests()
		gen.set_tutorial_load_override(0.40)
		var yellow: Color = gen.get_load_pulse_colour_for_tests()
		gen.set_tutorial_load_override(0.70)
		var orange: Color = gen.get_load_pulse_colour_for_tests()
		gen.set_tutorial_load_override(0.95)
		var red: Color = gen.get_load_pulse_colour_for_tests()
		_runner.assert_true(white.b > 0.85 and white.g > 0.85, "GLV6 white is bright")
		_runner.assert_true(yellow.g > 0.85 and yellow.b < 0.25, "GLV6 yellow is clearly yellow")
		_runner.assert_true(orange.g < yellow.g - 0.25 and orange.r > 0.95, "GLV6 orange distinct from yellow")
		_runner.assert_true(red.g < 0.2 and red.r > 0.95, "GLV6 red is clearly red")
		_runner.assert_true(yellow.g > orange.g and orange.g > red.g, "GLV6 green channel steps down")
		gen.queue_free()
	)
