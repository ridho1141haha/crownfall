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
var _executed_misses: int = 0
var _hit_signals: int = 0
var _breach_signals: int = 0
var _resolved_signals: int = 0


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

		var eg_payload: Dictionary = _base_payload.duplicate(true)
		eg_payload["day_count"] = 1
		eg_payload["world_time"] = 5.0
		eg_payload["world_phase"] = "daylight"
		eg_payload["resources"] = {"gold": 3, "wood": 12, "stone": 4}
		eg_payload["facts"] = [
			ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY,
			ProgressionState.FACT_ELDERGROVE_REACHED,
			ProgressionState.FACT_ELDERGROVE_FIRST_CAMP_BUILT,
		]
		EldergroveHandoffBridge.reset_for_tests()
		EldergroveHandoffBridge.arm_handoff(eg_payload, SAVE_RESOLVED)
		_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Loaded EldergroveForest.tscn for N6.14 Day 1 checks")
		_stage = 2
		_wait_frames = 0
		return false

	# Stage 2: Day 1 single Ordinary Threat — APPROACH -> WINDUP -> ATTACK (hit & miss) -> RECOVERY -> APPROACH, telegraph/strike/hit-confirm cues, HUD feedback, stagger cancel, defeat cancel, blocked protection, large-delta safety
	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		if not eg.is_session_initialized():
			return false

		var surv: EldergroveNightSurvival = eg.night_survival
		var pres: EldergroveThreatPresenter = eg.threat_presenter
		var tm: TimeManager = eg.time_manager
		var player: Node2D = eg.player

		surv.threat_attack_windup_started.connect(func(_d: int, _tid: String, _a: String, _x: float) -> void:
			_windup_signals += 1
		)
		surv.threat_attack_executed.connect(func(_d: int, _tid: String, _a: String, _x: float, hit_ok: bool) -> void:
			_executed_signals += 1
			if hit_ok:
				_executed_hits += 1
			else:
				_executed_misses += 1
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

		# Start Day 1 night encounter
		tm.set_time_state(1, TimeManager.DAYLIGHT_DURATION + TimeManager.SUNSET_DURATION + 46.0)
		tm.advance_time(0.05)
		surv.tick(0.05, true, player.position.x)
		pres.sync_from_survival(surv, 0.05, true)

		_check(surv.is_encounter_active(), "Day 1 night encounter is active")
		var tid: String = surv.get_active_threats()[0]["id"]
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Threat starts in APPROACH state")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph is hidden during APPROACH")

		# 1) Place player outside First Camp right at acquisition range; verify windup starts with ZERO immediate damage
		var threat_x0: float = float(surv.get_active_threats()[0]["x"])
		player.position.x = threat_x0 - 30.0
		var vit_before: int = surv.get_player_vitality()
		surv.tick(0.05, true, player.position.x)
		pres.sync_from_survival(surv, 0.05, true)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat enters WINDUP when player enters acquisition range")
		_check(surv.get_player_vitality() == vit_before and _hit_signals == 0, "Touching/entering acquisition range deals zero immediate contact damage")
		_check(_windup_signals == 1, "Windup start signal emitted once")
		_check(eg.status_label != null and eg.status_label.text.find("winding up") != -1, "HUD shows event-driven windup warning")
		_check(pres.is_threat_telegraph_visible(tid), "Telegraph warning visual is visible during WINDUP")

		# Verify integer pixel alignment of telegraph cue
		var tele_node: Node2D = pres.get_threat_actor_by_id(tid).get_node_or_null("TelegraphCue") as Node2D
		_check(tele_node != null and is_equal_approx(tele_node.position.x, roundf(tele_node.position.x)) and is_equal_approx(tele_node.position.y, roundf(tele_node.position.y)), "Telegraph cue is aligned to integer pixel coordinates")

		# 2) While in WINDUP: threat stops advancing, timer strictly decrements (no frame-by-frame restart), and HUD does not spam
		var x_windup_start: float = float(surv.get_active_threats()[0]["x"])
		var t_windup_1: float = float(surv.get_active_threats()[0]["attack_timer"])
		# Even if player overlaps exact threat x during windup, still no touch damage
		player.position.x = x_windup_start
		surv.tick(0.20, true, player.position.x)
		pres.sync_from_survival(surv, 0.20, true)
		var x_windup_mid: float = float(surv.get_active_threats()[0]["x"])
		var t_windup_2: float = float(surv.get_active_threats()[0]["attack_timer"])
		_check(is_equal_approx(x_windup_mid, x_windup_start), "Threat stops advancing during WINDUP")
		_check(t_windup_2 < t_windup_1 and t_windup_2 > 0.0, "Windup timer decrements cleanly without restarting every frame")
		_check(_windup_signals == 1, "Windup signal does not re-fire every frame during WINDUP")
		_check(surv.get_player_vitality() == vit_before, "Direct overlap during WINDUP still deals zero touch damage")

		# 3) Dodge/evade test: move player outside execution range before windup completes -> MISS
		player.position.x = x_windup_start - (EldergroveNightSurvival.THREAT_ATTACK_EXECUTION_RANGE + 35.0)
		surv.tick(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC, true, player.position.x)
		pres.sync_from_survival(surv, 0.05, true)
		_check(_executed_signals == 1 and _executed_misses == 1 and _executed_hits == 0, "Attack misses when player moves outside execution range before strike")
		_check(surv.get_player_vitality() == vit_before and _hit_signals == 0, "Missed attack applies zero damage")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.RECOVERY, "Missed attack enters RECOVERY immediately")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately upon leaving WINDUP (miss)")
		_check(pres.is_threat_strike_cue_visible(tid), "Brief attack execution strike cue is visible on attack execution")
		_check(not pres.is_threat_hit_confirm_visible(), "Hit confirmation cue is NOT shown on missed attack")
		_check(eg.status_label != null and eg.status_label.text.find("Evaded") != -1, "HUD shows event-driven evade/miss feedback")

		# 4) Recovery expires -> returns to APPROACH
		surv.tick(EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.05, true, player.position.x)
		pres.sync_from_survival(surv, 0.25, true)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Threat returns to APPROACH after RECOVERY completes")

		# 5) Confirmed hit test: player stays in range through windup -> HIT
		var x_before_hit: float = float(surv.get_active_threats()[0]["x"])
		player.position.x = x_before_hit - 24.0
		surv.tick(0.05, true, player.position.x) # Enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat re-enters WINDUP cleanly after recovery")
		surv.tick(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05, true, player.position.x) # Execute HIT
		pres.sync_from_survival(surv, 0.05, true)
		_check(_executed_hits == 1 and _hit_signals == 1, "Confirmed hit executes when player stays within execution range")
		_check(surv.get_player_vitality() == vit_before - 1, "Confirmed hit applies exactly 1 damage through existing vitality system")
		_check(surv.is_player_invulnerable(), "Confirmed hit activates existing player invulnerability")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.RECOVERY, "Confirmed hit transitions threat into RECOVERY")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately after confirmed hit")
		_check(pres.is_threat_hit_confirm_visible(), "Hit confirmation cue displays only on authoritative confirmed hit")

		# 6) Large-delta edge case: single huge tick cannot underflow or double-hit
		var vit_after_hit: int = surv.get_player_vitality()
		var hits_after_first: int = _hit_signals
		# Wait out invulnerability & recovery cleanly, then enter windup and pass a massive 5.0s delta
		surv.tick(EldergroveNightSurvival.PLAYER_HIT_INVULN_SEC + EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.1, true, player.position.x)
		var x_large: float = float(surv.get_active_threats()[0]["x"])
		player.position.x = x_large - 20.0
		surv.tick(0.05, true, player.position.x) # Enter WINDUP
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Threat enters WINDUP before large-delta check")
		surv.tick(5.0, true, player.position.x) # Massive delta: must execute AT MOST ONCE and land in RECOVERY with non-negative timer
		_check(_hit_signals == hits_after_first + 1 and surv.get_player_vitality() == vit_after_hit - 1, "Large delta executes at most one attack without double-hit")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.RECOVERY, "Large delta settles cleanly in RECOVERY")
		_check(float(surv.get_active_threats()[0]["attack_timer"]) >= 0.0, "Large delta does not cause negative timer underflow")

		# 7) Ward Pulse stagger cancels active WINDUP and prevents attacking while staggered
		surv.tick(EldergroveNightSurvival.PLAYER_HIT_INVULN_SEC + EldergroveNightSurvival.THREAT_ATTACK_RECOVERY_SEC + 0.1, true, player.position.x)
		var x_stg: float = float(surv.get_active_threats()[0]["x"])
		player.position.x = x_stg - 20.0
		surv.tick(0.05, true, player.position.x) # Enter WINDUP
		pres.sync_from_survival(surv, 0.05, true)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP and pres.is_threat_telegraph_visible(tid), "Threat is winding up with visible telegraph before Ward Pulse")
		var pulse_ok: bool = surv.apply_camp_defense_pulse(true)
		pres.sync_from_survival(surv, 0.05, true)
		_check(pulse_ok and surv.is_threat_staggered(), "Ward Pulse staggers winding-up threat")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Ward Pulse stagger resets attack state out of WINDUP")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately when threat is staggered")
		# Tick while staggered right next to player: must not wind up or attack
		var x_pushed: float = float(surv.get_active_threats()[0]["x"])
		player.position.x = x_pushed - 10.0
		var hits_before_stagger_tick: int = _hit_signals
		surv.tick(0.5, true, player.position.x)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH and _hit_signals == hits_before_stagger_tick, "Staggered threat cannot wind up or attack")

		# 8) Blocked Ordinary Threat cannot attack protected player inside First Camp
		surv.tick(EldergroveNightSurvival.ORDINARY_STAGGER_SEC + 0.2, true, EldergroveNightSurvival.CAMP_CENTER_X)
		player.position.x = EldergroveNightSurvival.CAMP_CENTER_X + EldergroveNightSurvival.CAMP_PROTECTION_RADIUS - 6.0 # Just inside camp boundary
		# Advance threat until it hits First Camp boundary
		for _i: int in range(100):
			surv.tick(0.1, true, player.position.x)
		var hits_before_block_wait: int = _hit_signals
		var windups_before_block_wait: int = _windup_signals
		for _i: int in range(15):
			surv.tick(0.1, true, player.position.x)
		pres.sync_from_survival(surv, 0.05, true)
		_check(surv.threat_blocked, "Ordinary Threat is blocked at First Camp boundary")
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Blocked Ordinary Threat cannot enter WINDUP against protected player")
		_check(_windup_signals == windups_before_block_wait and _hit_signals == hits_before_block_wait, "Blocked Ordinary Threat deals no attacks through First Camp protection")

		# 9) Defeated threat clears telegraph & attack state immediately and resolves encounter
		player.position.x = float(surv.get_active_threats()[0]["x"]) + 24.0
		surv.tick(0.05, true, player.position.x) # Enter WINDUP outside First Camp protection
		pres.sync_from_survival(surv, 0.05, true)
		_check(surv.get_threat_attack_state(tid) == EldergroveNightSurvival.ThreatAttackState.WINDUP and pres.is_threat_telegraph_visible(tid), "Threat winding up before defeat check")
		surv.apply_player_attack(player.position.x, -1)
		surv.tick(EldergroveNightSurvival.PLAYER_ATTACK_COOLDOWN_SEC + 0.05, true, player.position.x)
		surv.apply_player_attack(player.position.x, -1)
		pres.sync_from_survival(surv, 0.05, true)
		_check(not surv.is_encounter_active() and _resolved_signals == 1, "Defeating threat resolves encounter cleanly")
		_check(not pres.is_threat_telegraph_visible(tid), "Telegraph hides immediately when threat is defeated / encounter resolves")

		# Advance to Stage 3: Day 5 mixed-archetype (Gloom Brute + Ordinary Threat) for multi-threat independence, Brute breach + telegraph, and shared invulnerability
		var eg_payload5: Dictionary = _base_payload.duplicate(true)
		eg_payload5["day_count"] = 5
		eg_payload5["world_time"] = 5.0
		eg_payload5["world_phase"] = "daylight"
		eg_payload5["resources"] = {"gold": 3, "wood": 12, "stone": 4}
		eg_payload5["facts"] = [
			ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY,
			ProgressionState.FACT_ELDERGROVE_REACHED,
			ProgressionState.FACT_ELDERGROVE_FIRST_CAMP_BUILT,
		]
		EldergroveHandoffBridge.reset_for_tests()
		EldergroveHandoffBridge.arm_handoff(eg_payload5, SAVE_RESOLVED)
		_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Loaded EldergroveForest.tscn for Day 5 mixed-archetype N6.14 checks")
		_stage = 3
		_wait_frames = 0
		return false

	# Stage 3: Day 5 mixed-archetype (Gloom Brute + Ordinary Threat) — independent attack states/telegraphs, Brute breach preserved, shared invulnerability
	if _stage == 3:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		if not eg.is_session_initialized():
			return false

		var surv: EldergroveNightSurvival = eg.night_survival
		var pres: EldergroveThreatPresenter = eg.threat_presenter
		var tm: TimeManager = eg.time_manager
		var player: Node2D = eg.player

		var day5_hits: int = 0
		var day5_breaches: int = 0
		surv.player_hit_by_threat.connect(func(_d: int, _cv: int, _mv: int, _kb: int) -> void:
			day5_hits += 1
		)
		surv.camp_protection_breached.connect(func(_d: int, _a: String, _x: float) -> void:
			day5_breaches += 1
		)

		tm.set_time_state(5, TimeManager.DAYLIGHT_DURATION + TimeManager.SUNSET_DURATION + 46.0)
		tm.advance_time(0.05)
		surv.tick(0.05, true, EldergroveNightSurvival.CAMP_CENTER_X)
		pres.sync_from_survival(surv, 0.05, true)

		var threats: Array[Dictionary] = surv.get_active_threats()
		_check(threats.size() == 2, "Day 5 spawns both Gloom Brute and Ordinary Threat")
		var brute_id: String = threats[0]["id"]
		var raider_id: String = threats[1]["id"]

		# 1) Independent attack states & telegraphs: position player within acquisition range of Brute ONLY (not Raider)
		var bx: float = float(threats[0]["x"])
		var rx: float = float(threats[1]["x"])
		_check(absf(rx - bx) > EldergroveNightSurvival.THREAT_ATTACK_ACQUISITION_RANGE, "Brute and Ordinary spawn with separation larger than acquisition range")
		player.position.x = bx - 25.0 # Within 36px of Brute (~655), >85px from Raider (~740)
		surv.tick(0.05, true, player.position.x)
		pres.sync_from_survival(surv, 0.05, true)
		_check(surv.get_threat_attack_state(brute_id) == EldergroveNightSurvival.ThreatAttackState.WINDUP, "Gloom Brute independently enters WINDUP")
		_check(surv.get_threat_attack_state(raider_id) == EldergroveNightSurvival.ThreatAttackState.APPROACH, "Ordinary Threat remains independently in APPROACH while Brute winds up")
		_check(pres.is_threat_telegraph_visible(brute_id) and not pres.is_threat_telegraph_visible(raider_id), "Telegraph visuals are independent per threat ID")

		# 2) Shared invulnerability: let Raider advance close so BOTH execute attacks near-simultaneously against stationary player
		# Advance 0.35s so Brute is mid-windup and Raider reaches acquisition range and begins its own windup
		surv.tick(0.35, true, player.position.x)
		# Move player halfway between them so both stay inside execution range
		var t_mid: Array[Dictionary] = surv.get_active_threats()
		player.position.x = (float(t_mid[0]["x"]) + float(t_mid[1]["x"])) * 0.5
		var vit_before_pair: int = surv.get_player_vitality()
		# Tick enough for both windups to complete within the 1.2s player invulnerability window
		for _i: int in range(10):
			surv.tick(0.10, true, player.position.x)
		_check(day5_hits == 1 and surv.get_player_vitality() == vit_before_pair - 1, "Shared player invulnerability prevents repeated damage from simultaneous threats")

		# 3) Gloom Brute retains First Camp breach behavior & can wind up/attack after breaching
		player.position.x = EldergroveNightSurvival.CAMP_CENTER_X
		var integrity_before: int = surv.get_camp_integrity()
		for _i: int in range(150):
			surv.tick(0.10, true, player.position.x)
			if day5_breaches > 0:
				break
		_check(day5_breaches == 1 and surv.camp_breached and surv.did_encounter_breach(), "Gloom Brute retains First Camp breach behavior")
		_check(surv.get_camp_integrity() == integrity_before - 1, "Gloom Brute breach still reduces First Camp integrity by 1")

		# Continue ticking so breached Brute reaches player inside camp, winds up, and strikes
		var brute_wound_up_in_camp: bool = false
		var hits_before_camp_strike: int = day5_hits
		for _i: int in range(40):
			surv.tick(0.10, true, player.position.x)
			if surv.get_threat_attack_state(brute_id) == EldergroveNightSurvival.ThreatAttackState.WINDUP:
				brute_wound_up_in_camp = true
			if day5_hits > hits_before_camp_strike:
				break
		_check(brute_wound_up_in_camp, "Breached Gloom Brute winds up inside First Camp")
		_check(day5_hits > hits_before_camp_strike, "Breached Gloom Brute executes committed attack inside First Camp")

		# 4) Encounter resolution clears all attack states and hides all telegraphs
		surv.resolve_encounter(true)
		pres.sync_from_survival(surv, 0.05, true)
		_check(not pres.is_threat_telegraph_visible(brute_id) and not pres.is_threat_telegraph_visible(raider_id), "Encounter resolution hides all threat telegraphs immediately")
		_check(not pres.is_threat_hit_confirm_visible(), "Encounter resolution clears hit confirmation cue")

		print("PASS: All %d N614 Threat Attack Telegraph checks completed with 0 failures." % _checks)
		_cleanup()
		quit(0)
		return true

	return false
