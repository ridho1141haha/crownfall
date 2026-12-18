# Crownfall — N6.15 Implementation Report: Player Dodge & Evasion

**Milestone:** N6.15 — Player Dodge & Evasion
**Branch:** `feature/n615-player-dodge-evasion`
**Base `main` SHA:** `22ecd953285ccfaa1865c6b38dd85f0dbb0ef02c`
**Engine Target:** Godot `4.7.2.stable.official.ed1daf0bf` (`gl_compatibility`)
**Save Schema:** `SaveManager.SCHEMA_VERSION == 2` (unchanged)

---

## 1. Objective & Summary

N6.15 adds a deliberate, deterministic horizontal dodge action to `PlayerController` that pairs directly with N6.14's committed enemy attack sequence (`APPROACH -> WINDUP -> ATTACK -> RECOVERY -> APPROACH`). The player gains a responsive, readable defensive option during threat windup without adding stamina/resource economies, duplicating movement or combat state machines, or trivializing enemy pressure.

---

## 2. Dodge Tuning Values & Design Rationale

Implemented as centralized constants inside `scripts/player/Player.gd` (`PlayerController`):

| Constant | Value | Rationale |
|---|---|---|
| `DODGE_SPEED` | `420.0 px/s` | `1.75x` normal `move_speed` (`240.0 px/s`), creating a clear horizontal burst without crossing the entire clearing (`1520 px`). |
| `DODGE_DURATION_SEC` | `0.22 s` | Produces a deterministic `92.4 px` travel burst (`420.0 * 0.22`), strictly shorter than enemy `THREAT_ATTACK_WINDUP_SEC` (`0.65 s`) so the player can react cleanly and clear `THREAT_ATTACK_EXECUTION_RANGE` (`40.0 px`) with comfortable margin. |
| `DODGE_DEFENSE_WINDOW_SEC` | `0.12 s` | Short active evasion window covering the opening ~55% of the burst (`~11%` of the full `1.07 s` dodge + cooldown cycle). Justified by N6.12/N6.13 multi-threat and boundary-pressure encounters where a well-timed late dodge slips through a strike frame, while leaving the dodge tail (`0.12 s..0.22 s`) and entire cooldown (`0.85 s`) vulnerable. Kept strictly separate from `player_invuln_remaining` (`1.2 s` hit / `2.0 s` retreat). |
| `DODGE_COOLDOWN_SEC` | `0.85 s` | Applied when the dodge burst completes (`1.07 s` full cycle vs `1.79 s` threat attack cycle), preventing unlimited dodge spam in multi-threat encounters while allowing one deliberate dodge per enemy windup. |

---

## 3. Authoritative Implementation & Wiring

### Input Mapping (`project.godot`)
- Added dedicated `dodge` input action bound to `Shift` (`KEY_SHIFT`) and `L` (`KEY_L`), avoiding all existing bindings (`A/D`, `Left/Right`, `E`, `Q`, `R`, `B`, `F`, `K`, `Space`, `T`, `Enter`, `J`).

### Movement & Gating (`scripts/player/Player.gd`)
- `PlayerController` owns dodge state directly inside its existing `_physics_process` / `_unhandled_input` flow (no parallel movement controller).
- **Direction resolution (`try_dodge`):** Uses current horizontal movement axis (`move_left`/`move_right`) when held; falls back to `facing_direction` when stationary or when opposing horizontal keys cancel out.
- **Control lock & pause enforcement (`can_dodge`):** Refuses activation whenever `_physics_process` or `_unhandled_input` is disabled (`PlayerControlLock`), `get_tree().paused == true`, dodge is already active, or cooldown is remaining. Key echo events (`allow_echo = false`) are ignored.
- **Large-delta safety:** Caps horizontal burst displacement to `minf(delta, _dodge_time_remaining) * DODGE_SPEED` and transitions cleanly to full `DODGE_COOLDOWN_SEC` without timer underflow, teleportation, or double activation.
- **Transient reset (`reset_dodge_state`):** Clears active dodge, defense window, cooldown, and horizontal velocity on spawn, Continue/load restoration, hit knockback, overwhelmed retreat, and scene teardown.

### Combat Integration (`scripts/survival/EldergroveNightSurvival.gd` & `scripts/world/EldergroveForestArrival.gd`)
- Extended `EldergroveNightSurvival.tick(delta, player_x, camp_built, player_dodge_defense_remaining = 0.0)` so `EldergroveForestArrival` passes `player.get_dodge_defense_remaining()` rather than a coarse boolean. Strikes resolving inside a `WINDUP` tick compare `player_dodge_defense_remaining >= time_until_strike` (requiring `> 0.0`), preventing frame drops from extending the `0.12 s` defensive window past strike execution while keeping `player_invuln_remaining` untouched.
- Dodging out of `THREAT_ATTACK_EXECUTION_RANGE` during `WINDUP` classifies as `EVADED`; failing to clear range after the `0.12 s` defensive window expires resolves as `HIT` (vitality loss, knockback, `1.2 s` shared invulnerability); dodging after execution never retroactively cancels damage or attack state.
- Dodge deals zero damage and zero stagger to enemies; First Camp protection, Gloom Brute breach, shared invulnerability, knockback, and overwhelmed retreat remain unchanged.

### Visual Presentation (`scripts/survival/EldergroveThreatPresenter.gd` & `scripts/world/EldergroveForestArrival.gd`)
- Added restrained, integer-aligned, `TEXTURE_FILTER_NEAREST` pixel-art `PlayerDodgeCue` (`0.18 s` horizontal dust/speed streaks behind the player) triggered via `player.dodge_started`.
- Applied subtle cool translucent sprite tint during dodge in `EldergroveForestArrival._sync_threat_presentation()` (with hit flash retaining visual priority) and added `[Shift/L] Dodge` to the bottom exploration hint.

---

## 4. Verification & Test Coverage

- **Dedicated suite:** `tests/test_n615_player_dodge_evasion.gd` (registered in `tests/run_all.sh` and `.github/workflows/godot-ci.yml`), verifying all 15 milestone criteria (75 checks, 0 failures): input mapping & echo rejection, left/right directional dodge, stationary & opposing-input facing fallback, deterministic `92.4 px` burst distance & `0.22 s` duration, integer-aligned `PlayerDodgeCue`, cooldown enforcement, `0.12 s` defensive window expiry, sub-frame frame-drop timing precision (`0.02 s` vs `0.08 s` -> `HIT`; `0.12 s` vs `0.08 s` -> `EVADED` under `delta = 0.10`), N6.14 windup evade with zero enemy damage/stagger, failed dodge near boundary taking confirmed hit + knockback + invulnerability, no retroactive cancellation of executed attacks, `PlayerControlLock` & pause blocking, large-delta (`5.0 s`) safety, mid-dodge save + Continue clean state restoration, and `SaveManager.SCHEMA_VERSION == 2`.
- **Full regression suite (`tests/run_all.sh` under Godot `4.7.2.stable.official.ed1daf0bf`):** `SUMMARY: passed=55 failed=0 skipped=0`, `ALL SUITES PASSED`, `SAVE GUARD OK`, including N6.10 (31), N6.11 (31), N6.12 (49), N6.13 (46), N6.14 (71), and N6.15 (75).
- **Static integrity (`tests/verify_repo_integrity.py`):** 378/378 checks passed.

---

## 5. Known Limitations & Non-Goals

- Dodge is a single-plane horizontal burst on Eldergrove's 2D side-scrolling clearing; vertical jumps, stamina bars, parry/block counters, enemy lunge tracking, and dedicated dodge audio SFX are intentionally out of scope for N6.15.
- Dodge timers and cooldowns are transient runtime state and are intentionally not serialized in `SaveManager` (schema remains strictly v2).
