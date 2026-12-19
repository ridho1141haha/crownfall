class_name AudioVoicePool
extends RefCounted

# Higher tiers can replace the oldest voice at the lowest eligible tier.
const CRITICAL := ["sfx_hit", "sfx_threat_windup", "sfx_ward_pulse", "sfx_breach"]
const COMBAT := ["sfx_bow", "sfx_dodge", "sfx_evade", "sfx_threat_attack", "sfx_threat_defeat", "sfx_swing"]
const WORLD := ["sfx_coin", "sfx_build", "sfx_sunset", "sfx_night", "sfx_fire", "sfx_repair", "sfx_rest", "sfx_recruit", "sfx_step", "sfx_dawn", "sfx_crown", "sfx_storm"]
const UI := ["sfx_click", "sfx_hover", "sfx_error"]
var players: Array[AudioStreamPlayer] = []
var _cache := {}
var _anchor: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _play_counts: Dictionary = {}
var _play_history: Array[String] = []


func _init(anchor: AudioStreamPlayer, capacity: int) -> void:
	_anchor = anchor
	players.append(anchor)
	for i in range(1, capacity):
		var voice := AudioStreamPlayer.new()
		voice.volume_db = anchor.volume_db
		anchor.add_child(voice)
		players.append(voice)


func trigger(id: String) -> bool:
	var route := "World"
	var priority := 1
	if id in CRITICAL or id in COMBAT:
		priority = 3 if id in CRITICAL else 2
		route = "Combat"
	elif id in UI:
		priority = 1 if id == "sfx_hover" else 2
		route = "UI"
	elif id not in WORLD:
		return false
	if not _cache.has(id):
		var path := "res://assets/audio/%s.wav" % id
		if not ResourceLoader.exists(path):
			return false
		_cache[id] = load(path) as AudioStream
	if _cache[id] == null:
		return false
	var selected: AudioStreamPlayer
	for voice in players:
		if not voice.playing:
			selected = voice
			break
		if voice.get_meta("priority") <= priority and (selected == null or voice.get_meta("priority") < selected.get_meta("priority")):
			selected = voice
	if selected == null:
		return false
	players.erase(selected)
	players.append(selected)
	selected.set_meta("priority", priority)
	selected.bus = route
	selected.pitch_scale = _rng.randf_range(0.96, 1.04)
	selected.stream = _cache[id]
	selected.play()
	_play_counts[id] = int(_play_counts.get(id, 0)) + 1
	if _play_history.size() >= 128:
		_play_history.pop_front()
	_play_history.append(id)
	return true


func get_play_count(id: String) -> int:
	return int(_play_counts.get(id, 0))


func get_play_history() -> Array[String]:
	return _play_history.duplicate()


func reset_telemetry() -> void:
	_play_counts.clear()
	_play_history.clear()


func release() -> void:
	for voice in players:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null
			if voice != _anchor and voice.is_inside_tree():
				voice.queue_free()
	players.clear()
	_cache.clear()
	reset_telemetry()
