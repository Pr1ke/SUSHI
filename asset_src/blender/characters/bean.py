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
Hair: char_hair_short, _bun, _spiky, _bob, _ponytail, _twintails, _long,
_curly, _quiff, _buns (plus "none": 10 shapes, ART section 6).
Role accessories: char_acc_hachimaki (chef headband, accent key),
char_acc_apron (chef, cook; accent key), char_acc_straw_hat (farmhand), char_acc_cap
(fish handler, accent key), char_acc_coat (owner), char_acc_vest (server),
char_acc_boots (fish handler), char_acc_backpack (porter), char_acc_bandana (cook).
Variation (M1-07): hats char_acc_beanie, _bucket_hat, _beret, _bow, _flower (plus
cap and straw hat), char_acc_glasses, char_acc_bag.
Work tools (M1-07), parented to hand_r with the grip at the origin:
char_tool_knife (chop), _net, _paddle (stir), _seedling (plant).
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


def hair_ponytail(m):
    hp = m.part("hair_ponytail")
    _dome(hp, 0.8, 0.055, 0.3, 0.78)
    hp.sphere(0.07, at=(0.0, 0.86, 0.3), segments=8, rings=4, paint="key_accent:2")
    hp.capsule(0.085, 0.36, at=(0.0, 0.5, 0.36), segments=8, cap_rings=2, paint="key_hair",
               scale=(1.0, 1.0, 0.8))


def hair_twintails(m):
    ht = m.part("hair_twintails")
    _dome(ht, 0.8, 0.055, 0.3, 0.8)
    for sx in (-1, 1):
        ht.capsule(0.08, 0.3, at=(sx * 0.31, 0.5, 0.12), segments=8, cap_rings=2, paint="key_hair",
                   rot=(0, 0, sx * 12))
        ht.sphere(0.05, at=(sx * 0.28, 0.83, 0.12), segments=6, rings=3, paint="key_accent:2")


def hair_long(m):
    hl = m.part("hair_long")
    _dome(hl, 0.79, 0.05, 0.31, 0.84)
    # A curtain of hair down the back, flattened so it hugs the body.
    hl.capsule(0.27, 0.62, at=(0.0, 0.3, 0.13), segments=12, cap_rings=2, paint="key_hair",
               scale=(1.1, 1.0, 0.62))


def hair_curly(m):
    hc = m.part("hair_curly")
    _dome(hc, 0.79, 0.05, 0.29, 0.78)
    for i in range(7):
        a = 2.0 * math.pi * i / 7.0
        x, z = math.cos(a) * 0.22, math.sin(a) * 0.2 + 0.05
        y = 0.9 if z < -0.05 else 0.85
        hc.sphere(0.11, at=(x, y, z), segments=6, rings=3, paint="key_hair",
                  fn=lambda c, n: "key_hair:0" if n.y > 0.6 else None)
    hc.sphere(0.12, at=(0.0, 1.0, 0.05), segments=6, rings=3, paint="key_hair", top="key_hair:0")


def hair_quiff(m):
    hq = m.part("hair_quiff")
    _dome(hq, 0.79, 0.06, 0.3, 0.74)
    hq.sphere(0.14, at=(0.0, 0.98, -0.12), segments=8, rings=4, paint="key_hair",
              scale=(1.3, 0.7, 1.35), fn=lambda c, n: "key_hair:0" if n.y > 0.5 else None)


def hair_buns(m):
    hb = m.part("hair_buns")
    _dome(hb, 0.79, 0.06, 0.305, 0.8)
    for sx in (-1, 1):
        hb.sphere(0.1, at=(sx * 0.2, 1.0, 0.05), segments=8, rings=4, paint="key_hair",
                  fn=lambda c, n: "key_hair:0" if n.y > 0.6 else None)


# --- role accessories ---------------------------------------------------------

def acc_hachimaki(m):
    hk = m.part("acc_hachimaki")
    hk.ring(0.27, 0.305, 0.84, 0.9, segments=SEG, paint="key_accent", bevel=0.0)
    for side in (-1, 1):
        hk.box((0.05, 0.12, 0.03), at=(side * 0.05, 0.78, 0.3), rot=(10, 0, side * 30),
               paint="key_accent:2", bevel=0.01)


def acc_apron(m):
    ap = m.part("acc_apron")
    ap.box((0.36, 0.36, 0.03), at=(0.0, 0.14, -0.3), rot=(-6, 0, 0), paint="key_accent",
           bottom="key_accent:2", bevel=0.01)
    ap.box((0.42, 0.04, 0.03), at=(0.0, 0.5, -0.305), paint="key_accent:2", bevel=0.0)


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


def _front(y, x, out=0.0):
    """z of the body's front surface at height y and offset x, pushed out by `out`."""
    r = _radius_at(y) + out
    return -math.sqrt(max(0.0, r * r - x * x))


def acc_coat(m):
    """Owner (ART 6: a distinct indigo coat): a flared hem, paper lapels, buttons."""
    co = m.part("acc_coat")
    co.ring(0.3, 0.335, 0.03, 0.15, segments=SEG, paint="key_outfit:2", bevel=0.0)
    for sx in (-1, 1):
        x = sx * 0.07
        co.box((0.07, 0.2, 0.03), at=(x, 0.36, _front(0.45, x, 0.012)), rot=(-8, 0, sx * 22),
               paint="paper", top="paper:0", bevel=0.0)
    for y in (0.3, 0.2):
        co.sphere(0.022, at=(0.0, y, _front(y, 0.0, 0.01)), segments=6, rings=3, paint="tamago")


def acc_vest(m):
    """Server: a dark waistcoat over a light shirt, with a red bow tie."""
    ve = m.part("acc_vest")
    ve.ring(0.3, 0.323, 0.2, 0.53, segments=SEG, paint="nori", top="nori:0", bevel=0.0)
    # The shirt's V at the front, over the vest.
    ve.prism([(-0.1, 0.53), (0.0, 0.33), (0.1, 0.53)], 0.02, at=(0.0, 0.0, _front(0.45, 0.0, 0.02)),
             paint="paper", plane="xy")
    for sx in (-1, 1):
        ve.sphere(0.04, at=(sx * 0.04, 0.53, _front(0.53, 0.0, 0.035)), segments=6, rings=3,
                  paint="roof_red", scale=(1.2, 0.8, 0.6))


def acc_boots(m):
    """Fish handler: yellow rubber boots poking out at the front."""
    bo = m.part("acc_boots")
    for sx in (-1, 1):
        bo.cylinder(0.085, 0.16, at=(sx * 0.13, 0.0, -0.17), segments=8, paint="tamago",
                    top="tamago:2", bevel=0.02)


def acc_backpack(m):
    """Porter: a wooden carrying frame on the back, with shoulder straps."""
    bp = m.part("acc_backpack")
    bp.box((0.36, 0.34, 0.14), at=(0.0, 0.16, 0.33), paint="wood_mid", top="wood_light",
           bevel=0.02)
    bp.box((0.4, 0.04, 0.16), at=(0.0, 0.5, 0.33), paint="wood_dark", bevel=0.01)
    for sx in (-1, 1):
        x = sx * 0.13
        bp.tube([(x, 0.56, 0.2), (x, 0.58, _front(0.55, x, 0.0) + 0.08),
                 (x, 0.4, _front(0.4, x, 0.015)), (x, 0.22, _front(0.22, x, 0.015))], 0.02,
                segments=4, paint="wood_dark")


def acc_bandana(m):
    """Cook: a head scarf with a knot at the back."""
    bd = m.part("acc_bandana")
    bd.sphere(0.305, at=(0, 0.8, 0.05), segments=12, rings=5, paint="key_accent",
              scale=(1.05, 0.7, 1.02), fn=lambda c, n: "key_accent:0" if n.y > 0.85 else None)
    bd.sphere(0.06, at=(0.0, 0.8, 0.35), segments=6, rings=3, paint="key_accent:2")
    for sx in (-1, 1):
        bd.box((0.05, 0.13, 0.03), at=(sx * 0.04, 0.68, 0.36), rot=(15, 0, sx * 25),
               paint="key_accent:2", bevel=0.0)


def acc_glasses(m):
    gl = m.part("acc_glasses")
    for sx in (-1, 1):
        x = sx * 0.105
        z = _front(EYE_Y, x, 0.03)
        gl.ring(0.05, 0.064, -0.008, 0.008, at=(x, EYE_Y, z), rot=(90, 0, 0), segments=8,
                paint="outline", bevel=0.0)
    gl.box((0.08, 0.016, 0.016), at=(0.0, EYE_Y + 0.005, _front(EYE_Y, 0.0, 0.035)), paint="outline",
           bevel=0.0)


def acc_bag(m):
    """A shoulder bag on the right hip, strap across the chest."""
    bg = m.part("acc_bag")
    bg.box((0.09, 0.18, 0.22), at=(0.34, 0.16, 0.0), paint="key_accent", top="key_accent:0",
           bevel=0.02)
    path = []
    for i in range(5):
        t = i / 4.0
        x = -0.24 + 0.52 * t
        y = 0.55 - 0.3 * t
        path.append((x, y, _front(y, x, 0.015)))
    path.append((0.35, 0.3, -0.05))
    bg.tube(path, 0.016, segments=4, paint="key_accent:2")


def acc_beanie(m):
    bn = m.part("acc_beanie")
    bn.sphere(0.31, at=(0, 0.82, 0.04), segments=12, rings=5, paint="key_accent",
              scale=(1.05, 0.8, 1.02))
    bn.ring(0.3, 0.33, 0.76, 0.84, segments=SEG, paint="key_accent:2", bevel=0.0)
    bn.sphere(0.07, at=(0.0, 1.08, 0.04), segments=8, rings=4, paint="paper")


def acc_bucket_hat(m):
    bk = m.part("acc_bucket_hat")
    bk.lathe([(0.0, 0.8), (0.42, 0.8), (0.41, 0.84), (0.29, 0.9), (0.25, 1.05), (0.0, 1.07)],
             segments=SEG, paint="key_accent", fn=lambda c, n: "key_accent:2" if n.y < -0.3 else None,
             smooth=True)


def acc_beret(m):
    br = m.part("acc_beret")
    br.sphere(0.27, at=(0.04, 0.97, 0.04), rot=(0, 0, -12), segments=12, rings=4,
              paint="key_accent", scale=(1.15, 0.4, 1.15))
    br.cylinder(0.02, 0.05, at=(0.04, 1.06, 0.04), segments=5, paint="key_accent:2", bevel=0.0)


def acc_bow(m):
    """A ribbon bow on the side of the head."""
    bw = m.part("acc_bow")
    c = (0.2, 0.95, 0.06)
    for sx in (-1, 1):
        bw.sphere(0.07, at=(c[0] + sx * 0.07, c[1], c[2]), rot=(0, 0, sx * 20), segments=6, rings=3,
                  paint="key_accent", scale=(1.0, 0.7, 0.45))
    bw.sphere(0.03, at=c, segments=6, rings=3, paint="key_accent:2")


def acc_flower(m):
    """A flower hair clip on the left."""
    fl = m.part("acc_flower")
    c = (-0.24, 0.9, -0.08)
    for i in range(5):
        a = 2.0 * math.pi * i / 5.0
        fl.sphere(0.035, at=(c[0], c[1] + math.sin(a) * 0.045, c[2] + math.cos(a) * 0.045),
                  segments=5, rings=3, paint="otoro_pink", scale=(0.6, 1.0, 1.0))
    fl.sphere(0.025, at=(c[0] - 0.01, c[1], c[2]), segments=5, rings=3, paint="tamago")


# --- work tools (parented to hand_r; the grip is at the origin) ---------------

def tool_knife(m):
    kn = m.part("tool_knife")
    kn.box((0.04, 0.04, 0.12), at=(0.0, -0.02, 0.02), paint="wood_dark", bevel=0.008)
    kn.box((0.015, 0.07, 0.2), at=(0.0, -0.035, -0.14), paint="steel", top="steel:0", bevel=0.0,
           taper=(1.0, 0.7))


def tool_net(m):
    nt = m.part("tool_net")
    nt.tube([(0.0, -0.06, 0.12), (0.0, 0.1, -0.52)], 0.02, segments=5, paint="wood_light")
    nt.ring(0.1, 0.125, -0.012, 0.012, at=(0.0, 0.1, -0.64), segments=10, paint="steel", bevel=0.0)
    nt.sphere(0.105, at=(0.0, 0.05, -0.64), segments=8, rings=4, paint="sea_foam:2",
              scale=(1.0, 0.6, 1.0))


def tool_paddle(m):
    pd = m.part("tool_paddle")
    pd.tube([(0.0, 0.1, 0.0), (0.0, -0.34, -0.06)], 0.022, segments=5, paint="wood_light")
    pd.box((0.1, 0.14, 0.03), at=(0.0, -0.46, -0.08), rot=(-8, 0, 0), paint="wood_light",
           top="wood_light:0", bevel=0.012)


def tool_seedling(m):
    sd = m.part("tool_seedling")
    sd.sphere(0.06, at=(0.0, -0.02, -0.04), segments=6, rings=3, paint="soil")
    for sx in (-1, 1):
        sd.sphere(0.05, at=(sx * 0.035, 0.07, -0.04), rot=(0, 0, sx * 35), segments=5, rings=3,
                  paint="rice_young", scale=(0.5, 1.2, 0.35))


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
    "char_hair_ponytail": (hair_ponytail, "character"),
    "char_hair_twintails": (hair_twintails, "character"),
    "char_hair_long": (hair_long, "character"),
    "char_hair_curly": (hair_curly, "character"),
    "char_hair_quiff": (hair_quiff, "character"),
    "char_hair_buns": (hair_buns, "character"),
    "char_acc_coat": (acc_coat, "character"),
    "char_acc_vest": (acc_vest, "character"),
    "char_acc_boots": (acc_boots, "character"),
    "char_acc_backpack": (acc_backpack, "character"),
    "char_acc_bandana": (acc_bandana, "character"),
    "char_acc_glasses": (acc_glasses, "character"),
    "char_acc_bag": (acc_bag, "character"),
    "char_acc_beanie": (acc_beanie, "character"),
    "char_acc_bucket_hat": (acc_bucket_hat, "character"),
    "char_acc_beret": (acc_beret, "character"),
    "char_acc_bow": (acc_bow, "character"),
    "char_acc_flower": (acc_flower, "character"),
    "char_tool_knife": (tool_knife, "character"),
    "char_tool_net": (tool_net, "character"),
    "char_tool_paddle": (tool_paddle, "character"),
    "char_tool_seedling": (tool_seedling, "character"),
}.items()})
