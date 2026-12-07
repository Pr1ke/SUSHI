# Art and audio direction

## 1. The style in one sentence
**A sunny, hand-crafted seaside diorama in pixel art:** chunky low-poly shapes rendered as crisp pixel art (§4a), palette colors with pixel-level texture detail, warm light and cool tinted shadows, 1-pixel outlines, and lots of small moving life.

> **G1 feedback (2026-12-06):** the user asked for a look "closer to Stardew's pixel look". The first, smooth toon frame was not approved. Pixel rendering (§4a) is now part of the style. Stardew remains a reference for feel only; never copy it.

- **The mood we're after:** the coziness and warmth of farming-life games (the user mentioned Stardew Valley), combined with the clarity of tidy isometric builders.
- **No copying:** don't reproduce any existing game's art, characters or UI. Reference sheets for feel are fine. Copying isn't.
- **Readability beats detail.** At the default zoom, every object has to be identifiable by its silhouette and color.
- **Saturated but harmonious.** Use the palette (§3), never arbitrary colors.

## 2. Camera and scale
- **Camera:** orthographic `Camera3D`.
  - Pitch −30°, yaw 45°. This is a friendlier dimetric look than true isometric (35.26°).
  - Q/E rotate the yaw in 90° steps, tweened over 0.35 s.
- **Zoom:** orthographic size from 8 (close-up of a tank) to 60 (district view). Default 22.
- **Scale:** 1 Godot unit = 1 m = 1 tile.

  | Object | Size |
  |---|---|
  | Characters | 1.1 m tall (chibi) |
  | Doors | 1.0 × 2.0 m |
  | Walls | 2.5 m (0.5 m stub when cut away) |
  | Round tank | 2 m across, 1.2 m tall, standing in its 3 × 3 tile footprint (as in the G1 frame) |
- **Interior camera:** a restaurant map first opens centred on the room at ortho size 14. The camera is remembered per map.
- **Default composition:** the horizon is never visible. The sea fills the background on the coast side. (Tilt-shift depth of field was dropped at G1, see §4a.)

## 3. Palette (initial; tune at the style-frame gate)
All model colors come from a **256 × 256 palette atlas** (`assets/textures/palette.png`): 16 × 16 swatches, each with a light-to-dark ramp. Models UV-map faces to swatches, so there's **one shared material** and batching works.

| Group | Hex |
|---|---|
| Sea | deep `#1B6E8A` · mid `#2FA3B5` · shallow `#6FD6D0` · foam `#E8FFF8` |
| Land | sand `#F2D49B` / `#E0B872` · grass `#7BC95F` / `#4FA65A` / `#2F7D4F` · soil `#8A5A3B` · stone `#B8B5AE` |
| Paddy and crops | paddy water `#8FD3C7` · young rice `#A8D86E` · ripe rice `#E8C95A` · cucumber `#4CAF50` · avocado `#9CCC65` · wasabi `#8BC34A` |
| Wood | light `#D9A066` · mid `#A8693E` · dark `#6B3E26` |
| Roofs and fabric | roof red `#D9534F` · roof teal `#3E8E9E` · *noren* indigo `#2E3A87` · paper `#FFF3DC` |
| Fish and food | salmon `#FF8A65` · tuna red `#C62E45` · otoro pink `#F7A1A8` · hamachi cream `#F6E7C8` · rice white `#FFF8EC` · nori `#24352B` · ginger pink `#F4B6B6` · tamago `#FFD54F` |
| Metal and glass | steel `#9FB3BF` · tank glass tint `#BFEFFF` |
| Light | lantern glow `#FFC857` · neon pink `#FF4FA3` · neon cyan `#3FE0FF` |
| Line and shade | outline `#2B2238` (dark plum, **never pure black**) · shadow tint `#5B4B8A` |
| UI | paper `#FFF3DC` · ink `#3B2F2F` · accent `#E76F51` · good `#5BAE6A` · warn `#F2A541` · bad `#D9534F` |

## 4. Shading, lighting and post-processing
- **Toon shader** (`assets/shaders/toon.gdshader`):
  - A 3-band light ramp: lit, mid, shadow.
  - The shadow band is tinted toward `#5B4B8A`.
  - A soft rim light from the sky color.
  - Albedo comes from the palette atlas. Optionally, an emission mask from the atlas alpha channel.
- **Outlines:** a screen-space edge pass, run as a post-process on depth and normals.
  - 1.5 px at 1080p, scaling with resolution, in the outline color.
  - Fallback: an inverted-hull `next_pass` material for hero objects.
  - There's a toggle for low-end machines.
- **Shadows:** directional light shadows, soft, kept close to the camera's view (shadow distance tuned to the zoom).
- **Day/night cycle,** with keyframes on the sun angle, light color, ambient light and sky gradient:

  | Time | Look |
  |---|---|
  | Dawn (05–07) | Peach and pink |
  | Day (08–16) | Warm white |
  | Golden hour (17–18) | Amber |
  | Dusk (19–20) | Purple |
  | Night (21–04) | Deep blue ambient with warm emissive lanterns and windows. Fireflies over the paddies |
- **Post-processing:**

  | Effect | Setting |
  |---|---|
  | Glow | Subtle, on emissive surfaces only |
  | SSAO | Low intensity |
  | Color grading | A LUT with lifted shadows, slightly warm |
  | Tilt-shift depth of field | Removed at G1 (§4a) |
  | Vignette | Light |

## 5. Modeling rules
- **Triangle budgets:**

  | Kind | Triangles |
  |---|---|
  | Small props | 100–600 |
  | Machines and tanks | 400–2,000 |
  | Buildings | ≤ 4,000 |
  | Characters | ≤ 1,500 |
  | Fish | ≤ 400 |
  | Dishes on plates | ≤ 300 |
- **Shapes:** chunky proportions with slightly exaggerated tops. Small bevels on visible edges, roughly 0.03–0.06 m. No thin parts under 0.05 m.
- **Pivot and orientation:** the pivot sits at the bottom center of the footprint, and the front faces −Z. Footprints align exactly to the tile grid.
- **Export:** glTF 2.0 binary (`.glb`), Y-up, 1 unit = 1 m, the palette material only (plus special-shader material slots, named `mat_water`, `mat_glass`, `mat_emissive`).
- **Naming:** `<category>_<name>[_<variant>].glb`, for example `tank_round.glb`, `machine_rice_mill.glb`, `decor_lantern_paper.glb`, `fish_salmon.glb`, `dish_salmon_nigiri.glb`.
- **Readability:** every machine has a **distinct silhouette and an accent color**, plus a visible "working" animation (spinning, steam, bobbing, conveyor motion).

## 6. Characters (D11)
- **Bean body:** a capsule with the head merged into it, dot eyes, blush marks, and small floating mitten hands.
- **Variation** comes from:
  - skin and outfit palette swaps
  - about 10 hair shapes, about 8 hats, bags, glasses
  - role accessories:

  | Role | Accessory |
  |---|---|
  | Chef | Headband (*hachimaki*) and apron |
  | Waiter | Vest |
  | Farmhand | Straw hat |
  | Fish handler | Rubber boots and cap |
  | Owner | Distinct indigo coat |
- **Procedural animation** (all in code, `src/view/characters/bean_animator.gd`):

  | Animation | Motion |
  |---|---|
  | Walk | 2 Hz bob of 0.06 m, ±4° lean |
  | Carry | Crate held above the head |
  | Work | Squash and stretch, 3 Hz, with hand motion along a work-specific path (chop, stir, net) |
  | Sit | |
  | Eat | Bounce on each bite |
  | Happy | Hop and a heart particle |
  | Impatient | Foot tap and a steam puff |
  | Bow | On greeting: "irasshaimase!" bubble |
  | Blink | Shader or texture swap every 2–6 s at random |
- **Thought and speech bubbles:** a billboard with a dish icon, a clock, hearts or "!".
- **As built (M1-07):** role accessories for every staff role (processor, porter, mechanic, cook and dishwasher included), seed-driven hair, hats and palette swatches, and a small pixel effect at the hands for each work loop (sparks for chop, a splash for net, dirt for plant, steam for stir). Bubbles are pixel-snapped billboards inside the pixel viewport, one texel per internal pixel, drawn over walls. Models: `char_acc_*`, `char_hair_*`, `char_tool_*` in `assets/models`, built by `asset_src/blender/characters/bean.py`.

## 7. Fish and water
- **Fish:**
  - Distinct silhouettes and colors per species.
  - Swim cycle in a vertex shader: a sine wave along the body length, with amplitude growing toward the tail.
  - Boids per tank (cohesion, alignment, separation, plus bounds). The schools look different by species: salmon cruise, mackerel school tightly, octopus creep.
  - Stressed fish move slowly and their color desaturates by 30%.
- **Water shaders:**

  | Shader | Look |
  |---|---|
  | `water_sea` | Stylized waves, depth-based color, shoreline foam (depth difference), sparkles |
  | `water_tank` | Tinted volume: an inner box with fog and caustics projected onto the floor and the fish, a rippling surface, and a glass rim with a fresnel highlight |
  | `water_paddy` | A flat reflective tint with reeds poking through, and ripples when it rains |
  | `pipe_flow` | A scrolling stripe visible in the water overlay. The color shows the water type: fresh = blue, salt = teal, drain = olive |
- **Feeding splash, pellets, bubbles and harvest sparkles:** 1 px pixel sprites on palette, moved on the CPU and drawn by one MultiMesh per tank (decided in M1-02 instead of GPU particles: they stay crisp, screenshots repeat exactly, and an idle tank costs nothing).
- **Murk:** a tank's water turns a dithered algae green as clarity drops, hiding the fish. Only tanks connected to water show a trickle of inlet bubbles.
- **Fish size** follows the cohort's average weight (cube root of weight ÷ market weight), so young schools look small.

## 8. VFX and "juice" list
Each entry is cheap and runs off a sim event:
- Coins pop up and arc to the HUD counter on a sale, batched when there are many.
- Splash and a sparkle on harvest.
- Machines pop and bounce items out of their output.
- Steam from the rice cooker and the soup pot.
- Plate clatter and a small stack bump when a customer takes a plate.
- Placement squash and stretch, with a dust puff.
- Crop sway in the wind (a vertex shader, phase-offset by world position).
- Ripening sparkle on mature crops.
- Lanterns flicker on at dusk.
- A rule fired: a small glyph pulse on the building.
- A star milestone: confetti and a little fanfare.

## 9. UI look
- **Theme:** "washi paper and warm wood". Paper-colored panels, wood-trim headers, rounded corners (12 px), soft drop shadows.
- **Fonts** (OFL): **M PLUS Rounded 1c** for headings, **Nunito** for the body. Minimum 14 px at 100% UI scale.
- **Icons:**
  - **Generated:** items, dishes and buildings are rendered from their 3D models by the icon baker (§10.4) at 128 px on a transparent background.
  - **Hand-made SVG:** status icons and the UI glyphs.
- **Colorblind safety:** status icons use shape *and* color (circle = working, triangle = warning, octagon = stopped). Overlays have colorblind-safe palette options.
- **Watch-mode HUD:** a single translucent pill with coins per hour, stars, alert count and the time of day.

## 10. Asset pipeline
### 10.1 Blender scripts (primary)
- `asset_src/blender/lowpoly_kit.py` is a shared library with these helpers:
  - beveled box, rounded cylinder, lathe from a profile, extrude along a path, simple boolean
  - `assign_palette(face_selection, swatch_name)`, which sets UVs onto a palette swatch
  - export to glb with the conventions in §5
- One script per asset (or per family), for example `asset_src/blender/machines/rice_mill.py`, run with `blender --background --python <script> -- --out assets/models/<name>.glb`.
- `tools/build_assets.ps1` runs every script, or just those matching `-Only`. Assets are reproducible from source, so agents iterate by editing the scripts.
- **Animated parts** (mill wheel, belt rollers) are separate named nodes in the glb, and Godot animates them in code.

### 10.2 Meshy (organic hero models; only with approval, Q3)
- **Use it for:** complex organic shapes where scripts struggle, such as detailed fish species, bonsai, plush decor and character accessories.
- **Prompt template:** `low-poly stylized cartoon <subject>, chunky soft shapes, flat solid colors, no texture detail, game asset, isolated`.
- **Cleanup** (`asset_src/blender/meshy_cleanup.py`):
  1. Decimate to the triangle budget.
  2. Recenter and rescale.
  3. Snap each face's color to the **nearest palette swatch**, then reassign UVs to the palette atlas.
  4. Export using the conventions in §5.
- Log every generated asset in `assets/LICENSES.md` with its source.

### 10.3 Godot-side procedural assets
Terrain tiles, paddy bunds, pipes and belts are built in code from small modular pieces, using MultiMesh or SurfaceTool for auto-tiling.

### 10.4 Icon baker
`src/debug/icon_baker.tscn` loads every model referenced in `data/`, frames it with a fixed 3/4 camera and a studio light rig, and writes `assets/icons/generated/<id>.png`. It runs through `tools/run.ps1 -Scenario icon_bake`.

## 11. Asset list by milestone
| Milestone | Assets |
|---|---|
| M0 style frame | Terrain (grass, sand, sea, shore), round tank + water, salmon, pipe set (straight, corner, T, cross) + well pump, 6 tiles of rice in 3 stages, shack restaurant (floor, walls, roof, door with *noren*), counter + 4 stools, rice cooker, bean character (base + chef + customer variant), paper lantern, a few rocks and bushes |
| M1 slice | Fillet station, rice mill, storage shelf, cold storage, crates (one per item kind; color-coded label), salmon nigiri and cucumber maki dishes, plates, fridge, nigiri and maki stations, export dock, shack facade, shack interior kit (floor and wall styles, import hatch, pass, wash station, waste bin, table for 2, door), bush and tree set. Done in M1-09: `station_maki`, `kitchen_fridge`, `kitchen_wash_station`, `kitchen_waste_bin`. Still needed: the shack facade model with its name sign (the farm shows a placeholder box) |
| M2 automation | Belts (straight, curve, splitter, merger, filter, bridge, ramps), auto-feeder, harvest pump, filter, aerator, heater/chiller, biofilter, settling pond, valve, sea intake, sprinkler, drip line, sluice gate, drone hub, drone, kitchen machines (mixer, oven, slicer, nigiri assembler, maki roller), serving robot and dock, dishwasher pieces + 6 plate colors, replenishment station, belt seats, status icons |
| M3 content | Table conveyor and kaiten loop pieces with 6 plate colors, Every species and crop in CONTENT §2–3, every machine in §4–5, every dish in §7, decor kits for 5 styles (12–20 items each), display aquarium, *ikesu*, sea pen, raceway, pond, salt pan, fermentation cellar, nori press, market stall, terrain for the hills and stream |
| M5 depth | Seasonal variants (cherry blossom trees, autumn foliage, snow caps), ocean pen, tuna, rain and storm effects, second restaurant shells, festival decor |

## 12. Audio direction
- **Music** (sourcing: Q2):
  - Cozy acoustic lo-fi with Japanese instrument colors (koto, shakuhachi, shamisen, taiko accents) blended with soft beats.
  - Day and night playlists.
  - Each restaurant style has its own interior track (CONTENT §9). The camera zone crossfades between them.
  - The playlist never repeats one track back to back.
  - Music has its own volume slider and an "unfocused" behavior setting (TECH §6).
- **Ambience layers** blend by camera position and zoom:
  - surf and seagulls on the coast
  - frogs and insects over the paddies at night
  - wind in the hills
  - restaurant murmur, scaled by the number of customers
  - bubbling near tanks
- **Sound effects** (CC0 sources such as Kenney or Freesound CC0, or our own recordings):

  | Area | Sounds |
  |---|---|
  | UI | Click, hover, open, close, error |
  | Building | Place, remove |
  | Water | Splash (feed, harvest), bubbles, pump hum, valve |
  | Machines | Belt hum and crate clack, machine loop for each type, rice cooker "ding", knife chops, torch whoosh, fryer sizzle |
  | Restaurant | Plate clatter, register "cha-ching", door chime |
  | People | Greeting voice blips (gibberish "bean speak", no real voice lines), happy chime, review notification |
  | Events | Star fanfare, critical alert chime (gentle, never jarring) |
- **Mixing:**
  - Sound effects are spatialized and attenuated by zoom, and capped at N voices per type to avoid noise when hundreds of events fire.
  - In watch mode, only the music, the ambience and occasional highlights play.

## 4a. Pixel rendering (added at G1)
- **Low internal resolution.** The 3D scene renders into a SubViewport at a fixed fraction of the window (the pixel scale: **px3, one third of the window, so 640 × 360 at 1080p; chosen by the user at G1 on 2026-12-06**; px2 and px4 stay available as settings). It is scaled up with **nearest-neighbour** filtering. No smoothing, no MSAA, and no FXAA on the pixel layer.
- **Stable pixels.** The camera position snaps to the texel grid in view space, so static objects never shimmer while panning. Smooth scrolling comes from offsetting the upscaled image by the sub-pixel remainder (the standard "pixel-perfect 3D" technique). Movement of objects may stay unsnapped.
- **Pixel-level texture detail:**
  - Surfaces get pixel-art detail in world space, at the same density as the screen pixels: two- or three-tone noise or pattern variation per palette swatch (grass blades, sand speckle, wood planks, roof tiles, water sparkle).
  - This detail is what gives the hand-crafted feel. Flat surfaces alone look like low-res renders.
  - Use the existing palette ramps, so it stays on palette.
- **Shading:** keep the 3-band toon ramp, but band edges may use **ordered (Bayer) dithering**. Shadows stay plum-tinted.
- **Outlines:** exactly **1 pixel** at the internal resolution, in the plum outline color. Interior creases stay optional.
- **Removed:** tilt-shift depth of field (it fights the pixel look). Glow, if kept, also renders at the low resolution.
- **UI:** stays at full resolution, so text stays readable. The pixel-style UI theme is decided in M1-13 (OFL pixel fonts are fine).
- **Zoom:** the internal resolution stays fixed, so screen pixels stay the same size at every zoom. Zoom steps should keep the pixel density pleasing; prefer discrete steps. As built (M0-10): `IsoCamera.ZOOM_STEPS` = 8, 10, 13, 17, 22, 28, 36, 46, 60 (orthographic size in metres), one step per wheel notch.

## 13. Style frame (gate G1)
Produced by M0-09 at 1920 × 1080 using the `style_frame` scenario. **Revised at G1 (2026-12-06):** M0-09b produces two pixel-rendered frames, a farm exterior (below, with the shack facade instead of a cutaway, plus a carrier drone over the export dock) and a kitchen interior (import hatch, a short belt, rice cooker, nigiri station, the pass, a server bean carrying a plate to 2 customers). The original single frame showed, at golden hour:
- a stretch of coast with stylized sea and foam
- a round tank with a school of salmon and caustics, connected by a pipe to a well pump
- 6 rice tiles in mixed stages
- the shack restaurant in cutaway, with a chef bean behind the counter, 2 customer beans on stools and a lit paper lantern
- a few bushes and rocks

The user approves it, or gives notes, **before any M1 art production starts**.

**Approved 2026-12-06 at px3.** The reference frames are in `docs/art/g1/` (farm day and night, kitchen day and night). Match new art against them.
