# Crownfall — N5 Chapter I Implementation Roadmap

**Status (updated 2026-12-18):** N5.0–N5.6 and N6.0–N6.18 (including N6.16 combat audio, N6.17 Ward Pulse audio, and N6.18 Eldergrove ambient forest soundscape @ `a88df0a`) are IMPLEMENTED & MERGED on `main` @ `d71cdfc`; N6.19 (Dynamic Eldergrove Ambient Soundscape) is under review on branch `feature/n619-dynamic-eldergrove-ambient` (see [`N619_IMPLEMENTATION_REPORT.md`](N619_IMPLEMENTATION_REPORT.md)). Stage-3 vessel readiness != Set Sail != voyage != Eldergrove arrival.
**Base `main` SHA audited:** `d71cdfc64cf341699e29bd74f28d856a409082ae` (2026-12-18; N6.18 merge + README update)
**Owner decisions docket:** [`N5_OWNER_DECISIONS.md`](N5_OWNER_DECISIONS.md)
**Candidate beat sheet (DRAFT / NON-CANON):** [`../CHAPTER_01_BEAT_SHEET.md`](../CHAPTER_01_BEAT_SHEET.md)

---

## 1. Source-Audited Chapter I Gameplay Anchor Matrix (CP1)

All anchors below were verified directly against `scripts/world/ForgottenShoreSession.gd`, `ProgressionState.gd`, `TimeManager.gd`, `NightEncounterManager.gd`, `SpecialistDomain.gd`, `ResearchManager.gd`, `BuildingManager.gd`, and `data/specialists.json`.

| Beat ID | Gameplay anchor | Trigger | Authoritative owner | Idempotency | Save/load behavior | Player control | Recovery | Smallest missing integration | Risk |
|---|---|---|---|---|---|---|---|---|---|
| `ch1_01_arrival` | `PrologueShell` (`pl_09`) → `PrologueHandoffBridge` → `ForgottenShoreSession._ready()` | Fresh session init (`is_session_initialized() == true`, `was_loaded_from_save_on_start() == false`) | `PrologueHandoffBridge` + `ForgottenShoreSession` | One-shot token consumed on ack | Suppressed on Continue (`_loaded_from_save_on_start == true`) | Normal after `pl_09` handoff | Unload/cancel invalidates token | None (already covered by N4.5-C) | Duplicate intro if added again |
| `ch1_02_foothold` | `BuildingManager.wall_state_changed`, `WALL_ID = "wall_east_01"`, `NPCPopulationManager` | Pending `D-N5-01` (rec: `wall_east_01` reaches `STANDING`) | `BuildingManager` | In-session `NarrativeState` + existing wall state check | Silent on Continue when wall already standing / `day_count > 1` | Normal or brief `DialoguePanel` lock | Wall damaged/rebuilt does not re-fire | Narrow N5.0 observer in `ForgottenShoreSession` | Firing on load if not gated by `_is_restoring_save` |
| `ch1_03_first_night` | `TimeManager` (`sunset_started`/`night_started`/`sunrise_reached`), `NightEncounterManager.night_encounter_resolved(survived, wall_held)` | Day 1 night resolution (`completed_day == 1` sunrise) | `TimeManager` + `NightEncounterManager` | Checked once per Day 1 resolution; `NarrativeState.mark_completed()` | Silent on Continue when `day_count >= 2` | Unchanged during combat; brief non-blocking/skippable resolution | Both `survived=true` and `BREACH_PENALTY` advance (no soft-lock) | Connect `night_encounter_resolved` in N5.0 observer | Soft-lock or duplicate state machine if copied |
| `ch1_04_after_dawn` | `ForgottenShoreSession._on_sunrise_reached()` & `_on_night_resolved()` (`ReignState.ACTIVE` / `BREACH_PENALTY`) | Day 1 sunrise outcome (pending `D-N5-02`: fold into `ch1_03` vs separate `daylight_started(2)`) | `ForgottenShoreSession` | Single firing on Day 1 dawn | Silent on Continue when `day_count >= 2` | Normal (must not trap player after breach) | Autosave already runs on sunrise; reload resumes Day 2 | None if folded into `ch1_03` (`D-N5-02` Option A) | Duplicate HUD banner + dialogue fatigue |
| `ch1_05_scientist` | `SpecialistDomain` (`specialist_discovered`/`specialist_recruited`), `ProgressionState` (`FACT_SCIENTIST_DISCOVERED`/`RECRUITED`), `world_x = -1010.0`, `hut_scientist_01` | `specialist_discovered("scientist")` / `specialist_recruited("scientist")` | `SpecialistDomain` + `ProgressionState` | `ProgressionState.record_fact()` is idempotent | Silent on Continue when facts already present | Normal / brief skippable line | Optional — leaving without Scientist stays valid | Narrow listener on `SpecialistDomain` signals | Accidentally gating ship repair on Scientist |
| `ch1_06_research` | `ResearchManager` (`research_started`/`research_completed`), gated by `FACT_SCIENTIST_RECRUITED` | First `research_started` / `research_completed` | `ResearchManager` | `ResearchManager.is_completed()` + `NarrativeState` | Silent on Continue when `get_completed_tech_ids().size() > 0` | Normal | Optional — never blocks ship repair/departure | Narrow listener on `ResearchManager` signals | Creating hidden research requirement for ship |
| `ch1_07_prepare_vessel` | `ForgottenShoreSession._on_player_interact_shipwreck()` (`SHIPWRECK_X = -1350`, `shipwreck_stage` 0→3), `ProgressionState.FACT_FORGOTTEN_SHORE_VESSEL_READY` | `ProgressionState.fact_recorded(FACT_FORGOTTEN_SHORE_VESSEL_READY)` | `ForgottenShoreSession` + `ProgressionState` | `record_fact` idempotent at `shipwreck_stage >= 3` | Silent on Continue when `has_fact(FACT_FORGOTTEN_SHORE_VESSEL_READY)` | Normal | Readiness != departure != Chapter I end | Listen to `progression.fact_recorded` for vessel-ready fact | Treating vessel readiness as Chapter I completion |
| `ch1_08_departure` | `ForgottenShoreSession._on_player_interact_shipwreck()` (`shipwreck_stage >= 3` → `ReignState.ISLAND_CLEARED`), `ProgressionState.FACT_ELDERGROVE_REACHED` | Set Sail → voyage → Eldergrove arrival & control handoff | `ForgottenShoreSession` + future Eldergrove handoff | One-shot handoff token (mirroring N4.5-C) | Must not record `FACT_ELDERGROVE_REACHED` before arrival init | Locked during voyage, restored on Eldergrove arrival | Failed load/cancel leaves Forgotten Shore save intact | Dedicated voyage + Eldergrove arrival slice (N5.5) | Recording Chapter I complete at Set Sail instead of arrival |

---

## 2. Beat-by-Beat Readiness Classification (CP2)

| Beat ID | Candidate Name | Classification | Notes |
|---|---|---|---|
| `ch1_01_arrival` | The Stranded | **ALREADY COVERED BY EXISTING GAMEPLAY** | N4.5-C `pl_09` + two-stage handoff already returns control on Forgotten Shore. |
| `ch1_02_foothold` | A Place to Survive | **NEEDS OWNER DECISION** | Blocked on `D-N5-01` (exact early-game trigger) and `D-N5-03` (text scope). |
| `ch1_03_first_night` | The First Night | **READY FOR IMPLEMENTATION** | Authoritative `NightEncounterManager.night_encounter_resolved` supports both defense & breach recovery. |
| `ch1_04_after_dawn` | After the Night | **FOLDED INTO N5.2** | `D-N5-02` Option A approved (2026-11-20): folded into `ch1_03_first_night` Day 1 sunrise resolution; no separate `daylight_started(2)` trigger. |
| `ch1_05_scientist` | A Different Kind of Knowledge | **OPTIONAL / NON-BLOCKING** | Anchored on `SpecialistDomain` signals & `ProgressionState` facts; never required to finish Chapter I. |
| `ch1_06_research` | Signs of the Past | **OPTIONAL / NON-BLOCKING** | Anchored on `ResearchManager`; specialist-gated, never required for ship repair/departure. |
| `ch1_07_prepare_vessel` | The Way Forward | **READY FOR IMPLEMENTATION** | Anchored on `FACT_FORGOTTEN_SHORE_VESSEL_READY`; distinct from Set Sail and Chapter I end. |
| `ch1_08_departure` | Beyond the Shore | **SEPARATE FUTURE SLICE** | Requires Eldergrove arrival scene & two-stage handoff (`D-N5-05`, Slice N5.5). |

---

## 3. Small-PR N5 Implementation Slices (CP4)

Every slice below is independently reviewable, preserves `SaveManager` schema v2, avoids generic quest/event frameworks, and forbids firing narrative beats during silent save restoration.

### Slice N5.0 — Chapter I Narrative Integration Boundary (**IMPLEMENTED & MERGED** on `main` @ `ba2deb2`, see [`N50_IMPLEMENTATION_REPORT.md`](N50_IMPLEMENTATION_REPORT.md))
- **Objective:** Add a narrow, session-owned narrative observer (`scripts/narrative/ChapterOneNarrativeAdapter.gd`, instantiated by `ForgottenShoreSession`) wired to existing `DialoguePanel` + `NarrativeState` with a strict `restore_silent` guard during `load_game_state()`.
- **Files likely to change:** new `scripts/narrative/ChapterOneNarrativeAdapter.gd`, minimal hook in `scripts/world/ForgottenShoreSession.gd`, new `tests/test_n50_chapter1_boundary.gd`, `tests/run_all.sh`, `.github/workflows/godot-ci.yml`.
- **Authoritative state/signal:** `ForgottenShoreSession._is_restoring_save` (or `load_game_state` guard), `NarrativeState`.
- **Tests:** Adapter attaches cleanly, suppresses all triggers during Continue/reload, releases `PlayerControlLock` on teardown/unload, zero SaveManager schema changes, real user files byte-exact.
- **Out of scope:** Authored story beats, quest journal, event bus, save schema changes.
- **Dependencies:** `D-N5-04` (recommended default Option A).

### Slice N5.1 — First Foothold Milestone (`ch1_02_foothold`) — **IMPLEMENTED & MERGED** on `main` @ `90058ec` (see [`N51_IMPLEMENTATION_REPORT.md`](N51_IMPLEMENTATION_REPORT.md))
- **Objective:** Trigger one short, skippable foothold beat when the approved early-game milestone completes.
- **Files likely to change:** `scripts/narrative/ChapterOneNarrativeAdapter.gd`, `scripts/narrative/ChapterOneBeats.gd` (data-only), `tests/test_n51_foothold_beat.gd`, runner/CI.
- **Authoritative state/signal:** `BuildingManager.wall_state_changed` (if `D-N5-01` Option A approved).
- **Save/load & recovery:** Suppressed on Continue if `building_mgr.is_standing(WALL_ID)` or `day_count > 1`; wall destruction/rebuild never re-triggers.
- **Dependencies:** N5.0 + owner approval of `D-N5-01` and `D-N5-03`.

### Slice N5.2 — Mandatory First-Night Resolution (`ch1_03_first_night`; `ch1_04_after_dawn` folded in) — **IMPLEMENTED & MERGED** on `main` @ `1285e13` (see [`N52_IMPLEMENTATION_REPORT.md`](N52_IMPLEMENTATION_REPORT.md))
- **Objective:** Trigger exactly-once first-night resolution after Day 1 night ends, supporting both defense success (`survived=true`) and breach recovery (`ReignState.BREACH_PENALTY`) without soft-locking.
- **Files likely to change:** `ChapterOneNarrativeAdapter.gd`, `ChapterOneBeats.gd`, `tests/test_n52_first_night_narrative.gd`, runner/CI.
- **Authoritative state/signal:** `NightEncounterManager.night_encounter_resolved(survived, wall_held)` + `TimeManager.sunrise_reached(completed_day)`.
- **Save/load & recovery:** Suppressed on Continue when `day_count >= 2`; sunrise autosave & breach recovery remain untouched.
- **Dependencies:** N5.0 + owner approval of `D-N5-02`.

### Slice N5.3 — Optional Scientist & Research Integration (`ch1_05_scientist`, `ch1_06_research`) — **IMPLEMENTED & MERGED** on `main` @ `5abf2d1` (PR #41; see [`N53_IMPLEMENTATION_REPORT.md`](N53_IMPLEMENTATION_REPORT.md))
- **Objective:** Wire optional discovery/recruitment (`SpecialistDomain`) and first-research (`ResearchManager`) beats without gating ship repair or inventing Scientist/Relic/Shrine lore.
- **Files likely to change:** `ChapterOneNarrativeAdapter.gd`, `ChapterOneBeats.gd`, `tests/test_n53_scientist_research_narrative.gd`, runner/CI.
- **Authoritative state/signal:** `SpecialistDomain.specialist_discovered`, `SpecialistDomain.specialist_recruited`, `ResearchManager.research_started`/`research_completed`, `ProgressionState` facts.
- **Tests:** Verify departure remains reachable with Scientist undiscovered/unrecruited and zero research completed; verify research remains gated behind `FACT_SCIENTIST_RECRUITED`.
- **Dependencies:** N5.0.

### Slice N5.4 — Vessel Readiness & Departure Setup (`ch1_07_prepare_vessel`) — **IMPLEMENTED & MERGED** on `main` @ `0cc3462` (PR #42; see [`N54_IMPLEMENTATION_REPORT.md`](N54_IMPLEMENTATION_REPORT.md))
- **Objective:** Acknowledge vessel readiness when `shipwreck_stage == 3` records `FACT_FORGOTTEN_SHORE_VESSEL_READY`, keeping readiness distinct from Set Sail and Chapter I completion.
- **Files likely to change:** `ChapterOneNarrativeAdapter.gd`, `ChapterOneBeats.gd`, `tests/test_n54_vessel_readiness_narrative.gd`, runner/CI.
- **Authoritative state/signal:** `ProgressionState.fact_recorded` (`FACT_FORGOTTEN_SHORE_VESSEL_READY`).
- **Save/load & recovery:** Suppressed on Continue when fact already exists; `FACT_ELDERGROVE_REACHED` remains false.
- **Dependencies:** N5.0.

### Slice N5.5 — Voyage & Eldergrove Forest Arrival (`ch1_08_departure`) — **IMPLEMENTED & MERGED** on `main` @ `287feeb` (PR #43; see [`N55_IMPLEMENTATION_REPORT.md`](N55_IMPLEMENTATION_REPORT.md))
- **Objective:** Replace the current Set Sail victory-banner dead end with a distinct departure → voyage → Eldergrove Forest arrival handoff that records `FACT_ELDERGROVE_REACHED` and completes Chapter I **only** after the Eldergrove scene initializes and returns control.
- **Files likely to change:** `ForgottenShoreSession.gd`, narrow Eldergrove handoff bridge/scene, `tests/test_n55_eldergrove_handoff.gd`, runner/CI.
- **Save/load & recovery:** Failed transition or cancellation leaves Forgotten Shore save intact and never records `FACT_ELDERGROVE_REACHED`.
- **Dependencies:** N5.4 + owner approval of `D-N5-05`.

### Slice N5.6 — Island-Aware Continue & Save Restoration — **IMPLEMENTED & MERGED** on `main` @ `1ea1141` (see [`N56_IMPLEMENTATION_REPORT.md`](N56_IMPLEMENTATION_REPORT.md))
- **Objective:** Route Continue to `EldergroveForest.tscn` when the validated SaveManager v2 payload contains `ProgressionState.FACT_ELDERGROVE_REACHED`, restoring progression facts and era via a dedicated Continue path separate from the N5.5 one-shot departure handoff.
- **Files changed:** `scripts/core/Main.gd`, `scripts/world/EldergroveForestArrival.gd`, `tests/test_n56_island_continue.gd`, `tests/run_all.sh`, `.github/workflows/godot-ci.yml`.
- **Save/load & recovery:** `SaveManager` schema v2 untouched; legacy Forgotten Shore saves continue routing to `ForgottenShore.tscn`; invalid/failed restorations never overwrite disk saves and always restore player control.


### Slice N6.18 — Eldergrove Ambient Forest Soundscape (**IMPLEMENTED & MERGED** on `main` @ `a88df0a`)
- **Objective:** Add a restrained continuous forest ambience bed to Eldergrove without changing gameplay, combat SFX, or SaveManager schema v2.
- **Architecture:** A dedicated AmbientPlayer AudioStreamPlayer uses a procedural AudioStreamGenerator; it is separate from the existing SFXPlayer + ShoreFX combat cue path. No binary audio asset, external dependency, or parallel combat audio manager is introduced.
- **Lifecycle:** Ambient playback starts with the Eldergrove scene, pauses/resumes with the SceneTree, and stops/releases its generator on _exit_tree(). Continue creates a fresh scene/player instance.
- **Tests:** tests/test_n618_eldergrove_ambient.gd verifies initialization, separate SFX ownership, pause/resume, teardown, and schema v2 invariance.
- **Out of scope:** Music, audio mixer/volume UI, biome transitions, gameplay/combat/economy changes.
- **Base:** 1c483048818f68f0e822230570138c99b1276f0c.
- **Implementation report:** N618_IMPLEMENTATION_REPORT.md.

### Slice N6.19 — Dynamic Eldergrove Ambient Soundscape (**IMPLEMENTED — PR REVIEW**)
- **Objective:** Upgrade the continuous procedural `EldergroveAmbientPlayer` with distinct Daylight, Sunset, and Night atmospheric profiles driven by `TimeManager` signals, smooth non-restarting parameter transitions, and silent Continue restoration synchronization without modifying `SaveManager` schema v2.
- **Architecture:** Extended `scripts/world/EldergroveAmbientPlayer.gd` with `PHASE_PROFILES`, `set_ambient_phase(phase, immediate)`, exponential transition smoothing (`advance_transition(delta)`), and allocation-free per-block linear sample ramping; wired `EldergroveForestArrival.gd` phase signal handlers and post-`apply_save_dict(payload, true)` hydration sync.
- **Tests:** `tests/test_n619_dynamic_eldergrove_ambient.gd` (62 checks) verifies profiles, invalid phase safety, smooth/interrupted transitions without playback restarts, silent Daylight/Sunset/Night Continue restoration, combat SFX isolation, pause/resume, teardown, and schema v2 invariance.
- **Base:** `d71cdfc64cf341699e29bd74f28d856a409082ae`.
- **Implementation report:** [`N619_IMPLEMENTATION_REPORT.md`](N619_IMPLEMENTATION_REPORT.md).

### Slice N6.20 — Audio Foundation, Original Soundtrack & Replacement Effects (**IMPLEMENTED — DRAFT PR #67, PENDING MANUAL LISTENING QA**)
- **Objective:** Introduce the `AudioManager` (`AudioDirector.gd`) + `AudioVoicePool.gd` bus/voice foundation, per-bus PauseMenu volume sliders, 6 chamber-arranged original music loops, 3 stereo environmental beds, and 25 rebuilt SFX cues stacked on N6.19 (`codex/audio-foundation`) without altering `SaveManager` schema v2 or gameplay mechanics.
- **Audit fixes applied:** Deduplicated `PauseMenu` `Resume [Esc]` UI click (preventing double `sfx_click` alongside `AudioDirector._bind_button`), separated Eldergrove combat `sfx_swing` (active-encounter whiff only) from confirmed non-lethal `sfx_hit` and lethal `sfx_threat_defeat` (silent on cooldown/inactive rejection), and recorded exact source-archive URLs, immutable GitHub commit SHAs, and SHA-256 checksums in `docs/audio/README.md`. N6.19/N6.20 ambient layering remains untouched pending manual listening QA.
- **Tests:** `tests/check_audio.py`, `tests/test_audio_foundation.gd` (including PauseMenu single-click regression), and `tests/test_n616_eldergrove_combat_audio.gd` (exact per-action combat event history assertions).
- **Implementation report:** [`../audio/README.md`](../audio/README.md).
