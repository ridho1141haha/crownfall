# Crownfall — N6.13 Implementation Report (Mixed-Archetype Threat Encounters)

**Date:** 2026-12-18
**Branch:** `feature/n613-mixed-archetype-encounters`
**Base `main` SHA:** `fb15d962d95b877f8bc5e82142edeb5ea0d90192`
**Save schema version:** `SaveManager.SCHEMA_VERSION == 2` (unchanged)

---

## 1. Mixed Encounter Schedule

`EldergroveNightSurvival.get_scheduled_threat_classes(day_number: int) -> Array[ThreatClass]` defines the deterministic, RNG-free schedule:

| Day Rule | Archetypes Spawned | Stable Threat IDs | Max HP | Spawn X |
|---|---|---|---|---|
| Days 1–2 (`day % 5 != 0`, `day not in [3, 4]`) | `1x Ordinary Threat` | `day_<N>_raider_1` | `2` | `680.0` |
| Days 3–4 | `2x Ordinary Threat` | `day_<N>_raider_1`, `day_<N>_raider_2` | `2`, `2` | `680.0`, `740.0` |
| Every 5th day (`day >= 5 and day % 5 == 0`) | `1x Gloom Brute` + `1x Ordinary Threat` | `day_<N>_brute_1`, `day_<N>_raider_2` | `3`, `2` | `680.0`, `740.0` |
| Other non-5th days (`day >= 6`, `day % 5 != 0`) | `1x Ordinary Threat` | `day_<N>_raider_1` | `2` | `680.0` |

`get_scheduled_threat_count(day_number)` delegates directly to `get_scheduled_threat_classes(day_number).size()`, returning `2` on every fifth day and preserving `1` (Days 1–2) and `2` (Days 3–4). Explicit `forced_class` / `forced_count` arguments on `start_encounter()` remain supported for deterministic single-archetype unit setups.

---

## 2. Spawn Positions & Rationale

Verified Eldergrove world layout (`scripts/survival/EldergroveNightSurvival.gd` & `scripts/world/EldergroveForestArrival.gd`):
- Playable world bounds: `MIN_WORLD_X = -760.0` to `MAX_WORLD_X = 760.0`.
- Player spawn: `PLAYER_SPAWN_X = -320.0`.
- First Camp protection zone: `CAMP_CENTER_X = 80.0`, `CAMP_PROTECTION_RADIUS = 84.0` (`[-4.0, 164.0]`).
- Threat spawn coordinates:
  - Slot 0 (Gloom Brute): `THREAT_SPAWN_X = 680.0`. At 2x pixel scale (64px sprite width), occupies `[648.0, 712.0]`.
  - Slot 1 (Ordinary Threat): `SECONDARY_THREAT_SPAWN_X = 740.0`. At 1x pixel scale (32px sprite width), occupies `[724.0, 756.0]`.

**Rationale:**
- Both spawns sit well inside `[-760.0, 760.0]` with `4.0px` margin from `MAX_WORLD_X` on the right and `516.0px` clearance from the First Camp eastern edge (`164.0`).
- Center-to-center spacing is `60.0px`, leaving a `12.0px` horizontal gap between the 2x Brute sprite right edge (`712.0`) and 1x Raider sprite left edge (`724.0`), and a `24.0px` horizontal gap between their `36px`-wide HP bars (`[662.0, 698.0]` vs `[722.0, 758.0]`).
- Vertically, HP bars sit at `-74.0` (Brute) and `-40.0` (Raider), eliminating any bar overlap even during approach or stagger.
- Placing the slower Gloom Brute (`55.0 px/s`) in front of the faster Greedling Raider (`95.0 px/s`) allows the Raider to close distance quickly toward the camp boundary while the Brute steadily advances to threaten a breach.

---

## 3. State Ownership

- **`EldergroveNightSurvival`** remains the single authoritative owner of encounter lifecycle, per-threat state (`id`, `threat_class`, `x`, `hp`, `max_hp`, `stagger_timer`, `defeated`, `blocked`, `breached`), primary threat mirrors, player vitality/invulnerability, camp integrity, and `encounter_was_breached`.
- **`encounter_was_breached` vs `threat.breached` (N6.12-A preserved):** Each threat owns its active `breached` state (cleared on defeat or Ward Pulse knockback), while `encounter_was_breached` records whether any breach occurred during the active encounter and is never cleared by threat defeat or Ward Pulse. `resolve_encounter()` emits `encounter_resolved(day, threat_class, encounter_was_breached)`.
- **`EldergroveForestArrival`** owns scene wiring, player input routing, HUD presentation, and save/Continue integration without duplicating simulation rules.
- **`EldergroveThreatPresenter`** is a pure visual mirror driven by `sync_threats(threats)` and combat/pulse feedback cues.

---

## 4. Combat & Breach Behavior

- **Melee `[J]`:** Selects the nearest active, non-defeated, facing-aligned, eligible threat within `PLAYER_ATTACK_REACH` (`64.0px`). One swing damages at most one target (`PLAYER_ATTACK_DAMAGE = 1`) and starts the shared `0.45s` cooldown. Staggered Ordinary Threats remain non-hittable while staggered Gloom Brutes remain hittable.
- **Ward Pulse `[Space]`:** Spends `1` Wood once and applies knockback/stagger to every active non-defeated threat (`3.0s` for Ordinary, `1.5s` for Brute) without duplicate resource spending.
- **First Camp rules:** Ordinary Threat stays blocked at the camp boundary (`164.0`) while camp integrity > 0; Gloom Brute breaches into camp, dealing `1` integrity damage once per breach and setting `encounter_was_breached = true`. Simultaneous ticks cannot apply duplicate breach damage.
- **Player vulnerability:** Shared `PLAYER_HIT_INVULN_SEC = 1.2s` prevents multiple simultaneous threats from applying multiple hits within one invulnerability window.
- **Encounter resolution:** Resolves exactly once when all active threats are defeated (or at Sunrise). Sunrise, Rest, and Continue never duplicate or skip an active or resolved encounter.

---

## 5. Presentation Changes

No modifications to `scripts/survival/EldergroveThreatPresenter.gd` were required. Source audit and regression checks confirm the existing N6.12 presenter already:
- Maintains independent `_threat_slots` keyed by stable threat ID.
- Applies per-archetype scale (`2.0x` Brute vs `1.0x` Raider), tint, sprite frame, and HP bar vertical offset (`-74.0` vs `-40.0`) independently per slot.
- Hides defeated slots immediately while keeping surviving slots visible and accurately positioned.
- Tracks per-target hit recoil (`_recoil_target_id`) and HUD threat count/target feedback via `EldergroveForestArrival`.

---

## 6. Regression Tests & Verification

### Dedicated N6.13 Suite
- `tests/test_n613_mixed_archetype_encounters.gd` (registered in `tests/run_all.sh` and `.github/workflows/godot-ci.yml`) verifies all 15 milestone requirements:
  1. Days 1–4 retain existing schedules (`1`, `1`, `2`, `2` Ordinary).
  2. Every fifth day (Day 5, Day 10) spawns `1` Gloom Brute + `1` Ordinary Threat with deterministic spawn positions (`680.0`, `740.0`).
  3. Stable unique IDs (`day_5_brute_1`, `day_5_raider_2`, `day_10_brute_1`, `day_10_raider_2`).
  4. Independent HP (`3` vs `2`) and defeat states.
  5. Melee targets nearest eligible faced archetype (both Brute and Ordinary verified).
  6. Single melee attack never damages both threats.
  7. Ward Pulse affects both active threats for exactly `1` Wood spent.
  8. Ordinary Threat remains blocked at First Camp boundary while camp integrity > 0.
  9. Gloom Brute breaches First Camp and applies `1` integrity damage without duplicate breach damage.
  10. `encounter_was_breached` remains `true` after Ward Pulse repel and after Brute defeat; `encounter_resolved` reports `camp_breached == true`.
  11. Simultaneous overlapping threats cannot deal multiple player hits during one invulnerability window.
  12. Encounter resolves exactly once after both threats are defeated (defeated threats cannot act or take damage).
  13. Sunrise, Rest, and Continue do not duplicate or replay a resolved Day 5 mixed encounter.
  14. Presenter renders both archetypes simultaneously with non-overlapping actors/HP bars and hides defeated actors cleanly.
  15. `SaveManager.SCHEMA_VERSION == 2`.

### Schedule-Aware Updates to Existing Day 5 Suites (No Weakened Assertions)
- `tests/test_n68_gloom_brute_combat.gd`: verifies Brute defeat & hidden state on hit 3, then defeats companion Ordinary Threat in 2 hits to resolve Day 5.
- `tests/test_n69_melee_combat_presentation.gd`: verifies Brute defeat & hit impact cue on hit 3, then defeats companion Ordinary Threat after stagger expires to resolve Day 5.
- `tests/test_n610_player_threat_vulnerability.gd`: defeats Day 5 Brute + companion Ordinary Threat in 5 hits to resolve Day 5.
- `tests/test_n612_multi_threat_encounters.gd`: updates Day 5 scheduled count (`2`) and visible actor count (`2`), defeats both threats in 5 hits while preserving N6.12-A `encounter_was_breached` assertions.

### Execution Summary
- Local static verification (`python tests/verify_repo_integrity.py` and `git diff --check`) executed on the working branch.
- Full headless regression (`bash tests/run_all.sh`) and windowed visual evidence (`N44B`) executed on GitHub Actions CI under exact `Godot 4.7.2.stable.official.ed1daf0bf`.

---

## 7. Deferred Work

Explicitly out of scope for N6.13:
- Multi-direction / western flank spawns.
- New enemy archetypes or new sprite production.
- Audio overhaul or new player abilities.
- Save schema changes beyond v2.
- General combat refactoring or Forgotten Shore gameplay changes.

---

## 8. Save Compatibility

- `SaveManager.SCHEMA_VERSION` remains `2`.
- No save payload keys were added, removed, or renamed.
- Existing v2 saves continue cleanly without replaying resolved Day 5 encounters.
