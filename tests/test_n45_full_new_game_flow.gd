extends SceneTree

## N4.5 Full New Game Flow Integration Suite
##
## Drives the real production New Game entry path from Main.tscn through
## pl_01 -> pl_02 -> pl_03 -> pl_04 -> pl_05 -> pl_06 -> pl_07 -> pl_08 -> pl_09
## -> ForgottenShore.tscn -> destination acknowledgment -> PlayerProfile persistence.
##
## Strictly never invokes start_prologue(), start_voyage_sequence(),
## start_shore_handoff(), _finish_n44_boundary(), _finish_n45a_boundary(),
## _on_voyage_runner_completed(), or _on_handoff_runner_completed().

const MAIN_SCENE: String = "res://scenes/main/Main.tscn"
const PROLOGUE_SHELL_SCENE: String = "res://scenes/narrative/PrologueShell.tscn"
const FORGOTTEN_SHORE_SCENE: String = "res://scenes/world/ForgottenShore.tscn"

const TEST_DIR: String = "user://n45_full_new_game_flow_test"
const PROFILE_FIXTURE: String = "user://n45_full_new_game_flow_test/player_profile.json"
const SAVE_FIXTURE: String = "user://n45_full_new_game_flow_test/save_slot_0.json"
const REAL_PROFILE_PATH: String = PlayerProfile.DEFAULT_PROFILE_PATH

const MAX_WAIT_FRAMES: int = 2400

var _checks: int = 0
var _failures: int = 0
var _real_profile_snap: Dictionary = {}
var _real_save_snap: Dictionary = {}
var _cues: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if cond:
		print("PASS: " + msg)
		return true
	_failures += 1
	printerr("TEST FAILURE: [test_n45_full_new_game_flow] " + msg)
	return false


func _snapshot_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "bytes": PackedByteArray()}
	return {"exists": true, "bytes": FileAccess.get_file_as_bytes(path)}


func _verify_file_unchanged(path: String, snap: Dictionary, label: String) -> void:
	var after: Dictionary = _snapshot_file(path)
	var same: bool = bool(after["exists"]) == bool(snap["exists"]) and PackedByteArray(after["bytes"]) == PackedByteArray(snap["bytes"])
	_check(same, label)


func _read_fixture_completed() -> bool:
	var profile := PlayerProfile.new()
	profile.set_profile_path(PROFILE_FIXTURE)
	profile.load_profile()
	return profile.is_prologue_completed_once()


func _setup_fixtures() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	for p: String in [PROFILE_FIXTURE, PROFILE_FIXTURE + ".bak", PROFILE_FIXTURE + ".tmp", SAVE_FIXTURE, SAVE_FIXTURE + ".bak", SAVE_FIXTURE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var f := FileAccess.open(PROFILE_FIXTURE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"schema_version": 1, "prologue_completed_once": false}, "\t"))
		f.close()
	PrologueHandoffBridge.invalidate_pending("n45_full_flow_setup")
	EldergroveHandoffBridge.invalidate_pending("n45_full_flow_setup")
	# Ensure production defaults — no Prologue boundary overrides set.
	for key: String in [
		"crownfall_prologue_autostart",
		"crownfall_prologue_exploration",
		"crownfall_prologue_auto_voyage",
		"crownfall_prologue_auto_handoff",
		"crownfall_prologue_stage_texture",
		"crownfall_load_on_start",
	]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)
	Engine.set_meta("crownfall_profile_path", PROFILE_FIXTURE)
	Engine.set_meta("crownfall_menu_save_path", SAVE_FIXTURE)


func _cleanup_all() -> void:
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("interact")
	PrologueHandoffBridge.invalidate_pending("n45_full_flow_cleanup")
	EldergroveHandoffBridge.invalidate_pending("n45_full_flow_cleanup")
	for p: String in [PROFILE_FIXTURE, PROFILE_FIXTURE + ".bak", PROFILE_FIXTURE + ".tmp", SAVE_FIXTURE, SAVE_FIXTURE + ".bak", SAVE_FIXTURE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)
	for key: String in [
		"crownfall_prologue_autostart",
		"crownfall_prologue_exploration",
		"crownfall_prologue_auto_voyage",
		"crownfall_prologue_auto_handoff",
		"crownfall_prologue_stage_texture",
		"crownfall_profile_path",
		"crownfall_menu_save_path",
		"crownfall_load_on_start",
	]:
		if Engine.has_meta(key):
			Engine.remove_meta(key)


func _on_cue_observed(cue_id: String) -> void:
	_cues.append(cue_id)


func _teleport_explorer(explorer: Node2D, x: float) -> void:
	explorer.position.x = x


func _press_interact_until(cond: Callable, max_attempts: int = 30) -> bool:
	for _i: int in range(max_attempts):
		Input.action_release("interact")
		await process_frame
		Input.action_press("interact")
		await process_frame
		await process_frame
		if bool(cond.call()):
			Input.action_release("interact")
			await process_frame
			return true
	Input.action_release("interact")
	await process_frame
	return bool(cond.call())


func _run() -> void:
	_real_profile_snap = _snapshot_file(REAL_PROFILE_PATH)
	_real_save_snap = _snapshot_file(SaveManager.DEFAULT_SAVE_PATH)

	_setup_fixtures()
	_check(SaveManager.SCHEMA_VERSION == 2, "SaveManager.SCHEMA_VERSION remains 2")
	_check(not _read_fixture_completed(), "Initial temporary PlayerProfile has prologue_completed_once = false")

	# 1. Instantiate real Main.tscn and trigger Start New Game via its actual UI button
	change_scene_to_file(MAIN_SCENE)
	var main_node: Control = null
	for _i: int in range(180):
		if current_scene != null and current_scene.name == "Main":
			main_node = current_scene as Control
			break
		await process_frame
	if not _check(main_node != null, "Real Main.tscn loaded"):
		_finish()
		return

	var play_btn: Button = main_node.get_node_or_null("CenterContainer/VBoxContainer/PlayButton") as Button
	if not _check(play_btn != null and play_btn.visible, "Main menu PlayButton (Start New Game) exists and is visible"):
		_finish()
		return

	play_btn.pressed.emit()

	# 2. Verify routing into real PrologueShell.tscn with production autostart
	var shell: Control = null
	for _i: int in range(180):
		if current_scene != null and current_scene.scene_file_path == PROLOGUE_SHELL_SCENE:
			shell = current_scene as Control
			break
		await process_frame
	if not _check(shell != null and shell.scene_file_path == PROLOGUE_SHELL_SCENE, "New Game routed to real PrologueShell.tscn"):
		_finish()
		return

	shell.call("set_cue_player", Callable(self, "_on_cue_observed"))
	var state: NarrativeState = shell.call("narrative_state") as NarrativeState
	var panel: DialoguePanel = shell.call("dialogue_panel") as DialoguePanel
	_check(bool(shell.call("is_sequence_running")) and String(shell.call("current_beat_id")) == PrologueBeats.BEAT_IDS[0], "pl_01 auto-started via production New Game entry")

	# 3. Advance pl_01 and pl_02 through normal DialoguePanel progression until pl_03 exploration begins
	for _i: int in range(MAX_WAIT_FRAMES):
		if bool(shell.call("in_exploration")) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_03_WANDERER:
			break
		if panel != null and panel.is_open():
			panel.advance()
		await process_frame

	_check(state.is_completed(PrologueBeats.BEAT_IDS[0]) and state.is_completed(PrologueBeats.BEAT_IDS[1]), "pl_01 and pl_02 completed through normal runtime")
	_check(bool(shell.call("in_exploration")) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_03_WANDERER, "Exploration pl_03 activated automatically after pl_02")

	# Close pl_03 intro dialogue
	for _i: int in range(60):
		if panel == null or not panel.is_open():
			break
		panel.advance()
		await process_frame

	var stage: PrologueExplorationStage = shell.call("exploration_stage") as PrologueExplorationStage
	var explorer: Node2D = stage.explorer() as Node2D if stage != null else null
	if not _check(stage != null and explorer != null, "Exploration stage and explorer initialized for pl_03"):
		_finish()
		return

	# 4. pl_03: move right using real input until handoff completes pl_03 -> pl_04
	Input.action_press("move_right")
	for _i: int in range(MAX_WAIT_FRAMES):
		if state.is_completed(PrologueBeats.PL_03_WANDERER) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_04_REPEATED_MARK:
			break
		await process_frame
	Input.action_release("move_right")
	_check(state.is_completed(PrologueBeats.PL_03_WANDERER) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_04_REPEATED_MARK, "pl_03 completed via movement input and activated pl_04")

	# 5. pl_04: inspect two distinct marked objects using interact input
	var inspectables: PrologueMarkInspectables = stage.inspectables()
	_teleport_explorer(explorer, 430.0)
	var first_inspected: bool = await _press_interact_until(func() -> bool: return inspectables != null and inspectables.distinct_inspected_count() == 1)
	_check(first_inspected, "pl_04 first marked object inspected")

	_teleport_explorer(explorer, 630.0)
	var second_opened: bool = await _press_interact_until(func() -> bool: return panel != null and panel.is_open())
	_check(second_opened, "pl_04 second distinct marked object inspected and recognition dialogue opened")

	for _i: int in range(60):
		if state.is_completed(PrologueBeats.PL_04_REPEATED_MARK) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_05_FORGOTTEN_RUINS:
			break
		if panel != null and panel.is_open():
			panel.advance()
		await process_frame
	_check(state.is_completed(PrologueBeats.PL_04_REPEATED_MARK) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_05_FORGOTTEN_RUINS, "pl_04 completed and activated pl_05")

	# 6. pl_05: traverse ruins zones and reach altar threshold
	var ruins: PrologueRuinsEnvironment = stage.ruins()
	_teleport_explorer(explorer, 1500.0)
	for _i: int in range(60):
		if ruins != null and ruins.zone_state() == PrologueRuinsEnvironment.ZONE_INTERIOR_PASSAGE:
			break
		await process_frame
	_teleport_explorer(explorer, 1830.0)
	for _i: int in range(60):
		if ruins != null and ruins.is_chamber_revealed():
			break
		await process_frame
	_teleport_explorer(explorer, 1980.0)
	Input.action_press("move_right")
	for _i: int in range(MAX_WAIT_FRAMES):
		if state.is_completed(PrologueBeats.PL_05_FORGOTTEN_RUINS) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_06_CROWNS_CALL:
			break
		await process_frame
	Input.action_release("move_right")
	_check(state.is_completed(PrologueBeats.PL_05_FORGOTTEN_RUINS) and String(shell.call("active_exploration_beat")) == PrologueBeats.PL_06_CROWNS_CALL, "pl_05 completed at altar threshold and activated pl_06")

	# 7. pl_06: interact with crown, allow vision sequence, advance post-vision dialogue
	_teleport_explorer(explorer, ruins.altar_x())
	for _i: int in range(60):
		if ruins.is_crown_prompt_visible():
			break
		await process_frame
	var crown_triggered: bool = await _press_interact_until(func() -> bool: return ruins.is_crown_consumed() and bool(shell.call("is_awakening_handoff_active")))
	_check(crown_triggered, "pl_06 crown interaction triggered awakening/vision sequence")

	for _i: int in range(MAX_WAIT_FRAMES):
		if panel != null and panel.is_open():
			break
		await process_frame
	_check(panel != null and panel.is_open(), "pl_06 post-vision dialogue opened after vision fragments")

	# Advance post-vision dialogue to complete pl_06
	for _i: int in range(60):
		if state.is_completed(PrologueBeats.PL_06_CROWNS_CALL):
			break
		if panel != null and panel.is_open():
			panel.advance()
		await process_frame
	_check(state.is_completed(PrologueBeats.PL_06_CROWNS_CALL) and state.completed_count() == 6, "pl_06 completed exactly once (6/9 beats)")
	_check(not _read_fixture_completed(), "PlayerProfile remains false after pl_06 completion")

	# 8. Verify pl_07 starts AUTOMATICALLY (no start_voyage_sequence call)
	var saw_pl07: bool = false
	for _i: int in range(120):
		if bool(shell.call("is_voyage_active")) and String(shell.call("active_voyage_beat")) == PrologueBeats.PL_07_UNFINISHED_JOURNEY:
			saw_pl07 = true
			break
		await process_frame
	_check(saw_pl07, "pl_07 started automatically after pl_06 without manual transition calls")
	_check(not _read_fixture_completed(), "PlayerProfile remains false during pl_07")

	# 9. Verify pl_08 follows AUTOMATICALLY
	var saw_pl08: bool = false
	for _i: int in range(MAX_WAIT_FRAMES):
		if bool(shell.call("is_voyage_active")) and String(shell.call("active_voyage_beat")) == PrologueBeats.PL_08_SHIPWRECK:
			saw_pl08 = true
			break
		await process_frame
	_check(saw_pl08 and state.is_completed(PrologueBeats.PL_07_UNFINISHED_JOURNEY), "pl_08 started automatically after pl_07 completed")
	_check(not _read_fixture_completed(), "PlayerProfile remains false during pl_08")

	# 10. Verify pl_09 starts AUTOMATICALLY and displays real Forgotten Shore landing presentation
	var saw_pl09: bool = false
	var saw_landing_visible: bool = false
	var saw_crown_visible: bool = false
	var saw_exact_title: bool = false
	var profile_false_during_pl09: bool = true
	var shore_scene: Node = null

	for _i: int in range(MAX_WAIT_FRAMES):
		if is_instance_valid(shell) and current_scene == shell:
			if bool(shell.call("is_handoff_active")):
				saw_pl09 = true
				if bool(shell.call("is_shore_landing_visible")):
					saw_landing_visible = true
				if bool(shell.call("is_shore_crown_visible")):
					saw_crown_visible = true
				if String(shell.call("shore_title_text")) == "CHAPTER I — FORGOTTEN SHORE":
					saw_exact_title = true
				if _read_fixture_completed():
					profile_false_during_pl09 = false
		if current_scene != null and current_scene.scene_file_path == FORGOTTEN_SHORE_SCENE:
			shore_scene = current_scene
			break
		await process_frame

	# Allow one frame to settle after ForgottenShore._ready()
	await process_frame

	_check(saw_pl09, "pl_09 started automatically after pl_08 without manual start_shore_handoff call")
	_check(saw_landing_visible and saw_crown_visible and saw_exact_title, "Real Forgotten Shore landing presentation observed (overlay, crown continuity, 'CHAPTER I — FORGOTTEN SHORE')")
	_check(profile_false_during_pl09, "PlayerProfile remained false throughout pl_09 before destination acknowledgment")
	_check(_cues.has(PrologueBeats.CUE_PL07_DEPARTURE) and _cues.has(PrologueBeats.CUE_PL08_SHIPWRECK) and _cues.has(PrologueBeats.CUE_PL09_CHAPTER_TITLE), "Observed pl_07, pl_08, and pl_09 cues in full automatic run")

	# 11. Verify real ForgottenShore.tscn loaded, initialized fresh, consumed handoff token, and persisted profile
	_check(shore_scene != null and shore_scene.scene_file_path == FORGOTTEN_SHORE_SCENE, "Real ForgottenShore.tscn loaded as current_scene")
	if shore_scene != null:
		_check(bool(shore_scene.call("is_session_initialized")), "ForgottenShoreSession initialized cleanly")
		_check(not bool(shore_scene.call("was_loaded_from_save_on_start")), "ForgottenShoreSession started as fresh session (not Continue)")
		_check(
			shore_scene.get_node_or_null("Player") != null
			and shore_scene.get_node_or_null("TimeManager") != null
			and shore_scene.get_node_or_null("ClockHUD") != null,
			"ForgottenShore required gameplay nodes (Player, TimeManager, ClockHUD) exist"
		)
	_check(not PrologueHandoffBridge.has_pending_intent(), "One-shot PrologueHandoffBridge token consumed after destination initialization")
	var last_res: Dictionary = PrologueHandoffBridge.last_result()
	_check(bool(last_res.get("ok", false)) and bool(last_res.get("persisted", false)), "PrologueHandoffBridge recorded successful destination acknowledgment and persistence")
	_check(_read_fixture_completed(), "PlayerProfile.prologue_completed_once persisted as true AFTER ForgottenShore initialization")
	var dup_ack: Dictionary = PrologueHandoffBridge.acknowledge_destination_ready(FORGOTTEN_SHORE_SCENE, true, false)
	_check(not bool(dup_ack.get("ok", true)), "Duplicate destination acknowledgment rejected after real handoff")

	_finish()


func _finish() -> void:
	_cleanup_all()
	_verify_file_unchanged(REAL_PROFILE_PATH, _real_profile_snap, "Real user://player_profile.json remains byte-exact untouched")
	_verify_file_unchanged(SaveManager.DEFAULT_SAVE_PATH, _real_save_snap, "Real user://save_slot_0.json remains byte-exact untouched")
	if _failures == 0:
		print("PASS: All %d N45 Full New Game Flow checks completed with 0 failures." % _checks)
		quit(0)
	else:
		printerr("FAIL: N45 Full New Game Flow finished with %d failures out of %d checks." % [_failures, _checks])
		quit(1)
