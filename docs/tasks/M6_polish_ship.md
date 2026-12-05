# M6: Polish and ship

Goal: a build that's ready to release. **These cards are outlines. Refine them after gate G4.**

---

### M6-01 · Onboarding
Status: todo · Workstream: UI + SYS · Depends on: M3-14 · Needs: Q5

- A first-hour guided flow through the notebook goals: contextual hints, highlight arrows and a "why" tooltip on first sight of each system.
- The guidance can be skipped. No unskippable dialogue.
- A first-time watch-mode hint once the player has a first automation running.

---

### M6-02 · Audio, full pass
Status: todo · Workstream: AUDIO · Needs: Q2
Read: ART §12

- The final music (day, night, the 5 style interiors, seasonal variants).
- Every sound effect in ART §12, the final ambience mix, and voice limits.
- Licensing complete in `assets/LICENSES.md`.

---

### M6-03 · UI/UX polish and accessibility
Status: todo · Workstream: UI

- A consistency pass over every panel.
- Tooltips everywhere, and keyboard navigation for the panels.
- Colorblind palettes verified with a simulator.
- Text readability at 75% UI scale.

---

### M6-04 · Performance pass
Status: todo · Workstream: VIEW + CORE
Read: TECH §11

- Profile `late_game` plus 50% more content.
- Hit every budget in TECH §11.
- Consider a GDExtension port only for proven hot spots (D1).

---

### M6-05 · Localization prep
Status: todo · Workstream: CORE + UI
Read: TECH §9

- Extract every player-visible string into translation CSVs.
- Pseudo-localization test (+40% text length) for UI overflow.
- English as the baseline.

---

### M6-06 · Export and packaging
Status: todo · Workstream: CORE · Needs: Q1, Q4

- A Windows export preset, the app icon and the version stamp.
- A crash log written to `user://logs/`.
- `tools/export.ps1` producing a zip (or Steam depot files if Q4 says so).
- A clean-machine test.

---

### M6-07 · Final balance and playtest loop
Status: todo · Workstream: QA

- Two rounds of playtesting by the user (and anyone else they invite), each followed by a tuning round.

---

### M6-08 · Bug bash and save compatibility
Status: todo · Workstream: QA

- A full regression across all scenarios.
- Saves from M3 onward must load (migration fixtures).
- No known crash bugs.

---

### M6-09 · Release candidate — **GATE G5**
Status: todo · Workstream: QA

- **User sign-off on the release candidate build.**
