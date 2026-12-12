"""Farm processing machines for M1-08 (GDD 8.4, design M1-08).

  machine_fillet_station   2 x 1 tiles: a steel table with a pale cutting
                           board, a salmon on it, a knife rack at the back, an
                           ice tray on one end and a portion chute on the
                           other. The `board` part bobs in MachineView.
  machine_rice_mill        2 x 2 tiles: a wooden frame with a funnel hopper on
                           top, a stone mill housing, a front spout over a sack
                           and a crank wheel on one side. The `wheel` part
                           spins in MachineView.
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

TABLE_TOP = 0.8


def fillet_station(m):
    p = m.part("frame")
    # Steel table, 2.0 x 1.0 m, top at TABLE_TOP.
    p.box((2.0, 0.08, 1.0), at=(0, TABLE_TOP - 0.08, 0), paint="steel", top="steel:0", bevel=0.02)
    p.box((1.9, 0.06, 0.9), at=(0, 0.16, 0), paint="steel_dark", bevel=0.0)
    for x in (-0.88, 0.88):
        for z in (-0.38, 0.38):
            p.box((0.09, TABLE_TOP - 0.08, 0.09), at=(x, 0, z), paint="steel_dark", top="steel_dark:0",
                  bevel=0.012)
    # Pale cutting board in the middle; a separate part so the view can bob it.
    board = m.part("board", origin=(0, TABLE_TOP, 0))
    board.box((0.9, 0.05, 0.6), at=(0, TABLE_TOP, 0), paint="rice_white", top="rice_white:0", bevel=0.015)
    # A salmon lying on the board (blob + tail), like the crate fillets' fish.
    board.blob(0.16, at=(-0.05, TABLE_TOP + 0.12, 0), seed=11, jitter=0.08, segments=8, rings=4,
               scale=(1.5, 0.55, 0.7), paint="salmon:2", top="salmon")
    board.prism([(0.0, 0.0), (0.16, 0.11), (0.16, -0.11)], 0.03, at=(0.31, TABLE_TOP + 0.12, 0),
                paint="salmon")
    board.sphere(0.02, at=(-0.24, TABLE_TOP + 0.17, 0.05), segments=6, rings=3, paint="outline")
    # Knife rack at the back edge (+Z).
    p.box((0.5, 0.04, 0.08), at=(0.0, TABLE_TOP, 0.42), paint="wood_dark", top="wood_dark:0", bevel=0.01)
    for k in range(3):
        x = -0.15 + k * 0.15
        p.box((0.03, 0.22, 0.015), at=(x, TABLE_TOP + 0.04, 0.42), paint="steel", bevel=0.0)
        p.box((0.035, 0.07, 0.025), at=(x, TABLE_TOP + 0.26, 0.42), paint="outline", bevel=0.005)
    # Ice tray on the left end.
    p.box((0.34, 0.09, 0.4), at=(-0.76, TABLE_TOP, 0.0), paint="steel_dark", top="steel_dark:0", bevel=0.015)
    p.box((0.28, 0.03, 0.34), at=(-0.76, TABLE_TOP + 0.09, 0.0), paint="sea_foam", top="sea_foam:0", bevel=0.0)
    for i, (dx, dz) in enumerate(((-0.06, -0.08), (0.06, 0.02), (-0.02, 0.1))):
        p.blob(0.05, at=(-0.76 + dx, TABLE_TOP + 0.14, dz), seed=20 + i, jitter=0.15, segments=6,
               rings=3, paint="glass_tint", rot=(0, 30 * i, 0))
    # Portion chute on the right end: a small sloped tray toward the front.
    p.box((0.34, 0.04, 0.3), at=(0.76, TABLE_TOP + 0.02, -0.05), rot=(12, 0, 0), paint="steel",
          top="steel:0", bevel=0.01)
    for sx in (-1, 1):
        p.box((0.03, 0.08, 0.3), at=(0.76 + sx * 0.16, TABLE_TOP + 0.04, -0.05), paint="steel_dark",
              bevel=0.0)


def rice_mill(m):
    p = m.part("frame")
    # Wooden frame on a stone base, 2.0 x 2.0 m.
    p.box((2.0, 0.12, 2.0), at=(0, 0, 0), paint="stone", top="stone:0", bevel=0.03)
    for x in (-0.85, 0.85):
        for z in (-0.85, 0.85):
            p.box((0.14, 1.5, 0.14), at=(x, 0.12, z), paint="wood_mid", top="wood_mid:0", bevel=0.015)
    for z in (-0.85, 0.85):
        p.box((1.7, 0.12, 0.12), at=(0, 1.5, z), paint="wood_dark", top="wood_dark:0", bevel=0.012)
    for x in (-0.85, 0.85):
        p.box((0.12, 0.12, 1.7), at=(x, 1.5, 0), paint="wood_dark", top="wood_dark:0", bevel=0.012)
    # Funnel hopper on top, mouth at about 1.6 m up.
    p.lathe([(0.12, 1.6), (0.5, 2.1)], at=(0, 0, 0), segments=10, paint="wood_light",
            top="wood_light:0", fn=lambda c, n: "wood_mid:2" if c.y < 1.7 else None)
    p.lathe([(0.5, 2.1), (0.56, 2.18)], at=(0, 0, 0), segments=10, paint="wood_mid", bevel=0.01)
    # Round mill housing under the funnel.
    p.cylinder(0.55, 0.5, at=(0, 0.12, 0), segments=12, paint="stone", top="stone:0", bevel=0.03)
    p.ring(0.42, 0.58, 0.62, 0.72, at=(0, 0, 0), segments=12, paint="steel", bevel=0.015)
    # Spout at the front (-Z) over a rice sack.
    p.box((0.16, 0.16, 0.5), at=(0, 0.55, -0.7), rot=(-15, 0, 0), paint="steel_dark", top="steel_dark:0",
          bevel=0.015)
    p.capsule(0.22, 0.55, at=(0, 0.12, -0.95), segments=8, paint="paper",
              fn=lambda c, n: "paper:2" if c.y < 0.25 else None)
    p.cylinder(0.09, 0.08, at=(0, 0.62, -0.95), segments=6, paint="rice_ripe", bevel=0.0)
    # Crank wheel on the right side; the view spins it while working.
    wheel = m.part("wheel", origin=(1.0, 0.95, 0))
    wheel.ring(0.2, 0.26, -0.03, 0.03, at=(1.0, 0, 0), rot=(0, 0, 90), segments=10, paint="wood_dark",
               bevel=0.01)
    # Two crossing spokes through the hub (the wheel plane is YZ at x = 1.0).
    wheel.box((0.05, 0.05, 0.44), at=(1.0, 0.925, 0), paint="wood_mid", bevel=0.0)
    wheel.box((0.05, 0.44, 0.05), at=(1.0, 0.73, 0), paint="wood_mid", bevel=0.0)
    wheel.cylinder(0.06, 0.12, at=(0.96, 0.95, 0), rot=(0, 0, 90), segments=8, paint="steel", bevel=0.0)
    wheel.cylinder(0.035, 0.18, at=(1.03, 1.16, 0), rot=(0, 0, 90), segments=6, paint="outline", bevel=0.0)


K.main({
    "machine_fillet_station": (fillet_station, "machine"),
    "machine_rice_mill": (rice_mill, "machine"),
})
