"""The starter restaurant interior map's room (GDD 7.2), 10 x 7 tiles, for the
G1 kitchen frame. Built in world orientation for the default camera (yaw 45):
the far walls (-Z and -X) are full height, the near walls (+Z and +X) are
cut low (D4: "near walls cut low so the floor is always visible").

Model space: floor x -5..5, z -3.5..3.5, top at FLOOR_Y. The kitchen half
(z < KITCHEN_Z) has a stone tile floor; the dining half has wooden boards.
Parts:
  floor       tiles, boards and the plinth
  wall_back   -Z wall: wainscot, plaster, beam (the import hatch hangs on it)
  wall_left   -X wall: wainscot, plaster, two glowing shoji windows, a staff door
  wall_near   +Z and +X stubs, with the customer door gap in the +X stub
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

HX = 5.0
HZ = 3.5
FLOOR_Y = 0.12
WALL_H = 2.7
STUB_H = 0.55
T = 0.16
KITCHEN_Z = -0.6
WAINSCOT = 0.95


def _floor(p):
    p.box((2 * HX + 0.3, FLOOR_Y, 2 * HZ + 0.3), at=(0, 0, 0), paint="wood_dark", top="wood_dark", bevel=0.03)
    # Kitchen: half-metre stone tiles in a checker of two tones.
    z = -HZ
    j = 0
    while z < KITCHEN_Z - 0.01:
        x = -HX
        i = 0
        while x < HX - 0.01:
            p.plane((0.5, 0.5), at=(x + 0.25, FLOOR_Y + 0.002, z + 0.25),
                    paint="stone:0" if (i + j) % 2 == 0 else "stone")
            x += 0.5
            i += 1
        z += 0.5
        j += 1
    # Dining: boards running along Z.
    x = -HX
    k = 0
    while x < HX - 0.01:
        p.box((0.245, 0.03, HZ - KITCHEN_Z), at=(x + 0.125, FLOOR_Y - 0.028, (KITCHEN_Z + HZ) * 0.5),
              paint="wood_light" if k % 3 != 1 else "wood_light:2", bevel=0.0)
        x += 0.25
        k += 1
    # A wooden sill between kitchen and dining.
    p.box((2 * HX, 0.03, 0.1), at=(0, FLOOR_Y, KITCHEN_Z), paint="wood_dark", bevel=0.0)


def _wall_x(p, z, x0, x1, h, face):
    """A wall along X at depth z; `face` is +1 when its inside faces +Z."""
    zc = z + face * T * 0.5
    w = x1 - x0
    xc = (x0 + x1) * 0.5
    low = min(h, WAINSCOT)
    for k, (y0, y1) in enumerate(((0.0, low * 0.5), (low * 0.5, low))):
        p.box((w, y1 - y0 - 0.01, T), at=(xc, FLOOR_Y + y0, zc), paint="wood_mid" if k == 0 else "wood_mid:2",
              top="wood_mid:0", bevel=0.0)
    if h > WAINSCOT:
        p.box((w, 0.05, T + 0.04), at=(xc, FLOOR_Y + WAINSCOT, zc), paint="wood_dark", top="wood_dark:0", bevel=0.01)
        p.box((w, h - WAINSCOT - 0.05, T), at=(xc, FLOOR_Y + WAINSCOT + 0.05, zc), paint="hamachi_cream",
              bevel=0.0)
    p.box((w + 0.04, 0.08, T + 0.06), at=(xc, FLOOR_Y + h, zc), paint="wood_dark", top="wood_dark:0", bevel=0.015)


def _wall_z(p, x, z0, z1, h, face):
    """A wall along Z at x; `face` is +1 when its inside faces +X."""
    xc = x + face * T * 0.5
    w = z1 - z0
    zc = (z0 + z1) * 0.5
    low = min(h, WAINSCOT)
    for k, (y0, y1) in enumerate(((0.0, low * 0.5), (low * 0.5, low))):
        p.box((T, y1 - y0 - 0.01, w), at=(xc, FLOOR_Y + y0, zc), paint="wood_mid" if k == 0 else "wood_mid:2",
              top="wood_mid:0", bevel=0.0)
    if h > WAINSCOT:
        p.box((T + 0.04, 0.05, w), at=(xc, FLOOR_Y + WAINSCOT, zc), paint="wood_dark", top="wood_dark:0", bevel=0.01)
        p.box((T, h - WAINSCOT - 0.05, w), at=(xc, FLOOR_Y + WAINSCOT + 0.05, zc), paint="hamachi_cream",
              bevel=0.0)
    p.box((T + 0.06, 0.08, w + 0.04), at=(xc, FLOOR_Y + h, zc), paint="wood_dark", top="wood_dark:0", bevel=0.015)


def _shoji_z(p, x, zc, cy, w, h):
    """A glowing paper window on a wall along Z, proud of its inside face."""
    p.box((0.06, h + 0.1, w + 0.1), at=(x, cy - 0.05, zc), paint="wood_dark", bevel=0.01)
    p.box((0.07, h, w), at=(x + 0.01, cy, zc), paint="lantern_glow:0", bevel=0.0)
    for i in range(1, 4):
        p.box((0.09, h, 0.03), at=(x + 0.01, cy, zc - w * 0.5 + w * i / 4.0), paint="wood_dark", bevel=0.0)
    p.box((0.09, 0.03, w), at=(x + 0.01, cy + h * 0.5, zc), paint="wood_dark", bevel=0.0)


def room(m):
    fl = m.part("floor")
    _floor(fl)
    back = m.part("wall_back")
    _wall_x(back, -HZ, -HX, HX, WALL_H, +1)
    left = m.part("wall_left")
    _wall_z(left, -HX, -HZ, HZ, WALL_H, +1)
    for zc in (0.9, 2.4):
        _shoji_z(left, -HX + T, zc, FLOOR_Y + 1.6, 0.9, 0.8)
    # Staff doorway (dark) in the left wall, in the kitchen half.
    left.box((0.04, 2.0, 1.0), at=(-HX + T + 0.02, FLOOR_Y, -1.8), paint="outline", bevel=0.0)
    left.box((0.08, 0.1, 1.16), at=(-HX + T + 0.04, FLOOR_Y + 2.0, -1.8), paint="wood_dark", bevel=0.01)
    for zz in (-2.36, -1.24):
        left.box((0.08, 2.0, 0.08), at=(-HX + T + 0.04, FLOOR_Y, zz), paint="wood_dark", bevel=0.01)
    # Corner and end posts.
    for x, z in ((-HX, -HZ), (HX, -HZ), (-HX, HZ)):
        back.box((0.2, WALL_H + 0.08, 0.2), at=(x + (0.1 if x < 0 else -0.1), FLOOR_Y, z + (0.1 if z < 0 else -0.1)),
                 paint="wood_dark", top="wood_dark:0", bevel=0.02)
    near = m.part("wall_near")
    _wall_x(near, HZ, -HX, HX, STUB_H, -1)
    _wall_z(near, HX, -HZ, 0.8, STUB_H, -1)
    _wall_z(near, HX, 2.0, HZ, STUB_H, -1)
    for z in (0.8, 2.0, HZ):
        near.box((0.2, STUB_H + 0.1, 0.2), at=(HX - 0.1, FLOOR_Y, z - (0.1 if z == HZ else 0.0)),
                 paint="wood_dark", top="wood_dark:0", bevel=0.02)


K.main({"building_room_small": (room, "building")})
