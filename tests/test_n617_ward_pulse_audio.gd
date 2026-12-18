extends SceneTree

## N6.17 Ward Pulse Audio Feedback regression suite.

const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n617_test"
const TEST_SAVE: String = "user://n617_test/save.json"
const MAX_WAIT_FRAMES: int = 600

var _checks: int = 0
var _failures: int = 0
var _stage: int = 0
var _wait_frames: int = 0
var _base_payload: Dictionary = {}


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("TEST FAILURE: [test_n617_ward_pulse_audio] " + msg)
		_cleanup()
		quit(1)
		return false
	print("PASS: " + msg)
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
	_check(token > 0, "Authorized Eldergrove test handoff")
	var err: Error = change_scene_to_file(ELDERGROVE_SCENE)
	_check(err == OK, "Loaded EldergroveForest.tscn for Ward Pulse audio test")


func _process(_delta: float) -> bool:
	_wait_frames += 1
	if _wait_frames > MAX_WAIT_FRAMES:
		_check(false, "Timed out at stage %d" % _stage)
		return true

	if _stage == 0:
		_stage = 1
		_wait_frames = 0
		var err: Error = change_scene_to_file(FORGOTTEN_SHORE_SCENE)
		_check(err == OK, "Loaded ForgottenShore.tscn to capture a valid schema v2 payload")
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
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		var fx: ShoreFX = eg.get_combat_fx()
		_check(fx != null and fx.has_valid_sfx_player(), "Eldergrove uses the existing ShoreFX + SFXPlayer")
		_check(FileAccess.file_exists("res://assets/audio/sfx_ward_pulse.wav"), "Ward Pulse audio asset exists")

		# Rejected activation before a night encounter must stay silent.
		fx.reset_sfx_telemetry()
		var inactive: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X)
		_check(not bool(inactive.get("ok", false)), "Ward Pulse is rejected when no encounter is active")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_WARD_PULSE) == 0, "Rejected inactive Ward Pulse produces no audio")

		_check(bool(eg.try_build_first_camp(EldergroveForestArrival.CAMP_SITE_X).get("ok", false)), "Built First Camp for Ward Pulse audio test")
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + EldergroveNightSurvival.ENCOUNTER_START_OFFSET_SEC)
		eg._update_night_survival(0.1)
		_check(eg.night_survival.is_encounter_active(), "Night encounter is active before Ward Pulse test")

		# Out-of-range and insufficient-resource rejections must not play the cue.
		fx.reset_sfx_telemetry()
		var out_of_range: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X + EldergroveForestArrival.CAMP_DEFENSE_RANGE + 1.0)
		_check(not bool(out_of_range.get("ok", false)), "Out-of-range Ward Pulse activation is rejected")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_WARD_PULSE) == 0, "Out-of-range rejection produces no Ward Pulse audio")
		eg.ledger.try_spend({"wood": 8})
		var no_wood: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X)
		_check(not bool(no_wood.get("ok", false)) and bool(no_wood.get("insufficient_resources", false)), "Ward Pulse is rejected without its required Wood")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_WARD_PULSE) == 0, "Insufficient-resource rejection produces no Ward Pulse audio")
		eg.ledger.add_resource(&"wood", 8)

		# Only camp_defense_activated (emitted after the successful transaction) may play the cue.
		fx.reset_sfx_telemetry()
		var wood_before: int = eg.ledger.get_balance(&"wood")
		var activated: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X)
		_check(bool(activated.get("ok", false)), "Ward Pulse activation succeeds during an active encounter")
		_check(eg.ledger.get_balance(&"wood") == wood_before - 1, "Ward Pulse keeps its existing 1 Wood cost")
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_WARD_PULSE and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_WARD_PULSE) == 1, "Successful Ward Pulse triggers its audio cue exactly once")
		_check(eg.night_survival.is_defense_on_cooldown(), "Ward Pulse retains its existing cooldown behavior")
		var cooldown_reject: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X)
		_check(not bool(cooldown_reject.get("ok", false)) and bool(cooldown_reject.get("on_cooldown", false)), "Immediate repeat Ward Pulse is rejected by the existing cooldown")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_WARD_PULSE) == 1, "Cooldown rejection does not replay Ward Pulse audio")

		_check(eg.return_to_main_menu(), "Returned to Main Menu and detached Eldergrove audio cleanly")
		_cleanup()
		print("PASS: All %d N617 Ward Pulse Audio checks" % _checks)
		quit(0)
		return true

	return false
