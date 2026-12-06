"""Generates the palette atlas and its name map from palette_def.py.

Run through Blender's bundled Python (never the system `python`):
    blender --background --factory-startup --python asset_src/blender/gen_palette.py -- --out-dir assets/textures

Writes:
    <out-dir>/palette.png   256 x 256 RGBA, 16 x 16 cells, 4 tone columns per cell
    <out-dir>/palette.json  {name: {cell, hex, tones, emissive, group}} for Godot

Pure Python (zlib + struct), so the output is byte-for-byte reproducible.
"""

import json
import math
import os
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import palette_def as P  # noqa: E402

# OKLab tone offsets: (lightness delta, pull of the hue toward the shadow tint).
# Tone 1 is the base colour from the table and is written unchanged.
TONE_SHIFTS = [
    (+0.075, -0.06),  # light: brighter, a touch warmer (negative pull = away from the tint)
    (0.0, 0.0),       # base
    (-0.075, 0.16),   # shade
    (-0.15, 0.32),    # deep
]


def _srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _linear_to_srgb(c):
    c = max(0.0, min(1.0, c))
    return c * 12.92 if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055


def rgb_to_oklab(rgb):
    r, g, b = (_srgb_to_linear(c) for c in rgb)
    l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
    l, m, s = (math.copysign(abs(x) ** (1.0 / 3.0), x) for x in (l, m, s))
    return (
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    )


def oklab_to_rgb(lab):
    L, a, b = lab
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
    g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
    bb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    return tuple(_linear_to_srgb(c) for c in (r, g, bb))


SHADOW_LAB = rgb_to_oklab(P.hex_to_rgb("#5B4B8A"))


def tones_for(hex_color):
    """Four sRGB tones (light, base, shade, deep) for one swatch."""
    base = P.hex_to_rgb(hex_color)
    L, a, b = rgb_to_oklab(base)
    out = []
    for dl, pull in TONE_SHIFTS:
        if dl == 0.0 and pull == 0.0:
            out.append(base)
            continue
        na = a + (SHADOW_LAB[1] - a) * pull
        nb = b + (SHADOW_LAB[2] - b) * pull
        out.append(oklab_to_rgb((max(0.0, min(1.0, L + dl)), na, nb)))
    return out


def to_hex(rgb):
    return "#%02X%02X%02X" % tuple(int(round(c * 255)) for c in rgb)


def write_png(path, width, height, rgba_rows):
    """Minimal RGBA8 PNG writer. rgba_rows: list of bytes, one per row."""
    raw = b"".join(b"\x00" + row for row in rgba_rows)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def build():
    size = P.ATLAS_SIZE
    # Unused cells are a neutral mid grey so a wrong UV is obvious but not garish.
    pixels = [[(128, 128, 128, 255)] * size for _ in range(size)]
    cells = P.layout()
    entries = {}
    all_swatches = [(n, h, g, f) for n, h, g, f in P.SWATCHES]
    all_swatches += [(n, h, "key", ("key",)) for n, h, _u in P.KEY_SWATCHES]
    for name, hex_color, group, flags in all_swatches:
        col, row = cells[name]
        tones = tones_for(hex_color)
        glow = "glow" in flags
        alpha = 128 if glow else 255
        for t, rgb in enumerate(tones):
            px = tuple(int(round(c * 255)) for c in rgb) + (alpha,)
            x0 = col * P.CELL + t * P.TONE_WIDTH
            y0 = row * P.CELL
            for y in range(y0, y0 + P.CELL):
                for x in range(x0, x0 + P.TONE_WIDTH):
                    pixels[y][x] = px
        entries[name] = {
            "cell": [col, row],
            "hex": hex_color.upper(),
            "tones": [to_hex(t) for t in tones],
            "group": group,
            "emissive": glow,
            "key": "key" in flags,
            "added": "added" in flags,
        }
    rows = [bytes(c for px in row for c in px) for row in pixels]
    return rows, entries


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = "assets/textures"
    if "--out-dir" in argv:
        out_dir = argv[argv.index("--out-dir") + 1]
    os.makedirs(out_dir, exist_ok=True)
    rows, entries = build()
    png_path = os.path.join(out_dir, "palette.png")
    write_png(png_path, P.ATLAS_SIZE, P.ATLAS_SIZE, rows)
    meta = {
        "atlas_size": P.ATLAS_SIZE,
        "cell": P.CELL,
        "tones": P.TONES,
        "tone_width": P.TONE_WIDTH,
        "base_tone": P.BASE_TONE,
        "key_row": P.KEY_ROW,
        "key_uniforms": {n: u for n, _h, u in P.KEY_SWATCHES},
        "note": "Generated by asset_src/blender/gen_palette.py from palette_def.py. Do not edit by hand.",
        "swatches": entries,
    }
    json_path = os.path.join(out_dir, "palette.json")
    with open(json_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(meta, f, indent=1, sort_keys=True)
        f.write("\n")
    print("[palette] %d swatches -> %s, %s" % (len(entries), png_path, json_path))


if __name__ == "__main__":
    main()
