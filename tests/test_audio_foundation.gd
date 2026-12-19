extends SceneTree

var failed := false


func _init() -> void:
	run.call_deferred()


func _find_button_by_text(node: Node, label: String) -> Button:
	if node is Button and (node as Button).text == label:
		return node as Button
	for child in node.get_children():
		var found := _find_button_by_text(child, label)
		if found != null:
			return found
	return null


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("TEST FAILURE: ", message)


func run() -> void:
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/audio/assets.json"))
	_check(bank.size() == 34, "complete audio manifest")
	for id in bank:
		var item: Dictionary = bank[id]
		var stream := load("res://assets/audio/" + item["file"]) as AudioStream
		_check(stream != null, "import " + id)
		if stream != null:
			_check(absf(stream.get_length() - float(item["seconds"])) < 0.05, "duration " + id)
			_check((stream is AudioStreamOggVorbis) if item["loop"] else (stream is AudioStreamWAV), "format " + id)
	var director := root.get_node("AudioManager")
	for bus in ["Music", "Ambient", "SFX", "Combat", "World", "UI"]:
		_check(AudioServer.get_bus_index(bus) >= 0, bus)
	var anchor := AudioStreamPlayer.new()
	director.add_child(anchor)
	var pool := AudioVoicePool.new(anchor, 2)
	_check(not pool.trigger("missing"), "missing event")
	_check(pool.get_drop_count("missing") == 0 and pool.get_steal_count() == 0, "invalid stream does not leak or count as steal/drop")
	_check(pool.trigger("sfx_coin") and pool.trigger("sfx_build"), "overlap")
	_check(pool.get_steal_count() == 0, "idle allocation does not steal")
	_check(pool.trigger("sfx_hit") and pool.trigger("sfx_threat_windup"), "critical replacement")
	_check(pool.get_steal_count() == 2, "critical voices steal lower-tier world slots")
	_check(not pool.trigger("sfx_coin"), "protect critical voices")
	_check(pool.get_drop_count("sfx_coin") == 1, "dropped low-priority sound recorded in telemetry")
	_check(pool.players.all(func(p): return p.playing and p.bus == &"Combat"), "routing")
	var oldest_slot: AudioStreamPlayer = pool.players[0]
	_check(pool.trigger("sfx_dawn"), "milestone sfx_dawn is never dropped under combat saturation")
	_check(oldest_slot.bus == &"World" and pool.players[1] == oldest_slot and pool.get_steal_count() == 3, "sfx_dawn steals oldest eligible slot on World bus")
	oldest_slot.stop()
	_check(pool.trigger("sfx_coin") and pool.get_steal_count() == 3, "stopped voice is reused without stealing")
	director.select("day")
	var first: AudioStreamPlayer = director.music[0]
	director.select("day")
	_check(first.playing and not director.music[1].playing, "idempotence")
	director.select("night")
	_check(first.playing and director.music[1].playing, "crossfade")
	paused = true
	await process_frame
	_check(first.stream_paused and director.ui.trigger("sfx_click"), "pause")
	paused = false
	director.select("sunset")
	await create_timer(2.3).timeout
	_check(director.music.filter(func(p): return p.playing).size() == 1, "single music")
	_check(director.environment.filter(func(p): return p.playing).size() == 1, "single ambience")
	director.set_level("Music", 0)
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "mute")
	director.set_level("Music", 1)
	var pause_menu := PauseMenu.new()
	director.add_child(pause_menu)
	await process_frame
	pause_menu.set_master_volume(0.5)
	_check(is_equal_approx(float(director.levels.get("Master", -1.0)), 0.5), "pause menu master volume stays synced with AudioManager.levels")
	pause_menu.set_master_volume(1.0)
	var resume_btn := _find_button_by_text(pause_menu, "Resume [Esc]")
	var settings_btn := _find_button_by_text(pause_menu, "Settings")
	var back_btn := _find_button_by_text(pause_menu, "Back")
	_check(resume_btn != null and settings_btn != null and back_btn != null, "pause menu buttons")
	director.ui.reset_telemetry()
	pause_menu.toggle_pause()
	_check(paused and director.ui.get_play_history() == ["sfx_click"] and director.ui.get_play_count("sfx_click") == 1, "pause toggle single click")
	director.ui.reset_telemetry()
	settings_btn.pressed.emit()
	_check(director.ui.get_play_history() == ["sfx_click"] and director.ui.get_play_count("sfx_click") == 1, "pause settings single click")
	director.ui.reset_telemetry()
	back_btn.pressed.emit()
	_check(director.ui.get_play_history() == ["sfx_click"] and director.ui.get_play_count("sfx_click") == 1, "pause back single click")
	director.ui.reset_telemetry()
	resume_btn.pressed.emit()
	_check(not paused and director.ui.get_play_history() == ["sfx_click"] and director.ui.get_play_count("sfx_click") == 1, "pause resume no duplicate click")
	pause_menu.queue_free()
	await process_frame
	pool.release()
	_check(pool.players.is_empty() and not anchor.playing, "teardown")
	anchor.queue_free()
	director.stop_all()
	await create_timer(0.25).timeout
	if not failed:
		print("PASS: audio foundation")
	quit(1 if failed else 0)
