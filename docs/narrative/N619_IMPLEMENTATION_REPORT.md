# Crownfall — N6.19 Implementation Report: Dynamic Eldergrove Ambient Soundscape

**Milestone:** N6.19 — Dynamic Eldergrove Ambient Soundscape
**Branch:** `feature/n619-dynamic-eldergrove-ambient`
**Base `main` SHA:** `d71cdfc64cf341699e29bd74f28d856a409082ae`
**Engine Target:** Godot `4.7.2.stable.official.ed1daf0bf` (`gl_compatibility`)
**Save Schema:** `SaveManager.SCHEMA_VERSION == 2` (unchanged)

## 1. Objective & Audit Findings

- N6.18 introduced a dedicated procedural `EldergroveAmbientPlayer` (`AudioStreamGenerator`) isolated from combat `SFXPlayer` + `ShoreFX`, with SceneTree pause/resume and clean `_exit_tree()` teardown.
- `TimeManager` already emits event-driven phase transitions (`daylight_started`, `sunset_started`, `night_started`, `sunrise_reached`), and `EldergroveForestArrival._wire_clock_connections()` already connects all three phase signals.
- **Continue restoration gap identified in audit:** `_hydrate_gameplay_from_payload()` restores saved world time via `time_manager.apply_save_dict(payload, true)`, which intentionally suppresses phase signals (`restore_silent = true`). Without explicit post-hydration synchronization, restoring a Sunset or Night save left the ambient generator on its default Daylight configuration.

## 2. Dynamic Phase Profile Design

`EldergroveAmbientPlayer.PHASE_PROFILES` maps `TimeManager.Phase` directly to restrained procedural parameters (no external audio assets or dependencies):

| Parameter | `TimeManager.Phase.DAYLIGHT` | `TimeManager.Phase.SUNSET` | `TimeManager.Phase.NIGHT` | Musical / Atmospheric Role |
| --- | --- | --- | --- | --- |
| `low_freq` (Hz) | `130.81` (C3) | `110.00` (A2) | `82.41` (E2) | Deepens progressively into night while remaining audible on laptop speakers |
| `mid_freq` (Hz) | `196.00` (G3) | `164.81` (E3) | `123.47` (B2) | Warm open fifth -> hollow nocturnal fifth |
| `high_freq` (Hz) | `329.63` (E4) | `246.94` (B3) | `185.00` (F#3) | Open woodland shimmer recedes into dark night |
| `low_gain` | `0.056` | `0.068` | `0.092` | Subtle daylight drone -> deeper night drone |
| `mid_gain` | `0.044` | `0.036` | `0.048` | Balanced audible mid body across phases |
| `high_gain` | `0.030` | `0.018` | `0.009` | Open daylight air -> dark, non-harsh night |
| `wind_gain` | `0.130` | `0.195` | `0.105` | Soft daylight -> slightly stronger sunset breeze -> subdued night |
| `wind_smoothing` | `0.22` | `0.15` | `0.085` | Band-passed breeze (`_wind_noise - _wind_lowcut`) darkening toward night |
| `breath_rate` (Hz) | `0.11` | `0.085` | `0.055` | Slower, more mysterious nocturnal swell |
| `master_gain` | `1.00` | `0.96` | `0.94` | Restrained overall level (~`-24` to `-26.5 dBFS` RMS, well below combat SFX) |

- Unknown/invalid phase inputs passed to `set_ambient_phase(phase)` return `false` safely without modifying active or target parameters.

## 3. Smooth Transition Mechanism

- `EldergroveAmbientPlayer` maintains flat scalar current (`_cur_*`) and target (`_tgt_*`) parameter fields plus a reusable `_frame_buffer: PackedVector2Array` (zero allocations in the per-sample loop).
- `advance_transition(delta)` uses exponential smoothing (`alpha = 1.0 - exp(-dt * TRANSITION_SPEED)`, `TRANSITION_SPEED = 1.6`, snap epsilon `0.00005`), ensuring monotonic convergence and complete stability even if a new phase transition interrupts an in-progress fade.
- Inside `_process(delta)`, each audio block linearly ramps every parameter sample-by-sample from its pre-step value to its post-step value using precomputed per-sample increments (`step_*`) and `TAU_OVER_MIX_RATE`, preventing audible zipper clicks without restarting `AudioStreamPlayer.play()` or replacing the `AudioStreamGenerator`.

## 4. Event-Driven Integration & Continue Restoration

- **Runtime transitions:** `EldergroveForestArrival._on_daylight_started()`, `_on_sunset_started()`, and `_on_night_started()` call `_sync_ambient_to_current_phase(false)`, smoothly transitioning `ambient_player` without per-frame `TimeManager` polling.
- **Initial entry & silent Continue restoration:** `_ready()` and `_hydrate_gameplay_from_payload()` (immediately after `time_manager.apply_save_dict(payload, true)`) call `_sync_ambient_to_current_phase(true)`, snapping `ambient_player` directly to `time_manager.current_phase`. Restored Sunset or Night saves start immediately in their restored phase with zero unintended Daylight fade, while leaving `TimeManager` silent-restore semantics unchanged.

## 5. Lifecycle & Save Compatibility

- Preserves all N6.18 guarantees: dedicated `AmbientPlayer` separate from combat `SFXPlayer`/`ShoreFX`, SceneTree pause/resume (`stream_paused`), idempotent `stop_ambient()` + `_frame_buffer.resize(0)` + `stream = null` on `_exit_tree()`, and zero duplicate signal connections.
- `SaveManager.SCHEMA_VERSION == 2` is unchanged; no new save keys or audio settings are serialized.

## 6. Regression Coverage

`tests/test_n619_dynamic_eldergrove_ambient.gd` (registered in `tests/run_all.sh` and `.github/workflows/godot-ci.yml`) verifies:

1. Distinct Daylight, Sunset, and Night profile ordering and safe handling of invalid phase inputs.
2. Event-driven `TimeManager` transitions (`Daylight -> Sunset -> Night -> Daylight`), smooth monotonic parameter interpolation, interrupted mid-fade transitions, and zero playback restarts.
3. Silent Continue save restoration for Night, Sunset, and Daylight saves without relying on `TimeManager` phase signals and without unintended Daylight fades.
4. Combat SFX isolation, SceneTree pause/resume, scene teardown cleanup, and `SaveManager` schema v2 invariance.

## 7. Known Limitations

- Audio character is verified deterministically via runtime parameter inspection, buffer activation, and continuous playback telemetry in headless CI; subjective perceptual mix tuning remains best evaluated interactively on desktop audio hardware.
- Future audio features (per-bus volume sliders, music layers, cross-biome transitions) remain out of scope for N6.19.
