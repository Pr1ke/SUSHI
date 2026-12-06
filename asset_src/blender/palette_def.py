"""Palette swatch table: the single source of truth for every model color.

The hex values come from docs/ART_AUDIO.md section 3. `gen_palette.py` turns this
table into the 256 x 256 atlas (assets/textures/palette.png) plus a name map
(assets/textures/palette.json) that Godot reads. `lowpoly_kit.py` imports it to
map swatch names to UV coordinates.

Atlas layout (pixel space, origin top-left like Godot and glTF):
- 16 x 16 cells, each CELL = 16 px square.
- Each cell is a light-to-dark ramp of TONES = 4 columns, each 4 px wide:
  tone 0 = light, 1 = base (the hex below), 2 = shade, 3 = deep.
  Shade and deep tones shift hue toward the shadow tint (ART section 3).
- Alpha is an emission mask: 255 = not emissive. Emissive swatches ("glow")
  store alpha 128, which the toon shader reads as mask 1.0.
- Row 15 holds the "key" swatches. The toon shader replaces their color with
  per-instance colors (skin, outfit, hair, accent), which is how characters get
  palette swaps without extra materials. Their atlas color is the default.

Swatches marked `added` are not in ART section 3 yet. They are proposed
additions (skin tones, a few neutrals) to be confirmed at the G1 gate.
"""

ATLAS_SIZE = 256
CELL = 16
GRID = ATLAS_SIZE // CELL  # 16 cells per row and column
TONES = 4
TONE_WIDTH = CELL // TONES  # 4 px
BASE_TONE = 1
KEY_ROW = 15

# (name, hex, group, flags). Flags: "glow" = emissive, "added" = not in ART yet.
# Order matters only for layout: entries fill rows left to right, 16 per row,
# except KEY swatches, which go to row 15.
SWATCHES = [
    # Sea
    ("sea_deep", "#1B6E8A", "sea", ()),
    ("sea_mid", "#2FA3B5", "sea", ()),
    ("sea_shallow", "#6FD6D0", "sea", ()),
    ("sea_foam", "#E8FFF8", "sea", ()),
    # Land
    ("sand_light", "#F2D49B", "land", ()),
    ("sand_dark", "#E0B872", "land", ()),
    ("grass_light", "#7BC95F", "land", ()),
    ("grass_mid", "#4FA65A", "land", ()),
    ("grass_dark", "#2F7D4F", "land", ()),
    ("soil", "#8A5A3B", "land", ()),
    ("stone", "#B8B5AE", "land", ()),
    # Paddy and crops
    ("paddy_water", "#8FD3C7", "crops", ()),
    ("rice_young", "#A8D86E", "crops", ()),
    ("rice_ripe", "#E8C95A", "crops", ()),
    ("cucumber", "#4CAF50", "crops", ()),
    ("avocado", "#9CCC65", "crops", ()),
    ("wasabi", "#8BC34A", "crops", ()),
    # Wood
    ("wood_light", "#D9A066", "wood", ()),
    ("wood_mid", "#A8693E", "wood", ()),
    ("wood_dark", "#6B3E26", "wood", ()),
    # Roofs and fabric
    ("roof_red", "#D9534F", "fabric", ()),
    ("roof_teal", "#3E8E9E", "fabric", ()),
    ("noren_indigo", "#2E3A87", "fabric", ()),
    ("paper", "#FFF3DC", "fabric", ()),
    # Fish and food
    ("salmon", "#FF8A65", "food", ()),
    ("tuna_red", "#C62E45", "food", ()),
    ("otoro_pink", "#F7A1A8", "food", ()),
    ("hamachi_cream", "#F6E7C8", "food", ()),
    ("rice_white", "#FFF8EC", "food", ()),
    ("nori", "#24352B", "food", ()),
    ("ginger_pink", "#F4B6B6", "food", ()),
    ("tamago", "#FFD54F", "food", ()),
    # Metal and glass
    ("steel", "#9FB3BF", "metal", ()),
    ("glass_tint", "#BFEFFF", "metal", ()),
    # Light (emissive)
    ("lantern_glow", "#FFC857", "light", ("glow",)),
    ("neon_pink", "#FF4FA3", "light", ("glow",)),
    ("neon_cyan", "#3FE0FF", "light", ("glow",)),
    # Line and shade
    ("outline", "#2B2238", "line", ()),
    ("shadow_tint", "#5B4B8A", "line", ()),
    # UI (shared with the theme; ui_paper equals paper)
    ("ui_paper", "#FFF3DC", "ui", ()),
    ("ui_ink", "#3B2F2F", "ui", ()),
    ("ui_accent", "#E76F51", "ui", ()),
    ("ui_good", "#5BAE6A", "ui", ()),
    ("ui_warn", "#F2A541", "ui", ()),
    ("ui_bad", "#D9534F", "ui", ()),
    # Proposed additions (G1): skin tones for the bean folk, and a steel shade
    # for dark machine parts. Everything else reuses the table above.
    ("skin_light", "#FFE2C6", "added", ("added",)),
    ("skin_mid", "#F2C29B", "added", ("added",)),
    ("skin_tan", "#C98D63", "added", ("added",)),
    ("skin_deep", "#8F5E44", "added", ("added",)),
    ("steel_dark", "#5E7282", "added", ("added",)),
]

# Key swatches (row 15). The shader swaps these for per-instance colors.
# (name, default hex, instance uniform name in toon_common.gdshaderinc)
KEY_SWATCHES = [
    ("key_skin", "#F2C29B", "key_skin"),
    ("key_outfit", "#3E8E9E", "key_outfit"),
    ("key_hair", "#3B2F2F", "key_hair"),
    ("key_accent", "#FFF3DC", "key_accent"),
]


def hex_to_rgb(h):
    """'#RRGGBB' -> (r, g, b) floats in 0..1 (sRGB)."""
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def layout():
    """Returns {name: (col, row)} for every swatch, keys included."""
    cells = {}
    i = 0
    for name, _hex, _group, _flags in SWATCHES:
        row, col = divmod(i, GRID)
        if row >= KEY_ROW:
            raise ValueError("palette is full: too many swatches for rows 0..14")
        cells[name] = (col, row)
        i += 1
    for k, (name, _hex, _uniform) in enumerate(KEY_SWATCHES):
        cells[name] = (k, KEY_ROW)
    return cells


def uv_of(name, tone=BASE_TONE):
    """Image-space UV (origin top-left) at the centre of a swatch tone column."""
    cells = layout()
    if name not in cells:
        raise KeyError("unknown palette swatch '%s'" % name)
    if tone < 0 or tone >= TONES:
        raise ValueError("tone must be 0..%d, got %d" % (TONES - 1, tone))
    col, row = cells[name]
    px = col * CELL + tone * TONE_WIDTH + TONE_WIDTH * 0.5
    py = row * CELL + CELL * 0.5
    return (px / ATLAS_SIZE, py / ATLAS_SIZE)


def parse_ref(ref):
    """'wood_mid' or 'wood_mid:2' -> ('wood_mid', 2)."""
    if ":" in ref:
        name, tone = ref.split(":", 1)
        return name, int(tone)
    return ref, BASE_TONE
