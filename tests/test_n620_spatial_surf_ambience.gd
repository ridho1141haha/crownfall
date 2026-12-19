extends SceneTree

## N6.20 Spatial Surf Ambience Regression Suite
##
## Verifies:
## A. Audio routing (global music_shore preserved, global ambient_surf disabled,
##    prior global beds fade out cleanly, day/sunset/night/menu preserved).
## B. Spatial emitter configuration (exactly one AudioStreamPlayer2D on
##    WorldObjects/ShipwreckAnchor, Ambient bus, looping ambient_surf.ogg,
##    explicit max_distance & attenuation, central camp outside audible radius).
## C. Distance attenuation (live AudioEffectCapture RMS measurement when an
##    active audio driver produces mix frames; explicit honest configuration +
##    geometry verification when headless Dummy driver produces 0 frames).
## D. Lifecycle (start once, no duplicates on re-init or scene reload, pause &
##    resume, Main Menu teardown, Continue restoration, missing anchor/stream
##    fail-safe, SaveManager.SCHEMA_VERSION == 2, real save files untouched).

const MAIN_SCENE: String = "res://scenes/main/Main.tscn"
const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const TEST_DIR: String = "user://n620_spatial_surf_test"
const SAVE_FIXTURE: String = "user://n620_spatial_surf_test/save_slot_0.json"
const REAL_PROFILE_PATH: String = PlayerProfile.DEFAULT_PROFILE_PATH

var _checks: int = 0
var _failures: int = 0
var _real_save_snap: Dictionary = {}
var _real_profile_snap: Dictionary = {}
var _attenuation_mode: String = "unverified"


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if cond:
		print("PASS: " + msg)
		return true
	_failures += 1
	printerr("TEST FAILURE: [test_n620_spatial_surf_ambience] " + msg)
	return false


func _snapshot_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "bytes": PackedByteArray()}
	return {"exists": true, "bytes": FileAccess.get_file_as_bytes(path)}


func _verify_file_unchanged(path: String, snap: Dictionary, label: String) -> void:
	var after: Dictionary = _snapshot_file(path)
	var same: bool = bool(after["exists"]) == bool(snap["exists"]) and PackedByteArray(after["bytes"]) == PackedByteArray(snap["bytes"])
	_check(same, label)


func _cleanup_fixtures() -> void:
	for p: String in [SAVE_FIXTURE, SAVE_FIXTURE + ".bak", SAVE_FIXTURE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)
	for key: String in ["crownfall_menu_save_path", "crownfall_load_on_start"]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)


func _count_surf_emitters(node: Node) -> int:
	if node == null or not is_instance_valid(node):
		return 0
	var count: int = 0
	if node is AudioStreamPlayer2D and node.name == ForgottenShoreSession.SURF_AMBIENT_NODE_NAME:
		count += 1
	for child in node.get_children():
		count += _count_surf_emitters(child)
	return count


func _has_playing_track(players: Array, expected_path: String) -> bool:
	for p in players:
		var asp: AudioStreamPlayer = p as AudioStreamPlayer
		if asp != null and asp.playing and asp.stream != null and asp.stream.resource_path == expected_path:
			return true
	return false


func _wait_for_scene(scene_path: String, max_frames: int = 180) -> Node:
	change_scene_to_file(scene_path)
	for _i: int in range(max_frames):
		if current_scene != null and current_scene.scene_file_path == scene_path:
			await process_frame
			return current_scene
		await process_frame
	return null


func _measure_capture_rms(capture: AudioEffectCapture, wait_sec: float) -> Dictionary:
	capture.clear_buffer()
	await create_timer(wait_sec).timeout
	var frames: int = capture.get_frames_available()
	if frames <= 0:
		return {"frames": 0, "rms": 0.0}
	var buf: PackedVector2Array = capture.get_buffer(frames)
	var sum_sq: float = 0.0
	for sample: Vector2 in buf:
		sum_sq += 0.5 * (sample.x * sample.x + sample.y * sample.y)
	var rms: float = sqrt(sum_sq / float(buf.size())) if buf.size() > 0 else 0.0
	return {"frames": frames, "rms": rms}


func _test_distance_attenuation(shore: ForgottenShoreSession) -> void:
	var bus_name: StringName = &"_TestSpatialSurfCapture"
	var bus_idx: int = AudioServer.get_bus_count()
	AudioServer.add_bus(bus_idx)
	AudioServer.set_bus_name(bus_idx, bus_name)
	AudioServer.set_bus_mute(bus_idx, false)
	AudioServer.set_bus_send(bus_idx, &"Master")
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus_idx, capture, 0)

	var probe_parent := Node2D.new()
	probe_parent.name = "SpatialSurfAttenuationProbe"
	shore.add_child(probe_parent)

	var listener := AudioListener2D.new()
	listener.position = Vector2(ForgottenShoreSession.SHIPWRECK_X + 20.0, 0.0)
	probe_parent.add_child(listener)
	listener.make_current()

	var probe_emitter := AudioStreamPlayer2D.new()
	var surf_stream: AudioStream = load(ForgottenShoreSession.SURF_AMBIENT_STREAM_PATH) as AudioStream
	if surf_stream is AudioStreamOggVorbis:
		(surf_stream as AudioStreamOggVorbis).loop = true
	probe_emitter.stream = surf_stream
	probe_emitter.bus = bus_name
	probe_emitter.position = Vector2(ForgottenShoreSession.SHIPWRECK_X, 0.0)
	probe_emitter.max_distance = ForgottenShoreSession.SURF_AMBIENT_MAX_DISTANCE
	probe_emitter.attenuation = ForgottenShoreSession.SURF_AMBIENT_ATTENUATION
	probe_parent.add_child(probe_emitter)
	probe_emitter.play()

	var near_res: Dictionary = await _measure_capture_rms(capture, 0.25)
	if int(near_res["frames"]) > 0 and float(near_res["rms"]) > 0.0:
		_attenuation_mode = "measured_audio_capture"
		var rms_near: float = float(near_res["rms"])
		listener.position = Vector2(ForgottenShoreSession.SHIPWRECK_X + 600.0, 0.0)
		await create_timer(0.15).timeout
		var far_res: Dictionary = await _measure_capture_rms(capture, 0.25)
		var rms_far: float = float(far_res["rms"])

		listener.position = Vector2(0.0, 0.0)
		await create_timer(0.15).timeout
		var camp_res: Dictionary = await _measure_capture_rms(capture, 0.25)
		var rms_camp: float = float(camp_res["rms"])

		print("INFO: Live AudioEffectCapture RMS near=%.5f far=%.5f camp=%.5f" % [rms_near, rms_far, rms_camp])
		_check(rms_near > rms_far * 1.25, "Measured spatial surf RMS near Shipwreck exceeds far distance (%.5f > %.5f)" % [rms_near, rms_far])
		_check(rms_camp < 0.001, "Measured spatial surf RMS at central camp (beyond max_distance) is silent/inaudible (%.5f)" % rms_camp)
	else:
		_attenuation_mode = "configuration_verified_headless_dummy"
		print("INFO: Headless audio driver produced 0 capture frames; verifying spatial attenuation configuration and listener geometry deterministically (manual desktop listening still required).")
		var anchor: Node2D = shore.get_node_or_null("WorldObjects/ShipwreckAnchor") as Node2D
		var town: Node2D = shore.get_node_or_null("WorldObjects/TownCenterAnchor") as Node2D
		var emitter: AudioStreamPlayer2D = shore.get_spatial_surf_player()
		var near_dist: float = probe_emitter.global_position.distance_to(listener.global_position)
		listener.position = Vector2(ForgottenShoreSession.SHIPWRECK_X + 600.0, 0.0)
		var far_dist: float = probe_emitter.global_position.distance_to(listener.global_position)
		var camp_dist: float = anchor.global_position.distance_to(town.global_position) if (anchor != null and town != null) else 0.0
		_check(near_dist < far_dist and far_dist < emitter.max_distance, "Listener near (%.1f) < far (%.1f) < max_distance (%.1f)" % [near_dist, far_dist, emitter.max_distance])
		_check(camp_dist > emitter.max_distance, "Central camp distance (%.1f) exceeds spatial surf max_distance (%.1f)" % [camp_dist, emitter.max_distance])
		_check(emitter.attenuation > 0.0 and emitter.max_distance > 0.0, "Native AudioStreamPlayer2D attenuation (%.2f) and max_distance (%.1f) are positive and finite" % [emitter.attenuation, emitter.max_distance])

	# Clean up temporary probe listener, emitter, and bus
	listener.clear_current()
	probe_emitter.stop()
	probe_emitter.stream = null
	probe_parent.queue_free()
	await process_frame
	var rm_idx: int = AudioServer.get_bus_index(bus_name)
	if rm_idx >= 0:
		AudioServer.remove_bus(rm_idx)
	_check(AudioServer.get_bus_index(bus_name) < 0, "Temporary spatial capture bus cleaned up")


func _run() -> void:
	_real_save_snap = _snapshot_file(SaveManager.DEFAULT_SAVE_PATH)
	_real_profile_snap = _snapshot_file(REAL_PROFILE_PATH)
	_cleanup_fixtures()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))

	_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager.SCHEMA_VERSION remains 2")

	var director: Node = root.get_node_or_null("AudioManager")
	if not _check(director != null, "AudioManager autoload present"):
		_finish()
		return

	# A. Audio routing checks
	var main_node: Node = await _wait_for_scene(MAIN_SCENE)
	_check(main_node != null, "Main.tscn loaded")
	_check(_has_playing_track(director.music, "res://assets/audio/music_menu.ogg"), "Main Menu selects global music_menu")
	_check(_count_surf_emitters(root) == 0, "Main Menu has zero spatial surf emitters")

	# Verify existing global day, sunset, and night beds remain intact
	director.select("day")
	_check(_has_playing_track(director.music, "res://assets/audio/music_day.ogg") and _has_playing_track(director.environment, "res://assets/audio/ambient_forest.ogg"), "Day selects music_day + global ambient_forest")
	director.select("sunset")
	_check(_has_playing_track(director.music, "res://assets/audio/music_sunset.ogg") and _has_playing_track(director.environment, "res://assets/audio/ambient_forest.ogg"), "Sunset selects music_sunset + global ambient_forest")
	director.select("night")
	_check(_has_playing_track(director.music, "res://assets/audio/music_night.ogg") and _has_playing_track(director.environment, "res://assets/audio/ambient_crickets.ogg"), "Night selects music_night + global ambient_crickets")

	# Enter fresh ForgottenShore from night -> music_shore plays globally, global surf NOT started, prior crickets bed fades out
	var shore_node: Node = await _wait_for_scene(FORGOTTEN_SHORE_SCENE)
	var shore: ForgottenShoreSession = shore_node as ForgottenShoreSession
	if not _check(shore != null and shore.is_session_initialized(), "Fresh ForgottenShoreSession initialized"):
		_finish()
		return

	_check(_has_playing_track(director.music, "res://assets/audio/music_shore.ogg"), "Forgotten Shore selects global music_shore")
	_check(not _has_playing_track(director.environment, ForgottenShoreSession.SURF_AMBIENT_STREAM_PATH), "Global AudioDirector.environment does NOT play ambient_surf")

	# Allow 2.0s crossfade from night crickets to finish cleanly
	await create_timer(2.3).timeout
	var active_global_envs: int = 0
	for p in director.environment:
		if (p as AudioStreamPlayer).playing:
			active_global_envs += 1
	_check(active_global_envs == 0, "Previously active global environment bed faded out and stopped after entering Shore")
	_check(_has_playing_track(director.music, "res://assets/audio/music_shore.ogg"), "Global music_shore remains playing after environment fadeout")

	# B. Spatial emitter configuration
	_check(_count_surf_emitters(shore) == 1, "Fresh ForgottenShore has exactly one spatial surf emitter")
	var emitter: AudioStreamPlayer2D = shore.get_spatial_surf_player()
	var anchor: Node2D = shore.get_node_or_null("WorldObjects/ShipwreckAnchor") as Node2D
	var town: Node2D = shore.get_node_or_null("WorldObjects/TownCenterAnchor") as Node2D
	var player_node: Node2D = shore.get_node_or_null("Player") as Node2D
	var cam: Camera2D = player_node.get_node_or_null("Camera2D") as Camera2D if player_node != null else null

	_check(emitter != null and emitter is AudioStreamPlayer2D, "Spatial surf emitter is an AudioStreamPlayer2D")
	_check(emitter.get_parent() == anchor, "Spatial surf emitter is attached to WorldObjects/ShipwreckAnchor")
	_check(emitter.stream != null and emitter.stream.resource_path == ForgottenShoreSession.SURF_AMBIENT_STREAM_PATH, "Spatial surf emitter uses ambient_surf.ogg")
	_check(emitter.stream is AudioStreamOggVorbis and (emitter.stream as AudioStreamOggVorbis).loop, "Spatial surf stream is looping AudioStreamOggVorbis")
	_check(emitter.bus == &"Ambient", "Spatial surf emitter routes to Ambient bus")
	_check(emitter.playing, "Spatial surf emitter is playing while ForgottenShore is active")
	_check(emitter.global_position.is_equal_approx(anchor.global_position) and is_equal_approx(emitter.global_position.x, ForgottenShoreSession.SHIPWRECK_X), "Spatial surf emitter world position matches ShipwreckAnchor (-1350, 0)")
	_check(is_equal_approx(emitter.max_distance, ForgottenShoreSession.SURF_AMBIENT_MAX_DISTANCE) and emitter.max_distance > 0.0, "Spatial surf max_distance matches named constant (800.0)")
	_check(is_equal_approx(emitter.attenuation, ForgottenShoreSession.SURF_AMBIENT_ATTENUATION) and emitter.attenuation > 0.0, "Spatial surf attenuation matches named constant (1.5)")
	_check(cam != null and cam.global_position.distance_to(emitter.global_position) > emitter.max_distance, "Initial Camera2D listener at central camp is outside spatial surf max_distance")
	_check(town != null and town.global_position.distance_to(anchor.global_position) > emitter.max_distance, "TownCenterAnchor is outside spatial surf audible radius")

	# Verify Ambient volume/mute control affects the Ambient bus
	director.set_level("Ambient", 0.0)
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambient")), "Ambient volume 0 mutes Ambient bus used by spatial surf")
	director.set_level("Ambient", 1.0)
	_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambient")), "Ambient volume 1 unmutes Ambient bus")

	# C. Distance attenuation regression
	await _test_distance_attenuation(shore)

	# D. Lifecycle regression
	# 1. Re-initializing emitter does not create duplicates
	_check(shore._setup_spatial_surf_ambience(), "Re-initializing spatial surf succeeds cleanly")
	_check(_count_surf_emitters(shore) == 1, "Re-initializing spatial surf leaves exactly one emitter (no duplicates)")
	emitter = shore.get_spatial_surf_player()

	# 2. Pause and resume (allow one physics + process frame for AudioStreamPlayer2D playback start)
	await physics_frame
	await process_frame
	paused = true
	await process_frame
	_check(emitter.stream_paused, "Spatial surf emitter pauses when SceneTree is paused")
	paused = false
	await process_frame
	_check(not emitter.stream_paused and emitter.playing, "Spatial surf emitter resumes cleanly after unpause")

	# 3. Missing anchor / missing stream fail-safe
	_check(not shore._setup_spatial_surf_ambience(anchor, "res://assets/audio/nonexistent_surf.ogg"), "Invalid stream path fails safely without crashing")
	_check(shore.get_spatial_surf_player() == null and _count_surf_emitters(shore) == 0, "Failed setup leaves zero dangling spatial surf emitters")
	_check(shore._setup_spatial_surf_ambience(), "Valid setup recovers cleanly after fail-safe rejection")
	emitter = shore.get_spatial_surf_player()

	# Save isolated fixture for Continue restoration check
	_check(shore.save_game_state(SAVE_FIXTURE), "Isolated Continue save fixture written")
	var old_emitter: AudioStreamPlayer2D = emitter

	# 4. Return to Main Menu stops and tears down spatial surf emitter
	var menu_again: Node = await _wait_for_scene(MAIN_SCENE)
	_check(menu_again != null, "Returned to Main.tscn cleanly")
	_check(not is_instance_valid(old_emitter) or not old_emitter.playing, "Previous spatial surf emitter stopped/freed on return to Main Menu")
	_check(_count_surf_emitters(root) == 0, "Zero spatial surf emitters remain after returning to Main Menu")
	_check(_has_playing_track(director.music, "res://assets/audio/music_menu.ogg"), "Main Menu music restored on return")

	# 5. Continue restoration recreates exactly one valid spatial surf emitter
	Engine.set_meta("crownfall_menu_save_path", SAVE_FIXTURE)
	Engine.set_meta("crownfall_load_on_start", true)
	var restored_node: Node = await _wait_for_scene(FORGOTTEN_SHORE_SCENE)
	var restored_shore: ForgottenShoreSession = restored_node as ForgottenShoreSession
	_check(restored_shore != null and restored_shore.was_loaded_from_save_on_start(), "Continue restoration loaded ForgottenShoreSession from isolated save")
	_check(_count_surf_emitters(restored_shore) == 1, "Continue restoration creates exactly one spatial surf emitter")
	var restored_emitter: AudioStreamPlayer2D = restored_shore.get_spatial_surf_player()
	_check(restored_emitter != null and restored_emitter.playing and restored_emitter.bus == &"Ambient", "Restored spatial surf emitter is active on Ambient bus")
	_check(_has_playing_track(director.music, "res://assets/audio/music_shore.ogg"), "Global music_shore active after Continue restoration")
	_check(not _has_playing_track(director.environment, ForgottenShoreSession.SURF_AMBIENT_STREAM_PATH), "Global environment bed remains free of ambient_surf after Continue")

	# Final teardown back to Main Menu
	await _wait_for_scene(MAIN_SCENE)
	_check(_count_surf_emitters(root) == 0, "Final return to Main Menu leaves zero spatial surf emitters")
	director.stop_all()
	if current_scene != null and is_instance_valid(current_scene):
		current_scene.queue_free()
	await create_timer(0.25).timeout
	_finish()


func _finish() -> void:
	paused = false
	_cleanup_fixtures()
	_verify_file_unchanged(SaveManager.DEFAULT_SAVE_PATH, _real_save_snap, "Real user://save_slot_0.json remains byte-exact untouched")
	_verify_file_unchanged(REAL_PROFILE_PATH, _real_profile_snap, "Real user://player_profile.json remains byte-exact untouched")
	print("INFO: Attenuation verification mode = %s" % _attenuation_mode)
	if _failures == 0:
		print("PASS: All %d N620 Spatial Surf Ambience checks completed with 0 failures." % _checks)
		quit(0)
	else:
		printerr("FAIL: N620 Spatial Surf Ambience finished with %d failures out of %d checks." % [_failures, _checks])
		quit(1)
