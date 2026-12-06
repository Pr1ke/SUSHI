"""Logistics pieces for the G1 frames (GDD 8.5, D15, D18, D19).

  belt_straight          one tile, runs along Z (items travel toward -Z, the
                         model's front). Steel frame, dark rubber with chevrons.
  item_crate_rice        wooden crate with a rice sack, wheat-yellow tag
  item_crate_salmon      wooden crate with salmon fillets on ice, salmon tag
  logistics_export_dock  3 x 2 tiles: plank deck, a roller ramp into the chute
                         mouth, a teal canopy and a status lamp. Belts feed its
                         front (-Z) edge; crates slide into the chute at the back.
  drone_carrier          small four-rotor carrier drone with a face screen and
                         a crate clamp underneath; parts rotor_0..3 spin in place
  kitchen_import_hatch   the fixed hatch in a restaurant's back wall: steel
                         frame, roller shutter, outlet lip with rollers on the
                         front (-Z) side, a status lamp and the return chute slot
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

BELT_Y = 0.3


def belt_straight(m):
    p = m.part("belt")
    for sx in (-1, 1):
        p.box((0.08, 0.1, 1.0), at=(sx * 0.4, BELT_Y - 0.05, 0), paint="steel", top="steel:0", bevel=0.015)
        for z in (-0.32, 0.32):
            p.box((0.07, BELT_Y - 0.05, 0.07), at=(sx * 0.4, 0, z), paint="steel_dark", bevel=0.01)
    p.box((0.72, 0.05, 1.0), at=(0, BELT_Y - 0.03, 0), paint="steel_dark:3", top="steel_dark:2", bevel=0.0)
    # Chevrons point the way items travel (-Z).
    for k in range(3):
        z = -0.33 + k * 0.33
        for sx in (-1, 1):
            p.box((0.26, 0.012, 0.05), at=(sx * 0.12, BELT_Y + 0.02, z + 0.06), rot=(0, sx * -35, 0),
                  paint="steel_dark:0", bevel=0.0)


def _crate(p, tag):
    p.box((0.5, 0.06, 0.5), at=(0, 0, 0), paint="wood_mid", top="wood_mid", bevel=0.015)
    for z in (-0.22, 0.22):
        p.box((0.5, 0.26, 0.05), at=(0, 0.06, z), paint="wood_light", top="wood_light:0", bevel=0.012)
    for x in (-0.22, 0.22):
        p.box((0.05, 0.26, 0.4), at=(x, 0.06, 0), paint="wood_light:2", top="wood_light:0", bevel=0.012)
    for x in (-0.22, 0.22):
        for z in (-0.22, 0.22):
            p.box((0.07, 0.3, 0.07), at=(x, 0.04, z), paint="wood_dark", top="wood_dark:0", bevel=0.01)
    # Coloured tag on the front.
    p.box((0.2, 0.1, 0.02), at=(0, 0.14, -0.26), paint=tag, top=tag + ":0", bevel=0.0)


def crate_rice(m):
    p = m.part("crate")
    _crate(p, "rice_ripe")
    p.blob(0.2, at=(0, 0.26, 0.0), seed=7, segments=8, rings=4, jitter=0.08, scale=(1.05, 0.7, 1.0),
           paint="paper", fn=lambda c, n: "paper:0" if n.y > 0.6 else ("paper:2" if n.y < 0 else None))
    p.cylinder(0.05, 0.08, at=(0.0, 0.36, 0.0), segments=6, paint="rice_ripe", bevel=0.0)


def crate_salmon(m):
    p = m.part("crate")
    _crate(p, "salmon")
    p.box((0.4, 0.05, 0.4), at=(0, 0.24, 0), paint="sea_foam:2", top="sea_foam", bevel=0.0)
    for i, z in enumerate((-0.1, 0.1)):
        p.box((0.34, 0.07, 0.15), at=(0.0, 0.29, z), rot=(0, 8 - 16 * i, 0), paint="salmon:2", top="salmon",
              bevel=0.02)
        for k in range(3):
            p.box((0.02, 0.012, 0.13), at=(-0.1 + k * 0.1, 0.36, z), rot=(0, 8 - 16 * i, 0),
                  paint="otoro_pink", bevel=0.0)


def export_dock(m):
    p = m.part("dock")
    # Stone plinth and plank deck, 3 x 2 tiles.
    p.box((3.0, 0.16, 2.0), at=(0, 0, 0), paint="stone", top="stone:0", bevel=0.04)
    x = -1.48
    k = 0
    while x < 1.47:
        p.box((0.24, 0.06, 1.9), at=(x + 0.12, 0.16, 0), paint="wood_light" if k % 2 == 0 else "wood_light:2",
              bevel=0.0)
        x += 0.25
        k += 1
    # Chute house at the back (+Z): dark mouth framed in wood.
    p.box((1.3, 1.1, 0.5), at=(0.55, 0.22, 0.7), paint="wood_mid", top="wood_mid:0", bevel=0.03)
    p.box((0.9, 0.62, 0.06), at=(0.55, 0.26, 0.43), paint="outline", bevel=0.0)
    p.box((1.06, 0.08, 0.1), at=(0.55, 0.88, 0.43), paint="wood_dark", top="wood_dark:0", bevel=0.01)
    for sx in (-1, 1):
        p.box((0.08, 0.66, 0.1), at=(0.55 + sx * 0.49, 0.22, 0.43), paint="wood_dark", bevel=0.01)
    # Roller ramp from the front edge into the mouth.
    for i in range(6):
        z = -0.75 + i * 0.22
        p.cylinder(0.04, 0.8, at=(0.15, 0.27 + i * 0.012, z), rot=(0, 0, -90), segments=6, paint="steel",
                   bevel=0.0)
    for sx in (-1, 1):
        p.box((0.05, 0.08, 1.4), at=(0.55 + sx * 0.43, 0.22, -0.2), paint="steel_dark", bevel=0.0)
    # Teal canopy on two posts over the chute.
    for sx in (-1, 1):
        p.box((0.08, 1.4, 0.08), at=(0.55 + sx * 0.7, 0.22, 0.1), paint="wood_dark", bevel=0.01)
    p.box((1.7, 0.08, 1.0), at=(0.55, 1.62, 0.45), rot=(-12, 0, 0), paint="roof_teal:2", top="roof_teal",
          bevel=0.02)
    # Status lamp and a signboard with a fish mark.
    p.cylinder(0.06, 0.08, at=(1.1, 1.32, 0.42), segments=8, paint="steel_dark", bevel=0.0)
    p.sphere(0.06, at=(1.1, 1.42, 0.42), segments=8, rings=4, paint="neon_cyan")
    p.box((0.06, 0.9, 0.06), at=(-1.25, 0.22, -0.8), paint="wood_dark", bevel=0.01)
    p.box((0.55, 0.36, 0.06), at=(-1.25, 0.95, -0.84), paint="wood_light", top="wood_light:0", bevel=0.02)
    p.box((0.26, 0.1, 0.02), at=(-1.27, 1.08, -0.88), paint="salmon", bevel=0.0)
    p.prism([(0.0, 0.0), (0.08, 0.06), (0.08, -0.06)], 0.02, at=(-1.08, 1.13, -0.88), paint="salmon")


def drone(m):
    body = m.part("body")
    # A round little body: white shell, teal belly band, face screen in front.
    prof = [(0.0, 0.0), (0.16, 0.02), (0.22, 0.08), (0.23, 0.14), (0.19, 0.21), (0.1, 0.25), (0.0, 0.26)]
    body.lathe(prof, segments=10, paint="paper", smooth=True,
               fn=lambda c, n: "paper:2" if n.y < -0.4 else ("roof_teal" if 0.06 < c.y < 0.13 else None))
    body.box((0.2, 0.1, 0.04), at=(0, 0.1, -0.21), paint="outline", bevel=0.01)
    for sx in (-1, 1):
        body.sphere(0.022, at=(sx * 0.045, 0.155, -0.235), segments=6, rings=3, paint="neon_cyan")
    # Arms out to four rotor rings.
    for i in range(4):
        a = math.pi * 0.25 + i * math.pi * 0.5
        x, z = math.cos(a) * 0.34, math.sin(a) * 0.34
        body.box((0.05, 0.04, 0.3), at=(x * 0.55, 0.17, z * 0.55), rot=(0, -math.degrees(a) + 90, 0),
                 paint="steel_dark", bevel=0.0)
        body.ring(0.11, 0.135, 0.15, 0.2, at=(x, 0, z), segments=6, paint="steel", bevel=0.0)
    # Clamp arms under the body.
    for sx in (-1, 1):
        body.box((0.04, 0.12, 0.04), at=(sx * 0.17, -0.1, 0), paint="steel_dark", bevel=0.0)
        body.box((0.08, 0.03, 0.04), at=(sx * 0.15, -0.12, 0), paint="steel_dark", bevel=0.0)
    for i in range(4):
        a = math.pi * 0.25 + i * math.pi * 0.5
        x, z = math.cos(a) * 0.34, math.sin(a) * 0.34
        rotors = m.part("rotor_%d" % i, origin=(x, 0.21, z), parent="body")
        rotors.box((0.2, 0.012, 0.035), at=(x, 0.21, z), rot=(0, 30 + i * 40, 0), paint="paper:2", bevel=0.0)


def import_hatch(m):
    p = m.part("hatch")
    # Steel frame set into the wall; the front faces -Z (into the kitchen).
    p.box((1.5, 1.7, 0.35), at=(0, 0, 0.05), paint="steel", top="steel:0", bevel=0.04)
    p.box((1.1, 1.0, 0.06), at=(0, 0.5, -0.14), paint="steel_dark", bevel=0.0)
    # Roller shutter (raised halfway): slats above, dark opening below.
    for k in range(5):
        p.box((1.06, 0.09, 0.04), at=(0, 1.02 + k * 0.1, -0.16), paint="steel:0" if k % 2 == 0 else "steel",
              bevel=0.0)
    p.box((1.0, 0.5, 0.05), at=(0, 0.5, -0.15), paint="outline", bevel=0.0)
    # Outlet lip with rollers, at belt height.
    p.box((1.0, 0.08, 0.5), at=(0, 0.22, -0.4), paint="steel_dark", top="steel_dark:2", bevel=0.01)
    for i in range(3):
        p.cylinder(0.035, 0.9, at=(0.45, 0.31, -0.25 - i * 0.14), rot=(0, 0, 90), segments=6, paint="steel",
                   bevel=0.0)
    for sx in (-1, 1):
        p.box((0.06, 0.3, 0.06), at=(sx * 0.45, 0.0, -0.58), paint="steel_dark", bevel=0.0)
    # Status lamp and the return chute slot with a red flap.
    p.cylinder(0.07, 0.04, at=(0.55, 1.5, -0.13), rot=(90, 0, 0), segments=8, paint="neon_cyan", bevel=0.0)
    p.box((0.34, 0.24, 0.06), at=(-0.5, 1.32, -0.15), paint="roof_red", top="roof_red:0", bevel=0.01)
    p.box((0.26, 0.05, 0.03), at=(-0.5, 1.4, -0.19), paint="outline", bevel=0.0)


K.main({
    "belt_straight": (belt_straight, "prop"),
    "item_crate_rice": (crate_rice, "prop"),
    "item_crate_salmon": (crate_salmon, "prop"),
    "logistics_export_dock": (export_dock, "machine"),
    "drone_carrier": (drone, "prop"),
    "kitchen_import_hatch": (import_hatch, "machine"),
})
