# Crownfall — N6.14 Implementation Report: Telegraph & Committed Threat Attacks

**Milestone:** N6.14 — Telegraph & Committed Threat Attacks
**Branch:** `feature/n614-threat-attack-telegraph`
**Base `main` SHA:** `315539d2f414b93c95d0bac72348cf448356d7a6`
**Engine Target:** Godot 4.7.2 (`gl_compatibility`)
**Save Schema:** `SaveManager.SCHEMA_VERSION == 2` (unchanged)

---

## 1. Objective & Summary

N6.14 replaces immediate contact damage in Eldergrove night encounters with an explicit, readable, committed per-threat attack state machine:

`APPROACH -> WINDUP -> ATTACK -> RECOVERY -> APPROACH`

Every active threat (Ordinary Threat and Gloom Brute, including simultaneous multi-threat and Day 5 mixed-archetype encounters) independently owns its attack state, timers, and visual telegraph cues. Threats no longer deal damage merely by touching the player; instead, they halt and telegraph before striking, re-check player distance at execution so the player can step out of range to evade, and enter recovery whether the strike hits or misses.

---

## 2. Authoritative Attack State Machine & Final Tuning Values

Implemented inside `scripts/survival/EldergroveNightSurvival.gd` using `enum ThreatAttackState { APPROACH, WINDUP, ATTACK, RECOVERY }` and `enum ThreatAttackOutcome { HIT, EVADED, BLOCKED_BY_INVULNERABILITY }`.

### Centralized Constants

| Constant | Value | Rationale |
|---|---|---|
| `THREAT_ATTACK_ACQUISITION_RANGE` | `36.0 px` | Ensures a stationary player is reliably within execution range (`<= 40.0 px`) when the threat stops advancing to wind up, while allowing Gloom Brute to breach First Camp (`CAMP_PROTECTION_RADIUS = 84.0`, right boundary `164.0`) before winding up against a player near `CAMP_CENTER_X = 80.0`. |
| `THREAT_ATTACK_EXECUTION_RANGE` | `40.0 px` | Slight 4 px reach tolerance over acquisition so stationary players cannot accidentally slip out of a committed strike, while moving players (`Player.move_speed = 240.0 px/s`, covering `~156 px` in `0.65 s`) can cleanly step back and evade. |
| `THREAT_ATTACK_WINDUP_SEC` | `0.65 s` | Clear, readable anticipation window before strike execution. |
| `THREAT_ATTACK_EXECUTION_SEC` | `0.14 s` | Brief attack execution cue duration displayed on strike (hit or miss). |
| `THREAT_ATTACK_RECOVERY_SEC` | `1.0 s` | Post-strike recovery window before the threat resumes `APPROACH`. |

### Geometry Note vs. Suggested Initial Values
The initial prompt suggested `80–100 px` acquisition with `32–40 px` execution while stopping during windup. Because threats halt during `WINDUP`, an acquisition range strictly larger than execution range (`80 > 40`) would mean a stationary player could never be hit, and a Gloom Brute approaching a player at `CAMP_CENTER_X = 80.0` would stop at `160–180 px` outside the First Camp boundary (`164.0`) without breaching. Setting `THREAT_ATTACK_ACQUISITION_RANGE = 36.0` and `THREAT_ATTACK_EXECUTION_RANGE = 40.0` resolves both geometric invariants while preserving fair, readable dodging (`0.65 s` windup vs `240 px/s` player movement).

### Behavioral Guarantees
- **No touch damage:** Overlapping or touching a threat during `APPROACH`, `WINDUP`, or `RECOVERY` applies zero damage.
- **Single-transition-per-tick safety:** Large frame deltas (e.g., `delta = 5.0`) advance at most one attack transition per tick and clamp timers at `0.0`, preventing underflow or multi-hit bursts.
- **No windup restart:** Once in `WINDUP`, the threat halts and its timer strictly counts down; it never restarts `WINDUP` every frame.
- **Distance & invulnerability classification on execution:** At the end of `WINDUP`, the threat enters the real `ThreatAttackState.ATTACK` state (`0.14 s`) before transitioning to `RECOVERY` (`1.0 s`), and classifies execution into `ThreatAttackOutcome.HIT` (in range & vulnerable -> 1 damage via existing vitality/invulnerability/knockback), `ThreatAttackOutcome.EVADED` (out of range or shielded by First Camp -> 0 damage), or `ThreatAttackOutcome.BLOCKED_BY_INVULNERABILITY` (in range while player invulnerability is active -> 0 damage, not misreported as an evade).
- **First Camp & Archetype rules preserved:** Blocked Ordinary Threats cannot enter `WINDUP` or attack a protected player. Gloom Brute retains full First Camp breach and camp-integrity damage behavior, as well as N6.12-A historical `encounter_was_breached` tracking.
- **Interrupt & cleanup:** Ward Pulse stagger, threat defeat, and encounter resolution immediately reset attack state to `APPROACH` and clear timers.
- **Shared invulnerability:** Existing `PLAYER_HIT_INVULN_SEC` (`1.2 s`) prevents simultaneous multi-threat attacks from dealing repeated damage.

---

## 3. Presentation & HUD Feedback

### `scripts/survival/EldergroveThreatPresenter.gd`
- **Per-threat pixel-art telegraph (`TelegraphCue`):** Integer-aligned procedural `!` bar + dot positioned directly above each threat's HP bar (`hp_y - 16.0`), shifting from warm amber to bright crimson in the final 45% of windup. Each threat slot owns its own telegraph node; hidden immediately upon leaving `WINDUP`, stagger, defeat, or encounter resolution.
- **Attack execution cue (`ThreatStrikeCue`):** Brief directional pixel-art strike bar (`0.14 s`) oriented toward the player (bright red-amber on hit, muted slate on miss).
- **Hit confirmation cue (`ThreatHitConfirmCue`):** Pixel-art impact cross triggered strictly by `trigger_threat_attack_result(_threat_x, player_x, hit_confirmed)` **only** when `hit_confirmed == true`. Missed attacks never display hit confirmation.
- All cues use `CanvasItem.TEXTURE_FILTER_NEAREST` and integer pixel coordinates with zero external assets.

### `scripts/world/EldergroveForestArrival.gd`
- Wired `night_survival.threat_attack_windup_started` to show an event-driven status warning (`"%s is winding up an attack — step back!"`) once per windup start (zero per-frame spam).
- Wired `night_survival.threat_attack_executed` (`outcome: ThreatAttackOutcome`) to trigger `threat_presenter.trigger_threat_attack_result(...)` (showing `ThreatHitConfirmCue` strictly on `HIT`), show `"Evaded %s's attack!"` strictly on `EVADED`, and show `"%s's attack deflected (invulnerable)."` on `BLOCKED_BY_INVULNERABILITY` (hits continue using existing `_on_player_hit_by_threat` / `_on_player_overwhelmed` feedback).

---

## 4. Verification & Test Coverage

- **Dedicated suite:** `tests/test_n614_threat_attack_telegraph.gd` (registered in `tests/run_all.sh` and `.github/workflows/godot-ci.yml`). Covers approach/windup/attack/recovery lifecycle, zero touch damage, non-restarting windup, integer-aligned telegraph visibility, miss-on-retreat with no hit-confirm cue, confirmed hit with vitality/invulnerability/hit-confirm cue, large-delta safety, Ward Pulse stagger cancel, blocked Ordinary Threat protection, defeat & resolution cleanup, Day 5 mixed-archetype independent states/telegraphs, Gloom Brute breach + in-camp attack, shared invulnerability, event-driven HUD feedback, and `SaveManager.SCHEMA_VERSION == 2`.
- **Updated existing tests (for committed-attack timing without weakening assertions):**
  - `tests/test_n610_player_threat_vulnerability.gd`
  - `tests/test_n611_ordinary_threat_combat.gd`
  - `tests/test_n612_multi_threat_encounters.gd`
  - `tests/test_n613_mixed_archetype_encounters.gd`

---

## 5. Known Limitations & Non-Goals

- Threats commit to a stationary melee strike at their windup position; lunging attacks, ranged projectiles, player dodge/parry/block mechanics, new enemy archetypes, and audio SFX additions are intentionally out of scope for N6.14.
- `SaveManager` schema remains strictly v2; mid-encounter attack timers are transient runtime state and are not serialized.
