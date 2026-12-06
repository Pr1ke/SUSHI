"""Round fish tank, 2 x 2 tiles, 1.2 m tall (ART section 2 and 11, CONTENT: round tank).

Parts (Godot nodes):
  shell   stone plinth, steel rims, teal accent band, inlet spout, feeder box
  floor   gravel floor inside (the TankView sets the `caustics` instance uniform on it)
  water   closed water volume, slot mat_water (water_tank.gdshader)
  glass   open glass wall, slot mat_glass (glass.gdshader)
Water surface at y = WATER_Y; inner radius R_IN. The fish school's bounds are
radius R_IN - 0.15 and y from FLOOR_Y + 0.12 to WATER_Y - 0.1.
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

R_OUT = 0.98
R_IN = 0.86
FLOOR_Y = 0.30
WATER_Y = 1.02
TOP_Y = 1.2
SEG = 24


def tank_round(m):
    shell = m.part("shell")
    # Chunky stone plinth with a light top.
    shell.cylinder(R_OUT + 0.02, 0.16, at=(0, 0, 0), segments=SEG, paint="stone",
                   top="stone:0", bottom="stone:2", bevel=0.04)
    # Lower steel rim band that holds the glass.
    shell.ring(R_IN - 0.02, R_OUT - 0.02, 0.16, FLOOR_Y + 0.06, segments=SEG, paint="steel",
               top="steel:0", bevel=0.025)
    # Teal accent band (the tank's identity colour).
    shell.ring(R_OUT - 0.07, R_OUT - 0.01, 0.2, 0.27, segments=SEG, paint="roof_teal", bevel=0.0)
    # Top rim.
    shell.ring(R_IN - 0.03, R_OUT - 0.02, TOP_Y - 0.1, TOP_Y, segments=SEG, paint="steel",
               top="steel:0", bevel=0.025)
    # Four slim posts between the rims, so the glass reads as framed.
    for ang, (x, z) in enumerate([(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)]):
        r = R_OUT - 0.04
        shell.box((0.07, TOP_Y - FLOOR_Y - 0.12, 0.07), at=(x * r, FLOOR_Y + 0.04, z * r),
                  rot=(0, 45 * ang, 0), paint="steel:2", bevel=0.015)
    # Inlet port on the -X edge at the tile centre z = -0.5 (pipe height 0.25):
    # a riser beside the wall, over the rim, pouring in.
    spout = [(-1.0, 0.25, -0.5), (-0.97, 0.25, -0.5), (-0.95, 0.25, -0.5), (-0.95, 1.32, -0.5),
             (-0.62, 1.32, -0.42), (-0.62, 1.14, -0.42)]
    shell.tube(spout, 0.065, segments=8, paint="steel")
    shell.cylinder(0.12, 0.03, at=(-1.0, 0.25, -0.5), rot=(0, 0, -90), segments=10, paint="steel:2",
                   bevel=0.0)
    shell.cylinder(0.08, 0.06, at=(-0.95, 0.5, -0.5), segments=8, paint="roof_teal", bevel=0.0)
    shell.cylinder(0.085, 0.06, at=(-0.62, 1.1, -0.42), segments=8, paint="steel:2", bevel=0.0)
    # Feeder hopper on the rim (+X, front right): a cream box with a teal lid.
    shell.box((0.3, 0.22, 0.26), at=(0.78, TOP_Y, 0.42), rot=(0, -28, 0), paint="hamachi_cream",
              top="hamachi_cream:0", bevel=0.03)
    shell.box((0.34, 0.06, 0.3), at=(0.78, TOP_Y + 0.22, 0.42), rot=(0, -28, 0), paint="roof_teal",
              top="roof_teal:0", bevel=0.02)

    floor = m.part("floor")
    floor.cylinder(R_IN, 0.04, at=(0, FLOOR_Y - 0.04, 0), segments=SEG, paint="sand_light:2",
                   top="sand_light", bevel=0.0)
    # Pebbles and a little rock for scale.
    for i, (x, z, r) in enumerate([(0.35, -0.3, 0.09), (-0.4, 0.25, 0.07), (0.1, 0.5, 0.06),
                                   (-0.2, -0.5, 0.08), (0.55, 0.2, 0.05)]):
        floor.blob(r, at=(x, FLOOR_Y + r * 0.35, z), seed=70 + i, segments=6, rings=3,
                   paint="stone:2" if i % 2 else "stone", top="stone:0")
    floor.blob(0.2, at=(-0.3, FLOOR_Y + 0.08, -0.1), seed=81, segments=7, rings=4,
               scale=(1.2, 0.9, 1.0), paint="stone", top="stone:0")

    water = m.part("water")
    water.cylinder(R_IN + 0.005, WATER_Y - FLOOR_Y, at=(0, FLOOR_Y, 0), segments=SEG,
                   paint="sea_mid", mat="mat_water", bevel=0.0)

    glass = m.part("glass")
    glass.cylinder(R_IN + 0.04, TOP_Y - 0.1 - (FLOOR_Y + 0.06), at=(0, FLOOR_Y + 0.06, 0),
                   segments=SEG, paint="glass_tint", mat="mat_glass", bevel=0.0, caps=False)


K.main({"tank_round": (tank_round, "machine")})
