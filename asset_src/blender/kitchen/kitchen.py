"""Restaurant interior pieces for the G1 kitchen frame (GDD 7.2, 9.3, 9.4).

  station_nigiri        assembler, 2 x 1 tiles along X: rice hopper and fish
                        tray on the back (+Z), a press head, plates out front (-Z)
  machine_stand         a steel work stand (1 tile) that raises small machines
                        such as the rice cooker to belt height
  restaurant_pass       the pass, 3 x 1 tiles along X: wooden counter with a
                        heat-lamp bar (the lamp undersides glow) and a bell
  dish_salmon_nigiri    a round plate with two salmon nigiri
  restaurant_table      a square wooden table (1 tile) with soy and chopsticks
  decor_plant_pot       a leafy plant in a glazed pot
  decor_noren_curtain   a noren hanging from a rod, for a doorway in a wall
  decor_menu_board      wall board with paper menu strips
  station_maki          the maki station, 2 x 1 like the nigiri station: bamboo mat,
                        nori, rice tub, cucumber tray (M1-09)
  kitchen_fridge        a tall pantry fridge, 1 tile, front -Z (M1-09)
  kitchen_wash_station  steel sink counter with two basins, plates and a rack, 2 x 1 (M1-09)
  kitchen_waste_bin     a pedal bin with a red lid, 1 tile (M1-09)
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402


def _nigiri(p, x, z, yaw=0.0, y=0.0, scale=1.0):
    s = scale
    p.box((0.13 * s, 0.05 * s, 0.07 * s), at=(x, y, z), rot=(0, yaw, 0), paint="rice_white:2", top="rice_white",
          bevel=0.012 * s)
    p.box((0.15 * s, 0.03 * s, 0.085 * s), at=(x, y + 0.045 * s, z), rot=(0, yaw, 0), paint="salmon:2",
          top="salmon", bevel=0.0)
    p.box((0.015 * s, 0.006 * s, 0.075 * s), at=(x - 0.03 * s, y + 0.075 * s, z), rot=(0, yaw, 0),
          paint="otoro_pink", bevel=0.0)
    p.box((0.015 * s, 0.006 * s, 0.075 * s), at=(x + 0.03 * s, y + 0.075 * s, z), rot=(0, yaw, 0),
          paint="otoro_pink", bevel=0.0)


def dish_salmon_nigiri(m):
    p = m.part("dish")
    p.lathe([(0.0, 0.0), (0.12, 0.0), (0.17, 0.03), (0.13, 0.03), (0.0, 0.026)], segments=10, paint="paper",
            fn=lambda c, n: "roof_teal" if (c.x * c.x + c.z * c.z) > 0.0169 and n.y > 0.5 else ("paper:2" if n.y < 0.3 else None),
            caps=False, smooth=False)
    _nigiri(p, -0.045, 0.0, 10.0, 0.025)
    _nigiri(p, 0.055, 0.01, -8.0, 0.025)


def station_nigiri(m):
    p = m.part("station")
    # Body: steel cabinet with a teal front panel, legs and a worktop.
    p.box((1.8, 0.72, 0.8), at=(0, 0.08, 0), paint="steel", top="steel:0", bevel=0.03)
    for x in (-0.82, 0.82):
        for z in (-0.32, 0.32):
            p.box((0.08, 0.1, 0.08), at=(x, 0, z), paint="steel_dark", bevel=0.0)
    p.box((1.5, 0.42, 0.04), at=(0, 0.22, -0.4), paint="roof_teal", top="roof_teal:0", bevel=0.01)
    p.box((1.86, 0.05, 0.86), at=(0, 0.8, 0), paint="steel:2", top="steel:0", bevel=0.01)
    # Back inputs: a rice hopper (left) and a fish tray (right).
    p.lathe([(0.12, 0.85), (0.22, 1.25), (0.24, 1.32)], at=(-0.5, 0, 0.18), segments=10, paint="steel",
            caps=True, smooth=True)
    p.disc(0.21, at=(-0.5, 1.3, 0.18), segments=10, paint="rice_white")
    p.box((0.6, 0.1, 0.4), at=(0.45, 0.85, 0.2), paint="steel", top="sea_foam", bevel=0.01)
    for i in range(3):
        p.box((0.15, 0.05, 0.1), at=(0.28 + i * 0.17, 0.95, 0.2), paint="salmon:2", top="salmon", bevel=0.012)
    # Press head on a gantry, over a plate.
    for sx in (-1, 1):
        p.box((0.06, 0.6, 0.06), at=(sx * 0.3, 0.85, -0.12), paint="steel_dark", bevel=0.0)
    p.box((0.72, 0.12, 0.14), at=(0, 1.45, -0.12), paint="steel_dark", top="steel", bevel=0.02)
    p.box((0.22, 0.2, 0.16), at=(0, 1.22, -0.12), paint="roof_teal", top="roof_teal:0", bevel=0.02)
    p.box((0.12, 0.08, 0.08), at=(0, 1.14, -0.12), paint="steel:0", bevel=0.01)
    p.sphere(0.035, at=(0.26, 1.5, -0.2), segments=6, rings=3, paint="neon_pink")
    # The plate being made, on the worktop.
    p.cylinder(0.13, 0.02, at=(0, 0.85, -0.2), segments=10, paint="paper:2", top="paper", bevel=0.0)
    _nigiri(p, 0.0, -0.2, 0.0, 0.87)


def machine_stand(m):
    p = m.part("stand")
    p.box((0.8, 0.06, 0.8), at=(0, 0.44, 0), paint="steel:2", top="steel:0", bevel=0.015)
    p.box((0.7, 0.04, 0.7), at=(0, 0.14, 0), paint="steel_dark", bevel=0.0)
    for x in (-0.35, 0.35):
        for z in (-0.35, 0.35):
            p.box((0.06, 0.44, 0.06), at=(x, 0, z), paint="steel_dark", bevel=0.0)


def restaurant_pass(m):
    p = m.part("pass")
    L = 2.8
    p.box((L, 0.82, 0.6), at=(0, 0, 0), paint="wood_mid:2", top="wood_mid", bevel=0.03)
    p.box((L + 0.1, 0.07, 0.72), at=(0, 0.82, 0), paint="wood_light:2", top="wood_light", bevel=0.02)
    p.box((L - 0.2, 0.1, 0.04), at=(0, 0.0, -0.31), paint="wood_dark", bevel=0.0)
    # Heat-lamp bar on two posts; the lamp undersides glow.
    for sx in (-1, 1):
        p.box((0.06, 0.62, 0.06), at=(sx * (L * 0.5 - 0.15), 0.89, 0.22), paint="steel_dark", bevel=0.0)
    p.box((L - 0.1, 0.08, 0.12), at=(0, 1.5, 0.22), paint="steel", top="steel:0", bevel=0.01)
    for i in range(3):
        x = -0.9 + i * 0.9
        p.lathe([(0.04, 1.5), (0.17, 1.38), (0.18, 1.34)], at=(x, 0, 0.1), segments=10, paint="steel_dark",
                caps=False, smooth=True)
        p.disc(0.16, at=(x, 1.345, 0.1), rot=(180, 0, 0), segments=10, paint="lantern_glow")
    # Order tickets clipped to the bar, and a bell.
    for i in range(4):
        p.box((0.1, 0.14, 0.01), at=(-1.0 + i * 0.3, 1.33, 0.29), paint="paper", bevel=0.0)
    p.cylinder(0.06, 0.02, at=(1.2, 0.89, -0.2), segments=8, paint="wood_dark", bevel=0.0)
    p.lathe([(0.055, 0.91), (0.05, 0.95), (0.0, 0.98)], at=(1.2, 0, -0.2), segments=8, paint="tamago",
            caps=True, smooth=True)


def restaurant_table(m):
    p = m.part("table")
    p.box((0.95, 0.06, 0.95), at=(0, 0.6, 0), paint="wood_mid:2", top="wood_mid", bevel=0.025)
    for x in (-0.38, 0.38):
        for z in (-0.38, 0.38):
            p.box((0.07, 0.6, 0.07), at=(x, 0, z), paint="wood_dark", bevel=0.01)
    p.cylinder(0.04, 0.12, at=(0.3, 0.66, 0.3), segments=8, paint="paper", top="roof_red", bevel=0.0)
    p.cylinder(0.035, 0.05, at=(0.3, 0.78, 0.3), segments=6, paint="roof_red", bevel=0.0)
    for sx in (-1, 1):
        p.box((0.2, 0.015, 0.025), at=(sx * 0.18, 0.66, -0.3), rot=(0, 80, 0), paint="wood_light", bevel=0.0)


def plant_pot(m):
    pot = m.part("pot")
    pot.lathe([(0.0, 0.0), (0.16, 0.0), (0.22, 0.32), (0.24, 0.36), (0.2, 0.37)], segments=10,
              paint="roof_teal:2", fn=lambda c, n: "roof_teal" if c.y > 0.2 else None, caps=True, smooth=True)
    pot.disc(0.2, at=(0, 0.33, 0), segments=10, paint="soil")
    leaves = m.part("leaves")
    for i, (x, y, z, r) in enumerate([(0, 0.62, 0, 0.26), (0.14, 0.48, 0.1, 0.18), (-0.15, 0.5, -0.06, 0.18),
                                       (0.02, 0.86, -0.04, 0.16)]):
        leaves.blob(r, at=(x, y, z), seed=31 + i, segments=8, rings=5, jitter=0.12, smooth=True,
                    paint="grass_mid" if i % 2 == 0 else "grass_light", mat="mat_foliage", flat_bottom=False,
                    fn=lambda c, n: "grass_dark" if n.y < -0.3 else None)


def noren_curtain(m):
    p = m.part("noren")
    w = 1.0
    p.cylinder(0.025, w + 0.2, at=(-(w + 0.2) * 0.5, 2.0, 0), rot=(0, 0, -90), segments=6, paint="wood_dark",
               bevel=0.0)
    pw = w / 3.0
    for i in range(3):
        cx = -w * 0.5 + pw * (i + 0.5)
        p.box((pw - 0.03, 0.7, 0.025), at=(cx, 1.3, 0), paint="noren_indigo", bottom="noren_indigo:2", bevel=0.008)
    p.cylinder(0.1, 0.03, at=(0, 1.72, -0.04), rot=(90, 0, 0), segments=10, paint="paper", bevel=0.0)
    p.box((0.1, 0.03, 0.01), at=(0, 1.7, -0.05), paint="salmon", bevel=0.0)


def menu_board(m):
    p = m.part("board")
    p.box((1.0, 0.6, 0.05), at=(0, 0, 0), paint="wood_dark", top="wood_dark:0", bevel=0.02)
    for i in range(5):
        p.box((0.13, 0.46, 0.02), at=(-0.36 + i * 0.18, 0.07, -0.03), paint="paper", bevel=0.0)
        p.box((0.04, 0.2, 0.01), at=(-0.36 + i * 0.18, 0.2, -0.045), paint="ui_ink", bevel=0.0)
        p.box((0.06, 0.04, 0.01), at=(-0.36 + i * 0.18, 0.11, -0.045),
              paint=["salmon", "tuna_red", "tamago", "cucumber", "salmon"][i], bevel=0.0)


def station_maki(m):
    """The maki station, 2 x 1 like the nigiri station (front -Z): a wooden
    worktop with a bamboo rolling mat, nori sheets, a rice tub and a tray of
    cucumber sticks, and a roll being made."""
    p = m.part("station")
    p.box((1.8, 0.72, 0.8), at=(0, 0.08, 0), paint="steel", top="steel:0", bevel=0.03)
    for x in (-0.82, 0.82):
        for z in (-0.32, 0.32):
            p.box((0.08, 0.1, 0.08), at=(x, 0, z), paint="steel_dark", bevel=0.0)
    p.box((1.5, 0.42, 0.04), at=(0, 0.22, -0.4), paint="noren_indigo", top="noren_indigo:0", bevel=0.01)
    p.box((1.86, 0.06, 0.86), at=(0, 0.8, 0), paint="wood_light:2", top="wood_light", bevel=0.01)
    # Bamboo mat with slats, a sheet of nori and a roll on it.
    p.box((0.5, 0.012, 0.42), at=(-0.1, 0.86, -0.1), paint="wood_light:0", bevel=0.0)
    for i in range(6):
        p.box((0.5, 0.008, 0.02), at=(-0.1, 0.872, -0.28 + i * 0.07), paint="wood_mid", bevel=0.0)
    p.box((0.36, 0.008, 0.3), at=(-0.1, 0.88, -0.12), paint="nori", bevel=0.0)
    p.cylinder(0.06, 0.34, at=(-0.27, 0.95, -0.02), rot=(0, 0, -90), segments=8, paint="nori", top="rice_white",
               bevel=0.0)
    # Rice tub (hangiri) and the nori stack on the back.
    p.cylinder(0.2, 0.12, at=(-0.55, 0.86, 0.2), segments=10, paint="wood_mid", top="rice_white", bevel=0.0)
    p.box((0.3, 0.06, 0.24), at=(0.25, 0.86, 0.2), paint="nori", top="nori:0", bevel=0.01)
    # Cucumber sticks in a steel tray.
    p.box((0.42, 0.05, 0.2), at=(0.62, 0.86, 0.15), paint="steel", top="sea_foam", bevel=0.01)
    for i in range(4):
        p.box((0.36, 0.03, 0.03), at=(0.62, 0.91, 0.08 + i * 0.045), paint="cucumber", bevel=0.0)
    # Finished maki on a small plate at the front.
    p.cylinder(0.12, 0.02, at=(0.45, 0.86, -0.22), segments=10, paint="paper:2", top="paper", bevel=0.0)
    for i in range(3):
        p.cylinder(0.04, 0.05, at=(0.38 + i * 0.07, 0.88, -0.22), segments=8, paint="nori", top="rice_white",
                   bevel=0.0)


def fridge(m):
    """A tall pantry fridge, 1 tile (front -Z): steel body, two doors with
    handles, a small status display."""
    p = m.part("fridge")
    p.box((0.82, 1.9, 0.72), at=(0, 0.04, 0.02), paint="steel", top="steel:0", bevel=0.03)
    p.box((0.84, 0.04, 0.74), at=(0, 0.0, 0.02), paint="steel_dark", bevel=0.0)
    # Doors: a small freezer door above, the main door below, with a seam.
    p.box((0.76, 0.012, 0.02), at=(0, 1.38, -0.345), paint="steel_dark", bevel=0.0)
    p.box((0.76, 1.3, 0.02), at=(0, 0.06, -0.34), paint="steel:0", bevel=0.0)
    p.box((0.76, 0.5, 0.02), at=(0, 1.4, -0.34), paint="steel:0", bevel=0.0)
    for y0, h in ((0.5, 0.6), (1.48, 0.3)):
        p.box((0.04, h, 0.05), at=(0.3, y0, -0.37), paint="steel_dark", bevel=0.01)
    p.box((0.16, 0.08, 0.01), at=(-0.18, 1.68, -0.355), paint="neon_cyan", bevel=0.0)
    p.box((0.22, 0.16, 0.01), at=(-0.15, 1.0, -0.355), paint="paper", bevel=0.0)


def wash_station(m):
    """The wash station, 2 x 1 (front -Z): a steel sink counter with two
    basins and a tap, a stack of clean plates and a drying rack."""
    p = m.part("sink")
    p.box((1.8, 0.82, 0.76), at=(0, 0, 0), paint="steel", top="steel:0", bevel=0.03)
    p.box((1.7, 0.66, 0.02), at=(0, 0.08, -0.38), paint="steel:2", bevel=0.0)
    for sx in (-0.45, 0.25):
        p.box((0.6, 0.02, 0.5), at=(sx, 0.82, -0.02), paint="steel_dark:2", bevel=0.0)
        p.box((0.5, 0.015, 0.4), at=(sx, 0.83, -0.02), paint="sea_shallow", bevel=0.0)
    # Back splash and a gooseneck tap.
    p.box((1.8, 0.3, 0.06), at=(0, 0.82, 0.35), paint="steel", top="steel:0", bevel=0.01)
    p.box((0.05, 0.4, 0.05), at=(-0.1, 0.82, 0.25), paint="steel_dark", bevel=0.0)
    p.box((0.05, 0.05, 0.3), at=(-0.1, 1.2, 0.12), paint="steel_dark", bevel=0.0)
    # Clean plates stacked at the right end, a rack behind.
    for i in range(5):
        p.cylinder(0.14, 0.02, at=(0.7, 0.84 + i * 0.025, -0.05), segments=10, paint="paper:2", top="paper",
                   bevel=0.0)
    for i in range(4):
        p.box((0.02, 0.22, 0.2), at=(0.55 + i * 0.08, 0.86, 0.22), paint="paper", bevel=0.0)
    p.box((0.4, 0.04, 0.24), at=(0.67, 0.84, 0.22), paint="steel_dark", bevel=0.0)


def waste_bin(m):
    """The kitchen waste bin, 1 tile: a pedal bin with a red lid."""
    p = m.part("bin")
    p.lathe([(0.0, 0.0), (0.2, 0.0), (0.24, 0.7), (0.0, 0.7)], segments=10, paint="steel_dark",
            caps=False, smooth=True)
    p.lathe([(0.0, 0.7), (0.26, 0.7), (0.25, 0.76), (0.12, 0.8), (0.0, 0.8)], segments=10, paint="roof_red",
            fn=lambda c, n: "roof_red:0" if n.y > 0.5 else None, caps=False, smooth=False)
    p.box((0.16, 0.04, 0.1), at=(0, 0.02, -0.22), paint="steel", bevel=0.0)


K.main({
    "dish_salmon_nigiri": (dish_salmon_nigiri, "dish"),
    "station_nigiri": (station_nigiri, "machine"),
    "machine_stand": (machine_stand, "prop"),
    "restaurant_pass": (restaurant_pass, "machine"),
    "restaurant_table": (restaurant_table, "prop"),
    "decor_plant_pot": (plant_pot, "prop"),
    "decor_noren_curtain": (noren_curtain, "prop"),
    "decor_menu_board": (menu_board, "prop"),
    "station_maki": (station_maki, "machine"),
    "kitchen_fridge": (fridge, "machine"),
    "kitchen_wash_station": (wash_station, "machine"),
    "kitchen_waste_bin": (waste_bin, "prop"),
})
