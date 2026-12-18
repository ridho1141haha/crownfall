class_name EldergroveAmbientPlayer
extends AudioStreamPlayer

## N6.18 / N6.19: Continuous procedural Eldergrove forest ambient soundscape,
## isolated from one-shot combat SFX and dynamically shaped by world phase
## (Daylight, Sunset, Night) via smooth parameter interpolation.

const MIX_RATE: float = 22050.0
const TAU_OVER_MIX_RATE: float = TAU / MIX_RATE
const BUFFER_LENGTH_SEC: float = 0.5
const MAX_FRAMES_PER_PROCESS: int = 3072
const TRANSITION_SPEED: float = 1.6
const TRANSITION_EPSILON: float = 0.00005
const WIND_LOWCUT_ALPHA: float = 0.032

const PHASE_PROFILES: Dictionary = {
	TimeManager.Phase.DAYLIGHT: {
		"low_freq": 130.81,
		"mid_freq": 196.00,
		"high_freq": 329.63,
		"low_gain": 0.056,
		"mid_gain": 0.044,
		"high_gain": 0.030,
		"wind_gain": 0.130,
		"wind_smoothing": 0.22,
		"breath_rate": 0.11,
		"master_gain": 1.0,
	},
	TimeManager.Phase.SUNSET: {
		"low_freq": 110.00,
		"mid_freq": 164.81,
		"high_freq": 246.94,
		"low_gain": 0.068,
		"mid_gain": 0.036,
		"high_gain": 0.018,
		"wind_gain": 0.195,
		"wind_smoothing": 0.15,
		"breath_rate": 0.085,
		"master_gain": 0.96,
	},
	TimeManager.Phase.NIGHT: {
		"low_freq": 82.41,
		"mid_freq": 123.47,
		"high_freq": 185.00,
		"low_gain": 0.092,
		"mid_gain": 0.048,
		"high_gain": 0.009,
		"wind_gain": 0.105,
		"wind_smoothing": 0.085,
		"breath_rate": 0.055,
		"master_gain": 0.94,
	},
}

var _phase_low: float = 0.0
var _phase_mid: float = 0.0
var _phase_high: float = 0.0
var _phase_breath: float = 0.0
var _rng := RandomNumberGenerator.new()
var _side_noise := 0.0
var _wind_noise: float = 0.0
var _wind_lowcut: float = 0.0
var _generator_playback: AudioStreamGeneratorPlayback = null
var _frame_buffer: PackedVector2Array = PackedVector2Array()
var _started: bool = false
var _play_start_count: int = 0
var _target_phase: int = TimeManager.Phase.DAYLIGHT

var _cur_low_freq: float = 130.81
var _cur_mid_freq: float = 196.00
var _cur_high_freq: float = 329.63
var _cur_low_gain: float = 0.056
var _cur_mid_gain: float = 0.044
var _cur_high_gain: float = 0.030
var _cur_wind_gain: float = 0.130
var _cur_wind_smoothing: float = 0.22
var _cur_breath_rate: float = 0.11
var _cur_master_gain: float = 1.0

var _tgt_low_freq: float = 130.81
var _tgt_mid_freq: float = 196.00
var _tgt_high_freq: float = 329.63
var _tgt_low_gain: float = 0.056
var _tgt_mid_gain: float = 0.044
var _tgt_high_gain: float = 0.030
var _tgt_wind_gain: float = 0.130
var _tgt_wind_smoothing: float = 0.22
var _tgt_breath_rate: float = 0.11
var _tgt_master_gain: float = 1.0


static func is_valid_phase(phase: int) -> bool:
	return PHASE_PROFILES.has(phase)


static func get_profile_for_phase(phase: int) -> Dictionary:
	if not PHASE_PROFILES.has(phase):
		return {}
	return (PHASE_PROFILES[phase] as Dictionary).duplicate()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_ambient_phase(_target_phase, true)
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	generator.buffer_length = BUFFER_LENGTH_SEC
	stream = generator
	bus = &"Ambient"
	volume_db = 0.0
	play()
	_play_start_count += 1
	_generator_playback = get_stream_playback() as AudioStreamGeneratorPlayback
	_started = _generator_playback != null
	set_process(_started)


func set_ambient_phase(phase: int, immediate: bool = false) -> bool:
	if not PHASE_PROFILES.has(phase):
		return false
	var profile: Dictionary = PHASE_PROFILES[phase] as Dictionary
	_target_phase = phase
	_tgt_low_freq = float(profile["low_freq"])
	_tgt_mid_freq = float(profile["mid_freq"])
	_tgt_high_freq = float(profile["high_freq"])
	_tgt_low_gain = float(profile["low_gain"])
	_tgt_mid_gain = float(profile["mid_gain"])
	_tgt_high_gain = float(profile["high_gain"])
	_tgt_wind_gain = float(profile["wind_gain"])
	_tgt_wind_smoothing = float(profile["wind_smoothing"])
	_tgt_breath_rate = float(profile["breath_rate"])
	_tgt_master_gain = float(profile["master_gain"])
	if immediate:
		_snap_current_to_target()
	return true


func _snap_current_to_target() -> void:
	_cur_low_freq = _tgt_low_freq
	_cur_mid_freq = _tgt_mid_freq
	_cur_high_freq = _tgt_high_freq
	_cur_low_gain = _tgt_low_gain
	_cur_mid_gain = _tgt_mid_gain
	_cur_high_gain = _tgt_high_gain
	_cur_wind_gain = _tgt_wind_gain
	_cur_wind_smoothing = _tgt_wind_smoothing
	_cur_breath_rate = _tgt_breath_rate
	_cur_master_gain = _tgt_master_gain


func advance_transition(delta: float) -> void:
	if delta <= 0.0 or not is_transitioning():
		return
	var dt: float = clampf(delta, 0.0, 10.0)
	var alpha: float = 1.0 - exp(-dt * TRANSITION_SPEED)
	_cur_low_freq = _approach_param(_cur_low_freq, _tgt_low_freq, alpha)
	_cur_mid_freq = _approach_param(_cur_mid_freq, _tgt_mid_freq, alpha)
	_cur_high_freq = _approach_param(_cur_high_freq, _tgt_high_freq, alpha)
	_cur_low_gain = _approach_param(_cur_low_gain, _tgt_low_gain, alpha)
	_cur_mid_gain = _approach_param(_cur_mid_gain, _tgt_mid_gain, alpha)
	_cur_high_gain = _approach_param(_cur_high_gain, _tgt_high_gain, alpha)
	_cur_wind_gain = _approach_param(_cur_wind_gain, _tgt_wind_gain, alpha)
	_cur_wind_smoothing = _approach_param(_cur_wind_smoothing, _tgt_wind_smoothing, alpha)
	_cur_breath_rate = _approach_param(_cur_breath_rate, _tgt_breath_rate, alpha)
	_cur_master_gain = _approach_param(_cur_master_gain, _tgt_master_gain, alpha)


func _approach_param(current: float, target: float, alpha: float) -> float:
	var next_val: float = lerpf(current, target, alpha)
	if absf(target - next_val) <= TRANSITION_EPSILON:
		return target
	return next_val


func _process(delta: float) -> void:
	if not _started or _generator_playback == null or not is_instance_valid(_generator_playback):
		return
	var start_low_freq: float = _cur_low_freq
	var start_mid_freq: float = _cur_mid_freq
	var start_high_freq: float = _cur_high_freq
	var start_low_gain: float = _cur_low_gain
	var start_mid_gain: float = _cur_mid_gain
	var start_high_gain: float = _cur_high_gain
	var start_wind_gain: float = _cur_wind_gain
	var start_wind_smoothing: float = _cur_wind_smoothing
	var start_breath_rate: float = _cur_breath_rate
	var start_master_gain: float = _cur_master_gain

	advance_transition(delta)

	var frames_available: int = mini(_generator_playback.get_frames_available(), MAX_FRAMES_PER_PROCESS)
	if frames_available <= 0:
		return
	if _frame_buffer.size() != frames_available:
		_frame_buffer.resize(frames_available)

	var inv_frames: float = 1.0 / float(frames_available)
	var step_low_freq: float = (_cur_low_freq - start_low_freq) * inv_frames
	var step_mid_freq: float = (_cur_mid_freq - start_mid_freq) * inv_frames
	var step_high_freq: float = (_cur_high_freq - start_high_freq) * inv_frames
	var step_low_gain: float = (_cur_low_gain - start_low_gain) * inv_frames
	var step_mid_gain: float = (_cur_mid_gain - start_mid_gain) * inv_frames
	var step_high_gain: float = (_cur_high_gain - start_high_gain) * inv_frames
	var step_wind_gain: float = (_cur_wind_gain - start_wind_gain) * inv_frames
	var step_wind_smoothing: float = (_cur_wind_smoothing - start_wind_smoothing) * inv_frames
	var step_breath_rate: float = (_cur_breath_rate - start_breath_rate) * inv_frames
	var step_master_gain: float = (_cur_master_gain - start_master_gain) * inv_frames

	var low_freq: float = start_low_freq
	var mid_freq: float = start_mid_freq
	var high_freq: float = start_high_freq
	var low_gain: float = start_low_gain
	var mid_gain: float = start_mid_gain
	var high_gain: float = start_high_gain
	var wind_gain: float = start_wind_gain
	var wind_smoothing: float = start_wind_smoothing
	var breath_rate: float = start_breath_rate
	var master_gain: float = start_master_gain

	for i: int in range(frames_available):
		low_freq += step_low_freq
		mid_freq += step_mid_freq
		high_freq += step_high_freq
		low_gain += step_low_gain
		mid_gain += step_mid_gain
		high_gain += step_high_gain
		wind_gain += step_wind_gain
		wind_smoothing += step_wind_smoothing
		breath_rate += step_breath_rate
		master_gain += step_master_gain

		_phase_low = fposmod(_phase_low + low_freq * TAU_OVER_MIX_RATE, TAU)
		_phase_mid = fposmod(_phase_mid + mid_freq * TAU_OVER_MIX_RATE, TAU)
		_phase_high = fposmod(_phase_high + high_freq * TAU_OVER_MIX_RATE, TAU)
		_phase_breath = fposmod(_phase_breath + breath_rate * TAU_OVER_MIX_RATE, TAU)
		var breath: float = 0.76 + 0.24 * sin(_phase_breath)
		_wind_noise = lerpf(_wind_noise, _rng.randf_range(-1.0, 1.0), wind_smoothing)
		_wind_lowcut = lerpf(_wind_lowcut, _wind_noise, WIND_LOWCUT_ALPHA)
		var breeze: float = _wind_noise - _wind_lowcut
		# Slowly detune upper partials and diffuse the breeze across stereo.
		var drift := sin(_phase_breath * 2.0)
		var drone := sin(_phase_low) * low_gain
		drone += sin(_phase_mid + drift * 0.32) * mid_gain
		drone += sin(_phase_high + sin(_phase_mid) * 0.19) * high_gain
		_side_noise = lerpf(_side_noise, breeze, 0.12)
		var side := _side_noise * wind_gain * 0.36 * breath
		var sample: float = clampf((drone + breeze * wind_gain) * breath * master_gain, -1.0, 1.0)
		_frame_buffer[i] = Vector2(sample + side, sample - side)
	_generator_playback.push_buffer(_frame_buffer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		stream_paused = true
	elif what == NOTIFICATION_UNPAUSED and _started:
		stream_paused = false


func stop_ambient() -> void:
	set_process(false)
	_started = false
	_generator_playback = null
	_frame_buffer.resize(0)
	stop()
	stream = null


func _exit_tree() -> void:
	stop_ambient()


func is_ambient_ready() -> bool:
	return _started and playing and stream is AudioStreamGenerator


func is_ambient_buffer_active() -> bool:
	return _generator_playback != null and is_instance_valid(_generator_playback)


func get_target_phase() -> int:
	return _target_phase


func get_play_start_count() -> int:
	return _play_start_count


func is_transitioning() -> bool:
	return (
		absf(_cur_low_freq - _tgt_low_freq) > TRANSITION_EPSILON
		or absf(_cur_mid_freq - _tgt_mid_freq) > TRANSITION_EPSILON
		or absf(_cur_high_freq - _tgt_high_freq) > TRANSITION_EPSILON
		or absf(_cur_low_gain - _tgt_low_gain) > TRANSITION_EPSILON
		or absf(_cur_mid_gain - _tgt_mid_gain) > TRANSITION_EPSILON
		or absf(_cur_high_gain - _tgt_high_gain) > TRANSITION_EPSILON
		or absf(_cur_wind_gain - _tgt_wind_gain) > TRANSITION_EPSILON
		or absf(_cur_wind_smoothing - _tgt_wind_smoothing) > TRANSITION_EPSILON
		or absf(_cur_breath_rate - _tgt_breath_rate) > TRANSITION_EPSILON
		or absf(_cur_master_gain - _tgt_master_gain) > TRANSITION_EPSILON
	)


func get_current_parameters() -> Dictionary:
	return {
		"low_freq": _cur_low_freq,
		"mid_freq": _cur_mid_freq,
		"high_freq": _cur_high_freq,
		"low_gain": _cur_low_gain,
		"mid_gain": _cur_mid_gain,
		"high_gain": _cur_high_gain,
		"wind_gain": _cur_wind_gain,
		"wind_smoothing": _cur_wind_smoothing,
		"breath_rate": _cur_breath_rate,
		"master_gain": _cur_master_gain,
	}


func get_target_parameters() -> Dictionary:
	return {
		"low_freq": _tgt_low_freq,
		"mid_freq": _tgt_mid_freq,
		"high_freq": _tgt_high_freq,
		"low_gain": _tgt_low_gain,
		"mid_gain": _tgt_mid_gain,
		"high_gain": _tgt_high_gain,
		"wind_gain": _tgt_wind_gain,
		"wind_smoothing": _tgt_wind_smoothing,
		"breath_rate": _tgt_breath_rate,
		"master_gain": _tgt_master_gain,
	}
