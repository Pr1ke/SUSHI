"""Bean folk (ART section 6, D11): a capsule body with the head merged in, dot
eyes, blush marks, a little smile and floating mitten hands. 1.1 m tall with hair.

char_bean.glb is the base. Hair and role accessories are separate small models
(char_hair_*.glb, char_acc_*.glb) modelled in body space, so BeanLook parents
them to the `body` node at the origin. The view recolours the key swatches per
instance (skin, outfit, hair, accent), so variants cost no extra materials.
Each file has its own budget; a dressed bean (base + one hair + two
accessories) stays under the 1,500-triangle character budget.

char_bean node tree (`body` pivots at the bottom centre, so squash and stretch
keep the feet planted):
  body
    eye_l, eye_r        pivot at the eye centre (blink = scale y)
    face                blush and smile
    hand_l, hand_r      pivot at the hand centre
Hair: char_hair_short, _bun, _spiky, _bob.
Accessories: char_acc_hachimaki (chef headband, accent key, white by default),
char_acc_apron (chef, paper), char_acc_straw_hat (farmhand), char_acc_cap
(fish handler, accent key).
The face looks toward -Z (ART section 5 front).
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import lowpoly_kit as K  # noqa: E402

TOP = 1.0          # top of the head
SPLIT = 0.56       # outfit below, skin above
EYE_Y = 0.74
SEG = 16


def _radius_at(y):
    """Body radius at height y (matches the lathe profile below, roughly)."""
    if y < 0.12:
        return 0.3 * math.sqrt(max(0.0, 1.0 - ((0.12 - y) / 0.12) ** 2)) + 0.0
    if y < 0.7:
        return 0.31 - (y - 0.35) ** 2 * 0.15
    t = (y - 0.7) / 0.3
    return 0.293 * math.sqrt(max(0.0, 1.0 - t * t))


def _body_paint(c, n):
    return "key_skin" if c.y > SPLIT else "key_outfit"


def bean(m):
    body = m.part("body")
    prof = [(0.0, 0.0), (0.2, 0.012), (0.27, 0.045), (0.3, 0.1), (0.31, 0.22), (0.312, 0.38),
            (0.305, 0.5), (0.3, SPLIT), (0.295, 0.62), (0.29, 0.72), (0.27, 0.82), (0.22, 0.91),
            (0.14, 0.97), (0.0, TOP)]
    body.lathe(prof, segments=SEG, paint="key_outfit", fn=_body_paint, smooth=True,
               smooth_angle=math.radians(60))
    # A collar band of the accent colour at the split.
    body.ring(0.296, 0.318, SPLIT - 0.035, SPLIT + 0.005, segments=SEG, paint="key_accent:2",
              bevel=0.0)

    front_z = lambda y, x: -math.sqrt(max(0.0, _radius_at(y) ** 2 - x * x))  # noqa: E731
    for name, sx in (("eye_l", -1), ("eye_r", 1)):
        x = sx * 0.105
        z = front_z(EYE_Y, x) + 0.012
        eye = m.part(name, origin=(x, EYE_Y, z), parent="body")
        eye.sphere(0.042, at=(x, EYE_Y, z), segments=8, rings=4, paint="outline",
                   scale=(0.85, 1.15, 0.45))
        eye.sphere(0.013, at=(x + 0.012, EYE_Y + 0.02, z - 0.016), segments=5, rings=3, paint="paper",
                   scale=(1.0, 1.0, 0.5))

    face = m.part("face", parent="body")
    for sx in (-1, 1):
        x = sx * 0.19
        z = front_z(0.655, x) + 0.008
        face.sphere(0.048, at=(x, 0.655, z), segments=8, rings=3, paint="ginger_pink:0",
                    scale=(1.0, 0.55, 0.3), rot=(0, -sx * 35, 0))
    smile = []
    for i in range(5):
        t = -1.0 + 2.0 * i / 4.0
        x = t * 0.045
        y = 0.655 - (1.0 - t * t) * 0.022
        smile.append((x, y, front_z(y, x) - 0.004))
    face.tube(smile, 0.0, segments=4, radii=[0.008, 0.01, 0.01, 0.01, 0.008], paint="outline",
              caps=True)

    for name, sx in (("hand_l", -1), ("hand_r", 1)):
        c = (sx * 0.39, 0.33, -0.04)
        hand = m.part(name, origin=c, parent="body")
        hand.sphere(0.08, at=c, segments=8, rings=5, paint="key_skin", scale=(0.9, 1.0, 1.05))

# --- hair (separate models, attached to the body node by BeanLook) ----------

def _dome(part, cy, cz, r, sy=1.0, paint="key_hair"):
    part.sphere(r, at=(0, cy, cz), segments=12, rings=6, paint=paint, scale=(1.04, sy, 1.0),
                fn=lambda c, n: paint + ":0" if n.y > 0.8 else None)


def hair_short(m):
    hs = m.part("hair_short")
    _dome(hs, 0.8, 0.055, 0.3, 0.78)
    hs.box((0.36, 0.08, 0.1), at=(0.0, 0.9, -0.21), rot=(-25, 0, 0), paint="key_hair",
           top="key_hair:0", bevel=0.03)


def hair_bun(m):
    hb = m.part("hair_bun")
    _dome(hb, 0.79, 0.06, 0.305, 0.8)
    hb.sphere(0.12, at=(0.0, 1.06, 0.12), segments=10, rings=5, paint="key_hair",
              fn=lambda c, n: "key_hair:0" if n.y > 0.7 else None)


def hair_spiky(m):
    hsp = m.part("hair_spiky")
    _dome(hsp, 0.8, 0.05, 0.3, 0.76)
    for x, z, lean in [(-0.14, -0.12, -20), (0.0, -0.16, 0), (0.14, -0.12, 20),
                       (-0.08, 0.06, -10), (0.09, 0.07, 12)]:
        hsp.cylinder(0.075, 0.16, at=(x, 0.94, z), rot=(-15 if z < 0 else 10, 0, lean), segments=5,
                     radius_top=0.0, paint="key_hair", top="key_hair:0", bevel=0.0, smooth=False)


def hair_bob(m):
    hbob = m.part("hair_bob")
    _dome(hbob, 0.78, 0.04, 0.31, 0.85)
    for sx in (-1, 1):  # side locks that frame the face
        hbob.capsule(0.07, 0.36, at=(sx * 0.27, 0.5, -0.02), segments=8, cap_rings=2,
                     paint="key_hair")


# --- role accessories ---------------------------------------------------------

def acc_hachimaki(m):
    hk = m.part("acc_hachimaki")
    hk.ring(0.27, 0.305, 0.84, 0.9, segments=SEG, paint="key_accent", bevel=0.0)
    for side in (-1, 1):
        hk.box((0.05, 0.12, 0.03), at=(side * 0.05, 0.78, 0.3), rot=(10, 0, side * 30),
               paint="key_accent:2", bevel=0.01)


def acc_apron(m):
    ap = m.part("acc_apron")
    ap.box((0.36, 0.36, 0.03), at=(0.0, 0.14, -0.3), rot=(-6, 0, 0), paint="paper",
           bottom="paper:2", bevel=0.01)
    ap.box((0.42, 0.04, 0.03), at=(0.0, 0.5, -0.305), paint="paper:2", bevel=0.0)


def acc_straw_hat(m):
    sh = m.part("acc_straw_hat")
    sh.lathe([(0.0, 0.84), (0.52, 0.84), (0.5, 0.88), (0.24, 0.96), (0.2, 1.1), (0.0, 1.13)],
             segments=SEG, paint="rice_ripe", fn=lambda c, n: "rice_ripe:2" if n.y < -0.3 else None,
             smooth=True)
    sh.ring(0.205, 0.235, 0.96, 1.02, segments=SEG, paint="roof_red", bevel=0.0)


def acc_cap(m):
    cap = m.part("acc_cap")
    cap.sphere(0.31, at=(0, 0.83, 0.04), segments=12, rings=5, paint="key_accent",
               scale=(1.04, 0.72, 1.0))
    cap.box((0.32, 0.04, 0.2), at=(0.0, 0.86, -0.3), rot=(8, 0, 0), paint="key_accent:2",
            bevel=0.015)


# Squat, friendly proportions (style lab v2: the narrow bean read as a bottle).
# Applied to the base and every hair and hat, so they keep fitting together.
BEAN_SCALE = (1.15, 0.92, 1.15)


def _scaled(fn):
    def build(m):
        m.scale = BEAN_SCALE
        fn(m)
    return build


K.main({name: (_scaled(fn), kind) for name, (fn, kind) in {
    "char_bean": (bean, "character"),
    "char_hair_short": (hair_short, "character"),
    "char_hair_bun": (hair_bun, "character"),
    "char_hair_spiky": (hair_spiky, "character"),
    "char_hair_bob": (hair_bob, "character"),
    "char_acc_hachimaki": (acc_hachimaki, "character"),
    "char_acc_apron": (acc_apron, "character"),
    "char_acc_straw_hat": (acc_straw_hat, "character"),
    "char_acc_cap": (acc_cap, "character"),
}.items()})
