# Crownfall — N6.17 Implementation Report: Ward Pulse Audio Feedback

**Milestone:** N6.17 — Ward Pulse Audio Feedback  
**Branch:** `feature/n617-ward-pulse-audio`  
**Base `main` SHA:** `c58ce69bbdb679f78a7eb31b7c0f14fe7f1bca22` (PR #63 merged; post-merge CI successful)  
**Engine Target:** Godot 4.7.2 (`gl_compatibility`)  
**Save Schema:** `SaveManager.SCHEMA_VERSION == 2` (unchanged)

---

## 1. Objective

Add one concise audio cue when Ward Pulse successfully activates at First Camp during an active Eldergrove night encounter. Rejected activation attempts must remain silent.

## 2. Authoritative Event & Integration

The authoritative event is `EldergroveForestArrival.camp_defense_activated(day_number, threat_class, repelled_breach)`.

The session emits this signal only after:
1. progression, camp, active encounter, range, cooldown, and resource checks pass;
2. the existing one-Wood transaction succeeds;
3. `EldergroveNightSurvival.apply_camp_defense_pulse()` succeeds;
4. the existing HUD and threat presentation updates complete.

N6.17 connects this signal to `_on_camp_defense_activated()`, which calls the existing `_play_combat_sfx()` wrapper and `ShoreFX.play_sfx()`. It does not use the player's raw `kindle_flare_requested` input signal: that input can be rejected and is not proof that a pulse occurred.

## 3. Audio Asset

- Added `assets/audio/sfx_ward_pulse.wav`: deterministic mono 16-bit PCM, 22050 Hz, 0.18 s.
- Added its deterministic generator recipe to `scripts/tools/generate_sfx_assets.py`.
- Added the asset to the CI required-asset bootstrap list.
- Per-cue anti-spam interval: 0.22 s. The cue is emitted once per successful activation event.

## 4. Invariants Preserved

No changes to:
- Ward Pulse Wood cost (1 Wood);
- defense cooldown or cooldown start timing;
- knockback, stagger, breach repulsion, damage, or encounter behavior;
- save payload or SaveManager schema v2;
- shared `ShoreFX` lifecycle, pause handling, or SFXPlayer ownership.

No per-frame audio polling or parallel audio manager was introduced.

## 5. Regression Coverage

`tests/test_n617_ward_pulse_audio.gd` verifies:
- inactive-encounter rejection produces no audio;
- out-of-range rejection produces no audio;
- insufficient-Wood rejection produces no audio;
- a successful Ward Pulse spends the existing 1 Wood and plays exactly one cue;
- immediate cooldown rejection produces no second cue;
- the existing ShoreFX + SFXPlayer path is used.

The suite is registered in `tests/run_all.sh` and in the GitHub Actions coverage marker list. Final CI results are recorded after the PR workflow completes.
