extends SceneTree

## N6.13 Mixed-Archetype Threat Encounters integration & regression suite.

const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"
const ELDERGROVE_SCENE: String = "res://scenes/world/EldergroveForest.tscn"
const TEST_DIR: String = "user://n613_test"
const SAVE_RESOLVED: String = "user://n613_test/save_resolved.json"
const MAX_WAIT_FRAMES: int = 600

var _checks: int = 0
var _failures: int = 0
var _stage: int = 0
var _wait_frames: int = 0
var _base_payload: Dictionary = {}
var _defeat_signals: int = 0
var _resolved_signals: int = 0
var _last_resolved_breached: bool = false
var _hit_signals: int = 0
var _retreat_signals: int = 0
var _breach_signals: int = 0


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("TEST FAILURE: [test_n613_mixed_archetype_encounters] " + msg)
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

	# Stage 0: Verify deterministic N6.13 schedule (Days 1-4 unchanged; every 5th day mixed Brute + Ordinary)
	if _stage == 0:
		var d1: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(1)
		var d2: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(2)
		var d3: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(3)
		var d4: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(4)
		var d5: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(5)
		var d6: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(6)
		var d10: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(10)
		var d15: Array[EldergroveNightSurvival.ThreatClass] = EldergroveNightSurvival.get_scheduled_threat_classes(15)

		_check(d1.size() == 1 and d1[0] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 1 retains single Ordinary Threat schedule")
		_check(d2.size() == 1 and d2[0] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 2 retains single Ordinary Threat schedule")
		_check(d3.size() == 2 and d3[0] == EldergroveNightSurvival.ThreatClass.ORDINARY and d3[1] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 3 retains two Ordinary Threats schedule")
		_check(d4.size() == 2 and d4[0] == EldergroveNightSurvival.ThreatClass.ORDINARY and d4[1] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 4 retains two Ordinary Threats schedule")
		_check(d5.size() == 2 and d5[0] == EldergroveNightSurvival.ThreatClass.BREACH_CAPABLE and d5[1] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 5 schedules mixed Gloom Brute + Ordinary Threat")
		_check(d6.size() == 1 and d6[0] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 6 returns to single Ordinary Threat schedule")
		_check(d10.size() == 2 and d10[0] == EldergroveNightSurvival.ThreatClass.BREACH_CAPABLE and d10[1] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 10 schedules mixed Gloom Brute + Ordinary Threat")
		_check(d15.size() == 2 and d15[0] == EldergroveNightSurvival.ThreatClass.BREACH_CAPABLE and d15[1] == EldergroveNightSurvival.ThreatClass.ORDINARY, "Day 15 schedules mixed Gloom Brute + Ordinary Threat")
		_check(EldergroveNightSurvival.get_scheduled_threat_count(5) == 2 and EldergroveNightSurvival.is_breach_night(5), "Day 5 scheduled count is 2 and remains a breach night")

		Engine.set_meta("crownfall_load_on_start", false)
		_check(change_scene_to_file(FORGOTTEN_SHORE_SCENE) == OK, "Loaded ForgottenShore.tscn to build valid v2 fixture")
		_stage = 1
		_wait_frames = 0
		return false

	# Stage 1: Enter EldergroveForest.tscn at Day 5 Daylight with sufficient resources
	if _stage == 1:
		if current_scene == null or not (current_scene is ForgottenShoreSession):
			return false
		var sess: ForgottenShoreSession = current_scene as ForgottenShoreSession
		_base_payload = sess.build_save_payload()

		var eg_payload: Dictionary = _base_payload.duplicate(true)
		eg_payload["day_count"] = 5
		eg_payload["world_time"] = 5.0
		eg_payload["world_phase"] = "daylight"
		eg_payload["resources"] = {"gold": 2, "wood": 10, "stone": 2}

		var prog := ProgressionState.new()
		prog.record_fact(ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY)
		var era := EraProgressionManager.new()
		Engine.set_meta("crownfall_menu_save_path", SAVE_RESOLVED)
		Engine.set_meta("crownfall_load_on_start", false)
		var tok: int = EldergroveHandoffBridge.authorize_departure(ELDERGROVE_SCENE, {
			"progression": prog,
			"era_mgr": era,
			"save_path": SAVE_RESOLVED,
			"base_save_payload": eg_payload,
		})
		_check(tok > 0, "Authorized N5.5 handoff into Eldergrove on Day 5")
		_check(change_scene_to_file(ELDERGROVE_SCENE) == OK, "Transitioned to EldergroveForest.tscn")
		_stage = 2
		_wait_frames = 0
		return false

	# Stage 2: Verify Day 5 mixed encounter, combat targeting, Ward Pulse, camp breach/block, invuln, resolution & Day 10
	if _stage == 2:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg: EldergroveForestArrival = current_scene as EldergroveForestArrival
		eg.time_manager.auto_advance = false
		var surv: EldergroveNightSurvival = eg.night_survival
		var pres: EldergroveThreatPresenter = eg.threat_presenter
		_defeat_signals = 0
		_resolved_signals = 0
		_last_resolved_breached = false
		_hit_signals = 0
		_retreat_signals = 0
		_breach_signals = 0
		surv.threat_defeated.connect(func(_d: int, _a: String) -> void: _defeat_signals += 1)
		surv.encounter_resolved.connect(func(_d: int, _s: bool, b: bool) -> void:
			_resolved_signals += 1
			_last_resolved_breached = b
		)
		surv.player_hit_by_threat.connect(func(_d: int, _v: int, _m: int, _k: int) -> void: _hit_signals += 1)
		surv.camp_protection_breached.connect(func(_d: int, _a: String, _x: float) -> void: _breach_signals += 1)
		eg.player_retreated.connect(func(_d: int, _g: int) -> void: _retreat_signals += 1)

		# Build First Camp (4W 2S -> leaves 6W, 2G)
		_check(bool(eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X).get("ok", false)), "Constructed First Camp (6W, 2G remaining)")

		# Pre-activation rest on Day 5 Sunset (breach night) must still be blocked
		eg.player.global_position.x = EldergroveForestArrival.CAMP_SITE_X
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		var res_sunset_rest: Dictionary = eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X)
		_check(not bool(res_sunset_rest.get("ok", true)) and surv.is_rest_blocked_by_breach_night(5), "Day 5 Sunset rest remains blocked on mixed breach night")

		# Start Day 5 Night encounter -> spawns 1 Gloom Brute + 1 Ordinary Threat
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + EldergroveNightSurvival.ENCOUNTER_START_OFFSET_SEC)
		eg._update_night_survival(0.05)
		_check(surv.is_encounter_active() and surv.get_total_threat_count() == 2 and surv.get_active_threat_count() == 2, "Day 5 Night starts with 2 active threats")
		var list5: Array[Dictionary] = surv.get_threats()
		var brute_id: String = String(list5[0]["id"])
		var raider_id: String = String(list5[1]["id"])
		_check(brute_id == "day_5_brute_1" and raider_id == "day_5_raider_2" and brute_id != raider_id, "Mixed threats have deterministic unique stable IDs")
		_check(int(list5[0]["threat_class"]) == EldergroveNightSurvival.ThreatClass.BREACH_CAPABLE and String(list5[0]["archetype"]) == "brute" and int(list5[0]["hp"]) == 3 and int(list5[0]["max_hp"]) == 3, "Primary threat is Gloom Brute (3/3 HP)")
		_check(int(list5[1]["threat_class"]) == EldergroveNightSurvival.ThreatClass.ORDINARY and String(list5[1]["archetype"]) == "raider" and int(list5[1]["hp"]) == 2 and int(list5[1]["max_hp"]) == 2, "Secondary threat is Ordinary Night Raider (2/2 HP)")
		_check(absf(float(list5[1]["x"]) - float(list5[0]["x"])) >= 50.0, "Mixed threats spawn with non-overlapping horizontal separation inside playable bounds")
		_check(pres.get_visible_threat_count() == 2, "Presenter renders both archetypes simultaneously")
		var brute_actor: Node2D = pres.get_threat_actor_by_id(brute_id)
		var raider_actor: Node2D = pres.get_threat_actor_by_id(raider_id)
		_check(brute_actor != null and raider_actor != null and brute_actor != raider_actor and not is_equal_approx(brute_actor.position.x, raider_actor.position.x), "Presenter maintains distinct non-overlapping actors keyed by threat ID")
		var brute_hp_bg: ColorRect = brute_actor.get_node_or_null("BruteHpBg") as ColorRect
		var raider_hp_bg: ColorRect = raider_actor.get_node_or_null("BruteHpBg") as ColorRect
		_check(brute_hp_bg != null and raider_hp_bg != null and brute_hp_bg.position.y < raider_hp_bg.position.y, "HP bars align independently above 2x Brute and 1x Raider without overlap")

		# Melee targeting: face right toward Raider (hits Raider ONLY), then face left toward Brute (hits Brute ONLY)
		var mid_x: float = (float(surv.threats[0]["x"]) + float(surv.threats[1]["x"])) * 0.5
		var hit_raider: Dictionary = eg.try_attack_threat(mid_x, 1)
		_check(bool(hit_raider.get("ok", false)) and String(hit_raider["target_id"]) == raider_id and int(surv.threats[1]["hp"]) == 1 and int(surv.threats[0]["hp"]) == 3, "Melee facing right damages ONLY Raider (2->1) while Brute stays 3/3")
		var res_cd: Dictionary = eg.try_attack_threat(mid_x, -1)
		_check(not bool(res_cd.get("ok", true)) and bool(res_cd.get("on_cooldown", false)), "Shared melee cooldown rejects immediate follow-up attack")
		eg._update_night_survival(0.5)
		var hit_brute: Dictionary = eg.try_attack_threat(float(surv.threats[0]["x"]) + 20.0, -1)
		_check(bool(hit_brute.get("ok", false)) and String(hit_brute["target_id"]) == brute_id and int(surv.threats[0]["hp"]) == 2 and int(surv.threats[1]["hp"]) == 1, "Melee facing left damages ONLY Brute (3->2) while Raider stays 1/2")

		# Active rest during mixed encounter rejected
		var res_active_rest: Dictionary = eg.try_interact_at(EldergroveForestArrival.CAMP_SITE_X)
		_check(not bool(res_active_rest.get("ok", true)), "Rest during active mixed encounter is rejected")

		# Advance until Raider is strictly blocked outside First Camp AND Brute breaches inside First Camp
		eg.player.global_position.x = EldergroveForestArrival.CAMP_SITE_X
		for _i: int in range(30):
			eg._update_night_survival(0.5)
		var right_edge: float = EldergroveNightSurvival.CAMP_CENTER_X + EldergroveNightSurvival.CAMP_PROTECTION_RADIUS
		_check(float(surv.threats[1]["x"]) > right_edge and bool(surv.threats[1]["blocked"]) and not bool(surv.threats[1]["breached"]), "Ordinary Threat stays strictly blocked outside First Camp")
		_check(bool(surv.threats[0]["breached"]) and surv.camp_breached and surv.encounter_was_breached and _breach_signals == 1 and eg.get_camp_integrity() == 2, "Gloom Brute breaches First Camp exactly once (integrity 3 -> 2)")

		# Ward Pulse affects BOTH threats for 1 Wood (6W -> 5W), repels Brute outside camp, preserves encounter_was_breached!
		var pulse_res: Dictionary = eg.try_activate_camp_defense(EldergroveForestArrival.CAMP_SITE_X)
		_check(bool(pulse_res.get("ok", false)) and int(pulse_res["affected_count"]) == 2 and bool(pulse_res.get("repelled_breach", false)) and eg.ledger.get_amount(&"wood") == 5, "Ward Pulse affects both mixed threats once for 1 Wood and repels Brute")
		_check(float(surv.threats[0]["stagger_remaining"]) > 0.0 and float(surv.threats[1]["stagger_remaining"]) > 0.0, "Both Brute and Raider receive independent stagger timers")
		_check(not surv.camp_breached and surv.encounter_was_breached, "Repelling Brute clears active breach while preserving encounter breach history")

		# Simultaneous mixed-threat committed attacks cannot bypass invulnerability window
		eg._update_night_survival(3.1) # expire stagger on both
		surv.threats[0]["x"] = 400.0
		surv.threats[1]["x"] = 402.0
		surv.restore_player_vitality()
		eg.player.global_position.x = 401.0
		var hits_before: int = _hit_signals
		eg._update_night_survival(0.05) # both enter WINDUP
		eg._update_night_survival(EldergroveNightSurvival.THREAT_ATTACK_WINDUP_SEC + 0.05) # both execute simultaneously
		_check(_hit_signals == hits_before + 1 and surv.get_player_vitality() == 2 and surv.is_player_invulnerable(), "Simultaneous mixed threats cannot deal multiple player hits in one invulnerability window")

		# Defeat Brute FIRST -> Raider survives, encounter stays ACTIVE, Brute actor hides, Raider actor stays visible
		eg._update_night_survival(0.5)
		eg.try_attack_threat(float(surv.threats[0]["x"]) - 16.0, 1)
		eg._update_night_survival(0.5)
		var kill_brute: Dictionary = eg.try_attack_threat(float(surv.threats[0]["x"]) - 16.0, 1)
		_check(bool(kill_brute.get("defeated", false)) and int(kill_brute["remaining_active_threats"]) == 1, "Defeating Gloom Brute leaves 1 active Ordinary Threat")
		_check(surv.is_encounter_active() and _defeat_signals == 1 and _resolved_signals == 0, "Encounter stays active after Brute defeat while Raider survives")
		_check(pres.get_visible_threat_count() == 1 and not brute_actor.visible and raider_actor.visible, "Presenter hides defeated Brute while keeping surviving Raider visible")

		# Defeated Brute cannot be hit again; defeat final Raider -> resolves Day 5 ONCE with camp_breached == true!
		eg._update_night_survival(0.5)
		var kill_raider: Dictionary = eg.try_attack_threat(float(surv.threats[1]["x"]) - 16.0, 1)
		_check(bool(kill_raider.get("defeated", false)) and int(kill_raider["remaining_active_threats"]) == 0, "Defeating final Raider clears remaining threats")
		_check(not surv.is_encounter_active() and _defeat_signals == 2 and _resolved_signals == 1 and surv.is_day_resolved(5), "Mixed encounter resolves exactly once after all threats are defeated")
		_check(not surv.camp_breached and surv.encounter_was_breached and _last_resolved_breached, "encounter_resolved preserves camp_breached == true after Brute was repelled and defeated")
		_check(pres.get_visible_threat_count() == 0, "Presenter hides all threats after mixed encounter resolution")

		# Repair camp (2 -> 3 for 2W -> 3W left) & Sunrise must NOT double-resolve Day 5
		var rep_res: Dictionary = eg.try_repair_first_camp(EldergroveForestArrival.CAMP_SITE_X, true)
		_check(bool(rep_res.get("ok", false)) and eg.get_camp_integrity() == 3 and eg.ledger.get_amount(&"wood") == 3, "Camp repair [F] restores integrity 2 -> 3 cleanly")
		eg.time_manager.advance_time(eg.time_manager.get_current_phase_duration() - eg.time_manager.phase_elapsed + 1.0)
		_check(eg.time_manager.current_day == 6 and _resolved_signals == 1, "Sunrise does not double-resolve already-cleared Day 5 mixed encounter")

		# Save Day 5 resolved state under schema v2 and exit to Main for Continue verification
		_check(eg.save_game_state(SAVE_RESOLVED), "Saved Day 5 resolved state under SaveManager schema v2")
		_check(eg.return_to_main_menu(), "Exited Eldergrove cleanly to Main.tscn")
		_stage = 3
		_wait_frames = 0
		return false

	# Stage 3: Continue SAVE_RESOLVED
	if _stage == 3:
		if current_scene == null or current_scene.name != "Main":
			return false
		var main_node: Node = current_scene
		main_node.call("set_route_transition", Callable())
		Engine.set_meta("crownfall_menu_save_path", SAVE_RESOLVED)
		main_node.set("_route_started", false)
		main_node.call("_on_continue_button_pressed")
		_stage = 4
		_wait_frames = 0
		return false

	# Stage 4: Continue does not replay resolved Day 5 mixed encounter & SaveManager schema stays v2
	if _stage == 4:
		if current_scene == null or not (current_scene is EldergroveForestArrival):
			return false
		var eg2: EldergroveForestArrival = current_scene as EldergroveForestArrival
		eg2.time_manager.auto_advance = false
		_check(eg2.is_restored_from_continue() and eg2.night_survival.is_day_resolved(5), "Continue restored resolved Day 5 state cleanly")
		eg2._update_night_survival(0.5)
		_check(not eg2.night_survival.is_encounter_active() and eg2.threat_presenter.get_visible_threat_count() == 0, "Continue does NOT replay resolved Day 5 mixed encounter")
		_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager schema version remains v2")

		_cleanup()
		print("PASS: All %d N613 Mixed-Archetype Encounters checks completed with 0 failures." % _checks)
		quit(0)
		return true

	return false
