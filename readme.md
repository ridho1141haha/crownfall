# CROWNFALL: THE LAST LIGHT

<p align="center">
  <strong>A 2D Medieval Fantasy Kingdom-Building, Exploration & Survival Game</strong>
</p>

<p align="center">
  <em>Build a kingdom. Explore forgotten lands. Survive the darkness.</em>
</p>

---

## Project Status

**Document & Baseline Version:** 1.3  
**Repository status checked:** 2026-12-22  
**Engine:** Godot `4.7.2.stable`  
**Current development focus:** Single-player progression prototype — Forgotten Shore and Eldergrove Forest

This repository contains a runnable Godot 4 project (`project.godot`), playable scenes, modular gameplay systems (`scripts/`), data-driven definitions, and automated unit and scene-integration tests (`tests/`).

### Main branch — implemented progress

- **P0 Vertical Slice (M0–M8):** Implemented on Forgotten Shore. The slice covers player movement, the world clock, the Gold/Wood/Stone kingdom ledger, building and repair, Villager recruitment and Builder behavior, the first-night Greedling encounter, and local save/load with backup recovery.
- **N5 — Chapter I progression:** N5.0–N5.6 implemented and merged. This includes narrative integration boundaries, first foothold and first-night beats, optional Scientist/research beats, vessel readiness, voyage handoff, and island-aware Continue.
- **N6 — Eldergrove gameplay and presentation:** N6.0–N6.19 implemented and merged. This track includes First Camp survival, multiple threat encounters, player combat/evasion, Ward Pulse, combat feedback, and dynamic Daylight/Sunset/Night forest ambience.
- **Latest merged milestone:** **N6.19 — Dynamic Eldergrove Ambient Soundscape** (PR [#66](https://github.com/ridho1141haha/crownfall/pull/66)). It adds event-driven ambient profiles and safe Continue restoration synchronization while preserving `SaveManager` schema v2.
- **Save compatibility:** The recent N5/N6 milestones preserve `SaveManager` schema v2.

### Open draft work — not included in main

These branches are proposals under review; their changes must not be treated as part of the current `main` build until merged:

- **[PR #67 — N6.20 Audio foundation, original soundtrack and replacement effects](https://github.com/ridho1141haha/crownfall/pull/67):** Draft. Adds a broader audio package, voice allocation, replacement effects, music, and ambience. Human listening QA is pending.
- **[PR #68 — N4.5 Automatic Prologue Flow Integration](https://github.com/ridho1141haha/crownfall/pull/68):** Draft. Connects the production New Game flow through the prologue and Forgotten Shore handoff. CI and manual desktop QA are pending.

**Experimental P1 skeletons (M9–M10)** remain deferred: `scripts/networking/NetworkSessionManager.gd` and `scripts/kingdom/ContentExpansionM10.gd` are not production multiplayer or completed content-expansion systems.

---

## Game Identity

Crownfall is a 2D side-scrolling medieval fantasy game about building a kingdom, exploring forgotten lands, preparing for danger, and surviving the darkness in **Aetherion**.

Its core design pillars are:

1. **Build** — establish and expand a kingdom through construction and resource management.
2. **Explore** — discover regions, resource sites, landmarks, threats, and story elements.
3. **Prepare** — recruit citizens, assign responsibilities, improve defenses, and prepare for night.
4. **Survive** — defend the kingdom against Greed threats and adapt as danger increases.

The intended gameplay loop is:

`Explore → Gather Resources → Recruit & Organize → Build & Improve → Prepare → Survive the Night → Expand`

Kingdom: New Lands and Kingdom Two Crowns are high-level references for side-scrolling presentation, atmosphere, visual readability, kingdom management, exploration, and survival pacing. Crownfall must maintain its own world, characters, assets, maps, UI, and visual identity.

---

## Monarch Identity — Strategic Commander

**Design principle: “The Monarch decides. The Kingdom acts.”**

The Monarch is intended to feel like a strategic leader, not a worker wearing a crown. The player's focus should be exploration, leadership, high-level decisions, resource allocation, and defending the realm. Citizens should perform the kingdom's operational work.

### Intended division of responsibility

| Monarch — leadership | Citizens — execution |
|---|---|
| Chooses what the kingdom should build | Builders carry out construction and repair |
| Sets resource priorities | Appropriate workers gather and process resources as those jobs are implemented |
| Decides which defenses need attention | Assigned citizens perform their defensive duties |
| Manages the royal treasury | The economy systems validate income and spending |
| Chooses and leads expeditions | Assigned expedition members perform their roles |
| Explores and responds to threats | Citizens contribute through their specialized roles |

The Monarch may still explore, interact with the world, make strategic choices, and personally defend the kingdom when gameplay calls for it. Routine tree cutting, mining, material hauling, and construction should not be the Monarch's core job.

### Planned Royal Command System

The following is an approved **design direction**, not a claim that the complete command system already exists in `main`:

- **Construction and repair orders:** choose a structure, location, and priority; available Builders perform the work.
- **Resource priorities:** direct appropriate citizens toward Wood, Stone, or other supported resource activities.
- **Defense priorities:** identify vulnerable positions and prioritize repairs or defensive readiness.
- **Command feedback:** show task status, progress, and clear reasons when an order is blocked or cannot be completed.
- **Expedition orders:** a later expansion, after the core command and citizen-task loop is reliable.

The first implementation should remain small. Do not turn Crownfall into a full RTS with constant unit micromanagement. Taxation simulation, political diplomacy, detailed individual citizen schedules, and complex Royal Authority progression are outside the initial command-system scope.

**Implementation status:** the repository already contains economy, building, NPC-role, Builder-task, and survival foundations. The full Royal Command System and the shift of all routine resource-gathering work away from the Monarch still require design and implementation. Verify current behavior in source code before treating any planned order as available in-game.

---

## Planned Gameplay Concept — Traveling Merchant

A traveling merchant is being explored as an additional economy and exploration feature:

- The merchant visits **Coastline Cove** for a limited daytime period.
- The Monarch approaches the stall and opens an interactive trade menu.
- A distant maritime horn signals the merchant's arrival.
- As sunset approaches, the merchant packs up, boards a rowboat, and sails away.
- Purchases must use the authoritative kingdom economy and validate both available funds and merchant stock.

This is a **design concept**, not a currently implemented feature in `main`. Its scope should complement—not replace—the core kingdom-building and night-survival loop.

---

## Current Gameplay Foundations

### Economy

The authoritative kingdom ledger manages **Gold, Wood, and Stone**. Transactions must validate resource IDs and amounts, reject insufficient balances, and remain atomic: a failed multi-resource transaction must not partially change the kingdom's balances.

### Citizens

Existing citizen roles include:

- **Builder:** performs assigned construction and repair tasks.
- **Farmer:** supports the kingdom economy through farm production.
- **Archer:** contributes to defensive support.

The NPC systems include task validation, movement/work states, and safety behavior. The Strategic Commander direction builds on these foundations rather than replacing them with a separate NPC framework.

### Building and Survival

The current project includes data-driven construction and repair, kingdom defenses, a day/night cycle, and Greed encounters. Eldergrove has additional region-specific mechanics, including First Camp protection, Ward Pulse, and breach-capable threats. Do not assume every Eldergrove mechanic applies to Forgotten Shore or future regions.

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

## Milestone Status — Original P0/P1 Foundation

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

N5/N6 are the subsequent narrative, island-progression, gameplay, and presentation milestone tracks. Their implementation history is maintained in the detailed roadmap and changelog.

---

## Documentation Index

- **[Changelog (`docs/CHANGELOG.md`)](docs/CHANGELOG.md):** Factual record of implemented and verified repository changes.
- **[N5 Chapter I Implementation Roadmap (`docs/narrative/N5_IMPLEMENTATION_ROADMAP.md`)](docs/narrative/N5_IMPLEMENTATION_ROADMAP.md):** Chapter I narrative integration and island-progression slices.
- **[N6.18 Implementation Report](docs/narrative/N618_IMPLEMENTATION_REPORT.md):** Ambient forest soundscape architecture, lifecycle, and regression coverage.
- **[N6.19 Implementation Report](docs/narrative/N619_IMPLEMENTATION_REPORT.md):** Dynamic Daylight/Sunset/Night ambient profiles, smooth transitions, and Continue restoration synchronization.
- **[Project Roadmap & Backlog (`docs/ROADMAP.md`)](docs/ROADMAP.md):** Planned and unimplemented ideas.
- **[Revised Project Baseline (`docs/REVISED_PROJECT_BASELINE.md`)](docs/REVISED_PROJECT_BASELINE.md):** Cross-project authority for scope, priorities, and milestone gates.
- **[Product Requirements Document (`docs/PRD.md`)](docs/PRD.md):** Product scope, requirement IDs, and acceptance criteria.
- **[Game Design Document (`docs/GDD.md`)](docs/GDD.md):** World premise and gameplay direction.
- **[Game Systems Specification (`docs/SYSTEMS.md`)](docs/SYSTEMS.md):** System contracts, state transitions, invariants, and test gates.
- **[Technical Design Document (`docs/TDD.md`)](docs/TDD.md):** Architecture layers, command return contracts, and save/load safety.
- **[Asset & Visual Guidelines (`docs/ASSET_GUIDELINES.md`)](docs/ASSET_GUIDELINES.md):** Pixel-art specifications and placeholder conventions.
