extends SceneTree

## N6.14 Telegraph & Committed Threat Attacks integration & regression suite.

const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n614_test"
const SAVE_RESOLVED: String = "user://n614_test/save_resolved.json"
const MAX_WAIT_FRAMES: int = 600

var _checks: int = 0
var _failures: int = 0
var _stage: int = 0
var _wait_frames: int = 0
var _base_payload: Dictionary = {}
var _windup_signals: int = 0
var _executed_signals: int = 0
var _executed_hits: int = 0
var _executed_evaded: int = 0
var _executed_blocked_invuln: int = 0
var _hit_signals: int = 0
var _breach_signals: int = 0
var _resolved_signals: int = 0
var _feedback_log: Array[String] = []


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("TEST FAILURE: [test_n614_threat_attack_telegraph] " + msg)
		_cleanup()
		quit(1)
		return false
	print("PASS: " + msg)
	return true


func _rm(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _cleanup() -> void:
	EldergroveHandoffBridge.reset_for_tests()
	for meta_key: String in ["crownfall_menu_save_path", "crownfall_profile_path", "crownfall_load_on_start"]:
		if Engine.has_meta(meta_key):
			Engine.remove_meta(meta_key)
	_rm(SAVE_RESOLVED)
	for suffix: String in [".tmp", ".old", ".bak", ".bak.tmp"]:
		_rm(SAVE_RESOLVED + suffix)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_cleanup()


func _authorize_and_enter_eldergrove(day_number: int) -> void:
	var eg_payload: Dictionary = _base_payload.duplicate(true)
	eg_payload["day_count"] = day_number
	eg_payload["world_time"] = 5.0
	eg_payload["world_phase"] = "daylight"
	eg_payload["resources"] = {"gold": 3, "wood": 12, "stone": 4}
	var prog := ProgressionState.new()
	prog.record_fact(ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY)
	var era := EraProgressionManager.new()
	Engine.set_meta("crownfall_menu_save_path", SAVE_RESOLVED)
	Engine.set_meta("crownfall_load_on_start", false)
	EldergroveHandoffBridge.reset_for_tests()
	var tok: int = EldergroveHandoffBridge.authorize_departure(ELDERGROVE_SCENE, {
		"progression": prog,
		"era_mgr": era,
		"save_path": SAVE_RESOLVED,
		"base_save_payload": eg_payload,
	})
	_check(tok > 0, "Authorized N5.5 handoff into Eldergrove on Day %d" % day_number)
	_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Transitioned to EldergroveForest.tscn for Day %d" % day_number)


func _process(_delta: float) -> bool:
	_wait_frames += 1
	if _wait_frames > MAX_WAIT_FRAMES:
		_check(false, "Timed out at stage %d" % _stage)
		return true

	# Stage 0: Verify centralized constants & load ForgottenShore fixture
	if _stage == 0:
		_check(EldergroveNightSurvival.THREAT_ATTACK_ACQUISITION_RANGE > 0.0 and EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_RANGE >= EldergroveNightSurvival.THREAT_ATTACK_ACQUISITION_RANGE, "Attack acquisition & execution ranges are centralized and geometrically consistent")
		_check(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC >= 0.5, "Windup duration is readable (>= 0.5s)")
		_check(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC >= 0.8, "Recovery duration is meaningful (>= 0.8s)")
		_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager.SCHEMA_VERSION remains v2")

		Engine.set_meta("crownfall_load_on_start", false)
		_check(change_scene_to_file(FORGOTTEN_SHORE_SCENE) == OK, "Loaded ForgottenShore.tscn to build valid v2 fixture")
		_stage = 1
		_wait_frames = 0
		return false

	# Stage 1: Transition to EldergroveForest.tscn on Day 1 Daylight
	if _stage == 1:
		if current_scene == null or not (current_scene is ForgottenShoreSession):
			return false
		var sess: ForgottenShoreSession = current_scene as ForgottenShoreSession
		_base_payload = sess.build_save_payload()
		_authorize_and_enter_eldergrove(1)
		_stage = 2
		_wait_frames = 0
		return false

	# Stage 2: Day 1 single Ordinary Threat — APPROACH -> WINDUP -> ATTACK (miss & hit) -> RECOVERY -> APPROACH, telegraph/strike/hit-confirm cues, HUD feedback, stagger cancel, defeat cancel, blocked protection, large-delta safety
	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		eg.time_manager.auto_advance = false
		var surv: EldergroveNightSurvival = eg.night_survival
		var pres: EldergroveThreatPresenter = eg.threat_presenter

		_windup_signals = 0
		_executed_signals = 0
		_executed_hits = 0
		_executed_evaded = 0
		_executed_blocked_invuln = 0
		_hit_signals = 0
		_breach_signals = 0
		_resolved_signals = 0
		_feedback_log.clear()

		surv.threat_attack_windup_started.connect(func(_d: int, _tid: String, _a: String, _x: float) -> void:
			_windup_signals += 1
		)
		surv.threat_attack_executed.connect(func(_d: int, _tid: String, _a: String, _x: float, outcome: int) -> void:
			_executed_signals += 1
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
		surv.camp_protection_breached.connect(func(_d: int, _a: String, _x: float) -> void:
			_breach_signals += 1
		)
		surv.encounter_resolved.connect(func(_d: int, _s: bool, _b: bool) -> void:
			_resolved_signals += 1
		)
		eg.feedback_message.connect(func(txt: String) -> void:
			_feedback_log.append(txt)
		)

		# Build First Camp (4W 2S -> leaves 8W, 2S, 3G)
		_check(bool(eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X).get("ok", false)), "Constructed First Camp for Day 1 N6.14 checks")

		# Start Day 1 night encounter
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + EldergroveNightSurvival.ENCOUNTER_START_OFFSET_SEC)
		eg._update_night_survival(0.05)

		_check(surv.is_encounter_active() and surv.get_active_threat_count() == 1, "Day 1 night encounter is active with 1 Ordinary Threat")
		var tid: String = String(surv.threats[0]["id"])
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Threat starts in APPROACH state")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph is hidden during APPROACH")

		# 1) Place player outside First Camp right inside acquisition range; verify windup starts with ZERO immediate damage
		var threat_x0: float = float(surv.threats[0]["x"])
		eg.player.global_position.x = threat_x0 - 30.0
		var vit_before: int = surv.get_player_vitality()
		_feedback_log.clear()
		eg._update_night_survival(0.05)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat enters WINDUP when player enters acquisition range")
		_check(surv.get_player_vitality() == vit_before and _hit_signals == 0, "Entering acquisition range deals zero immediate contact damage")
		_check(_windup_signals == 1, "Windup start signal emitted once")
		_check(_feedback_log.size() == 1 and _feedback_log[0].find("winding up") != -1, "HUD emits event-driven windup warning once")
		_check(pres.is_threat_telegraph_visible(tid), "Telegraph warning visual is visible during WINDUP")

		# Verify integer pixel alignment of telegraph cue
		var tele_node: Node2D = pres.get_threat_actor_by_id(tid).get_node_or_null("TelegraphCue") as Node2D
		_check(tele_node != null and is_equal_approx(tele_node.position.x, roundf(tele_node.position.x)) and is_equal_approx(tele_node.position.y, roundf(tele_node.position.y)), "Telegraph cue is aligned to integer pixel coordinates")

		# 2) While in WINDUP: threat stops advancing, timer strictly decrements (no frame-by-frame restart), and HUD does not spam
		var x_windup_start: float = float(surv.threats[0]["x"])
		var t_windup_1: float = float(surv.threats[0]["attack_timer"])
		# Even if player overlaps exact threat x during windup, still no touch damage
		eg.player.global_position.x = x_windup_start
		eg._update_night_survival(0.20)
		var x_windup_mid: float = float(surv.threats[0]["x"])
		var t_windup_2: float = float(surv.threats[0]["attack_timer"])
		_check(is_equal_approx(x_windup_mid, x_windup_start), "Threat stops advancing during WINDUP")
		_check(t_windup_2 < t_windup_1 and t_windup_2 > 0.0, "Windup timer decrements cleanly without restarting every frame")
		_check(_windup_signals == 1 and _feedback_log.size() == 1, "Windup signal and HUD warning do not spam every frame")
		_check(surv.get_player_vitality() == vit_before, "Direct overlap during WINDUP still deals zero touch damage")

		# 3) Evade/miss test: move player outside execution range before windup completes -> EVADED, enters real ATTACK state then RECOVERY
		eg.player.global_position.x = x_windup_start - (EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_RANGE + 35.0)
		_feedback_log.clear()
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC)
		_check(_executed_signals == 1 and _executed_evaded == 1 and _executed_hits == 0 and _executed_blocked_invuln == 0, "Attack resolves as EVADED when player moves outside execution range before strike")
		_check(surv.get_player_vitality() == vit_before and _hit_signals == 0, "Evaded attack applies zero damage")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.ATTACK, "Windup completion transitions into real ATTACK state before RECOVERY")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately upon leaving WINDUP (evaded)")
		_check(pres.is_threat_strike_cue_visible(tid), "Brief attack execution strike cue is visible during ATTACK state")
		_check(not pres.is_threat_hit_confirm_visible(), "Hit confirmation cue is NOT shown on evaded attack")
		_check(_feedback_log.size() == 1 and _feedback_log[0].find("Evaded") != -1, "HUD shows event-driven evade feedback")

		# 4) ATTACK state expires -> enters RECOVERY -> RECOVERY expires -> returns to APPROACH
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.02)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.RECOVERY, "Evaded ATTACK state transitions into RECOVERY after execution duration")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Threat returns to APPROACH after RECOVERY completes")

		# 5) Confirmed hit test: player stays in range through windup -> HIT -> ATTACK -> RECOVERY
		var x_before_hit: float = float(surv.threats[0]["x"])
		eg.player.global_position.x = x_before_hit - 24.0
		eg._update_night_survival(0.05) # Enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat re-enters WINDUP cleanly after recovery")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC - 0.04) # Advance near end of windup
		eg._update_night_survival(0.06) # Execute HIT with normal frame-scale delta so 0.20s hit-confirm cue is active
		_check(_executed_hits == 1 and _hit_signals == 1, "Confirmed hit executes when player stays within execution range")
		_check(surv.get_player_vitality() == vit_before - 1, "Confirmed hit applies exactly 1 damage through existing vitality system")
		_check(surv.is_player_invulnerable(), "Confirmed hit activates existing player invulnerability")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.ATTACK, "Confirmed hit enters real ATTACK state before RECOVERY")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately after confirmed hit")
		_check(pres.is_threat_hit_confirm_visible(), "Hit confirmation cue displays only on authoritative confirmed hit")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.02)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.RECOVERY, "Confirmed hit ATTACK state transitions cleanly into RECOVERY")

		# 6) Large-delta edge case: single huge tick cannot underflow or double-hit
		var vit_after_hit: int = surv.get_player_vitality()
		var hits_after_first: int = _hit_signals
		eg._update_night_survival(EldergroveNightSurvival.PLAYER_HIT_INVULN_SEC + EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.1)
		var x_large: float = float(surv.threats[0]["x"])
		eg.player.global_position.x = x_large - 20.0
		eg._update_night_survival(0.05) # Enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat enters WINDUP before large-delta check")
		eg._update_night_survival(5.0) # Massive delta: must execute AT MOST ONCE and settle in ATTACK with non-negative timer
		_check(_hit_signals == hits_after_first + 1 and surv.get_player_vitality() == vit_after_hit - 1, "Large delta executes at most one attack without double-hit")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.ATTACK, "Large delta settles cleanly in ATTACK (single transition per tick)")
		_check(float(surv.threats[0]["attack_timer"]) >= 0.0, "Large delta does not cause negative timer underflow")
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_SEC + 0.05) # ATTACK -> RECOVERY
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.RECOVERY, "Following tick transitions ATTACK cleanly into RECOVERY")

		# 7) Ward Pulse stagger cancels active WINDUP and prevents attacking while staggered
		eg._update_night_survival(EldergroveNightSurvival.PLAYER_HIT_INVULN_SEC + EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.1)
		var x_stg: float = float(surv.threats[0]["x"])
		eg.player.global_position.x = x_stg - 20.0
		eg._update_night_survival(0.05) # Enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP and pres.is_threat_telegraph_visible(tid), "Threat is winding up with visible telegraph before Ward Pulse")
		var pulse_res: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X)
		eg._sync_threat_presentation(0.05)
		_check(bool(pulse_res.get("ok", false)) and surv.is_threat_staggered(), "Ward Pulse staggers winding-up threat")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Ward Pulse stagger resets attack state out of WINDUP")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately when threat is staggered")
		# Tick while staggered right next to player: must not wind up or attack
		var x_pushed: float = float(surv.threats[0]["x"])
		eg.player.global_position.x = x_pushed - 10.0
		var hits_before_stagger_tick: int = _hit_signals
		eg._update_night_survival(0.5)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH and _hit_signals == hits_before_stagger_tick, "Staggered threat cannot wind up or attack")

		# 8) Blocked Ordinary Threat cannot attack protected player inside First Camp
		eg._update_night_survival(EldergroveNightSurvival.ORDINARY_STAGGER_SEC + 0.2)
		eg.player.global_position.x = EldergroveNightSurvival.CAMP_CENTER_X + EldergroveNightSurvival.CAMP_PROTECTION_RADIUS - 6.0 # Just inside camp boundary
		for _i: int in range(100):
			eg._update_night_survival(0.1)
		var hits_before_block_wait: int = _hit_signals
		var windups_before_block_wait: int = _windup_signals
		for _i: int in range(15):
			eg._update_night_survival(0.1)
		_check(surv.threat_blocked, "Ordinary Threat is blocked at First Camp boundary")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Blocked Ordinary Threat cannot enter WINDUP against protected player")
		_check(_windup_signals == windups_before_block_wait and _hit_signals == hits_before_block_wait, "Blocked Ordinary Threat deals no attacks through First Camp protection")

		# 9) Defeated threat clears telegraph & attack state immediately and resolves encounter
		eg.player.global_position.x = float(surv.threats[0]["x"]) + 24.0 # Outside First Camp protection
		eg._update_night_survival(0.05) # Enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP and pres.is_threat_telegraph_visible(tid), "Threat winding up before defeat check")
		eg.try_attack_threat(eg.player.global_position.x, -1)
		eg._update_night_survival(EldergroveNightSurvival.PLAYER_ATTACK_COOLDOWN_SEC + 0.05)
		eg.try_attack_threat(eg.player.global_position.x, -1)
		eg._sync_threat_presentation(0.05)
		_check(not surv.is_encounter_active() and _resolved_signals == 1, "Defeating threat resolves encounter cleanly")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately when threat is defeated / encounter resolves")

		# Advance to Stage 3: Day 5 mixed-archetype (Gloom Brute + Ordinary Threat)
		_authorize_and_enter_eldergrove(5)
		_stage = 3
		_wait_frames = 0
		return false

	# Stage 3: Day 5 mixed-archetype (Gloom Brute + Ordinary Threat) — independent attack states/telegraphs, Brute breach preserved, shared invulnerability
	if _stage == 3:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		eg.time_manager.auto_advance = false
		var surv: EldergroveNightSurvival = eg.night_survival
		var pres: EldergroveThreatPresenter = eg.threat_presenter

		_hit_signals = 0
		_breach_signals = 0
		_executed_hits = 0
		_executed_evaded = 0
		_executed_blocked_invuln = 0
		_feedback_log.clear()
		surv.player_hit_by_threat.connect(func(_d: int, _cv: int, _mv: int, _kb: int) -> void:
			_hit_signals += 1
		)
		surv.camp_protection_breached.connect(func(_d: int, _a: String, _x: float) -> void:
			_breach_signals += 1
		)
		surv.threat_attack_executed.connect(func(_d: int, _tid: String, _a: String, _x: float, outcome: int) -> void:
			if outcome == EldergroveNightSurvival.ThreatAttackOutcome.HIT:
				_executed_hits += 1
			elif outcome == EldergroveNightSurvival.ThreatAttackOutcome.EVADED:
				_executed_evaded += 1
			elif outcome == EldergroveNightSurvival.ThreatAttackOutcome.BLOCKED_BY_INVULNERABILITY:
				_executed_blocked_invuln += 1
		)
		eg.feedback_message.connect(func(txt: String) -> void:
			_feedback_log.append(txt)
		)

		_check(bool(eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X).get("ok", false)), "Constructed First Camp for Day 5 N6.14 checks")

		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + EldergroveNightSurvival.ENCOUNTER_START_OFFSET_SEC)
		eg.player.global_position.x = EldergroveNightSurvival.CAMP_CENTER_X
		eg._update_night_survival(0.05)

		_check(surv.get_active_threat_count() == 2, "Day 5 spawns both Gloom Brute and Ordinary Threat")
		var brute_id: String = String(surv.threats[0]["id"])
		var raider_id: String = String(surv.threats[1]["id"])

		# 1) Independent attack states & telegraphs: position player within acquisition range of Brute ONLY (not Raider)
		var bx: float = float(surv.threats[0]["x"])
		var rx: float = float(surv.threats[1]["x"])
		_check(absf(rx - bx) > EldergroveNightSurvival.THREAT_ATTACK_ACQUISITION_RANGE, "Brute and Ordinary spawn with separation larger than acquisition range")
		eg.player.global_position.x = bx - 25.0 # Within 36px of Brute, well outside 36px of Raider
		eg._update_night_survival(0.05)
		_check(surv.get_threat_attack_state(brute_id) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Gloom Brute independently enters WINDUP")
		_check(surv.get_threat_attack_state(raider_id) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Ordinary Threat remains independently in APPROACH while Brute winds up")
		_check(pres.is_threat_telegraph_visible(brute_id) and not pres.is_threat_telegraph_visible(raider_id), "Telegraph visuals are independent per threat ID")

		# 2) Shared invulnerability: both threats execute attacks near-simultaneously against stationary player
		eg._update_night_survival(0.35)
		var mid_pair_x: float = (float(surv.threats[0]["x"]) + float(surv.threats[1]["x"])) * 0.5
		eg.player.global_position.x = mid_pair_x
		var vit_before_pair: int = surv.get_player_vitality()
		_feedback_log.clear()
		for _i: int in range(10):
			eg.player.global_position.x = mid_pair_x # Keep player in range despite knockback so second threat's strike lands during invuln
			eg._update_night_survival(0.10)
		_check(_hit_signals == 1 and surv.get_player_vitality() == vit_before_pair - 1, "Shared player invulnerability prevents repeated damage from simultaneous threats")
		_check(_executed_hits == 1 and _executed_blocked_invuln == 1 and _executed_evaded == 0, "Strike during invulnerability resolves as BLOCKED_BY_INVULNERABILITY rather than EVADED")
		var saw_evaded_msg: bool = false
		var saw_deflected_msg: bool = false
		for msg: String in _feedback_log:
			if msg.find("Evaded") != -1:
				saw_evaded_msg = true
			if msg.find("deflected (invulnerable)") != -1:
				saw_deflected_msg = true
		_check(not saw_evaded_msg and saw_deflected_msg, "HUD distinguishes invulnerability-deflected strike from genuine player evasion")

		# 3) Gloom Brute retains First Camp breach behavior & can wind up/attack after breaching
		eg.player.global_position.x = EldergroveNightSurvival.CAMP_CENTER_X
		var integrity_before: int = surv.get_camp_integrity()
		for _i: int in range(150):
			eg._update_night_survival(0.10)
			if _breach_signals > 0:
				break
		_check(_breach_signals == 1 and surv.camp_breached and surv.encounter_was_breached, "Gloom Brute retains First Camp breach behavior")
		_check(surv.get_camp_integrity() == integrity_before - 1, "Gloom Brute breach still reduces First Camp integrity by 1")

		# Continue ticking so breached Brute reaches player inside camp, winds up, and strikes
		var brute_wound_up_in_camp: bool = false
		var hits_before_camp_strike: int = _hit_signals
		for _i: int in range(40):
			eg._update_night_survival(0.10)
			if surv.get_threat_attack_state(brute_id) == EldergroveNightSurvival.ThreatAttackState.WINDUP:
				brute_wound_up_in_camp = true
			if _hit_signals > hits_before_camp_strike:
				break
		_check(brute_wound_up_in_camp, "Breached Gloom Brute winds up inside First Camp")
		_check(_hit_signals > hits_before_camp_strike, "Breached Gloom Brute executes committed attack inside First Camp")

		# 4) Encounter resolution clears all attack states and hides all telegraphs
		surv.resolve_encounter(true)
		eg._sync_threat_presentation(0.05)
		_check(not pres.is_threat_telegraph_visible(brute_id) and not pres.is_threat_telegraph_visible(raider_id), "Encounter resolution hides all threat telegraphs immediately")
		_check(not pres.is_threat_hit_confirm_visible(), "Encounter resolution clears hit confirmation cue")

		print("PASS: All %d N614 Threat Attack Telegraph checks completed with 0 failures." % _checks)
		_cleanup()
		quit(0)
		return true

	return false
