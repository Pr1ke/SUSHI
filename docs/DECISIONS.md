# Locked decisions

Agents build on these and don't reopen them. Only the user can change one. Agents propose changes in `OPEN_QUESTIONS.md`.

| # | Decision | Why |
|---|---|---|
| D1 | **Godot 4.x**, latest stable version, pinned in M0-01. Standard (non-.NET) build. **Typed GDScript**. A C++ GDExtension only if profiling shows a hot path needs it. | It's a native desktop runtime that keeps running in the background. Scenes and scripts are text files agents can edit. It's free and exports to Windows. |
| D2 | **Real-time 3D, low-poly, toon-shaded "seaside diorama" look**, through an **orthographic isometric camera** that rotates in 90° steps. **Amended at G1 (2026-12-06): rendered as "3D pixel art"**, meaning a low internal resolution scaled up with nearest-neighbour (no smoothing), pixel-aligned texture detail and 1-pixel outlines (ART_AUDIO §4a). | Agents can produce consistent 3D models in code. Water, lighting and day/night read beautifully in 3D. The user chose this, then asked at G1 for a look closer to Stardew-style pixel art. |
| D3 | **Offline catch-up is a setting.** On by default, capped at 8 real hours (adjustable from 0 to 24 h). It is conservative: it yields at most what live play would. | The user chose optional catch-up. Active play should stay worth more than leaving the game closed. |
| D4 | **One continuous map.** Interiors are shown by cutaway (roofs fade, front walls lower), never as separate scenes. | Seeing everything at once is what makes watching enjoyable. |
| D5 | **The simulation is plain data on a fixed 10 Hz tick**, deterministic, and separate from rendering. | Makes background running, fast-forward, save/load, headless tests and balance runs possible. |
| D6 | **No power grid.** Machines have running costs instead. | Water and items are the two networks. A third would dilute both. |
| D7 | **Water is simulated per network** (a set of connected pipes), not per pipe segment. | Readable and cheap, and still a real puzzle: mixing, treatment, capacity. |
| D8 | **Machines take items from belts through input and output ports** on their sides. There are no inserter arms. | Fewer fiddly pieces, and the flow stays visible. |
| D9 | **No directly controlled avatar.** The **Owner** is a character in the world who performs the jobs the player clicks, at top priority. Otherwise the Owner works like any staff member. | One job system covers both manual and automated work, so moving from manual to automated feels natural. |
| D10 | **No game over.** No bankruptcy. Losses are capped, and everything can be recovered. | Background play comes first. |
| D11 | **People are chibi "bean" folk** with procedural (code-driven) animation. | Readable at isometric scale, cheap to vary, and no rigging pipeline is needed. |
| D12 | **Content is data**: JSON files in `data/`, validated at load time and in tests. | Balance changes need no code changes, and agents can edit content safely. |
| D13 | **Windows desktop first**, mouse and keyboard. | The user's platform. Godot can export to Mac and Linux later. |
| D14 | **Fictional town "Shiokaze Bay"** with real foods, and no real brands or restaurant names. The currency is **coins**. | An original setting. |
| D15 | **Simple belts**: one lane, slot-based, each slot carries a crate of a single item type. | Readable, deterministic, cheap to simulate. |
| D16 | **The kaiten (conveyor-belt sushi) loop is the restaurant's showpiece** for automation. | It's the restaurant equivalent of a factory belt, and very satisfying to watch. |
| D17 | **Closed loops are a core theme.** Fish waste water fertilizes paddies, rice bran and fish scraps become feed, and spoiled food becomes compost. | It gives the farm and the restaurant one shared puzzle and a feeling of circular efficiency. |
