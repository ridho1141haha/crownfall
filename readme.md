# CROWNFALL: THE LAST LIGHT

<p align="center">
  <strong>A 2D Medieval Fantasy Kingdom-Building & Survival Adventure</strong>
</p>

<p align="center">
  <em>Build a kingdom. Explore forgotten lands. Survive the darkness.</em>
</p>

---

## Audio foundation and original score (N6.20 — Draft PR #67)

See the [audio implementation report](docs/audio/README.md) for bus routing, voice pooling, source archive reproducibility, rendering, regression coverage, and pending manual listening QA.

## Project Status

**Document & Baseline Version:** 1.3  
**Current Development Stage:** Single-player progression prototype — Forgotten Shore and Eldergrove Forest (N5–N6)  
**Engine Target:** Godot `4.7.2.stable`

This repository contains a runnable Godot 4 project (`project.godot`), playable scenes, modular gameplay systems (`scripts/`), and automated unit and scene-integration test suites (`tests/`).

### Latest Development Progress

- **N5 — Chapter I progression:** N5.0–N5.6 implemented and merged. This includes the narrative integration boundary, first foothold and first-night beats, optional Scientist/research beats, vessel readiness, voyage handoff, and island-aware Continue.
- **N6 — Eldergrove gameplay and presentation:** N6.0–N6.18 implemented and merged; **N6.19 — Dynamic Eldergrove Ambient Soundscape** implemented and under PR review. Recent work includes multi-threat combat, First Camp defense, player dodge/evasion, combat and Ward Pulse audio feedback, and a phase-aware procedural ambient forest soundscape.
- **Latest merged milestone:** **N6.18 — Eldergrove Ambient Forest Soundscape** (PR #65). The dedicated `AmbientPlayer` is isolated from combat `SFXPlayer`, follows SceneTree pause/resume, and releases its playback reference on scene teardown.
- **Current milestone in review:** **N6.19 — Dynamic Eldergrove Ambient Soundscape** (`feature/n619-dynamic-eldergrove-ambient`), adding Daylight/Sunset/Night ambient profiles, event-driven `TimeManager` signal integration, smooth non-restarting parameter transitions, and silent Continue restoration synchronization.
- **Save compatibility:** Recent N5/N6 milestones preserve `SaveManager` schema v2.

The original **P0 Vertical Slice (M0–M8)** remains implemented on Forgotten Shore: player movement, deterministic world clock, atomic Gold/Wood/Stone kingdom ledger, multi-plot Wooden Wall construction/repair, Villager recruitment and Builder priority/safety AI, nighttime Greedling survival encounter, and local save/load with backup recovery.

**Experimental P1 skeletons (M9–M10)** remain deferred: `scripts/networking/NetworkSessionManager.gd` and `scripts/kingdom/ContentExpansionM10.gd` are not production multiplayer or completed content-expansion systems.

---

## Running the Game & Automated Tests

### 1. Run the Project in Godot Editor

Open `project.godot` in **Godot 4.7.2.stable** and press **F5**.

### 2. Run Automated Test Suites (Headless CLI)

Run the complete regression suite with the same log traps used by CI:

```bash
bash tests/run_all.sh
```

Additional focused checks:

```bash
# P0 unit tests
godot --headless --script res://tests/test_unit_m2_m7.gd

# P0 full scene/gameplay-loop integration
godot --headless --script res://tests/test_integration_m8_slice.gd

# Experimental P1 skeleton tests (deferred systems)
godot --headless --script res://tests/test_experimental_p1_m9_m10.gd

# Repository static and scene-graph integrity
python3 tests/verify_repo_integrity.py
```

Use the Godot executable available in your environment; CI is the authoritative repository-wide regression gate.

---

## Milestone Status (Original P0/P1 Foundation)

| Milestone | Priority | Scope | Current Repository Status |
|---|---|---|---|
| **M0 — Godot Foundation** | `P0` | `project.godot`, `Main.tscn`, input map | **Implemented & Runtime Verified** |
| **M1 — Player Prototype** | `P0` | `Player.tscn`, `Player.gd`, bounds, `Camera2D` | **Implemented & Runtime Verified** |
| **M2 — World Clock** | `P0` | `TimeManager.gd`, phase signals | **Implemented & Tested** |
| **M3 — Economy** | `P0` | `EconomyLedger.gd`, world caches | **Implemented & Tested** |
| **M4 — Building** | `P0` | `BuildingManager.gd`, wall state machine | **Implemented & Tested** |
| **M5 — NPC Builder** | `P0` | `NPCBuilderAgent.gd`, task validation & dusk safety | **Implemented & Tested** |
| **M6 — First Night** | `P0` | `NightEncounterManager.gd`, raider encounter | **Implemented & Tested** |
| **M7 — Save/Load** | `P0` | `SaveManager.gd`, backup recovery | **Implemented & Tested** |
| **M8 — Slice Integration** | `P0` | `ForgottenShoreSession.gd`, end-to-end loop | **Implemented & Scene-Integration Tested** |
| **M9 — Multiplayer** | `P1` | `NetworkSessionManager.gd` skeleton | **Experimental Only — Deferred** |
| **M10 — Expansion** | `P1` | `ContentExpansionM10.gd` skeleton | **Experimental Only — Deferred** |

N5/N6 are the subsequent narrative, island-progression, gameplay, and presentation milestone tracks. Their implementation history is maintained in the detailed roadmap and changelog below.

---

## Documentation Index

- **[Changelog (`docs/CHANGELOG.md`)](docs/CHANGELOG.md):** Factual record of implemented and verified repository changes.
- **[N5 Chapter I Implementation Roadmap (`docs/narrative/N5_IMPLEMENTATION_ROADMAP.md`)](docs/narrative/N5_IMPLEMENTATION_ROADMAP.md):** Chapter I narrative integration and island progression slices.
- **[N6.18 Implementation Report](docs/narrative/N618_IMPLEMENTATION_REPORT.md):** Ambient forest soundscape architecture, lifecycle, and regression coverage.
- **[N6.19 Implementation Report](docs/narrative/N619_IMPLEMENTATION_REPORT.md):** Dynamic Daylight/Sunset/Night ambient profiles, smooth transitions, and Continue restoration synchronization.
- **[Project Roadmap & Backlog (`docs/ROADMAP.md`)](docs/ROADMAP.md):** Planned and unimplemented ideas only.
- **[Revised Project Baseline (`docs/REVISED_PROJECT_BASELINE.md`)](docs/REVISED_PROJECT_BASELINE.md):** Cross-project authority for scope, priorities, and milestone gates.
- **[Product Requirements Document (`docs/PRD.md`)](docs/PRD.md):** Product scope, requirement IDs, and acceptance criteria.
- **[Game Design Document (`docs/GDD.md`)](docs/GDD.md):** World premise and gameplay direction.
- **[Game Systems Specification (`docs/SYSTEMS.md`)](docs/SYSTEMS.md):** System contracts, state transitions, invariants, and test gates.
- **[Technical Design Document (`docs/TDD.md`)](docs/TDD.md):** Architecture layers, command return contracts, and save/load safety.
- **[Asset & Visual Guidelines (`docs/ASSET_GUIDELINES.md`)](docs/ASSET_GUIDELINES.md):** Pixel-art specifications and placeholder conventions.
