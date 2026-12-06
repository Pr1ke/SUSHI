# Roadmap

Milestones run in order. Inside a milestone, tasks run in parallel wherever their dependencies allow. Task cards are in `docs/tasks/`, one file per milestone.

## Milestones
| Milestone | Goal | It's done when | Gate |
|---|---|---|---|
| **M0 Foundation** | A solid, empty project that agents can build, test, screenshot and benchmark | Tests, screenshots and the balance harness run from scripts; sim core is deterministic; the style frame is approved | **G1:** the user approves the style frame (M0-09) |
| **M1 Vertical slice: "Salmon to Nigiri"** | The whole loop with minimal content: a manual start, then the first automation | A salmon tank, a rice paddy and a fillet station on the farm, feeding the shack's interior kitchen through the export dock. Servers serve customers. One day runs unattended with profit. Looks pretty | **G2:** the user plays the slice (M1-16) |
| **M2 Automation core** | The systems that make it a factory game | Water networks, belts on both maps, machines, drones and logistics, the belt-fed kitchen line and serving robots, rules, menu planner, alerts and reports, stats. 7 unattended game days with no stall | **G3:** the user tries the automation feel (M2-16) |
| **M3 Content and progression** | A game worth playing for 10+ hours | All species, crops, chains and dishes in CONTENT; research; market; reputation; styles; land; blueprints; the first balance pass | none |
| **M4 Background play** | The defining feature, polished | Watch mode, director camera, offline catch-up, background CPU budget met, notifications, settings | **G4:** the user watches a movie with it (M4-08) |
| **M5 Depth and late game** | Long-term goals | Seasons, breeding, tuna, multiple restaurants, events, weather | none |
| **M6 Polish and ship** | A shippable build | Onboarding, audio, UI polish, performance, localization prep, export | **G5:** release candidate sign-off |

The M5 and M6 cards are intentionally lighter. Refine them after G3 and G4 using what was learned.

## Workstreams
| Workstream | Owns | Main docs |
|---|---|---|
| **CORE** | SimWorld, driver, save, content, commands, fast-forward, tools | TECH |
| **FARM** | Water, livestock, crops, processing, logistics | GDD §8, CONTENT §2–4 |
| **RESTO** | Restaurant interior maps, customers, kitchen line, serving, menu, style, reputation | GDD §7.2, §9, CONTENT §5–9 |
| **SYS** | Rules, staff and jobs, economy, research, alerts, stats | GDD §10–15 |
| **VIEW** | Camera, rendering, shaders, views, VFX, director camera | TECH §5, ART |
| **ART** | Blender scripts, models, palette, icons | ART §5–11 |
| **UI** | HUD, panels, theme, watch mode | TECH §13, ART §9 |
| **AUDIO** | Music, sound effects, ambience, mixing | ART §12 |
| **QA/BAL** | Scenarios, balance runs, benchmarks, bug bash | TECH §10–11, CONTENT §12 |

## Suggested parallel lanes
**M0**

M0-01 runs first, by itself.

| Step | Lane A (CORE) | Lane B (VIEW) | Lane C (ART) |
|---|---|---|---|
| 1 | M0-02 Sim core | M0-06 Camera and grid view | M0-09 Art pipeline (its final screenshot needs M0-10) |
| 2 | M0-03 Content DB | M0-07 Background spike (needs M0-02) | |
| 3 | M0-04 Save | M0-10 Screenshot harness (needs M0-08) | |
| 4 | M0-05 Grid model | M0-11 Debug tools | |
| 5 | M0-08 Scenarios and runner | | |

**M1**

| Lane | Tasks |
|---|---|
| FARM | M1-01 Livestock → M1-03 Crops → M1-05 Items and storage → M1-08 Processing |
| SYS | M1-06 Jobs and staff → M1-12 Economy |
| RESTO | M1-09 Interior map and map switching → M1-17 Export dock and import hatch → M1-10 Customers → M1-11 Kitchen, pass and servers |
| VIEW/ART | M1-02 Fish visuals, M1-04 Crop visuals, M1-07 Bean characters, M1-14 Lighting |
| UI | M1-13 HUD |
| QA | M1-15 First automation + headless run → M1-16 GATE |

**M2**

| Lane | Tasks |
|---|---|
| FARM | M2-01 Water → M2-03 Irrigation; M2-04 Belts → M2-06 Machines v2 → M2-07 Logistics and drones |
| RESTO | M2-08 Belt-fed kitchen line and serving robots → M2-11 Menu planner |
| SYS | M2-10 Rules, M2-12 Alerts and reports, M2-13 Stats, M2-14 Staff v2 |
| VIEW/UI | M2-02, M2-05, M2-09 (the visual twins of the sim tasks) |
| QA | M2-15 → M2-16 GATE |

**M3–M6:** content tasks parallelize well. Up to 4–5 agents at once.

## Rules for running several agents
- One task per agent session. Branch per task. Merge only after the checks in CLAUDE.md pass.
- Shared hot files: `data/*.json`, `src/core/*`, `project.godot`.
  - Keep edits small and additive, and rebase before merging.
  - Changes to `src/core/` contracts (TECH §3) need a note in the card and a heads-up in the PR description.
- A view task may start before its sim twin is done, as long as it uses the sim's documented data shape (TECH §4) and stubs it. Remove the stubs once the sim lands.
- Every task that adds a mechanic also adds or extends a **scenario**, so the next agents can see it and test it.
