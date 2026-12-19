class_name AudioVoicePool
extends RefCounted

# Higher tiers can replace the oldest voice at the lowest eligible tier.
const CRITICAL := ["sfx_hit", "sfx_threat_windup", "sfx_ward_pulse", "sfx_breach"]
const COMBAT := ["sfx_bow", "sfx_dodge", "sfx_evade", "sfx_threat_attack", "sfx_threat_defeat", "sfx_swing"]
const WORLD_CRITICAL := ["sfx_dawn", "sfx_crown", "sfx_storm"]
const WORLD := ["sfx_coin", "sfx_build", "sfx_sunset", "sfx_night", "sfx_fire", "sfx_repair", "sfx_rest", "sfx_recruit", "sfx_step"]
const UI := ["sfx_click", "sfx_hover", "sfx_error"]
var players: Array[AudioStreamPlayer] = []
var _milestone_player: AudioStreamPlayer = null
var _cache := {}
var _anchor: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _play_counts: Dictionary = {}
var _play_history: Array[String] = []
var _drop_counts: Dictionary = {}
var _steal_count: int = 0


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
	var is_milestone := false
	if id in CRITICAL or id in COMBAT:
		priority = 3 if id in CRITICAL else 2
		route = "Combat"
	elif id in WORLD_CRITICAL:
		priority = 3
		route = "World"
		is_milestone = true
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
	if is_milestone:
		if _milestone_player == null or not is_instance_valid(_milestone_player):
			if _anchor == null or not is_instance_valid(_anchor):
				return false
			_milestone_player = AudioStreamPlayer.new()
			_milestone_player.volume_db = _anchor.volume_db
			_anchor.add_child(_milestone_player)
		if _milestone_player.playing:
			_steal_count += 1
		_milestone_player.set_meta("priority", priority)
		_milestone_player.bus = route
		_milestone_player.pitch_scale = _rng.randf_range(0.96, 1.04)
		_milestone_player.stream = _cache[id]
		_milestone_player.play()
		_record_play(id)
		return true
	var selected: AudioStreamPlayer
	var stolen := false
	for voice in players:
		if not voice.playing:
			selected = voice
			stolen = false
			break
		var voice_priority: int = int(voice.get_meta("priority", 0))
		if voice_priority <= priority and (selected == null or voice_priority < int(selected.get_meta("priority", 0))):
			selected = voice
			stolen = true
	if selected == null:
		_drop_counts[id] = int(_drop_counts.get(id, 0)) + 1
		return false
	if stolen:
		_steal_count += 1
	players.erase(selected)
	players.append(selected)
	selected.set_meta("priority", priority)
	selected.bus = route
	selected.pitch_scale = _rng.randf_range(0.96, 1.04)
	selected.stream = _cache[id]
	selected.play()
	_record_play(id)
	return true


func _record_play(id: String) -> void:
	_play_counts[id] = int(_play_counts.get(id, 0)) + 1
	if _play_history.size() >= 128:
		_play_history.pop_front()
	_play_history.append(id)


func get_milestone_player() -> AudioStreamPlayer:
	return _milestone_player


func get_play_count(id: String) -> int:
	return int(_play_counts.get(id, 0))


func get_play_history() -> Array[String]:
	return _play_history.duplicate()


func get_drop_count(id: String) -> int:
	return int(_drop_counts.get(id, 0))


func get_steal_count() -> int:
	return _steal_count


func reset_telemetry() -> void:
	_play_counts.clear()
	_play_history.clear()
	_drop_counts.clear()
	_steal_count = 0


func release() -> void:
	for voice in players:
		if is_instance_valid(voice):
			voice.stop()
			voice.stream = null
			if voice != _anchor and voice.is_inside_tree():
				voice.queue_free()
	players.clear()
	if _milestone_player != null and is_instance_valid(_milestone_player):
		_milestone_player.stop()
		_milestone_player.stream = null
		if _milestone_player.is_inside_tree():
			_milestone_player.queue_free()
	_milestone_player = null
	_cache.clear()
	reset_telemetry()
