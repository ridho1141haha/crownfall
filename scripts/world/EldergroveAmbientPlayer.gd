class_name EldergroveAmbientPlayer
extends AudioStreamPlayer

## N6.18: A lightweight procedural forest bed, isolated from one-shot combat SFX.
## The generator is continuous, so there is no WAV loop seam or asset dependency.

const MIX_RATE: float = 22050.0
const BUFFER_LENGTH_SEC: float = 0.5
const MAX_FRAMES_PER_PROCESS: int = 1024

var _phase_low: float = 0.0
var _phase_mid: float = 0.0
var _phase_high: float = 0.0
var _phase_breath: float = 0.0
var _wind_noise: float = 0.0
var _generator_playback: AudioStreamGeneratorPlayback = null
var _started: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	generator.buffer_length = BUFFER_LENGTH_SEC
	stream = generator
	volume_db = -4.0
	play()
	_generator_playback = get_stream_playback() as AudioStreamGeneratorPlayback
	_started = _generator_playback != null
	set_process(_started)


func _process(_delta: float) -> void:
	if not _started or _generator_playback == null or not is_instance_valid(_generator_playback):
		return
	var frames_available: int = mini(_generator_playback.get_frames_available(), MAX_FRAMES_PER_PROCESS)
	if frames_available <= 0:
		return
	var frames := PackedVector2Array()
	frames.resize(frames_available)
	for i in range(frames_available):
		_phase_low = fposmod(_phase_low + TAU * 58.0 / MIX_RATE, TAU)
		_phase_mid = fposmod(_phase_mid + TAU * 91.0 / MIX_RATE, TAU)
		_phase_high = fposmod(_phase_high + TAU * 137.0 / MIX_RATE, TAU)
		_phase_breath = fposmod(_phase_breath + TAU * 0.075 / MIX_RATE, TAU)
		var breath: float = 0.72 + 0.28 * sin(_phase_breath)
		_wind_noise = lerpf(_wind_noise, randf_range(-1.0, 1.0), 0.012)
		var drone: float = sin(_phase_low) * 0.026 + sin(_phase_mid) * 0.014 + sin(_phase_high) * 0.007
		var sample: float = (drone + _wind_noise * 0.018) * breath
		frames[i] = Vector2(sample, sample)
	_generator_playback.push_buffer(frames)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		stream_paused = true
	elif what == NOTIFICATION_UNPAUSED and _started:
		stream_paused = false


func stop_ambient() -> void:
	set_process(false)
	_started = false
	_generator_playback = null
	stop()
	stream = null


func _exit_tree() -> void:
	stop_ambient()


func is_ambient_ready() -> bool:
	return _started and playing and stream is AudioStreamGenerator


func is_ambient_buffer_active() -> bool:
	return _generator_playback != null and is_instance_valid(_generator_playback)
