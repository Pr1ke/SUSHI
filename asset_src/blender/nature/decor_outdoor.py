"""Small outdoor props that fill the farm lawn (G1 review: "the lawn is a large
empty area").

  decor_flowers     a clump of leaves with a few blossoms (sways)
  decor_fence       one tile of low wooden fence along X
  decor_signpost    a farm signpost with a little roof and a rice mark
  decor_barrel      a banded wooden barrel with a lid
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402


def flowers(m):
    p = m.part("flowers")
    p.blob(0.16, at=(0, 0.06, 0), seed=3, segments=7, rings=4, jitter=0.15, scale=(1.3, 0.6, 1.1),
           paint="grass_light", mat="mat_foliage", smooth=True)
    spots = [(-0.1, 0.2, 0.02, "ginger_pink"), (0.08, 0.24, -0.06, "paper"), (0.12, 0.18, 0.1, "tamago"),
             (-0.02, 0.27, 0.12, "ginger_pink"), (-0.14, 0.17, -0.1, "paper")]
    for x, y, z, col in spots:
        p.cylinder(0.012, y, at=(x, 0.0, z), segments=4, paint="grass_dark", mat="mat_foliage", bevel=0.0,
                   smooth=False)
        p.sphere(0.045, at=(x, y, z), segments=6, rings=3, paint=col, top=col + ":0", mat="mat_foliage",
                 smooth=False)
        p.sphere(0.016, at=(x, y + 0.03, z), segments=4, rings=2, paint="tamago", mat="mat_foliage", smooth=False)


def fence(m):
    p = m.part("fence")
    for x in (-0.45, 0.45):
        p.box((0.09, 0.55, 0.09), at=(x, 0, 0), paint="wood_mid", top="wood_light:0", bevel=0.015)
    for y in (0.18, 0.38):
        p.box((1.0, 0.07, 0.05), at=(0, y, 0), paint="wood_light", top="wood_light:0", bevel=0.01)


def signpost(m):
    p = m.part("sign")
    p.box((0.09, 1.1, 0.09), at=(0, 0, 0), paint="wood_dark", top="wood_dark:0", bevel=0.015)
    p.box((0.7, 0.38, 0.06), at=(0, 0.7, -0.07), paint="wood_light", top="wood_light:0", bevel=0.02)
    p.box((0.8, 0.05, 0.16), at=(0, 1.1, -0.05), rot=(-10, 0, 0), paint="roof_red:2", top="roof_red", bevel=0.01)
    # A painted rice-bowl mark.
    p.lathe([(0.0, 0.0), (0.06, 0.005), (0.1, 0.06)], at=(-0.15, 0.8, -0.11), rot=(-90, 0, 0), segments=8,
            paint="roof_teal", caps=True, smooth=False)
    p.sphere(0.06, at=(-0.15, 0.9, -0.11), segments=6, rings=3, paint="rice_white", scale=(1.0, 0.6, 0.5))
    p.box((0.22, 0.04, 0.01), at=(0.14, 0.92, -0.11), paint="ui_ink", bevel=0.0)
    p.box((0.18, 0.04, 0.01), at=(0.12, 0.82, -0.11), paint="ui_ink", bevel=0.0)


def barrel(m):
    p = m.part("barrel")
    p.lathe([(0.0, 0.0), (0.2, 0.0), (0.24, 0.25), (0.2, 0.5), (0.0, 0.5)], segments=10, paint="wood_mid",
            fn=lambda c, n: "wood_light" if n.y > 0.7 else None, caps=False, smooth=True)
    for y in (0.08, 0.4):
        p.ring(0.215, 0.245, y, y + 0.04, segments=10, paint="steel_dark", bevel=0.0)


K.main({
    "decor_flowers": (flowers, "prop"),
    "decor_fence": (fence, "prop"),
    "decor_signpost": (signpost, "prop"),
    "decor_barrel": (barrel, "prop"),
})
