extends RefCounted
class_name GeneratorLoadState

enum Band {
	NORMAL,
	MEDIUM,
	HIGH,
}

const SMOOTHING_SECONDS := 30.0
const MEDIUM_ENTER := 0.42
const MEDIUM_EXIT := 0.36
const HIGH_ENTER := 0.72
const HIGH_EXIT := 0.66
const RANGE_NORMAL_MAX := 0.40
const RANGE_MEDIUM_MAX := 0.70
const RANGE_HIGH_MAX := 0.90

var activity: float = 0.0
var band: int = Band.NORMAL


func reset() -> void:
	activity = 0.0
	band = Band.NORMAL


func advance(delta: float, producing: bool) -> void:
	if delta <= 0.0:
		return
	var target: float = 1.0 if producing else 0.0
	var alpha: float = 1.0 - exp(-delta / maxf(0.001, SMOOTHING_SECONDS))
	activity = clampf(lerpf(activity, target, alpha), 0.0, 1.0)
	_update_band()


func get_activity() -> float:
	return activity


func get_utilisation() -> float:
	return activity


func get_band() -> int:
	return band


func get_pulse_params() -> Dictionary:
	match band:
		Band.HIGH:
			return _red_pulse_params() if activity < RANGE_HIGH_MAX else _max_pulse_params()
		Band.MEDIUM:
			return _orange_pulse_params()
		_:
			return _white_pulse_params()


func get_smoothed_pulse_params(activity_value: float) -> Dictionary:
	var t: float = clampf(activity_value, 0.0, 1.0)
	if t <= RANGE_NORMAL_MAX:
		var blend: float = t / RANGE_NORMAL_MAX if t > 0.0 else 0.0
		return _lerp_pulse_params(_white_pulse_params(), _yellow_pulse_params(), blend)
	if t <= RANGE_MEDIUM_MAX:
		var blend: float = (t - RANGE_NORMAL_MAX) / (RANGE_MEDIUM_MAX - RANGE_NORMAL_MAX)
		return _lerp_pulse_params(_yellow_pulse_params(), _orange_pulse_params(), blend)
	if t <= RANGE_HIGH_MAX:
		var blend: float = (t - RANGE_MEDIUM_MAX) / (RANGE_HIGH_MAX - RANGE_MEDIUM_MAX)
		return _lerp_pulse_params(_orange_pulse_params(), _red_pulse_params(), blend)
	var blend: float = (t - RANGE_HIGH_MAX) / (1.0 - RANGE_HIGH_MAX)
	var params := _lerp_pulse_params(_red_pulse_params(), _max_pulse_params(), blend)
	params["beats"] = 3
	return params


func _white_pulse_params() -> Dictionary:
	return {
		"period": 2.15,
		"expand": 8.0,
		"alpha": 0.12,
		"width": 1.4,
		"glow_alpha": 0.0,
		"glow_radius": 0.0,
		"beats": 1,
	}


func _yellow_pulse_params() -> Dictionary:
	return {
		"period": 1.55,
		"expand": 12.0,
		"alpha": 0.22,
		"width": 1.7,
		"glow_alpha": 0.0,
		"glow_radius": 0.0,
		"beats": 1,
	}


func _orange_pulse_params() -> Dictionary:
	return {
		"period": 1.05,
		"expand": 15.0,
		"alpha": 0.30,
		"width": 2.0,
		"glow_alpha": 0.08,
		"glow_radius": 18.0,
		"beats": 1,
	}


func _red_pulse_params() -> Dictionary:
	return {
		"period": 0.72,
		"expand": 18.0,
		"alpha": 0.38,
		"width": 2.2,
		"glow_alpha": 0.18,
		"glow_radius": 22.0,
		"beats": 1,
	}


func _max_pulse_params() -> Dictionary:
	return {
		"period": 0.72,
		"expand": 18.0,
		"alpha": 0.42,
		"width": 2.2,
		"glow_alpha": 0.22,
		"glow_radius": 24.0,
		"beats": 3,
	}


func _lerp_pulse_params(from: Dictionary, to: Dictionary, blend: float) -> Dictionary:
	var t: float = clampf(blend, 0.0, 1.0)
	var beats: int = int(from.get("beats", 1))
	if t >= 0.5:
		beats = int(to.get("beats", 1))
	return {
		"period": lerpf(float(from.get("period", 2.15)), float(to.get("period", 2.15)), t),
		"expand": lerpf(float(from.get("expand", 8.0)), float(to.get("expand", 8.0)), t),
		"alpha": lerpf(float(from.get("alpha", 0.12)), float(to.get("alpha", 0.12)), t),
		"width": lerpf(float(from.get("width", 1.4)), float(to.get("width", 1.4)), t),
		"glow_alpha": lerpf(float(from.get("glow_alpha", 0.0)), float(to.get("glow_alpha", 0.0)), t),
		"glow_radius": lerpf(float(from.get("glow_radius", 0.0)), float(to.get("glow_radius", 0.0)), t),
		"beats": beats,
	}


func _update_band() -> void:
	match band:
		Band.HIGH:
			if activity < HIGH_EXIT:
				band = Band.MEDIUM if activity >= MEDIUM_EXIT else Band.NORMAL
		Band.MEDIUM:
			if activity >= HIGH_ENTER:
				band = Band.HIGH
			elif activity < MEDIUM_EXIT:
				band = Band.NORMAL
		_:
			if activity >= HIGH_ENTER:
				band = Band.HIGH
			elif activity >= MEDIUM_ENTER:
				band = Band.MEDIUM
