extends Node

# The Linux sandbox gate loads autoloads before refreshing the class cache.
const VoicePool := preload("res://scripts/audio/AudioVoicePool.gd")
const GAINS := {"Music": -10.0, "Ambient": -2.0, "SFX": -3.0, "UI": -6.0}
var levels := {}
var music: Array[AudioStreamPlayer] = []
var environment: Array[AudioStreamPlayer] = []
var ui: VoicePool
var _fades := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var config := ConfigFile.new()
	config.load("user://settings.cfg")
	for key in GAINS:
		set_level(key, config.get_value("audio", key, 1.0))
	set_level("Master", config.get_value("audio", "master_volume", 1.0))
	for i in 2:
		music.append(_player("Music"))
		environment.append(_player("Ambient"))
	var anchor := _player("UI")
	anchor.process_mode = Node.PROCESS_MODE_ALWAYS
	ui = VoicePool.new(anchor, 3)
	get_tree().node_added.connect(_bind_button)


func _player(route: String) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = route
	add_child(voice)
	return voice


func _bind_button(node: Node) -> void:
	if node is BaseButton:
		var click := ui.trigger.bind("sfx_click")
		var hover := ui.trigger.bind("sfx_hover")
		if not node.pressed.is_connected(click):
			node.pressed.connect(click)
		if not node.mouse_entered.is_connected(hover):
			node.mouse_entered.connect(hover)


func set_level(key: String, value: float) -> void:
	var index := AudioServer.get_bus_index(key)
	if index < 0:
		return
	value = clampf(value, 0, 1)
	levels[key] = value
	AudioServer.set_bus_mute(index, value <= 0.001)
	AudioServer.set_bus_volume_db(index, float(GAINS.get(key, 0)) + linear_to_db(maxf(value, 0.001)))


func select(place: String) -> void:
	var bed := ""
	match place:
		"shore": bed = "surf"
		"day", "sunset": bed = "forest"
		"night": bed = "crickets"
	_crossfade(music, "music_" + place)
	_crossfade(environment, "ambient_" + bed if bed else "")


func _crossfade(pair: Array[AudioStreamPlayer], id: String) -> void:
	var path := "res://assets/audio/%s.ogg" % id
	var incoming: AudioStreamPlayer
	if not id.is_empty():
		for voice in pair:
			if voice.playing and voice.stream.resource_path == path:
				incoming = voice
		if incoming == null:
			if not ResourceLoader.exists(path):
				return
			var track := load(path) as AudioStreamOggVorbis
			if track == null:
				return
			track.loop = true
			incoming = pair[0]
			if pair[0].playing and (not pair[1].playing or pair[1].volume_db < pair[0].volume_db):
				incoming = pair[1]
			incoming.stream = track
			incoming.volume_linear = 0.0001
			incoming.play()
	for voice in pair:
		if not voice.playing:
			continue
		var target := 1.0 if voice == incoming else 0.0001
		if voice.get_meta("target", -1.0) == target and voice.get_meta("track", "") == voice.stream.resource_path:
			continue
		voice.set_meta("target", target)
		voice.set_meta("track", voice.stream.resource_path)
		if _fades.has(voice):
			_fades[voice].kill()
		var fade := create_tween()
		_fades[voice] = fade
		fade.tween_property(voice, "volume_linear", target, 2.0)
		if voice != incoming:
			fade.tween_callback(voice.stop)


func stop_all() -> void:
	for fade in _fades.values():
		fade.kill()
	_fades.clear()
	for voice in music + environment:
		voice.stop()
		voice.stream = null
		voice.set_meta("track", "")


func _exit_tree() -> void:
	stop_all()
	ui.release()
