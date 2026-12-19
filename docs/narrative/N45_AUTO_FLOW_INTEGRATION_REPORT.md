# N4.5 Implementation Report — Automatic Prologue Flow Integration

**Status:** IMPLEMENTED (AUTOMATED CI VERIFICATION PENDING; MANUAL DESKTOP QA OUTSTANDING)
**Base `main` SHA:** `0c752f32e8190bf379495f2926ce709e5209454e`
**Branch:** `fix/n45-prologue-auto-flow`
**Engine:** `4.7.2.stable.official.ed1daf0bf`

## 1. Root Cause Found on `main`
While N4.5-A (`pl_07`–`pl_08`), N4.5-B (`pl_09`), and N4.5-C (`PrologueHandoffBridge` + `ShoreLandingLayer`) were already implemented and merged on `main`, two boundary methods in `scripts/narrative/PrologueShell.gd` still halted normal production progression:
1. `_finish_n44_boundary()` stopped at the N4.4 exploration completion overlay (`N4.4 Prologue exploration complete (pl_01-pl_06)...`) instead of automatically advancing into `start_voyage_sequence()` (`pl_07` → `pl_08`).
2. `_finish_n45a_boundary()` stopped at the N4.5-A shipwreck completion overlay instead of automatically advancing into `start_shore_handoff()` (`pl_09` → `ForgottenShore.tscn`).

As a result, players starting a real `New Game` could not reach `pl_07`–`pl_09`, could not transition into `ForgottenShore.tscn`, and never persisted `PlayerProfile.prologue_completed_once = true` without manually invoking internal methods.

## 2. Automatic Production Flow Changes
- **`scripts/narrative/PrologueShell.gd`:**
  - Added `AUTO_VOYAGE_META = "crownfall_prologue_auto_voyage"` and `AUTO_HANDOFF_META = "crownfall_prologue_auto_handoff"` (matching the existing `AUTOSTART_META` / `EXPLORATION_META` convention; both default to `true` in production).
  - Updated `_finish_n44_boundary()` to advance `_voyage_generation` and schedule `call_deferred("_auto_start_voyage_deferred", _voyage_generation)` when `_auto_voyage_enabled()` and `not _exit_started`, falling back safely to `_set_n44_boundary_status()` if disabled or if `start_voyage_sequence()` fails.
  - Updated `_finish_n45a_boundary()` to advance `_handoff_generation` and schedule `call_deferred("_auto_start_handoff_deferred", _handoff_generation)` when `_auto_handoff_enabled()` and `not _exit_started`, falling back safely to `_set_n45a_boundary_status()` if disabled or if `start_shore_handoff()` fails.
  - Preserved `PrologueHandoffBridge` two-stage handshake, `PlayerProfile` persistence timing (written only after `ForgottenShoreSession._ready()` confirms fresh-session initialization), Skip/Cancel/Exit teardown guards, Development Exit button, and `SaveManager.SCHEMA_VERSION == 2`.

## 3. Regression & Integration Testing
- **New end-to-end production test:** `tests/test_n45_full_new_game_flow.gd`
  - Boots real `scenes/main/Main.tscn`, triggers `CenterContainer/VBoxContainer/PlayButton`, enters `PrologueShell.tscn` with production defaults (all override metas cleared), drives `pl_01`–`pl_06` via `DialoguePanel` and real exploration inputs, verifies automatic progression through `pl_07` → `pl_08` → `pl_09` without calling any internal transition or boundary methods, verifies real `ForgottenShore.tscn` load, fresh-session initialization, `PrologueHandoffBridge` token consumption, `PlayerProfile.prologue_completed_once == true` written only after destination readiness, `SaveManager.SCHEMA_VERSION == 2`, and byte-exact preservation of real `user://player_profile.json` and `user://save_slot_0.json`.
  - Registered in `tests/run_all.sh` and `.github/workflows/godot-ci.yml`.
- **Legacy epoch-scoped boundary tests preserved (zero assertions weakened):**
  - `tests/test_n44d_vision_sequence.gd` and `tests/test_n44_full_flow.gd` explicitly set/clean `crownfall_prologue_auto_voyage = false` to preserve their N4.4 boundary assertions.
  - `tests/test_n45a_voyage_shipwreck.gd`, `tests/test_n45b_forgotten_shore_handoff.gd`, and `tests/test_n45c_real_handoff_integration.gd` explicitly set/clean `crownfall_prologue_auto_voyage = false` and `crownfall_prologue_auto_handoff = false` to preserve their isolated stage-by-stage assertions.

## 4. Verification Status Distinction
- **Sequence implementation (N4.5-A/B/C):** Previously implemented and merged on `main`.
- **Automatic production integration:** Implemented on `fix/n45-prologue-auto-flow`.
- **Automated verification:** Local static integrity (`tests/verify_repo_integrity.py`) and GitHub Actions CI (`Godot 4.7.2` headless full regression suite + Xvfb visual evidence).
- **Manual desktop QA:** **NOT YET PERFORMED.** Interactive desktop playthrough from `Start New Game` through `pl_01`–`pl_09` into `ForgottenShore.tscn` (pacing, visual transitions, and returning-player `Play Prologue Again / Skip` check) remains required before release sign-off.
