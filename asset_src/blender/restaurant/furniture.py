"""Shack interior: itamae counter, stool, rice cooker and the paper lantern
(ART section 11, M0). Sized for 1.1 m bean folk: counter top 0.85 m, seat 0.45 m.

  restaurant_counter   4 x 1 tiles; customers sit on the -Z side, the chef
                       works on the +Z side; a glass neta case on top
  restaurant_stool     round red cushion on a wooden stool
  machine_rice_cooker  chunky white pot on a small stand; red "on" light
  decor_lantern_paper  hanging paper lantern; the paper is the emissive
                       lantern_glow swatch, so it lights up at dusk (glow_energy)
"""

import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402


def counter(m):
    p = m.part("counter")
    L = 3.8
    # Body: dark wood with a light wood top that overhangs the customer side.
    p.box((L, 0.78, 0.55), at=(0, 0, 0.05), paint="wood_mid:2", top="wood_mid", bevel=0.03)
    p.box((L + 0.1, 0.07, 0.8), at=(0, 0.78, -0.05), paint="wood_light:2", top="wood_light",
          bevel=0.025)
    # Kick plate and foot rail on the customer side.
    p.box((L - 0.1, 0.12, 0.05), at=(0, 0.0, -0.26), paint="wood_dark", bevel=0.01)
    p.tube([(-L * 0.5 + 0.1, 0.16, -0.36), (L * 0.5 - 0.1, 0.16, -0.36)], 0.025, segments=6,
           paint="steel")
    # Glass neta case on the chef side with fillets inside.
    case_z = 0.18
    p.box((L - 0.6, 0.04, 0.32), at=(0, 0.85, case_z), paint="steel", top="steel:0", bevel=0.0)
    p.box((L - 0.6, 0.22, 0.3), at=(0, 0.89, case_z), paint="glass_tint", mat="mat_glass",
          bevel=0.0, taper=(1.0, 0.55))
    p.box((L - 0.56, 0.03, 0.2), at=(0, 1.11, case_z + 0.05), paint="steel", bevel=0.0)
    fills = ["salmon", "tuna_red", "hamachi_cream", "salmon", "otoro_pink", "tamago", "salmon"]
    for i, f in enumerate(fills):
        x = -L * 0.5 + 0.45 + i * 0.45
        p.box((0.26, 0.06, 0.12), at=(x, 0.89, case_z + 0.02), paint=f, top=f + ":0", bevel=0.015)
        p.box((0.05, 0.02, 0.1), at=(x + 0.16, 0.89, case_z + 0.02), paint="grass_mid", bevel=0.0)
    # Chopstick holders and soy dishes on the customer side.
    for i in range(4):
        x = -L * 0.5 + 0.5 + i * 0.93
        p.cylinder(0.07, 0.02, at=(x, 0.85, -0.25), segments=8, paint="paper", top="nori", bevel=0.0)
        p.box((0.16, 0.025, 0.03), at=(x + 0.14, 0.85, -0.25), rot=(0, 20, 0), paint="wood_light",
              bevel=0.0)


def stool(m):
    p = m.part("stool")
    p.cylinder(0.2, 0.06, at=(0, 0.33, 0), segments=12, paint="wood_mid", top="wood_light", bevel=0.02)
    p.cylinder(0.19, 0.08, at=(0, 0.38, 0), segments=12, paint="roof_red:2", top="roof_red",
               bevel=0.03, radius_top=0.17)
    for i in range(4):
        import math
        a = math.pi * 0.25 + i * math.pi * 0.5
        x, z = math.cos(a) * 0.12, math.sin(a) * 0.12
        p.box((0.05, 0.34, 0.05), at=(x, 0.0, z), rot=(0, 0, 0), paint="wood_dark", bevel=0.01)
    p.ring(0.1, 0.14, 0.12, 0.15, segments=10, paint="wood_dark", bevel=0.0)


def rice_cooker(m):
    p = m.part("cooker")
    # Stand.
    p.box((0.62, 0.06, 0.62), at=(0, 0, 0), paint="steel:2", bevel=0.02)
    # Pot: a fat white drum with a steel band and two handles.
    prof = [(0.0, 0.06), (0.24, 0.06), (0.27, 0.1), (0.28, 0.34), (0.26, 0.4)]
    p.lathe(prof, segments=16, paint="rice_white", fn=lambda c, n: "rice_white:2" if n.y < -0.5 else None,
            caps=True, smooth=True)
    p.ring(0.27, 0.295, 0.2, 0.26, segments=16, paint="steel", bevel=0.0)
    for side in (-1, 1):
        p.box((0.1, 0.05, 0.06), at=(side * 0.31, 0.3, 0), paint="nori", bevel=0.015)
    # Domed lid with a knob and a steam vent.
    p.lathe([(0.0, 0.4), (0.27, 0.4), (0.25, 0.45), (0.17, 0.5), (0.0, 0.52)], segments=16,
            paint="steel", top="steel:0", smooth=True)
    p.sphere(0.04, at=(0, 0.54, 0), segments=8, rings=4, paint="nori")
    p.cylinder(0.025, 0.05, at=(0.12, 0.47, 0.06), segments=6, paint="steel:2", bevel=0.0)
    # Control panel with the red "cooking" light, facing -Z (front).
    p.box((0.16, 0.12, 0.04), at=(0, 0.16, -0.27), paint="nori", bevel=0.01)
    p.sphere(0.025, at=(-0.03, 0.22, -0.295), segments=6, rings=3, paint="neon_pink")
    p.sphere(0.02, at=(0.04, 0.22, -0.29), segments=6, rings=3, paint="ui_good")


def lantern(m):
    """Paper chochin lantern, hanging: pivot at the hook top (it hangs down from y=0)."""
    p = m.part("lantern")
    p.cylinder(0.012, 0.12, at=(0, -0.12, 0), segments=6, paint="wood_dark", bevel=0.0)
    p.cylinder(0.11, 0.06, at=(0, -0.18, 0), segments=12, paint="outline", top="wood_dark", bevel=0.01)
    # Ribbed body: alternating rings of glowing paper and slightly darker ribs.
    prof = []
    import math
    n = 7
    for i in range(n + 1):
        t = i / n
        r = 0.13 + 0.09 * math.sin(math.pi * t)
        prof.append((r, -0.18 - 0.5 * t))

    def rib(c, nrm):
        k = int(round((-0.18 - c.y) / (0.5 / n) - 0.5))
        return "lantern_glow" if k % 2 == 0 else "lantern_glow:2"
    p.lathe(prof, segments=12, paint="lantern_glow", fn=rib, caps=False, smooth=True)
    # Red bands top and bottom and a dark bottom cap.
    p.ring(0.13, 0.15, -0.27, -0.21, segments=12, paint="roof_red", bevel=0.0)
    p.ring(0.13, 0.15, -0.67, -0.61, segments=12, paint="roof_red", bevel=0.0)
    p.cylinder(0.11, 0.05, at=(0, -0.72, 0), segments=12, paint="outline", top="wood_dark", bevel=0.01)
    p.cylinder(0.03, 0.08, at=(0, -0.8, 0), segments=6, paint="roof_red", bevel=0.0)


K.main({
    "restaurant_counter": (counter, "machine"),
    "restaurant_stool": (stool, "prop"),
    "machine_rice_cooker": (rice_cooker, "machine"),
    "decor_lantern_paper": (lantern, "prop"),
})
