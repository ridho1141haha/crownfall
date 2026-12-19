extends SceneTree

## N6.19 Dynamic Eldergrove Ambient Soundscape integration & regression suite.

const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n619_test"
const TEST_SAVE_DAYLIGHT: String = "user://n619_test/save_daylight.json"
const TEST_SAVE_SUNSET: String = "user://n619_test/save_sunset.json"
const TEST_SAVE_NIGHT: String = "user://n619_test/save_night.json"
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
		printerr("TEST FAILURE: [test_n619_dynamic_eldergrove_ambient] " + message)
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
	for save_path: String in [TEST_SAVE_DAYLIGHT, TEST_SAVE_SUNSET, TEST_SAVE_NIGHT]:
		_rm(save_path)
		for suffix: String in [".tmp", ".old", ".bak", ".bak.tmp"]:
			_rm(save_path + suffix)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_cleanup()


func _authorize_and_enter_eldergrove(phase_id: String = "daylight", save_path: String = TEST_SAVE_DAYLIGHT) -> void:
	var payload: Dictionary = _base_payload.duplicate(true)
	payload["day_count"] = 1
	payload["world_time"] = 5.0
	payload["world_phase"] = phase_id
	payload["resources"] = {"gold": 8, "wood": 12, "stone": 12}
	var progression := ProgressionState.new()
	progression.record_fact(ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY)
	var era_mgr := EraProgressionManager.new()
	Engine.set_meta("crownfall_menu_save_path", save_path)
	Engine.set_meta("crownfall_load_on_start", false)
	EldergroveHandoffBridge.reset_for_tests()
	var token: int = EldergroveHandoffBridge.authorize_departure(ELDERGROVE_SCENE, {
		"progression": progression,
		"era_mgr": era_mgr,
		"save_path": save_path,
		"base_save_payload": payload,
	})
	_check(token > 0, "Authorized Eldergrove dynamic ambient handoff (%s)" % phase_id)
	_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Loaded EldergroveForest.tscn (%s)" % phase_id)


func _params_match_profile(params: Dictionary, profile: Dictionary, tol: float = 0.0002) -> bool:
	for k: String in profile.keys():
		if not params.has(k):
			return false
		var v: float = float(params[k])
		var expected: float = float(profile[k])
		if is_nan(v) or is_inf(v) or absf(v - expected) > tol:
			return false
	return true


func _params_all_finite(params: Dictionary) -> bool:
	for k: String in params.keys():
		var v: float = float(params[k])
		if is_nan(v) or is_inf(v):
			return false
	return true


func _start_continue_from_main(save_path: String) -> void:
	var main_node: Node = current_scene
	main_node.call("set_route_transition", Callable())
	Engine.set_meta("crownfall_menu_save_path", save_path)
	main_node.set("_route_started", false)
	main_node.call("_on_continue_button_pressed")


func _process(_delta: float) -> bool:
	_wait_frames += 1
	if _failed:
		_cleanup()
		quit(1)
		return true
	if _wait_frames > MAX_WAIT_FRAMES:
		_check(false, "Timed out at stage %d" % _stage)
		return true

	# Stage 0: Verify static phase profiles and load ForgottenShore for schema v2 base payload
	if _stage == 0:
		var day_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.DAYLIGHT)
		var sun_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.SUNSET)
		var night_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.NIGHT)
		_check(not day_prof.is_empty() and not sun_prof.is_empty() and not night_prof.is_empty(), "Daylight, Sunset, and Night ambient profiles are defined")
		_check(EldergroveAmbientPlayer.get_profile_for_phase(-1).is_empty() and EldergroveAmbientPlayer.get_profile_for_phase(999).is_empty(), "Invalid phases safely return empty profile dictionaries")
		_check(float(sun_prof["wind_gain"]) > float(day_prof["wind_gain"]), "Sunset profile has slightly stronger wind presence than Daylight")
		_check(float(sun_prof["master_gain"]) <= float(day_prof["master_gain"]) and float(sun_prof["high_gain"]) < float(day_prof["high_gain"]), "Sunset profile is more subdued rather than uniformly louder")
		_check(float(night_prof["low_freq"]) < float(sun_prof["low_freq"]) and float(sun_prof["low_freq"]) < float(day_prof["low_freq"]), "Low drone frequency deepens progressively Daylight -> Sunset -> Night")
		_check(float(night_prof["low_gain"]) > float(sun_prof["low_gain"]) and float(sun_prof["low_gain"]) > float(day_prof["low_gain"]), "Low drone presence deepens toward Night")
		_check(float(night_prof["wind_smoothing"]) < float(sun_prof["wind_smoothing"]) and float(sun_prof["wind_smoothing"]) < float(day_prof["wind_smoothing"]), "Wind filter darkens progressively toward Night")
		_check(float(night_prof["wind_gain"]) < float(sun_prof["wind_gain"]) and float(night_prof["master_gain"]) <= float(day_prof["master_gain"]), "Night wind and master level remain subdued and restrained")
		_stage = 1
		_wait_frames = 0
		_check(change_scene_to_file(FORGOTTEN_SHORE_SCENE) == OK, "Loaded ForgottenShore.tscn to capture schema v2 payload")
		return false

	# Stage 1: Capture baseline schema v2 payload and enter Eldergrove in Daylight
	if _stage == 1:
		if current_scene == null or current_scene.name != "ForgottenShore":
			return false
		_base_payload = current_scene.call("build_save_payload") as Dictionary
		_check(int(_base_payload.get("schema_version", 0)) == 2 and SaveManager.SCHEMA_VERSION == 2, "SaveManager schema version is strictly v2")
		_authorize_and_enter_eldergrove("daylight", TEST_SAVE_DAYLIGHT)
		_stage = 2
		_wait_frames = 0
		return false

	# Stage 2: Verify initial Daylight profile, smooth event-driven transitions, invalid input, lifecycle, and save Daylight/Sunset/Night files
	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg := current_scene as EldergroveForestArrival
		var tm: TimeManager = eg.time_manager
		var amb: EldergroveAmbientPlayer = eg.get_node_or_null("AmbientPlayer") as EldergroveAmbientPlayer
		_ambient_ref = amb
		_check(tm != null and amb != null, "Eldergrove owns TimeManager and dedicated AmbientPlayer")
		_check(amb.is_ambient_ready() and amb.is_ambient_buffer_active(), "AmbientPlayer starts continuous AudioStreamGenerator cleanly")
		_check(eg.sfx_player != amb and eg.get_combat_fx() != null and eg.get_combat_fx().has_valid_sfx_player(), "AmbientPlayer remains separate from combat SFXPlayer")

		var day_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.DAYLIGHT)
		var sun_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.SUNSET)
		var night_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.NIGHT)

		# Initial Daylight state
		_check(tm.current_phase == TimeManager.Phase.DAYLIGHT, "Initial Eldergrove phase is Daylight")
		_check(amb.get_target_phase() == TimeManager.Phase.DAYLIGHT and not amb.is_transitioning(), "Initial ambient target and current profile start synchronized to Daylight")
		_check(_params_match_profile(amb.get_current_parameters(), day_prof), "Initial current ambient parameters match Daylight profile")

		# Save Daylight snapshot (schema v2)
		_check(eg.save_game_state(TEST_SAVE_DAYLIGHT), "Saved Eldergrove Daylight state under schema v2")

		# Unknown/invalid phase safety
		var prev_params: Dictionary = amb.get_current_parameters()
		_check(not amb.set_ambient_phase(-1) and not amb.set_ambient_phase(42), "Invalid phase inputs return false safely")
		_check(amb.get_target_phase() == TimeManager.Phase.DAYLIGHT and _params_match_profile(amb.get_current_parameters(), prev_params), "Invalid phase inputs leave target and current parameters intact")

		# Event-driven transition: Daylight -> Sunset via TimeManager
		var initial_stream: AudioStream = amb.stream
		var initial_play_starts: int = amb.get_play_start_count()
		tm.advance_time(tm.get_current_phase_duration() - tm.phase_elapsed + 1.0)
		_check(tm.current_phase == TimeManager.Phase.SUNSET, "TimeManager transitioned to Sunset")
		_check(amb.get_target_phase() == TimeManager.Phase.SUNSET, "TimeManager sunset_started updated ambient target phase to Sunset")
		_check(_params_match_profile(amb.get_target_parameters(), sun_prof), "Ambient target parameters match Sunset profile")
		_check(amb.is_transitioning(), "Phase transition begins smoothly rather than jumping abruptly")
		_check(amb.get_play_start_count() == initial_play_starts and amb.stream == initial_stream and amb.is_ambient_ready(), "Sunset transition does not restart playback or replace stream")

		# Step transition partially and verify monotonic smooth progression
		var before_step: Dictionary = amb.get_current_parameters()
		amb.advance_transition(0.35)
		var mid_step: Dictionary = amb.get_current_parameters()
		_check(float(mid_step["low_freq"]) < float(before_step["low_freq"]) and float(mid_step["low_freq"]) > float(sun_prof["low_freq"]), "Low drone frequency interpolates smoothly toward Sunset target")
		_check(float(mid_step["wind_gain"]) > float(before_step["wind_gain"]) and float(mid_step["wind_gain"]) < float(sun_prof["wind_gain"]), "Wind gain interpolates smoothly toward Sunset target")
		_check(amb.is_transitioning(), "Mid-transition state remains active before convergence")

		# Save Sunset snapshot (schema v2)
		_check(eg.save_game_state(TEST_SAVE_SUNSET), "Saved Eldergrove Sunset state under schema v2")

		# Repeated/interrupted transition before Sunset completes: Sunset -> Night
		tm.advance_time(tm.get_current_phase_duration() - tm.phase_elapsed + 1.0)
		_check(tm.current_phase == TimeManager.Phase.NIGHT, "TimeManager transitioned to Night while Sunset fade was mid-flight")
		_check(amb.get_target_phase() == TimeManager.Phase.NIGHT and _params_match_profile(amb.get_target_parameters(), night_prof), "Interrupted transition updates target cleanly to Night")
		amb.advance_transition(0.4)
		var mid_night: Dictionary = amb.get_current_parameters()
		_check(_params_all_finite(mid_night) and float(mid_night["low_freq"]) < float(mid_step["low_freq"]) and float(mid_night["low_freq"]) > float(night_prof["low_freq"]), "Interrupted transition smoothly redirects toward Night without corruption")
		for _i: int in range(30):
			amb.advance_transition(0.5)
		_check(not amb.is_transitioning() and _params_match_profile(amb.get_current_parameters(), night_prof), "Smooth transition converges cleanly onto Night profile")
		_check(amb.get_play_start_count() == initial_play_starts and amb.stream == initial_stream and amb.is_ambient_ready(), "Interrupted Daylight->Sunset->Night transitions never restart playback")

		# Save Night snapshot (schema v2)
		_check(eg.save_game_state(TEST_SAVE_NIGHT), "Saved Eldergrove Night state under schema v2")

		# Event-driven transition: Night -> Daylight via Sunrise
		tm.advance_time(tm.get_current_phase_duration() - tm.phase_elapsed + 1.0)
		_check(tm.current_phase == TimeManager.Phase.DAYLIGHT and amb.get_target_phase() == TimeManager.Phase.DAYLIGHT, "Sunrise transitions ambient target back to Daylight")
		_check(amb.is_transitioning(), "Night -> Daylight transition starts smoothly")
		for _i: int in range(30):
			amb.advance_transition(0.5)
		_check(not amb.is_transitioning() and _params_match_profile(amb.get_current_parameters(), day_prof), "Night -> Daylight transition converges cleanly onto Daylight profile")
		_check(amb.get_play_start_count() == initial_play_starts, "Full Daylight->Sunset->Night->Daylight cycle keeps continuous playback without restarts")

		# Combat SFX isolation + Pause/Resume safety
		eg.get_combat_fx().reset_sfx_telemetry()
		_check(eg.player.try_dodge(1.0) and eg.get_combat_fx().get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_DODGE, "Combat SFX triggers cleanly without interfering with dynamic ambient")
		_check(amb.is_ambient_ready() and amb.get_play_start_count() == initial_play_starts, "Ambient playback stays uninterrupted when combat SFX plays")
		paused = true
		_check(amb.stream_paused, "Dynamic ambient pauses with SceneTree")
		paused = false
		_check(not amb.stream_paused, "Dynamic ambient resumes when SceneTree unpauses")

		# Verify schema v2 compatibility of saved Night payload
		var sm := SaveManager.new()
		var loaded_night: Dictionary = sm.load_state(TEST_SAVE_NIGHT)
		var night_data: Dictionary = loaded_night.get("data", {}) as Dictionary
		_check(bool(loaded_night.get("ok", false)) and int(night_data.get("schema_version", 0)) == 2 and String(night_data.get("world_phase", "")) == "night", "Saved Night payload validates under SaveManager schema v2 with world_phase=night")

		# Return to Main Menu -> verify teardown, then Continue Night save
		_check(eg.return_to_main_menu(), "Returned to Main Menu to verify teardown and Continue restoration")
		_stage = 3
		_wait_frames = 0
		return false

	# Stage 3: Verify teardown, then Continue Night save
	if _stage == 3:
		if current_scene == null or current_scene.name != "Main":
			return false
		if _ambient_ref != null and is_instance_valid(_ambient_ref) and _ambient_ref.is_ambient_ready():
			return false
		_check(_ambient_ref == null or not is_instance_valid(_ambient_ref) or (not _ambient_ref.is_ambient_ready() and _ambient_ref.stream == null), "Teardown stops dynamic ambient generator and clears stream")
		_start_continue_from_main(TEST_SAVE_NIGHT)
		_stage = 4
		_wait_frames = 0
		return false

	# Stage 4: Verify silent Night Continue restoration -> Night ambient immediately, then return to Main for Sunset Continue
	if _stage == 4:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg_night := current_scene as EldergroveForestArrival
		var amb_night: EldergroveAmbientPlayer = eg_night.get_node_or_null("AmbientPlayer") as EldergroveAmbientPlayer
		var night_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.NIGHT)
		_check(eg_night.is_restored_from_continue(), "Continue restored saved Night Eldergrove scene")
		_check(eg_night.time_manager.current_phase == TimeManager.Phase.NIGHT, "Silent save restore set TimeManager phase to Night")
		_check(amb_night != null and amb_night.is_ambient_ready() and amb_night.get_target_phase() == TimeManager.Phase.NIGHT, "Silent Night Continue synchronizes AmbientPlayer target to Night")
		_check(not amb_night.is_transitioning() and _params_match_profile(amb_night.get_current_parameters(), night_prof), "Silent Night Continue starts directly in Night profile without unintended Daylight fade")
		_check(eg_night.return_to_main_menu(), "Returned to Main Menu before Sunset Continue check")
		_stage = 5
		_wait_frames = 0
		return false

	# Stage 5: Continue Sunset save from Main Menu
	if _stage == 5:
		if current_scene == null or current_scene.name != "Main":
			return false
		_start_continue_from_main(TEST_SAVE_SUNSET)
		_stage = 6
		_wait_frames = 0
		return false

	# Stage 6: Verify silent Sunset Continue restoration -> Sunset ambient immediately, then return to Main for Daylight Continue
	if _stage == 6:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg_sun := current_scene as EldergroveForestArrival
		var amb_sun: EldergroveAmbientPlayer = eg_sun.get_node_or_null("AmbientPlayer") as EldergroveAmbientPlayer
		var sun_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.SUNSET)
		_check(eg_sun.is_restored_from_continue(), "Continue restored saved Sunset Eldergrove scene")
		_check(eg_sun.time_manager.current_phase == TimeManager.Phase.SUNSET, "Silent save restore set TimeManager phase to Sunset")
		_check(amb_sun != null and amb_sun.is_ambient_ready() and amb_sun.get_target_phase() == TimeManager.Phase.SUNSET, "Silent Sunset Continue synchronizes AmbientPlayer target to Sunset")
		_check(not amb_sun.is_transitioning() and _params_match_profile(amb_sun.get_current_parameters(), sun_prof), "Silent Sunset Continue starts directly in Sunset profile without unintended Daylight fade")
		_check(eg_sun.return_to_main_menu(), "Returned to Main Menu before Daylight Continue check")
		_stage = 7
		_wait_frames = 0
		return false

	# Stage 7: Continue Daylight save from Main Menu
	if _stage == 7:
		if current_scene == null or current_scene.name != "Main":
			return false
		_start_continue_from_main(TEST_SAVE_DAYLIGHT)
		_stage = 8
		_wait_frames = 0
		return false

	# Stage 8: Verify silent Daylight Continue restoration & schema v2 invariance
	if _stage == 8:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg_day := current_scene as EldergroveForestArrival
		var amb_day: EldergroveAmbientPlayer = eg_day.get_node_or_null("AmbientPlayer") as EldergroveAmbientPlayer
		var day_prof: Dictionary = EldergroveAmbientPlayer.get_profile_for_phase(TimeManager.Phase.DAYLIGHT)
		_check(eg_day.is_restored_from_continue(), "Continue restored saved Daylight Eldergrove scene")
		_check(eg_day.time_manager.current_phase == TimeManager.Phase.DAYLIGHT, "Silent save restore set TimeManager phase to Daylight")
		_check(amb_day != null and amb_day.is_ambient_ready() and amb_day.get_target_phase() == TimeManager.Phase.DAYLIGHT, "Silent Daylight Continue synchronizes AmbientPlayer target to Daylight")
		_check(not amb_day.is_transitioning() and _params_match_profile(amb_day.get_current_parameters(), day_prof), "Silent Daylight Continue starts directly in Daylight profile")
		_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager schema version remains v2 after all N6.19 checks")

		_cleanup()
		print("PASS: All %d N619 Dynamic Eldergrove Ambient checks completed with 0 failures." % _checks)
		quit(0)
		return true

	return false
