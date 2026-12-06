# M4: Background play

Goal: polish the defining feature. The game should be a pleasure to keep in a corner of the screen during a movie: cheap to run, pretty to glance at, and rewarding to come back to.

---

### M4-01 · Watch mode window
Status: todo · Branch: — · Workstream: UI + VIEW · Depends on: M0-07
Read: GDD §4 · TECH §6 · ART §9

Build:
- Toggle with F, or a HUD button. It switches to a compact window (size presets 480×270, 640×360 and 960×540, or the last size used). It's borderless, with optional always-on-top, and it remembers its position, including on a second monitor.
- The watch HUD pill: coins per hour, stars, alert count, time of day.
- Click-through is not required. A hover reveals small controls: exit watch mode, pause, mute.
- Restores the previous window state exactly on exit.

Acceptance:
- [ ] Works on a multi-monitor setup, and restores after Windows sleep and resume.
- [ ] Screenshots at every size preset.

Notes for next agent: —

---

### M4-02 · Director camera
Status: todo · Branch: — · Workstream: VIEW · Depends on: M4-01, M2-12
Read: GDD §4

Build:
- An "interest" scorer over the sim events: a kitchen-line rush, harvests, a drone convoy reaching the export dock, critic visits, star milestones, a feeding frenzy, fireflies at night.
- The camera tours the high-interest spots with slow eased pans and zooms, holds 15–40 s per shot, avoids repeating itself, and lingers on the restaurant during rushes.
- It runs in watch mode, and optionally in the main window after N minutes without input (a "screensaver" setting).
- Any input hands control back immediately.

Acceptance:
- [ ] A 10-minute screen-capture sequence (`-Sequence` at intervals) shows at least 6 distinct shots with no jarring cuts.

Notes for next agent: —

---

### M4-03 · Offline catch-up
Status: todo · Branch: — · Workstream: CORE · Depends on: all M3 systems
Read: TECH §7 · D3

Build:
- `fast_forward()` implementations for every system, following TECH §7.
- The load-time trigger, the cap setting, the progress UI and the efficiency factor.
- The "While you were away" report.
- Guards: a clock that went backwards, a save from the future, and a first launch.

Acceptance:
- [ ] Validation test: fast-forward income over 1 game day is within 75–100% of the live run.
- [ ] 8 h of catch-up on `late_game` takes ≤ 10 s.
- [ ] No negative stock or other impossible state after catch-up (invariant checks).

Notes for next agent: —

---

### M4-04 · Focus states and performance, finalized
Status: todo · Branch: — · Workstream: VIEW · Depends on: M0-07, M3-15
Read: TECH §6, §11

Build:
- Tune the UNFOCUSED quality reductions.
- Verify the MINIMIZED behavior on `late_game`.
- Audio ducking and muting on unfocus (a setting).
- Measure everything again and update the "Measured" subsection in TECH §6.

Acceptance:
- [ ] Budgets met on `late_game`: unfocused ≤ 5% CPU and minimized ≤ 3%, with drift ≤ 1% over 30 minutes.
- [ ] Playing a 1080p video in another app alongside shows no stutter in either one. This is a manual check, reported by the agent or the user.

Notes for next agent: —

---

### M4-05 · Notifications and alert filters
Status: todo · Branch: — · Workstream: UI · Depends on: M2-12
Read: GDD §4 (R2–R4)

Build:
- Taskbar flash for critical alerts (`window_request_attention`) and an optional gentle chime.
- Per-category alert filters: mute, show, or flash.
- "Quiet hours" (no flashing during set hours).

Acceptance:
- [ ] A critical alert raised while unfocused flashes the taskbar once. Repeats of the same alert don't flash again.

Notes for next agent: —

---

### M4-06 · Gentle-failure audit and chaos test
Status: todo · Branch: — · Workstream: QA · Depends on: M3-15
Read: GDD §14 · D10

Build:
- An audit of every system for death spirals. Write each finding and its fix into the card.
- A chaos mode in the balance harness: random breakdowns, staff absences, a supplier delay, a price crash and a heat wave.
- A run of `late_game` for 24 game days with chaos on.

Acceptance:
- [ ] Chaos run: no permanent stall, losses bounded as the GDD specifies, coins recover without input.
- [ ] Every new alert type has a "Suggested fix".

Notes for next agent: —

---

### M4-07 · Settings menu
Status: todo · Branch: — · Workstream: UI · Depends on: M4-01, M4-03, M4-04

Build:
- **Graphics:** preset, outlines, depth of field, shadows, SSAO, fps caps per focus state.
- **Background:** unfocused fps, audio behavior, "since you looked" threshold, director screensaver delay, offline catch-up toggle and cap.
- **Audio:** sliders per bus.
- **UI:** scale, colorblind palettes, key rebinding.
- **Saves:** autosave interval.
- Stored in `user://settings.cfg`.

Acceptance:
- [ ] Every setting applies live and persists after a restart.

Notes for next agent: —

---

### M4-08 · Movie test — **GATE G4**
Status: todo · Branch: — · Workstream: QA

Build:
- `docs/PLAYTEST_M4.md`: "Set up your island, start a movie, put the game in watch mode, and come back now and then. Close the game overnight and reopen it."

Acceptance:
- [ ] **The user does a movie session and an overnight close, then gives feedback.** It's turned into cards.

Notes for next agent: —
