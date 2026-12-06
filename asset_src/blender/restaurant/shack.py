"""The starter shack restaurant, 5 x 4 tiles (ART section 11, M0; GDD: the old shack).

Model space: footprint x -2.5..2.5, z -2..2, entrance on the front (-Z) wall.
Every wall has a full and a `_stub` version (0.5 m, D4 cutaway) as separate
nodes; the view shows one of each pair. Parts:
  floor                  stone plinth and plank floor
  kitchen                built-in back bench along the +Z wall
  wall_front[_stub]      -Z, with the door gap
  wall_back[_stub]       +Z, with a shoji window
  wall_left[_stub]       -X
  wall_right[_stub]      +X, with a shoji window
  entrance               door posts, lintel, awning and the indigo noren (always shown)
  roof                   gable roof and gables (hidden or faded in cutaway)
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

HX = 2.5
HZ = 2.0
FLOOR_Y = 0.18
WALL_H = 2.5
STUB_H = 0.5
T = 0.12          # wall thickness
DOOR_X0 = 0.5     # door gap on the front wall (the +X end, so in the default
                  # view it stands beside the interior, not in front of it)
DOOR_X1 = 1.5
DOOR_H = 2.0
PLANK = 0.31


def _planks(p, x0, x1, z, y0, y1, axis="x"):
    """Horizontal shiplap boards between y0 and y1 along one wall line."""
    y = y0
    k = 0
    while y < y1 - 0.01:
        h = min(PLANK, y1 - y)
        paint = "wood_mid" if k % 2 == 0 else "wood_mid:2"
        if axis == "x":
            p.box((x1 - x0, h - 0.015, T), at=((x0 + x1) * 0.5, y, z), paint=paint, top="wood_mid:0",
                  bevel=0.0)
        else:
            p.box((T, h - 0.015, x1 - x0), at=(z, y, (x0 + x1) * 0.5), paint=paint, top="wood_mid:0",
                  bevel=0.0)
        y += h
        k += 1


def _cap(p, x0, x1, z, y, axis="x"):
    if axis == "x":
        p.box((x1 - x0 + 0.04, 0.07, T + 0.06), at=((x0 + x1) * 0.5, y, z), paint="wood_dark",
              top="wood_dark:0", bevel=0.015)
    else:
        p.box((T + 0.06, 0.07, x1 - x0 + 0.04), at=(z, y, (x0 + x1) * 0.5), paint="wood_dark",
              top="wood_dark:0", bevel=0.015)


def _posts(p, h):
    for x in (-HX + 0.06, HX - 0.06):
        for z in (-HZ + 0.06, HZ - 0.06):
            p.box((0.16, h, 0.16), at=(x, FLOOR_Y, z), paint="wood_dark", top="wood_dark:0",
                  bevel=0.02)


def _shoji(p, cx, cy, z, w, h, axis="x", out=1.0):
    """A paper window with a dark wooden lattice, proud of the wall on both sides."""
    d = T + 0.05
    if axis == "x":
        p.box((w + 0.1, h + 0.1, d), at=(cx, cy - 0.05, z), paint="wood_dark", bevel=0.015)
        p.box((w, h, d + 0.02), at=(cx, cy, z), paint="lantern_glow:0", bevel=0.0)
        for i in range(1, 3):
            p.box((0.03, h, d + 0.04), at=(cx - w * 0.5 + w * i / 3.0, cy, z), paint="wood_dark",
                  bevel=0.0)
        p.box((w, 0.03, d + 0.04), at=(cx, cy + h * 0.5 - 0.015, z), paint="wood_dark", bevel=0.0)
    else:
        p.box((d, h + 0.1, w + 0.1), at=(z, cy - 0.05, cx), paint="wood_dark", bevel=0.015)
        p.box((d + 0.02, h, w), at=(z, cy, cx), paint="lantern_glow:0", bevel=0.0)
        for i in range(1, 3):
            p.box((d + 0.04, h, 0.03), at=(z, cy, cx - w * 0.5 + w * i / 3.0), paint="wood_dark",
                  bevel=0.0)
        p.box((d + 0.04, 0.03, w), at=(z, cy + h * 0.5 - 0.015, cx), paint="wood_dark", bevel=0.0)


def _wall_front(p, h):
    z = -HZ + T * 0.5
    _planks(p, -HX + 0.14, DOOR_X0, z, FLOOR_Y, FLOOR_Y + h)
    _planks(p, DOOR_X1, HX - 0.14, z, FLOOR_Y, FLOOR_Y + h)
    if h > DOOR_H:
        _planks(p, DOOR_X0, DOOR_X1, z, FLOOR_Y + DOOR_H, FLOOR_Y + h)
        _cap(p, -HX, HX, z, FLOOR_Y + h)
    else:
        _cap(p, -HX, DOOR_X0, z, FLOOR_Y + h)
        _cap(p, DOOR_X1, HX, z, FLOOR_Y + h)


def shack(m):
    floor = m.part("floor")
    floor.box((2 * HX + 0.1, FLOOR_Y - 0.04, 2 * HZ + 0.1), at=(0, 0, 0), paint="stone",
              top="stone:0", bevel=0.04)
    x = -HX + 0.02
    k = 0
    while x < HX - 0.03:
        w = min(0.32, HX - 0.02 - x)
        floor.box((w - 0.012, 0.05, 2 * HZ - 0.04), at=(x + w * 0.5, FLOOR_Y - 0.05, 0),
                  paint="wood_light" if k % 2 == 0 else "wood_light:2", bevel=0.0)
        x += w
        k += 1
    # Entrance step.
    floor.box((1.2, 0.1, 0.4), at=((DOOR_X0 + DOOR_X1) * 0.5, 0.0, -HZ - 0.2), paint="stone",
              top="stone:0", bevel=0.03)

    kitchen = m.part("kitchen")
    # Raised duckboard behind the counter, so the chef stands tall enough to
    # be seen over the neta case (style lab v2).
    kitchen.box((4.6, 0.5, 0.74), at=(0.0, FLOOR_Y - 0.01, 0.9), paint="wood_light:2",
                top="wood_light:0", bevel=0.02)
    kz = HZ - T - 0.32
    kitchen.box((3.6, 0.8, 0.6), at=(0.3, FLOOR_Y, kz), paint="wood_mid:2", top="wood_light",
                bevel=0.03)
    kitchen.box((3.6, 0.05, 0.62), at=(0.3, FLOOR_Y + 0.8, kz), paint="steel", top="steel:0",
                bevel=0.0)
    # A shelf with stacked plates and a bowl above the bench.
    kitchen.box((2.4, 0.06, 0.3), at=(0.6, FLOOR_Y + 1.6, HZ - T - 0.16), paint="wood_dark",
                bevel=0.012)
    for i in range(5):
        kitchen.cylinder(0.12, 0.05, at=(-0.3 + i * 0.07, FLOOR_Y + 1.66 + i * 0.0, HZ - T - 0.16),
                         segments=10, paint="paper" if i % 2 == 0 else "paper:2", bevel=0.0)
    kitchen.lathe([(0.0, 0.0), (0.08, 0.01), (0.14, 0.08), (0.15, 0.11)],
                  at=(0.9, FLOOR_Y + 1.66, HZ - T - 0.16), segments=10, paint="roof_teal",
                  caps=True, smooth=True)
    kitchen.box((0.5, 0.32, 0.22), at=(1.55, FLOOR_Y + 1.66, HZ - T - 0.16), paint="wood_light",
                top="wood_light:0", bevel=0.02)

    for h, suffix in ((WALL_H, ""), (STUB_H, "_stub")):
        wf = m.part("wall_front" + suffix)
        _wall_front(wf, h)
        wb = m.part("wall_back" + suffix)
        _planks(wb, -HX + 0.14, HX - 0.14, HZ - T * 0.5, FLOOR_Y, FLOOR_Y + h)
        _cap(wb, -HX, HX, HZ - T * 0.5, FLOOR_Y + h)
        if h > 1.5:
            _shoji(wb, -1.4, FLOOR_Y + 1.55, HZ - T * 0.5, 0.9, 0.7)
        wl = m.part("wall_left" + suffix)
        _planks(wl, -HZ + 0.14, HZ - 0.14, -HX + T * 0.5, FLOOR_Y, FLOOR_Y + h, axis="z")
        _cap(wl, -HZ, HZ, -HX + T * 0.5, FLOOR_Y + h, axis="z")
        if h > 1.5:
            # Warm windows on the two walls the default camera sees (G1b facade).
            _shoji(wl, 0.2, FLOOR_Y + 1.45, -HX + T * 0.5, 1.3, 0.8, axis="z")
            _shoji(wf, -1.25, FLOOR_Y + 1.45, -HZ + T * 0.5, 1.1, 0.75)
        wr = m.part("wall_right" + suffix)
        _planks(wr, -HZ + 0.14, HZ - 0.14, HX - T * 0.5, FLOOR_Y, FLOOR_Y + h, axis="z")
        _cap(wr, -HZ, HZ, HX - T * 0.5, FLOOR_Y + h, axis="z")
        if h > 1.5:
            _shoji(wr, -0.3, FLOOR_Y + 1.45, HX - T * 0.5, 1.2, 0.8, axis="z")
        _posts(wf if suffix == "" else wf, h + 0.04)

    ent = m.part("entrance")
    dz = -HZ + T * 0.5
    for x in (DOOR_X0, DOOR_X1):
        ent.box((0.13, DOOR_H + 0.1, 0.17), at=(x, FLOOR_Y, dz), paint="wood_dark", top="wood_dark:0",
                bevel=0.02)
    ent.box((DOOR_X1 - DOOR_X0 + 0.4, 0.14, 0.2), at=((DOOR_X0 + DOOR_X1) * 0.5, FLOOR_Y + DOOR_H, dz),
            paint="wood_dark", top="wood_dark:0", bevel=0.02)
    # Little awning over the door.
    ent.box((DOOR_X1 - DOOR_X0 + 0.7, 0.07, 0.62), at=((DOOR_X0 + DOOR_X1) * 0.5, FLOOR_Y + DOOR_H + 0.22, dz - 0.24),
            rot=(-18, 0, 0), paint="roof_red:2", top="roof_red", bevel=0.02)
    # Noren: three indigo panels with a paper emblem on the middle one.
    pw = (DOOR_X1 - DOOR_X0) / 3.0
    for i in range(3):
        cx = DOOR_X0 + pw * (i + 0.5)
        ent.box((pw - 0.03, 0.62, 0.025), at=(cx, FLOOR_Y + DOOR_H - 0.62, dz - 0.11),
                paint="noren_indigo", bottom="noren_indigo:2", bevel=0.008)
    ent.cylinder(0.09, 0.03, at=((DOOR_X0 + DOOR_X1) * 0.5, FLOOR_Y + DOOR_H - 0.3, dz - 0.14),
                 rot=(90, 0, 0), segments=10, paint="paper", bevel=0.0)
    ent.box((DOOR_X1 - DOOR_X0 + 0.1, 0.04, 0.04), at=((DOOR_X0 + DOOR_X1) * 0.5, FLOOR_Y + DOOR_H - 0.02, dz - 0.11),
            paint="wood_light", bevel=0.0)

    roof = m.part("roof")
    over = 0.35
    rise = 1.05
    import math
    half_w = HZ + over
    slope_len = math.hypot(half_w, rise)
    ang = math.degrees(math.atan2(rise, half_w))
    for side in (-1, 1):
        cz = side * half_w * 0.5
        roof.box((2 * HX + 2 * over, 0.12, slope_len + 0.05),
                 at=(0, FLOOR_Y + WALL_H + rise * 0.5 - 0.08, cz),
                 rot=(side * ang, 0, 0), paint="roof_red:2", top="roof_red",
                 fn=lambda c, n: "roof_red:0" if n.y > 0.85 else None, bevel=0.03)
    roof.box((2 * HX + 2 * over + 0.1, 0.14, 0.2), at=(0, FLOOR_Y + WALL_H + rise - 0.06, 0),
             paint="wood_dark", top="wood_dark:0", bevel=0.03)
    gable = [(-HZ, 0.0), (HZ, 0.0), (0.0, rise - 0.05)]
    for x in (-HX + T * 0.5, HX - T * 0.5):
        roof.prism(gable, T, at=(x, FLOOR_Y + WALL_H, 0), rot=(0, 90, 0), plane="xy",
                   paint="wood_mid:2", bevel=0.0)


K.main({"building_shack": (shack, "building")})
