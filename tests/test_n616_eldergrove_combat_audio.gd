extends SceneTree

## N6.16 Eldergrove Combat Audio Feedback integration & regression suite.

const MAIN_SCENE: String = "res://scenes/main/Main.tscn"
const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n616_test"
const SAVE_AUDIO_TEST: String = "user://n616_test/save_audio_test.json"
const MAX_WAIT_FRAMES: int = 600

var _checks: int = 0
var _failures: int = 0
var _stage: int = 0
var _wait_frames: int = 0
var _base_payload: Dictionary = {}
var _old_fx: ShoreFX = null


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("TEST FAILURE: [test_n616_eldergrove_combat_audio] " + msg)
		_cleanup()
		quit(1)
		return false
	print("PASS: " + msg)
	return true


func _rm(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _cleanup() -> void:
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("dodge")
	paused = false
	EldergroveHandoffBridge.reset_for_tests()
	for meta_key: String in ["crownfall_menu_save_path", "crownfall_profile_path", "crownfall_load_on_start"]:
		if Engine.has_meta(meta_key):
			Engine.remove_meta(meta_key)
	_rm(SAVE_AUDIO_TEST)
	for suffix: String in [".tmp", ".old", ".bak", ".bak.tmp"]:
		_rm(SAVE_AUDIO_TEST + suffix)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_cleanup()


func _step_player(player: PlayerController, total_sec: float, step_dt: float = 0.02) -> void:
	var remaining: float = total_sec
	while remaining > 0.0001:
		var dt: float = minf(step_dt, remaining)
		player._physics_process(dt)
		remaining -= dt


func _authorize_and_enter_eldergrove(day_number: int) -> void:
	var eg_payload: Dictionary = _base_payload.duplicate(true)
	eg_payload["day_count"] = day_number
	eg_payload["world_time"] = 5.0
	eg_payload["world_phase"] = "daylight"
	eg_payload["resources"] = {"gold": 8, "wood": 12, "stone": 12}
	var prog := ProgressionState.new()
	prog.record_fact(ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY)
	var era_mgr := EraProgressionManager.new()
	Engine.set_meta("crownfall_menu_save_path", SAVE_AUDIO_TEST)
	Engine.set_meta("crownfall_load_on_start", false)
	EldergroveHandoffBridge.reset_for_tests()
	var token: int = EldergroveHandoffBridge.authorize_departure(ELDERGROVE_SCENE, {
		"progression": prog,
		"era_mgr": era_mgr,
		"save_path": SAVE_AUDIO_TEST,
		"base_save_payload": eg_payload,
	})
	_check(token > 0, "Authorized Eldergrove handoff token for Day %d" % day_number)
	var err: Error = change_scene_to_file(ELDERGROVE_SCENE)
	_check(err == OK, "Loaded EldergroveForest.tscn for Day %d" % day_number)


func _process(_delta: float) -> bool:
	_wait_frames += 1
	if _wait_frames > MAX_WAIT_FRAMES:
		_check(false, "Timed out at stage %d" % _stage)
		return true

	# Stage 0: Boot ForgottenShore to capture valid schema v2 payload
	if _stage == 0:
		_stage = 1
		_wait_frames = 0
		var err: Error = change_scene_to_file(FORGOTTEN_SHORE_SCENE)
		_check(err == OK, "Loaded ForgottenShore.tscn to capture schema v2 payload")
		return false

	# Stage 1: Capture payload and enter Eldergrove Day 1
	if _stage == 1:
		if current_scene == null or current_scene.name != "ForgottenShore":
			return false
		_base_payload = current_scene.call("build_save_payload") as Dictionary
		_check(int(_base_payload.get("schema_version", 0)) == SaveManager.SCHEMA_VERSION and SaveManager.SCHEMA_VERSION == 2, "SaveManager schema version is strictly v2")
		_authorize_and_enter_eldergrove(1)
		_stage = 2
		_wait_frames = 0
		return false

	# Stage 2: Execute N6.16 Eldergrove combat audio verification suite
	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		var player: PlayerController = eg.player
		var surv: EldergroveNightSurvival = eg.night_survival
		var fx: ShoreFX = eg.get_combat_fx()
		_check(player != null and surv != null and fx != null, "Eldergrove player, survival, and shared ShoreFX audio helper initialized")
		_check(eg.sfx_player != null and eg.sfx_player is AudioStreamPlayer and eg.sfx_player.is_inside_tree(), "EldergroveForest.tscn provides an active SFXPlayer AudioStreamPlayer node")
		_check(fx.has_valid_sfx_player(), "ShoreFX holds a valid in-tree SFXPlayer reference")

		# Verify all 6 combat audio WAV assets exist on disk
		for sfx_id: String in [
			EldergroveForestArrival.COMBAT_SFX_DODGE,
			EldergroveForestArrival.COMBAT_SFX_THREAT_WINDUP,
			EldergroveForestArrival.COMBAT_SFX_THREAT_ATTACK,
			EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT,
			EldergroveForestArrival.COMBAT_SFX_EVADE,
			EldergroveForestArrival.COMBAT_SFX_THREAT_DEFEAT,
		]:
			var wav_path: String = "res://assets/audio/%s.wav" % sfx_id
			_check(FileAccess.file_exists(wav_path), "Combat audio asset exists: %s" % wav_path)

		# 1. Player dodge activation -> sfx_dodge (and rejected dodge does not play)
		fx.reset_sfx_telemetry()
		player.global_position.x = 0.0
		player.facing_direction = 1
		_check(player.try_dodge(1.0), "Player activated dodge for audio check")
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_DODGE and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_DODGE) == 1, "Dodge activation triggers sfx_dodge exactly once")
		_check(not player.try_dodge(1.0) and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_DODGE) == 1, "Rejected dodge while active triggers no extra dodge audio")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.05, 0.02)
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)

		# Start Day 1 Night encounter (1 Night Raider)
		_check(bool(eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X).get("ok", false)), "Built First Camp for Day 1 combat audio checks")
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + EldergroveNightSurvival.ENCOUNTER_START_OFFSET_SEC)
		eg._update_night_survival(0.1)
		_check(surv.is_encounter_active(), "Day 1 Night Raider encounter active")
		var tid: String = String(surv.get_threats()[0]["id"])
		var tx: float = float(surv.get_threat_by_id(tid)["x"])

		# 2. Threat attack windup -> sfx_threat_windup (event-driven, no per-frame re-trigger)
		fx.reset_sfx_telemetry()
		player.global_position.x = tx - 20.0
		eg._update_night_survival(0.05) # enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat entered WINDUP")
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_THREAT_WINDUP and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_WINDUP) == 1, "Threat windup triggers sfx_threat_windup")
		eg._update_night_survival(0.05) # still winding up
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_WINDUP) == 1, "Ongoing WINDUP frames do not re-poll or spam windup audio")

		# 3. Missed threat attack (EVADED) -> sfx_evade and NEVER sfx_hit
		fx.reset_sfx_telemetry()
		player.global_position.x = tx - 95.0
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05)
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_EVADE and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_EVADE) == 1, "Successful player evade triggers sfx_evade")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 0, "Missed/evaded threat attack never triggers confirmed-hit audio")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_ATTACK) == 0, "Evaded attack plays sfx_evade rather than invulnerability-blocked swing audio")
		_check(surv.get_player_vitality() == 3, "Evaded attack preserves player vitality (3)")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)

		# 4. Confirmed player hit (HIT) -> sfx_hit and NEVER sfx_evade
		fx.reset_sfx_telemetry()
		tx = float(surv.get_threat_by_id(tid)["x"])
		player.global_position.x = tx - 12.0
		eg._update_night_survival(0.05) # enter WINDUP
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_WINDUP) == 1, "Second threat windup triggers sfx_threat_windup")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05) # HIT
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 1, "Confirmed player hit triggers sfx_hit")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_EVADE) == 0, "Confirmed player hit never triggers evade audio")
		_check(surv.get_player_vitality() == 2 and surv.is_player_invulnerable(), "Confirmed hit reduces vitality (3 -> 2) and activates shared hit invulnerability")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)

		# 5. BLOCKED_BY_INVULNERABILITY -> sfx_threat_attack (distinct from EVADED and HIT)
		fx.reset_sfx_telemetry()
		surv.player_invuln_remaining = 2.0
		tx = float(surv.get_threat_by_id(tid)["x"])
		player.global_position.x = tx - 12.0
		eg._update_night_survival(0.05) # enter WINDUP
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05) # BLOCKED_BY_INVULNERABILITY
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_THREAT_ATTACK and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_ATTACK) == 1, "Threat attack blocked by invulnerability triggers distinct sfx_threat_attack execution cue")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_EVADE) == 0, "BLOCKED_BY_INVULNERABILITY never triggers sfx_evade")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 0, "BLOCKED_BY_INVULNERABILITY never triggers sfx_hit")
		_check(surv.get_player_vitality() == 2, "Invulnerability-blocked strike preserves player vitality (2)")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)
		surv.player_invuln_remaining = 0.0

		# 6. Rejected player attacks -> no hit/defeat audio; confirmed hit -> sfx_hit; defeat -> sfx_threat_defeat
		fx.reset_sfx_telemetry()
		tx = float(surv.get_threat_by_id(tid)["x"])
		var rej_range: Dictionary = eg.try_attack_threat(tx - 200.0, 1)
		_check(not bool(rej_range.get("ok", false)) and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 0 and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_DEFEAT) == 0, "Out-of-range rejected attack triggers no hit or defeat audio")
		var rej_face: Dictionary = eg.try_attack_threat(tx - 24.0, -1)
		_check(not bool(rej_face.get("ok", false)) and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 0, "Wrong-facing rejected attack triggers no hit audio")
		var hit1: Dictionary = eg.try_attack_threat(tx - 24.0, 1)
		_check(bool(hit1.get("ok", false)) and int(hit1.get("remaining_hp", -1)) == 1, "Confirmed non-lethal player melee hit succeeded")
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 1, "Confirmed non-lethal melee hit triggers sfx_hit")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_DEFEAT) == 0, "Non-lethal melee hit does not trigger defeat audio")
		var rej_cd: Dictionary = eg.try_attack_threat(tx - 24.0, 1)
		_check(not bool(rej_cd.get("ok", false)) and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 1, "Cooldown-rejected attack triggers no hit audio")
		eg._update_night_survival(EldergroveNightSurvival.PLAYER_ATTACK_COOLDOWN_SEC + 0.05)
		var kill_res: Dictionary = eg.try_attack_threat(tx - 24.0, 1)
		_check(bool(kill_res.get("ok", false)) and bool(kill_res.get("defeated", false)), "Lethal melee hit defeated Day 1 Night Raider")
		_check(fx.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_THREAT_DEFEAT and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_DEFEAT) == 1, "Threat defeat triggers sfx_threat_defeat")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 1, "Lethal hit plays defeat audio without duplicate hit clobber")

		# 7. Simultaneous multi-threat encounter (Day 3: 2 threats) does not spam overlapping audio
		_check(surv.start_encounter(3), "Started Day 3 two-threat encounter for anti-spam verification")
		_check(surv.get_active_threat_count() == 2, "Day 3 spawns 2 simultaneous threats")
		surv.threats[0]["x"] = 300.0
		surv.threats[1]["x"] = 310.0
		surv._sync_primary_threat_mirrors()
		player.global_position.x = 290.0
		fx.reset_sfx_telemetry()
		eg._update_night_survival(0.05) # both threats enter WINDUP in the same tick
		var id0: String = String(surv.threats[0]["id"])
		var id1: String = String(surv.threats[1]["id"])
		_check(surv.get_threat_attack_state(id0) == EldergroveNightSurvival.ThreatAttackState.WINDUP and surv.get_threat_attack_state(id1) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Both Day 3 threats entered WINDUP simultaneously")
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_THREAT_WINDUP) == 1, "Simultaneous multi-threat windups throttle to 1 windup SFX (no spam)")
		player.global_position.x = 120.0
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05) # both execute EVADED simultaneously
		_check(fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_EVADE) == 1 and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_PLAYER_HIT) == 0, "Simultaneous multi-threat evades throttle to 1 evade SFX with 0 hit audio")

		# 8. Missing/unavailable stream and paused tree safety
		fx.reset_sfx_telemetry()
		_check(not fx.play_sfx("sfx_missing_nonexistent_stream"), "Missing audio stream safely returns false without error")
		_check(not fx.play_sfx(""), "Empty audio stream name safely returns false")
		_check(fx.get_last_played_sfx() == "" and fx.get_sfx_play_count("sfx_missing_nonexistent_stream") == 0, "Missing stream records zero false plays")
		paused = true
		_check(not fx.play_sfx(EldergroveForestArrival.COMBAT_SFX_DODGE) and fx.get_sfx_play_count(EldergroveForestArrival.COMBAT_SFX_DODGE) == 0, "Paused scene tree suppresses audio playback safely")
		paused = false

		# 9. Save schema v2 + scene teardown safety -> Continue reload
		_old_fx = fx
		_check(eg.save_game_state(SAVE_AUDIO_TEST), "Saved Eldergrove state under SaveManager schema v2")
		_check(eg.return_to_main_menu(), "Returned cleanly to Main Menu to test scene teardown")
		_stage = 3
		_wait_frames = 0
		return false

	# Stage 3: Verify detached audio reference after teardown, then Continue SAVE_AUDIO_TEST
	if _stage == 3:
		if current_scene == null or current_scene.name != "Main":
			return false
		_check(_old_fx != null and not _old_fx.has_valid_sfx_player(), "Scene teardown detached ShoreFX and cleared SFXPlayer reference")
		_check(not _old_fx.play_sfx(EldergroveForestArrival.COMBAT_SFX_DODGE), "Detached ShoreFX safely ignores post-teardown playback calls")
		var main_node: Node = current_scene
		main_node.call("set_route_transition", Callable())
		Engine.set_meta("crownfall_menu_save_path", SAVE_AUDIO_TEST)
		main_node.set("_route_started", false)
		main_node.call("_on_continue_button_pressed")
		_stage = 4
		_wait_frames = 0
		return false

	# Stage 4: Verify Continue restored Eldergrove audio cleanly and schema remains v2
	if _stage == 4:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg2: EldergroveForestArrival = current_scene as EldergroveForestArrival
		var fx2: ShoreFX = eg2.get_combat_fx()
		_check(eg2.is_restored_from_continue(), "Continue restored EldergroveForest.tscn cleanly")
		_check(fx2 != null and fx2.has_valid_sfx_player(), "Restored Eldergrove scene initialized a fresh valid ShoreFX + SFXPlayer")
		fx2.reset_sfx_telemetry()
		_check(eg2.player.try_dodge(1.0) and fx2.get_last_played_sfx() == EldergroveForestArrival.COMBAT_SFX_DODGE, "Dodge audio triggers cleanly after Continue reload")
		_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager schema version remains v2 after Continue")

		_cleanup()
		print("PASS: All %d N616 Eldergrove Combat Audio checks completed with 0 failures." % _checks)
		quit(0)
		return true

	return false
