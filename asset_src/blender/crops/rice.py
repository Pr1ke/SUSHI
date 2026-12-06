"""Rice on one paddy tile, in three stages (ART section 11, M0: 6 tiles in 3 stages).

  crop_rice_stage1  transplanted seedlings, bright young green, ~0.25 m
  crop_rice_stage2  full green clumps, ~0.5 m
  crop_rice_stage3  ripe: golden leaves and drooping grain heads, ~0.6 m

A 3 x 3 grid of clumps per tile. Pivot at the tile's bottom centre, which the
view places on the paddy mud floor (about 0.1 m below the water surface). All
faces use mat_foliage (wind sway + soft outlines).
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402


def blade(p, base, height, lean, yaw, width, paint, rng):
    """A chunky leaf: triangular cross-section, bending outward along `yaw`."""
    dx, dz = math.cos(yaw), math.sin(yaw)
    w = width
    # Cross-section around the blade axis: front edge plus two back corners.
    sec = [(dx * w, dz * w), (-dz * w * 0.8 - dx * w * 0.4, dx * w * 0.8 - dz * w * 0.4),
           (dz * w * 0.8 - dx * w * 0.4, -dx * w * 0.8 - dz * w * 0.4)]
    bx, by, bz = base
    mid_off = lean * 0.35
    tip_off = lean
    pts = []
    for (sx, sz) in sec:
        pts.append((bx + sx, by, bz + sz))
    for (sx, sz) in sec:
        pts.append((bx + sx * 0.6 + dx * mid_off, by + height * 0.55, bz + sz * 0.6 + dz * mid_off))
    pts.append((bx + dx * tip_off, by + height * rng.uniform(0.92, 1.05), bz + dz * tip_off))
    faces = []
    for i in range(3):
        j = (i + 1) % 3
        faces.append((i, j, 3 + j, 3 + i))
        faces.append((3 + i, 3 + j, 6))
    p.add_mesh(pts, faces, K.Paint(paint), mat="mat_foliage", smooth=True, closed=True,
               smooth_angle=math.radians(80))


def grain_head(p, base, height, yaw, paint):
    """Drooping panicle: a small bent spindle hanging off a stalk top."""
    dx, dz = math.cos(yaw), math.sin(yaw)
    bx, by, bz = base
    top = (bx + dx * 0.04, by + height, bz + dz * 0.04)
    tip = (bx + dx * 0.16, by + height - 0.12, bz + dz * 0.16)
    mid = ((top[0] + tip[0]) * 0.5 + dx * 0.03, (top[1] + tip[1]) * 0.5 + 0.03, (top[2] + tip[2]) * 0.5 + dz * 0.03)
    p.tube([top, mid, tip], 0.0, segments=4, paint=paint, mat="mat_foliage",
           radii=[0.018, 0.03, 0.006], caps=False)


def _grid():
    for gx in (-0.31, 0.0, 0.31):
        for gz in (-0.31, 0.0, 0.31):
            yield gx, gz


def stage1(m):
    p = m.part("rice")
    rng = random.Random(101)
    for gx, gz in _grid():
        for k in range(3):
            yaw = rng.uniform(0, 2 * math.pi) + k * 2.1
            blade(p, (gx + rng.uniform(-0.03, 0.03), 0.0, gz + rng.uniform(-0.03, 0.03)),
                  rng.uniform(0.22, 0.28), rng.uniform(0.05, 0.08), yaw, 0.022,
                  "rice_young:0" if k == 0 else "rice_young", rng)


def stage2(m):
    p = m.part("rice")
    rng = random.Random(202)
    for gx, gz in _grid():
        for k in range(4):
            yaw = rng.uniform(0, 2 * math.pi) + k * 1.6
            blade(p, (gx + rng.uniform(-0.03, 0.03), 0.0, gz + rng.uniform(-0.03, 0.03)),
                  rng.uniform(0.42, 0.55), rng.uniform(0.1, 0.16), yaw, 0.03,
                  ("rice_young", "grass_light", "rice_young:2", "rice_young:0")[k], rng)


def stage3(m):
    p = m.part("rice")
    rng = random.Random(303)
    for gx, gz in _grid():
        base = (gx + rng.uniform(-0.03, 0.03), 0.0, gz + rng.uniform(-0.03, 0.03))
        for k in range(3):
            yaw = rng.uniform(0, 2 * math.pi) + k * 2.1
            blade(p, base, rng.uniform(0.45, 0.55), rng.uniform(0.12, 0.18), yaw, 0.03,
                  ("rice_ripe:2", "rice_ripe:3", "rice_ripe:2")[k], rng)
        for k in range(2):
            yaw = rng.uniform(0, 2 * math.pi) + k * math.pi
            grain_head(p, base, rng.uniform(0.55, 0.62), yaw, "rice_ripe:0" if k == 0 else "rice_ripe")


K.main({
    "crop_rice_stage1": (stage1, "prop"),
    "crop_rice_stage2": (stage2, "prop"),
    "crop_rice_stage3": (stage3, "prop"),
})
