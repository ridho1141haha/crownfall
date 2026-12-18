extends SceneTree

## N6.15 Player Dodge & Evasion integration & regression suite.

const MAIN_SCENE: String = "res://scenes/main/Main.tscn"
const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n615_test"
const SAVE_MID_DODGE: String = "user://n615_test/save_mid_dodge.json"
const MAX_WAIT_FRAMES: int = 600

var _checks: int = 0
var _failures: int = 0
var _stage: int = 0
var _wait_frames: int = 0
var _base_payload: Dictionary = {}
var _dodge_started_count: int = 0
var _dodge_finished_count: int = 0
var _last_dodge_dir: int = 0
var _executed_hits: int = 0
var _executed_evaded: int = 0
var _executed_blocked_invuln: int = 0
var _hit_signals: int = 0
var _feedback_log: Array[String] = []


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("TEST FAILURE: [test_n615_player_dodge_evasion] " + msg)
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
	_rm(SAVE_MID_DODGE)
	for suffix: String in [".tmp", ".old", ".bak", ".bak.tmp"]:
		_rm(SAVE_MID_DODGE + suffix)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_cleanup()


func _make_dodge_key_event(is_echo: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SHIFT
	ev.pressed = true
	ev.echo = is_echo
	return ev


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
	eg_payload["resources"] = {"gold": 3, "wood": 12, "stone": 4}
	var prog := ProgressionState.new()
	prog.record_fact(ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY)
	var era := EraProgressionManager.new()
	Engine.set_meta("crownfall_menu_save_path", SAVE_MID_DODGE)
	Engine.set_meta("crownfall_load_on_start", false)
	EldergroveHandoffBridge.reset_for_tests()
	var tok: int = EldergroveHandoffBridge.authorize_departure(ELDERGROVE_SCENE, {
		"progression": prog,
		"era_mgr": era,
		"save_path": SAVE_MID_DODGE,
		"base_save_payload": eg_payload,
	})
	_check(tok > 0, "Authorized N5.5 handoff into Eldergrove on Day %d" % day_number)
	_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Transitioned to EldergroveForest.tscn for Day %d" % day_number)


func _process(_delta: float) -> bool:
	_wait_frames += 1
	if _wait_frames > MAX_WAIT_FRAMES:
		_check(false, "Timed out at stage %d" % _stage)
		return true

	# Stage 0: Verify input mapping, centralized constants, SaveManager schema v2, and load ForgottenShore fixture
	if _stage == 0:
		_check(InputMap.has_action("dodge"), "InputMap defines dedicated 'dodge' action")
		var dodge_events: Array[InputEvent] = InputMap.action_get_events("dodge")
		var has_shift: bool = false
		var has_l: bool = false
		for ev: InputEvent in dodge_events:
			if ev is InputEventKey:
				var kev: InputEventKey = ev as InputEventKey
				if kev.physical_keycode == KEY_SHIFT:
					has_shift = true
				elif kev.physical_keycode == KEY_L:
					has_l = true
		_check(has_shift and has_l, "Dodge action is bound to Shift and L keys")
		_check(PlayerController.DODGE_SPEED > 240.0 and PlayerController.DODGE_DURATION_SEC > 0.1 and PlayerController.DODGE_DURATION_SEC < EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC, "Dodge speed & duration are centralized and responsive vs windup")
		_check(PlayerController.DODGE_DEFENSE_WINDOW_SEC > 0.0 and PlayerController.DODGE_DEFENSE_WINDOW_SEC < PlayerController.DODGE_DURATION_SEC, "Dodge defensive window is strictly shorter than dodge duration")
		_check(PlayerController.DODGE_COOLDOWN_SEC >= 0.5, "Dodge cooldown prevents unlimited spam")
		_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager.SCHEMA_VERSION remains v2")

		Engine.set_meta("crownfall_load_on_start", false)
		_check(change_scene_to_file(FORGOTTEN_SHORE_SCENE) == OK, "Loaded ForgottenShore.tscn to build valid v2 fixture")
		_stage = 1
		_wait_frames = 0
		return false

	# Stage 1: Enter EldergroveForest.tscn on Day 1 Daylight
	if _stage == 1:
		if current_scene == null or not (current_scene is ForgottenShoreSession):
			return false
		var sess: ForgottenShoreSession = current_scene as ForgottenShoreSession
		_base_payload = sess.build_save_payload()
		_authorize_and_enter_eldergrove(1)
		_stage = 2
		_wait_frames = 0
		return false

	# Stage 2: Core dodge mechanics (input, echo guard, directions, facing fallback, distance/duration, cooldown, defensive window, lock/pause, large-delta, N6.14 interaction, save mid-dodge)
	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		eg.time_manager.auto_advance = false
		var player: PlayerController = eg.player
		var surv: EldergroveNightSurvival = eg.night_survival
		var pres: EldergroveThreatPresenter = eg.threat_presenter

		_dodge_started_count = 0
		_dodge_finished_count = 0
		_last_dodge_dir = 0
		_executed_hits = 0
		_executed_evaded = 0
		_executed_blocked_invuln = 0
		_hit_signals = 0
		_feedback_log.clear()

		player.dodge_started.connect(func(_sx: float, ddir: int) -> void:
			_dodge_started_count += 1
			_last_dodge_dir = ddir
		)
		player.dodge_finished.connect(func(_ex: float) -> void:
			_dodge_finished_count += 1
		)
		surv.threat_attack_executed.connect(func(_d: int, _tid: String, _a: String, _x: float, outcome: int) -> void:
			if outcome == EldergroveNightSurvival.ThreatAttackOutcome.HIT:
				_executed_hits += 1
			elif outcome == EldergroveNightSurvival.ThreatAttackOutcome.EVADED:
				_executed_evaded += 1
			elif outcome == EldergroveNightSurvival.ThreatAttackOutcome.BLOCKED_BY_INVULNERABILITY:
				_executed_blocked_invuln += 1
		)
		surv.player_hit_by_threat.connect(func(_d: int, _cv: int, _mv: int, _kb: int) -> void:
			_hit_signals += 1
		)
		eg.feedback_message.connect(func(txt: String) -> void:
			_feedback_log.append(txt)
		)

		# 1. Key echo is rejected; fresh dodge input activates dodge
		player.global_position.x = 0.0
		player.facing_direction = 1
		player._unhandled_input(_make_dodge_key_event(true))
		_check(not player.is_dodging() and _dodge_started_count == 0, "Dodge ignores key echo events")

		# 2. Directional dodge RIGHT while holding move_right
		Input.action_press("move_right")
		player._unhandled_input(_make_dodge_key_event(false))
		Input.action_release("move_right")
		_check(player.is_dodging() and player.get_dodge_direction() == 1 and _dodge_started_count == 1, "Directional dodge right activates via dodge input")
		_check(player.is_dodge_defensive_window_active(), "Short defensive window is active immediately upon dodge start")
		_check(pres.is_dodge_cue_visible(), "Dodge triggers pixel-art PlayerDodgeCue")
		var cue_pos: Vector2 = pres.get_dodge_cue_position()
		_check(is_equal_approx(cue_pos.x, roundf(cue_pos.x)) and is_equal_approx(cue_pos.y, roundf(cue_pos.y)), "PlayerDodgeCue is integer-aligned")

		# Repeated input during active dodge cannot re-activate or reset timers
		var rem_before_spam: float = player.get_dodge_time_remaining()
		_check(not player.try_dodge() and player.get_dodge_time_remaining() == rem_before_spam and _dodge_started_count == 1, "Repeated dodge input during active dodge is rejected")

		# Advance past defensive window (0.12s) but still inside dodge duration (0.22s)
		_step_player(player, PlayerController.DODGE_DEFENSE_WINDOW_SEC + 0.02, 0.02)
		_check(player.is_dodging() and not player.is_dodge_defensive_window_active(), "Defensive window expires cleanly before dodge burst finishes")

		# Finish dodge duration and verify distance (~92.4px) & cooldown activation
		_step_player(player, PlayerController.DODGE_DURATION_SEC, 0.02)
		var expected_dist: float = PlayerController.DODGE_SPEED * PlayerController.DODGE_DURATION_SEC
		_check(not player.is_dodging() and _dodge_finished_count == 1, "Dodge finishes cleanly after DODGE_DURATION_SEC")
		_check(absf(player.global_position.x - expected_dist) <= 2.5, "Directional dodge right travels deterministic burst distance (~%.1fpx, got %.1fpx)" % [expected_dist, player.global_position.x])
		_check(player.is_dodge_on_cooldown() and not player.is_dodge_defensive_window_active(), "Dodge enters cooldown upon completion with zero defensive window")
		_check(not player.try_dodge(), "Cooldown prevents immediate dodge reuse")

		# Expire cooldown partially -> still blocked; expire fully -> allowed again
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC * 0.5, 0.05)
		_check(player.is_dodge_on_cooldown() and not player.try_dodge(), "Dodge remains blocked mid-cooldown")
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC * 0.6, 0.05)
		_check(not player.is_dodge_on_cooldown() and player.can_dodge(), "Dodge becomes available again after cooldown expires")

		# 3. Directional dodge LEFT while holding move_left (even if facing right)
		player.facing_direction = 1
		var start_left_x: float = player.global_position.x
		Input.action_press("move_left")
		_check(player.try_dodge(), "Directional dodge left activates while holding move_left")
		Input.action_release("move_left")
		_check(player.get_dodge_direction() == -1 and player.facing_direction == -1, "Directional dodge left overrides facing to -1")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.02, 0.02)
		_check(absf((start_left_x - player.global_position.x) - expected_dist) <= 2.5, "Directional dodge left travels deterministic burst distance")
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)

		# 4. Facing-direction fallback when stationary (both -1 and +1, plus opposing L+R keys)
		player.facing_direction = -1
		var stat_x1: float = player.global_position.x
		_check(player.try_dodge() and player.get_dodge_direction() == -1, "Stationary dodge falls back to facing_direction (-1)")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.02, 0.02)
		_check(player.global_position.x < stat_x1 - 70.0, "Stationary left-facing dodge moves left")
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)

		player.facing_direction = 1
		Input.action_press("move_left")
		Input.action_press("move_right")
		_check(player.try_dodge() and player.get_dodge_direction() == 1, "Simultaneous opposing movement inputs fall back cleanly to facing_direction (+1)")
		Input.action_release("move_left")
		Input.action_release("move_right")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.02, 0.02)
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)

		# 5. Large-delta safety: single huge delta cannot overshoot distance or skip cooldown
		player.global_position.x = 0.0
		player.facing_direction = 1
		_check(player.try_dodge(), "Activated dodge for large-delta safety test")
		player._physics_process(5.0)
		_check(not player.is_dodging() and absf(player.global_position.x - expected_dist) <= 2.5, "Large delta (5.0s) caps dodge travel to single-burst distance without teleporting")
		_check(player.is_dodge_on_cooldown() and is_equal_approx(player.get_dodge_cooldown_remaining(), PlayerController.DODGE_COOLDOWN_SEC), "Large delta transitions cleanly to full cooldown without underflow")
		_check(not player.try_dodge(), "Cannot immediately re-dodge after large-delta dodge completion")
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)

		# 6. PlayerControlLock & paused tree block dodge activation
		var test_lock := PlayerControlLock.new()
		_check(test_lock.lock(player), "Locked player with PlayerControlLock")
		_check(not player.can_dodge() and not player.try_dodge(), "Dodge cannot activate while PlayerControlLock is active")
		player._unhandled_input(_make_dodge_key_event(false))
		_check(not player.is_dodging(), "Dodge input ignored while PlayerControlLock is active")
		test_lock.unlock()
		_check(player.can_dodge(), "Dodge allowed again after PlayerControlLock unlocks")

		paused = true
		_check(not player.can_dodge() and not player.try_dodge(), "Dodge cannot activate while scene tree is paused")
		paused = false
		_check(player.can_dodge(), "Dodge allowed again after unpause")

		# 7. Combat integration with N6.14: successful dodge out of execution range during WINDUP
		_check(bool(eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X).get("ok", false)), "Built First Camp for Day 1 combat checks")
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + EldergroveNightSurvival.ENCOUNTER_START_OFFSET_SEC)
		eg._update_night_survival(0.1)
		_check(surv.is_encounter_active(), "Day 1 Night Raider active for dodge combat checks")

		var t0: Dictionary = surv.get_threats()[0]
		var tid: String = String(t0["id"])
		var hp_before_dodge: int = int(t0["hp"])
		player.global_position.x = float(t0["x"]) - 20.0
		player.facing_direction = -1
		eg._update_night_survival(0.05) # enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat entered WINDUP at close range")
		# Dodge away (left) during windup
		_check(player.try_dodge(-1.0), "Player dodged away during WINDUP")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.02, 0.02)
		var dist_after_dodge: float = absf(float(surv.get_threat_by_id(tid)["x"]) - player.global_position.x)
		_check(dist_after_dodge > EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_RANGE, "Dodge moved player outside execution range (%.1fpx > %.1fpx)" % [dist_after_dodge, EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_RANGE])
		# Threat did not take damage or stagger from dodge
		var t_after_dodge: Dictionary = surv.get_threat_by_id(tid)
		_check(int(t_after_dodge["hp"]) == hp_before_dodge and float(t_after_dodge["stagger_remaining"]) <= 0.0, "Dodge deals zero damage and zero stagger to enemies")
		# Complete WINDUP -> ATTACK -> EVADED
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05)
		_check(_executed_evaded == 1 and _executed_hits == 0 and _hit_signals == 0 and surv.get_player_vitality() == 3, "Dodging out of range classifies attack as EVADED with zero damage")
		_check(not pres.is_threat_hit_confirm_visible(), "Evaded attack shows no hit-confirm cue")
		_check(not surv.is_player_invulnerable(), "Successful dodge does not grant permanent/hit invulnerability")

		# Advance threat through ATTACK -> RECOVERY -> APPROACH and clear dodge cooldown
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)

		# 8. Short dodge defensive window evades strike even inside execution range (without modifying hit invuln)
		player.global_position.x = float(surv.get_threat_by_id(tid)["x"]) - 12.0
		eg._update_night_survival(0.05) # enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat entered second WINDUP for defensive window check")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC - 0.05) # 0.05s left in windup
		_check(player.try_dodge(1.0), "Player triggered timed dodge right before strike execution")
		_check(player.is_dodge_defensive_window_active(), "Dodge defensive window active on strike frame")
		eg._update_night_survival(0.08) # strike executes while defensive window active
		_check(_executed_evaded == 2 and _executed_hits == 0 and surv.get_player_vitality() == 3 and not surv.is_player_invulnerable(), "Timed dodge defensive window evades in-range strike as EVADED without modifying hit invulnerability")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.05, 0.02)
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)

		# 8b. Frame-drop timing precision: defensive window (0.12s) >= strike time (0.08s) under delta=0.10 -> EVADED
		player.global_position.x = float(surv.get_threat_by_id(tid)["x"]) - 12.0
		eg._update_night_survival(0.05) # enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat entered WINDUP for frame-drop EVADED timing test")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC - 0.08) # 0.08s left until strike
		_check(player.try_dodge(1.0), "Player triggered dodge with full 0.12s defensive window remaining")
		_check(is_equal_approx(player.get_dodge_defense_remaining(), 0.12), "Player reports exact 0.12s dodge defensive window remaining")
		eg._update_night_survival(0.10) # frame drop delta=0.10: 0.12s >= 0.08s -> EVADED
		_check(_executed_evaded == 3 and _executed_hits == 0 and surv.get_player_vitality() == 3 and not surv.is_player_invulnerable(), "Frame-drop delta=0.10 with 0.12s defense vs 0.08s strike classifies as EVADED")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.05, 0.02)
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)

		# 8c. Frame-drop timing precision: defensive window (0.02s) < strike time (0.08s) under delta=0.10 -> HIT (not EVADED)
		surv.threats[0]["x"] = EldergroveForestArrival.MAX_BOUND_X - 18.0
		surv._sync_primary_threat_mirrors()
		player.global_position.x = EldergroveForestArrival.MAX_BOUND_X - 6.0
		player.facing_direction = 1
		eg._update_night_survival(0.05) # enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat entered WINDUP for frame-drop HIT timing test")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC - 0.08) # 0.08s left until strike
		_check(player.try_dodge(1.0), "Player triggered dodge before advancing defensive window to 0.02s remaining")
		_step_player(player, PlayerController.DODGE_DEFENSE_WINDOW_SEC - 0.02, 0.02) # 0.02s remaining, clamped at right boundary
		_check(absf(player.get_dodge_defense_remaining() - 0.02) <= 0.001, "Player reports ~0.02s dodge defensive window remaining before frame drop")
		eg._update_night_survival(0.10) # frame drop delta=0.10: 0.02s < 0.08s -> MUST be HIT
		_check(_executed_hits == 1 and _executed_evaded == 3 and _hit_signals == 1 and surv.get_player_vitality() == 2, "Frame-drop delta=0.10 with 0.02s defense vs 0.08s strike classifies as HIT (not EVADED)")
		_check(surv.is_player_invulnerable(), "Frame-drop HIT activates shared hit invulnerability")
		# Restore vitality and clear invulnerability/cooldown for subsequent tests
		surv.player_vitality = EldergroveNightSurvival.PLAYER_MAX_VITALITY
		surv.player_invuln_remaining = 0.0
		surv.player_hit_flash_remaining = 0.0
		_executed_hits = 0
		_hit_signals = 0
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05)
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)

		# 9. Failed dodge: player dodges into boundary / remains inside execution range after defensive window expires -> HIT + knockback + hit invuln
		# Place threat near right boundary and player at right boundary so dodging right stays inside execution range
		surv.threats[0]["x"] = EldergroveForestArrival.MAX_BOUND_X - 18.0
		surv._sync_primary_threat_mirrors()
		player.global_position.x = EldergroveForestArrival.MAX_BOUND_X - 4.0
		player.facing_direction = 1
		eg._update_night_survival(0.05) # enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat entered WINDUP near boundary for failed-dodge test")
		_check(player.try_dodge(1.0), "Player dodged right into world boundary")
		_step_player(player, PlayerController.DODGE_DURATION_SEC + 0.02, 0.02) # dodge finishes at MAX_BOUND_X, defensive window expired
		_check(not player.is_dodging() and not player.is_dodge_defensive_window_active(), "Dodge and defensive window expired while still within execution range")
		var pre_hit_vit: int = surv.get_player_vitality()
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05)
		_check(_executed_hits == 1 and _hit_signals == 1 and surv.get_player_vitality() == pre_hit_vit - 1, "Failed dodge remaining inside execution range takes confirmed HIT (3 -> 2)")
		_check(surv.is_player_invulnerable(), "Confirmed hit after failed dodge activates shared hit invulnerability")

		# 10. Dodge does NOT retroactively cancel an already executed attack
		_step_player(player, PlayerController.DODGE_COOLDOWN_SEC + 0.05, 0.05)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.ATTACK, "Threat is in ATTACK state immediately after execution")
		_check(player.try_dodge(-1.0), "Player activated dodge after attack already executed")
		_check(surv.get_player_vitality() == pre_hit_vit - 1 and _executed_hits == 1 and surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.ATTACK, "Post-execution dodge does not retroactively cancel damage or attack state")

		# 11. Save mid-dodge under schema v2 and verify Continue does NOT restore an active dodge
		_check(player.is_dodging(), "Player is mid-dodge before saving")
		_check(eg.save_game_state(SAVE_MID_DODGE), "Saved Eldergrove state mid-dodge under SaveManager schema v2")
		_check(eg.return_to_main_menu(), "Returned cleanly to Main Menu from mid-dodge state")
		_stage = 3
		_wait_frames = 0
		return false

	# Stage 3: Continue SAVE_MID_DODGE from Main Menu
	if _stage == 3:
		if current_scene == null or current_scene.name != "Main":
			return false
		var main_node: Node = current_scene
		main_node.call("set_route_transition", Callable())
		Engine.set_meta("crownfall_menu_save_path", SAVE_MID_DODGE)
		main_node.set("_route_started", false)
		main_node.call("_on_continue_button_pressed")
		_stage = 4
		_wait_frames = 0
		return false

	# Stage 4: Verify Continue restored clean non-dodging state & schema remains v2
	if _stage == 4:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg2: EldergroveForestArrival = current_scene as EldergroveForestArrival
		_check(eg2.is_restored_from_continue(), "Continue restored EldergroveForest.tscn cleanly")
		_check(not eg2.player.is_dodging() and not eg2.player.is_dodge_defensive_window_active() and not eg2.player.is_dodge_on_cooldown(), "Continue/load never restores an unintended active dodge or cooldown")
		_check(eg2.is_player_control_restored() and eg2.player.can_dodge(), "Player regains full dodge capability after Continue")
		_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager schema version remains v2 after Continue")

		_cleanup()
		print("PASS: All %d N615 Player Dodge & Evasion checks completed with 0 failures." % _checks)
		quit(0)
		return true

	return false
