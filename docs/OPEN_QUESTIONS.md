# Open questions

These need the user's decision. Agents add new entries at the bottom with the date and the task ID that raised them. Don't build anything that depends on an open answer. Use a placeholder and keep going.

| # | Question | Needed by | Current placeholder |
|---|---|---|---|
| Q1 | Final title of the game. | M6-06 | "Reel to Roll" |
| Q2 | Where does the music come from: commissioned, a licensed library, CC0, or a licensed generator? | M6-02 | Silence, or a CC0 placeholder loop |
| Q3 | ~~Budget of Meshy credits~~ **Answered 2026-12-05:** a *small* Meshy budget is allowed for organic models (fish, bean accessories). Report every generation (what it was, and the credits) in the task card and in `assets/LICENSES.md`. Still ask before any batch of more than about 5 models. | — | — |
| Q4 | Distribution: Steam, itch.io, or personal use only? This affects the export, achievements and the save location. | M6-06 | Personal (zip build) |
| Q5 | Story framing. Proposed: a light "Grandma's notebook" thread that gives the first hours direction. The alternative is no story. | M6-01 | Notebook goals with no dialogue |
| Q6 | Staff and customers: human beans (current) or animal folk (otters, cats…)? | Before the M3 character content | Human beans |
| Q7 | (2026-12-06, M0-07) Godot can't tell when a focused window is hidden: on a locked PC, or under an always-on-top window, the game stays ACTIVE and renders at full rate. Should the game drop to the UNFOCUSED caps after 5 minutes in ACTIVE with no input (or when Windows reports the session locked)? This would add a row to the TECH §6 state table. | M4-04 | Not built. ACTIVE stays at full rate |
| Q8 | (2026-12-07, M1-01) Which conditions should earn fish grades A and S? GDD §8.2 says the grade comes from lifetime conditions plus feed quality, and CONTENT §6 prices A at ×1.15 and S at ×1.35. If ideal water with plain pellets gave A or S, every competent tank would sell above B, which shifts the whole economy. | M1-15 (slice balance) | Ideal water + plain pellets = score 1.0 = **B**. A needs score ≥ 1.05 and S ≥ 1.15, reachable only through a feed-quality bonus that doesn't exist yet. Poor water (lifetime average under 0.85) gives C. Thresholds in `balance.json` `livestock.grade_thresholds` |
