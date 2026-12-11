extends Node2D
class_name GeneratorLoadPulse

const BASE_RADIUS := 22.0

var _period: float = 2.15
var _expand: float = 8.0
var _alpha: float = 0.12
var _width: float = 1.4
var _glow_alpha: float = 0.0
var _glow_radius: float = 0.0
var _beats: int = 1
var _colour: Color = Color.WHITE
var _phase: float = 0.0
var _paused: bool = false


func _ready() -> void:
	z_index = -1
	z_as_relative = true
	set_process(true)
	queue_redraw()


func set_paused(paused: bool) -> void:
	_paused = paused


func configure(params: Dictionary, colour: Color) -> void:
	_period = maxf(0.2, float(params.get("period", 2.15)))
	_expand = maxf(0.0, float(params.get("expand", 8.0)))
	_alpha = clampf(float(params.get("alpha", 0.12)), 0.0, 1.0)
	_width = maxf(0.8, float(params.get("width", 1.4)))
	_glow_alpha = clampf(float(params.get("glow_alpha", 0.0)), 0.0, 1.0)
	_glow_radius = maxf(0.0, float(params.get("glow_radius", 0.0)))
	_beats = maxi(1, int(params.get("beats", 1)))
	_colour = colour
	queue_redraw()


func _process(delta: float) -> void:
	if _paused or delta <= 0.0:
		return
	_phase += delta / _period
	if _phase >= 1.0:
		_phase = fmod(_phase, 1.0)
	queue_redraw()


func _draw() -> void:
	if _glow_alpha > 0.0 and _glow_radius > 0.0:
		var glow := _colour
		glow.a = _glow_alpha
		draw_circle(Vector2.ZERO, _glow_radius, glow)
	var beat_count: int = maxi(1, _beats)
	for beat_index in range(beat_count):
		var t: float = _phase
		if beat_count > 1:
			t = fmod(_phase + float(beat_index) / float(beat_count), 1.0)
		var radius: float = BASE_RADIUS + t * _expand
		var ring := _colour
		ring.a = _alpha * (1.0 - t)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, ring, _width, true)


func get_period_for_tests() -> float:
	return _period
