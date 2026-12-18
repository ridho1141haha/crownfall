extends SceneTree

## N6.18 Eldergrove ambient soundscape lifecycle regression suite.

const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n618_test"
const TEST_SAVE: String = "user://n618_test/save.json"
const MAX_WAIT_FRAMES: int = 600

var _stage: int = 0
var _wait_frames: int = 0
var _base_payload: Dictionary = {}
var _ambient_ref: EldergroveAmbientPlayer = null
var _checks: int = 0
var _failed: bool = false


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		printerr("TEST FAILURE: [test_n618_eldergrove_ambient] " + message)
		_failed = true
		return false
	print("PASS: " + message)
	return true


func _rm(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _cleanup() -> void:
	paused = false
	EldergroveHandoffBridge.reset_for_tests()
	for meta_key: String in ["crownfall_menu_save_path", "crownfall_profile_path", "crownfall_load_on_start"]:
		if Engine.has_meta(meta_key):
			Engine.remove_meta(meta_key)
	_rm(TEST_SAVE)
	for suffix: String in [".tmp", ".old", ".bak", ".bak.tmp"]:
		_rm(TEST_SAVE + suffix)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_cleanup()


func _authorize_and_enter_eldergrove() -> void:
	var payload: Dictionary = _base_payload.duplicate(true)
	payload["day_count"] = 1
	payload["world_time"] = 5.0
	payload["world_phase"] = "daylight"
	payload["resources"] = {"gold": 8, "wood": 12, "stone": 12}
	var progression := ProgressionState.new()
	progression.record_fact(ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY)
	var era_mgr := EraProgressionManager.new()
	Engine.set_meta("crownfall_menu_save_path", TEST_SAVE)
	Engine.set_meta("crownfall_load_on_start", false)
	EldergroveHandoffBridge.reset_for_tests()
	var token: int = EldergroveHandoffBridge.authorize_departure(ELDERGROVE_SCENE, {
		"progression": progression,
		"era_mgr": era_mgr,
		"save_path": TEST_SAVE,
		"base_save_payload": payload,
	})
	_check(token > 0, "Authorized Eldergrove ambient test handoff")
	_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Loaded Eldergrove scene for ambient test")


func _process(_delta: float) -> bool:
	_wait_frames += 1
	if _failed:
		_cleanup()
		quit(1)
		return true
	if _wait_frames > MAX_WAIT_FRAMES:
		_check(false, "Timed out at stage %d" % _stage)
		return true

	if _stage == 0:
		_stage = 1
		_wait_frames = 0
		_check(change_scene_to_file(FORGOTTEN_SHORE_SCENE) == OK, "Loaded Forgotten Shore to capture schema v2 payload")
		return false

	if _stage == 1:
		if current_scene == null or current_scene.name != "ForgottenShore":
			return false
		_base_payload = current_scene.call("build_save_payload") as Dictionary
		_check(int(_base_payload.get("schema_version", 0)) == 2 and SaveManager.SCHEMA_VERSION == 2, "Baseline save payload remains schema v2")
		_authorize_and_enter_eldergrove()
		_stage = 2
		_wait_frames = 0
		return false

	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg := current_scene as EldergroveForestArrival
		_ambient_ref = eg.get_node_or_null("AmbientPlayer") as EldergroveAmbientPlayer
		_check(_ambient_ref != null, "Eldergrove scene owns a dedicated AmbientPlayer")
		_check(_ambient_ref.is_ambient_ready(), "Ambient player starts a continuous AudioStreamGenerator")
		_check(_ambient_ref.is_ambient_buffer_active(), "Ambient generator playback buffer is initialized")
		_check(eg.get_combat_fx() != null and eg.get_combat_fx().has_valid_sfx_player(), "Combat ShoreFX retains its separate SFXPlayer")
		_check(eg.sfx_player != _ambient_ref, "Ambient playback never shares or replaces the combat SFXPlayer")

		paused = true
		_check(_ambient_ref.stream_paused, "Ambient playback pauses with the scene tree")
		paused = false
		_check(not _ambient_ref.stream_paused, "Ambient playback resumes when the scene tree unpauses")

		_check(eg.return_to_main_menu(), "Returned to Main Menu and triggered ambient teardown")
		_stage = 3
		_wait_frames = 0
		return false

	if _stage == 3:
		if current_scene == null or current_scene.name != "Main":
			return false
		# Scene changes assign current_scene before the old scene's queued deletion
		# necessarily finishes. Wait for the ambient node's actual teardown.
		if _ambient_ref != null and is_instance_valid(_ambient_ref) and _ambient_ref.is_ambient_ready():
			return false
		_check(_ambient_ref == null or not is_instance_valid(_ambient_ref) or not _ambient_ref.is_ambient_ready(), "Ambient playback stops after Eldergrove scene teardown")
		if _ambient_ref != null and is_instance_valid(_ambient_ref):
			_check(_ambient_ref.stream == null, "Ambient stream reference is cleared on teardown")
		else:
			_check(true, "Ambient player is freed with the Eldergrove scene")
		_check(SaveManager.SCHEMA_VERSION == 2, "Ambient soundscape leaves SaveManager schema v2 unchanged")
		_cleanup()
		print("PASS: All %d N618 Eldergrove Ambient Soundscape checks" % _checks)
		quit(0)
		return true

	return false
