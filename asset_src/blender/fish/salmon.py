"""Salmon (ART section 7, 11): market-size fish, ~0.6 m, head toward -Z.

Pivot at the body centre (the swim shader bends vertices by their z, from
-0.3 at the nose to +0.33 at the tail tip). Colours: dusky back, salmon flanks,
cream belly, so it reads as salmon at 20-30 px.
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402


def _body_paint(c, n):
    if c.y > 0.045 or n.y > 0.75:
        return "salmon:3"
    if c.y < -0.035:
        return "hamachi_cream"
    if c.y < -0.005:
        return "salmon:0"
    return "salmon"


def salmon(m):
    p = m.part("body")
    # Lathe along +Y, then rotate so +Y points to +Z (tail). Profile: nose -> tail stem.
    prof = [(0.0, -0.29), (0.035, -0.27), (0.068, -0.22), (0.088, -0.14), (0.094, -0.05),
            (0.086, 0.04), (0.066, 0.12), (0.04, 0.19), (0.026, 0.23), (0.0, 0.25)]
    p.lathe(prof, rot=(90, 0, 0), segments=10, scale=(0.62, 1.0, 1.0), paint="salmon",
            fn=_body_paint, smooth=True, smooth_angle=1.2)
    # Tail fin: a forked flat wedge in the y/z plane.
    tail = [(0.0, 0.0), (0.09, 0.075), (0.12, 0.07), (0.07, 0.0), (0.12, -0.07), (0.09, -0.075)]
    # Outlines are (along the body, up); rot y=-90 turns "along" into +Z.
    p.prism(tail, 0.016, at=(0.0, 0.0, 0.225), rot=(0, -90, 0), plane="xy",
            paint="salmon:2")
    # Dorsal fin.
    p.prism([(-0.05, 0.0), (0.05, 0.0), (-0.01, 0.06)], 0.014, at=(0.0, 0.075, -0.02),
            rot=(0, -90, 0), plane="xy", paint="salmon:2")
    # Pectoral fins.
    for side in (-1, 1):
        p.prism([(0.0, 0.0), (0.06, -0.012), (0.045, -0.03)], 0.01, at=(side * 0.04, -0.03, -0.1),
                rot=(0, -90 + side * 35, side * 20), plane="xy", paint="salmon:2")
    # Eyes: dark dot on a cream ring.
    for side in (-1, 1):
        p.sphere(0.017, at=(side * 0.043, 0.018, -0.2), segments=6, rings=3, paint="paper")
        p.sphere(0.011, at=(side * 0.051, 0.019, -0.205), segments=6, rings=3, paint="outline")


K.main({"fish_salmon": (salmon, "fish")})
