# Crownfall — N6.18 Implementation Report: Eldergrove Ambient Forest Soundscape

**Milestone:** N6.18 — Eldergrove Ambient Forest Soundscape  
**Branch:** feature/n618-eldergrove-ambient-soundscape  
**Base main SHA:** 1c483048818f68f0e822230570138c99b1276f0c  
**Engine Target:** Godot 4.7.2 (gl_compatibility)  
**Save Schema:** SaveManager.SCHEMA_VERSION == 2 (unchanged)

## 1. Audit Findings

- Eldergrove already owns a dedicated SFXPlayer and constructs ShoreFX in _ready().
- Combat audio is event-driven through authoritative gameplay signals and uses the shared SFX player; sharing it with a looping bed would let combat cues truncate ambience or vice versa.
- EldergroveForestArrival._exit_tree() already calls fx.detach(); Continue creates a new Eldergrove scene instance.
- Existing sfx_night.wav and sfx_sunset.wav are short one-shot tones (0.55s and 0.45s) with WAV import loop mode disabled, so they are not suitable as a continuous forest ambience loop.

## 2. Implementation

- Added EldergroveAmbientPlayer.gd, a dedicated AudioStreamPlayer subclass using a continuous AudioStreamGenerator with a restrained layered low-frequency drone and softly filtered wind-noise component.
- Added a separate AmbientPlayer node to EldergroveForest.tscn; the combat SFXPlayer, ShoreFX, and all cue routing remain unchanged.
- The player pauses/resumes with SceneTree pause notifications and stops/clears its playback reference on _exit_tree().
- No binary audio asset, external dependency, new audio manager, gameplay polling, or save payload change.

## 3. Regression Coverage

 tests/test_n618_eldergrove_ambient.gd covers:
1. Ambient player node exists and initializes a live AudioStreamGenerator playback.
2. Combat SFXPlayer remains valid and is not shared with ambient playback.
3. SceneTree pause and resume are reflected by the ambient stream.
4. Main Menu transition stops playback and clears the stream reference.
5. SaveManager schema remains v2.

The suite is registered in tests/run_all.sh and the GitHub Actions coverage marker gate.

## 4. Invariants & Non-Goals

- No changes to Ward Pulse cost/cooldown/knockback, enemy attacks, dodge, damage, encounter scheduling, economy, or player controls.
- No music, mixer settings UI, volume sliders, or cross-biome audio transition.
- SaveManager schema v2 remains unchanged.
