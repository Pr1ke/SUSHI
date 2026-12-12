# Work queue

Status values: `waiting-user`, `design` (the orchestrator has to design it before a packet exists), `ready` (a packet exists), `running`, `review`, `done`.

Last updated: 2026-12-12, by the orchestrator taking over from the previous session.

## Where M1 stands
- **M0:** done. G1 was approved on 2026-12-06 (pixel look px3).
- **M1, merged to main:** 01 livestock, 02 fish visuals, 03 crops, 05 items and storage, 07 beans, 09 interior map, 12 economy. Their cards still say `review`, waiting for the user's OK to mark them `done`.
- **M1, todo:** 04, 06, 08, 10, 11, 13, 14, 15, 17, and 16 (GATE G2).

The critical path to G2:
```
M1-06 jobs/staff ──┬─> M1-08 machines ──┐
                   └─> M1-10 customers ─┼─> M1-11 kitchen ─> M1-15 unattended day ─> M1-16 GATE G2
M1-17 dock/hatch ───────────────────────┘                    ^
M1-13 HUD, M1-04 crop visuals, M1-14 lighting ───────────────┘ (M1-16 needs 13 and 14)
```

## Phase 0: environment (blocks everything)
| # | Step | Who | Status |
|---|---|---|---|
| 0.1 | Install git-lfs, then `git lfs install && git lfs pull`. | user | done (2026-12-12). All 588 tests on main pass with the assets |
| 0.2 | Install the Godot 4.7.2 standard Linux build and pwsh 7, and later Blender 5.3. Put the paths in `tools/paths.local.ps1`. | orchestrator | done (Godot, pwsh and Blender 5.3.1 in `~/.local`) |
| 0.3 | Local model: Strata at `http://localhost:8080`, Qwen4-35B-A3B UD-IQ4_XS, 128k context. The harness is the orchestrator's runner (`~/Dokumente/SUSHI/agent-runner/run_packet.py`, outside the repo). | user | done |
| 0.4 | **P00**: tools run on Linux; green baseline | implementer (or orchestrator, if the user prefers not to wait) | ready |
| 0.5 | Mark the merged M1 cards `done` | orchestrator, after the user's OK | waiting-user |

## Phase 1: tasks whose dependencies are met
| Packet | Card | What | Status |
|---|---|---|---|
| P01, P01-2 to P01-5 | M1-17 | Dock and hatch sim, data and tests, test fallout, review fixes | done and **merged into main** (223ef96, local, not pushed): 588/588 pass, lint clean. The card stays in-progress until P01b's screenshots |
| P01b, P01b-2, P01b-3 | M1-17 | Dock and hatch view, screenshot pair. Branch `task/M1-17-dock-view`, worktree `wt-dock-view` | done and **merged into main** (9d97564, local, not pushed): 596/596, lint clean, screenshot pair checked. Card at review. P01b hit the round limit once; P01b-2 fixed review bugs (deck leak, hatch slides never shown, hatch placement); P01b-3 fixed what the screenshots showed (`DockSystem.dock_at` so scenario spawns reach the inbox, hatch buried in the wall, shot timing) |
| P02a–g | M1-06 | Jobs, staff and the Owner (7 packets plus the P02d-2 carry fix). Design: `docs/handoff/design/M1-06_jobs_staff.md` | done and **merged into main** (29d74dc, local, not pushed): 675/675, lint clean, bean screenshot checked. Card at review |
| P03a–c | M1-08 | Machines. Design: `docs/handoff/design/M1-08_machines.md`. Branch `task/M1-08-machines` from main. P03a: MachineSystem core; P03b: step 0 review fixes, operators, feed hauls, adjacent pull, acceptance tests, `scenarios/machines.json`; P03c: fillet station and rice mill models (Blender 5.3.1 now installed; runner tool `build_model`), status icon SVGs, MachineView | done and **merged into main** (10abbd0, local, not pushed): 698/698, lint clean, screenshots checked. Card at review. Review fixes by the orchestrator: b63b54a, 6756493, 4097274 (status seeding, board bob, wheel spin, icon height, fillet output 8 crates) |
| P04a–c | M1-10 | Customers. Design: `docs/handoff/design/M1-10_customers.md`. Branch `task/M1-10-customers` from main after M1-08 merges. P04a: tuning, seat data, state, seating, arrivals; P04b: the flow, stub pass, satisfaction, reviews, FF, acceptance; P04c: the view (to write after P04b) | done: P04a–c and the orchestrator reviews; merged into main (M1-10 card at review) |
| P05a–d | M1-11 | Kitchen, pass and servers. Design: `docs/handoff/design/M1-11_kitchen.md`. Branch `task/M1-11-kitchen` from main after M1-10 merges. P05a: data, state, shari hold, waste bin, demand, sold out; P05b: stations (dish recipes, COOK jobs, unattended rice cooker, plates to the pass); P05c: servers (serve, clear, wash), acceptance; P05d: view | P05a, P05b and P05c written (P05c has the FF design of §9: restaurant staff work inside the restaurant sub-steps). P05d to write after P05c. P05a next on `task/M1-11-kitchen` |
| P06 | M1-13 | HUD, build menu, inspector, at 100% and 150% UI scale. The fonts are already in `assets/fonts/`. | design |
| P07 | M1-04 | Crop and terrain visuals | design |
| P08 | M1-14 | Day/night lighting and ambience. Every sound must be licensed (Q2: music placeholder). | design |

Suggested order for a single local model: P03 (M1-08) → P04 (M1-10) → P05 (M1-11). P06–P08 fill gaps while the orchestrator reviews.

## The M1-06 split (the orchestrator designs it before cutting packets)
| Packet | Scope |
|---|---|
| P02a | done. `StaffTuning` (`balance.staff`) and `PathGrid`/`PathPlanner`: one `AStarGrid2D` per map, incremental updates, FIFO queue capped at 20 per tick |
| P02b | `Job` and `JobBoard`: kinds, target (map + cell + structure), role, priority, reservation, the unreachable flag, save and load |
| P02c | `StaffSystem` core: staff agents, assignment every 5 ticks (role → priority → distance → id), walking at the data speed, work progress, the Owner with every role, `daily_wages()` (the M1-12 hook) |
| P02d | Job producers and executors for the farm kinds: feed (pellets from storage), harvest tank, plant, harvest plot, water and flood, haul (`Inventory.take_at` and `put_at`) |
| P02e | Map transfer for the Owner through the door (2 game minutes, CONTENT §1), clicked jobs on another map, the return home |
| P02e2 | `HireStaffCommand` with the fixed candidate list, shifts, staff fast-forward |
| P02f | View: a `StaffCharacterSource` implementing `CharacterSource`, wired into `WorldView`. Remove the staff stubs and keep the customer stubs until M1-10. Update the `beans` scenario. |
| P02g | The card's acceptance tests: the 3-day fish handler, the farm ↔ shack crossing, the path cap. CONTENT §1 numbers. |

The orchestrator must decide these before writing P02a:
1. **D9 says clicks become Owner jobs.** Today the inspector-style commands (`FeedTankCommand`, `HarvestTankCommand` and so on) act instantly. Plan:
   - keep those commands as the instant *effects* (scenarios and tests use them)
   - add a `QueueOwnerJobCommand` (map, cell, kind) that the UI issues
   - check this against M1-13's needs
2. **Walkability.**
   - Terrain: which types block? Sea and wall surely, rock probably.
   - Building layer: which kinds block, and which are passable (the door)?
   - Work tile: the nearest walkable tile next to the footprint, with ties broken by a fixed order.
3. **Where jobs come from.**
   - Producers scan with the systems' query APIs every N ticks, in a sorted order, and dedupe on (kind, target).
   - Exclude the **import hatch as a haul target**: kitchen hauls must not ping-pong into it (see P01, decision 5).
4. **Data.**
   - New `balance.staff` keys: walk speed (the stub uses 1.6 tiles/s), work durations per job kind, the path cap, the assignment interval, and the shift hours.
   - Where the hire candidate list lives: `balance.json`, or a new content table. A new table touches `ContentDB`, which is a core change.
5. **The farm side of the shack door.** It's the facade at (78, 150), 6 × 5. Which tile is its doorway? The staff entrance tile on each map also needs deciding.

## Phase 2 onwards
- **M1-08 machines** (fillet station and rice mill): after P02. Use the M1-05 rule that outputs inherit the lowest input freshness, and the "operate" jobs from P02.
- **M1-10 customers:** after P02. Use the seat positions from the M1-09 notes, and the bubbles and poses from the M1-07 notes.
- **M1-11 kitchen, pass and servers:** after M1-08, M1-10 and P01. The waste bin empties through `DockSystem.hatch_returns`.
- **M1-15** auto-feeder, auto-haul, supplier auto-buy fallback, the `slice` scenario, and a 3-day balance run. Decide on the new-game tank stress (M1-01 orchestrator note), and on Q8 (fish grades), which is the user's call.
- **M1-16 GATE G2:** the user plays the slice. The orchestrator writes `docs/PLAYTEST_M1.md` and stops for sign-off.

## Carry-over notes (don't lose these)
- **Two conflicting notes on the hatch role.** M1-05 suggested `OUTPUT`, but the M1-12 supplier needs `can_put()`. P01 settles it as `STORE`, with a hidden `returns` buffer.
- **Running costs.** The dock adds 5 c/h, so the `empty` scenario now loses about 312 c a day instead of 192.
- **Windows-only tooling.** `bg_probe.ps1` and the TECH §6.1 focus measurements are Windows-specific. Q7 (locked-screen detection) is still open.
- **The tank hopper.** It reads like a bean's head peeking out of the water (M1-02 note). Look at it in M1-16.
- **Screenshot baselines** (`docs/art/g1`) were rendered on Windows. Linux/Vulkan output may differ slightly, so compare by eye and not pixel for pixel.


## Lint on Linux
`~/Dokumente/SUSHI/agent-runner/lint.sh <repo>` is a bash port of `tools/lint.ps1`. The runner exposes it as `run_lint`. main passes it (294 scripts). P01-5 fixed M1-17's 4 problems (the M1-17 branch is lint-clean; merged into M1-06). P02c step 0 fixes the P02a and P02b problems.
