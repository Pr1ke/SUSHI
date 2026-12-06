"""Pipe set (straight, corner, T, cross) and the well pump (ART section 11, M0).

Pipes are one tile each, pivot at the tile's bottom centre. The pipe axis runs
at PIPE_Y; ends sit exactly on tile edges, each with a half flange, so two
neighbours meet in a chunky double flange. Straight runs along Z (front -Z).
  corner: -Z edge -> +X edge
  t:      along Z, branch to +X
  cross:  along Z and X
The well pump's outlet leaves on its +X edge at PIPE_Y.
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

PIPE_Y = 0.25
PIPE_R = 0.085
FLANGE_R = 0.12
SEG = 10


def _flange(p, center, axis):
    """Half flange at a tile edge. axis: 'x' or 'z' (the pipe direction there)."""
    # rot (90,0,0) turns the cylinder's +Y into +Z; (0,0,-90) into +X. Either way
    # it extends 0.03 m in the positive direction from `at`, so shift the
    # flange inward on the positive edge.
    x, y, z = center
    if axis == "z":
        rot = (90, 0, 0)
        at = (x, y, z - 0.03 if z > 0 else z)
    else:
        rot = (0, 0, -90)
        at = (x - 0.03 if x > 0 else x, y, z)
    p.cylinder(FLANGE_R, 0.03, at=at, rot=rot, segments=SEG, paint="steel:2", bevel=0.0)


def _straight_run(p, axis, start, end):
    """Pipe body along an axis between two points on the pipe line."""
    if axis == "z":
        p.cylinder(PIPE_R, end - start, at=(0, PIPE_Y, start), rot=(90, 0, 0), segments=SEG,
                   paint="steel", bevel=0.0, caps=False)
    else:
        p.cylinder(PIPE_R, end - start, at=(start, PIPE_Y, 0), rot=(0, 0, -90), segments=SEG,
                   paint="steel", bevel=0.0, caps=False)


def _saddle(p, rot_y=0):
    # Small concrete saddle holding the pipe off the ground.
    p.box((0.26, PIPE_Y - 0.02, 0.14), at=(0, 0, 0), rot=(0, rot_y, 0), paint="stone",
          top="stone:0", bevel=0.025)


def _band(p, axis, pos):
    # Teal ring: fresh-water line accent.
    rot = (90, 0, 0) if axis == "z" else (0, 0, -90)
    at = (0, PIPE_Y, pos) if axis == "z" else (pos, PIPE_Y, 0)
    p.cylinder(PIPE_R + 0.012, 0.06, at=at, rot=rot, segments=SEG, paint="roof_teal", bevel=0.0,
               caps=False)


def pipe_straight(m):
    p = m.part("pipe")
    _straight_run(p, "z", -0.5, 0.5)
    _flange(p, (0, PIPE_Y, -0.5), "z")
    _flange(p, (0, PIPE_Y, 0.5), "z")
    _band(p, "z", -0.03)
    _saddle(p)


def pipe_corner(m):
    p = m.part("pipe")
    # Quarter bend centred on the (+0.5, -0.5) tile corner, radius 0.5.
    path = []
    steps = 6
    for i in range(steps + 1):
        a = math.pi * 0.5 * i / steps
        path.append((0.5 - math.cos(a) * 0.5, PIPE_Y, -0.5 + math.sin(a) * 0.5))
    p.tube(path, PIPE_R, segments=SEG, paint="steel", caps=False)
    _flange(p, (0, PIPE_Y, -0.5), "z")
    _flange(p, (0.5, PIPE_Y, 0), "x")
    _saddle(p, rot_y=45)


def _junction(p):
    p.box((0.28, 0.28, 0.28), at=(0, PIPE_Y - 0.14, 0), paint="steel", top="steel:0", bevel=0.04)
    # Valve wheel on top (accent).
    p.cylinder(0.025, 0.1, at=(0, PIPE_Y + 0.14, 0), segments=6, paint="steel:2", bevel=0.0)
    p.ring(0.06, 0.1, PIPE_Y + 0.22, PIPE_Y + 0.25, segments=10, paint="ui_bad", bevel=0.0)


def pipe_t(m):
    p = m.part("pipe")
    _straight_run(p, "z", -0.5, 0.5)
    _straight_run(p, "x", 0.0, 0.5)
    _flange(p, (0, PIPE_Y, -0.5), "z")
    _flange(p, (0, PIPE_Y, 0.5), "z")
    _flange(p, (0.5, PIPE_Y, 0), "x")
    _junction(p)


def pipe_cross(m):
    p = m.part("pipe")
    _straight_run(p, "z", -0.5, 0.5)
    _straight_run(p, "x", -0.5, 0.5)
    for c, ax in [((0, PIPE_Y, -0.5), "z"), ((0, PIPE_Y, 0.5), "z"), ((0.5, PIPE_Y, 0), "x"),
                  ((-0.5, PIPE_Y, 0), "x")]:
        _flange(p, c, ax)
    _junction(p)


def well_pump(m):
    """A little covered well with an electric pump: stone ring, two posts and a
    tiny gable roof, a teal pump housing with a spinning flywheel (node `wheel`)
    and an outlet pipe on the +X edge."""
    body = m.part("body")
    # Stone well ring with dark water inside.
    body.ring(0.26, 0.4, 0.0, 0.42, at=(-0.08, 0, 0.02), segments=14, paint="stone",
              top="stone:0", bevel=0.03)
    body.disc(0.27, at=(-0.08, 0.3, 0.02), segments=14, paint="sea_deep:3")
    # Posts and gable roof.
    for z in (-0.38, 0.42):
        body.box((0.09, 1.25, 0.09), at=(-0.08, 0.0, z), paint="wood_mid", top="wood_light",
                 bevel=0.02)
    body.box((0.08, 0.08, 0.92), at=(-0.08, 1.12, 0.02), paint="wood_dark", bevel=0.015)
    roof = [(-0.42, 0.0), (0.42, 0.0), (0.0, 0.3)]
    body.prism(roof, 1.08, at=(-0.08, 1.2, 0.02), plane="xy", paint="roof_red:2",
               fn=lambda c, n: "roof_red" if n.y > 0.2 else None, bevel=0.02)
    # Bucket rope pulley on the beam.
    body.cylinder(0.06, 0.06, at=(-0.08, 1.04, -0.03), rot=(90, 0, 0), segments=8, paint="wood_dark",
                  bevel=0.0)
    # Pump housing: a rounded teal box beside the well.
    body.box((0.3, 0.44, 0.34), at=(0.26, 0.0, -0.06), paint="roof_teal", top="roof_teal:0",
             bevel=0.05)
    body.cylinder(0.13, 0.12, at=(0.26, 0.44, -0.06), segments=10, paint="steel", top="steel:0",
                  bevel=0.03)
    # Suction pipe from the well to the pump, and the outlet to the +X edge.
    body.tube([(-0.08, 0.36, 0.02), (0.05, 0.5, 0.02), (0.2, 0.5, 0.02), (0.2, 0.42, 0.02)], 0.045,
              segments=8, paint="steel:2")
    body.cylinder(PIPE_R, 0.12, at=(0.38, PIPE_Y, 0.0), rot=(0, 0, -90), segments=SEG,
                  paint="steel", bevel=0.0)
    body.cylinder(FLANGE_R, 0.03, at=(0.47, PIPE_Y, 0.0), rot=(0, 0, -90), segments=SEG,
                  paint="steel:2", bevel=0.0)
    # Flywheel on the -Z face of the housing, spun by the view while pumping.
    wheel = m.part("wheel", origin=(0.26, 0.24, -0.25), parent="body")
    wheel.ring(0.09, 0.15, -0.02, 0.02, at=(0.26, 0.24, -0.25), rot=(90, 0, 0), segments=12,
               paint="ui_warn", bevel=0.0)
    wheel.box((0.26, 0.035, 0.03), at=(0.26, 0.24 - 0.0175, -0.25), paint="ui_warn:2", bevel=0.0)
    wheel.box((0.035, 0.26, 0.03), at=(0.26, 0.11, -0.25), paint="ui_warn:2", bevel=0.0)
    wheel.cylinder(0.04, 0.06, at=(0.26, 0.24, -0.22), rot=(90, 0, 0), segments=8, paint="steel:2",
                   bevel=0.0)


K.main({
    "pipe_straight": (pipe_straight, "prop"),
    "pipe_corner": (pipe_corner, "prop"),
    "pipe_t": (pipe_t, "prop"),
    "pipe_cross": (pipe_cross, "prop"),
    "machine_well_pump": (well_pump, "machine"),
})
