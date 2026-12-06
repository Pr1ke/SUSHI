"""Rocks, bushes and grass tufts for the coast and fields (ART section 11, M0)."""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402


def _rock_paint(c, n):
    # Light, sun-facing tops; mid sides; a mossy fleck on one upper face is too
    # fiddly at this scale, so tones only.
    if n.y > 0.55:
        return "stone:0"
    if n.y < -0.3:
        return "stone:2"
    return None


def rock_a(m):
    p = m.part("rock")
    p.blob(radius=0.42, at=(0, 0.17, 0), seed=11, scale=(1.25, 0.8, 1.0), segments=8, rings=5,
           paint="stone", fn=_rock_paint)
    p.blob(radius=0.2, at=(0.38, 0.07, 0.22), seed=5, scale=(1.0, 0.8, 1.0), segments=6, rings=4,
           paint="stone", fn=_rock_paint)


def rock_b(m):
    p = m.part("rock")
    p.blob(radius=0.34, at=(0, 0.2, 0), seed=23, scale=(0.9, 1.15, 0.85), segments=7, rings=5,
           paint="stone", fn=_rock_paint, jitter=0.22)


def rock_c(m):
    # A flat shore slab cluster, reads well half in the water.
    p = m.part("rock")
    p.blob(radius=0.5, at=(0, 0.1, 0), seed=37, scale=(1.3, 0.45, 1.0), segments=9, rings=4,
           paint="stone", fn=_rock_paint)
    p.blob(radius=0.24, at=(-0.45, 0.12, 0.3), seed=41, scale=(1.0, 0.9, 1.0), segments=6, rings=4,
           paint="stone", fn=_rock_paint)
    p.blob(radius=0.16, at=(0.5, 0.06, -0.3), seed=43, segments=6, rings=3,
           paint="stone", fn=_rock_paint)


def _bush_paint(base):
    def fn(c, n):
        if n.y > 0.75:
            return base + ":0"
        if n.y < -0.2:
            return base + ":2"
        return None
    return fn


def bush_a(m):
    # Round three-clump bush. Leaves sway (mat_foliage); the stem stays put.
    leaves = m.part("leaves")
    leaves.blob(radius=0.36, at=(0.0, 0.36, 0.0), seed=3, segments=9, rings=6, jitter=0.1,
                paint="grass_mid", fn=_bush_paint("grass_mid"), smooth=True, mat="mat_foliage",
                flat_bottom=False)
    leaves.blob(radius=0.26, at=(0.3, 0.26, 0.12), seed=4, segments=8, rings=5, jitter=0.1,
                paint="grass_mid", fn=_bush_paint("grass_mid"), smooth=True, mat="mat_foliage",
                flat_bottom=False)
    leaves.blob(radius=0.24, at=(-0.26, 0.24, 0.16), seed=5, segments=8, rings=5, jitter=0.1,
                paint="grass_light", fn=_bush_paint("grass_light"), smooth=True, mat="mat_foliage",
                flat_bottom=False)
    leaves.blob(radius=0.2, at=(0.05, 0.62, -0.05), seed=6, segments=7, rings=4, jitter=0.1,
                paint="grass_light", fn=_bush_paint("grass_light"), smooth=True, mat="mat_foliage",
                flat_bottom=False)


def bush_b(m):
    # Flowering bush: darker leaves with a few ginger-pink blossoms.
    leaves = m.part("leaves")
    leaves.blob(radius=0.34, at=(0.0, 0.3, 0.0), seed=13, segments=9, rings=6, jitter=0.12,
                scale=(1.25, 0.85, 1.0), paint="grass_dark", fn=_bush_paint("grass_dark"),
                smooth=True, mat="mat_foliage", flat_bottom=False)
    leaves.blob(radius=0.22, at=(0.32, 0.22, -0.1), seed=14, segments=7, rings=5, jitter=0.12,
                paint="grass_mid", fn=_bush_paint("grass_mid"), smooth=True, mat="mat_foliage",
                flat_bottom=False)
    for i, (x, y, z) in enumerate([(0.1, 0.55, 0.12), (-0.25, 0.45, 0.15), (0.3, 0.42, 0.05),
                                   (-0.05, 0.5, -0.22), (0.38, 0.3, -0.25)]):
        leaves.sphere(0.065, at=(x, y, z), segments=5, rings=3, paint="ginger_pink" if i % 2 else "paper",
                      mat="mat_foliage", smooth=False)


def grass_tuft(m):
    # Chunky, short tuft of five rounded cones, lighter than the ground so it
    # reads as texture, not as dark scribbles (style lab v1 note).
    p = m.part("tuft")
    cones = [((0.0, 0.0, 0.0), (0, 0, 0), 0.2), ((-0.07, 0.0, 0.03), (8, 0, 22), 0.15),
             ((0.07, 0.0, 0.02), (-6, 0, -24), 0.16), ((0.01, 0.0, -0.07), (-22, 0, 4), 0.14),
             ((0.0, 0.0, 0.08), (20, 0, -6), 0.13)]
    for at, rot, h in cones:
        p.cylinder(0.045, h, at=at, rot=rot, segments=5, radius_top=0.0, paint="grass_light",
                   fn=lambda c, n: "grass_light:0" if c.y > 0.09 else "grass_light",
                   mat="mat_foliage", bevel=0.0, smooth=True)


K.main({
    "nature_rock_a": (rock_a, "prop"),
    "nature_rock_b": (rock_b, "prop"),
    "nature_rock_c": (rock_c, "prop"),
    "nature_bush_a": (bush_a, "prop"),
    "nature_bush_b": (bush_b, "prop"),
    "nature_grass_tuft": (grass_tuft, "prop"),
})
