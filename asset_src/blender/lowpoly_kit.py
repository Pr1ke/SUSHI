"""lowpoly_kit: shared helpers for the scripted low-poly models (ART section 10.1).

Every asset script builds models out of primitives, paints faces with palette
swatches and exports a .glb that follows ART section 5:

    import lowpoly_kit as K

    def rock(m):
        p = m.part("rock")
        p.blob(radius=0.4, at=(0, 0.2, 0), seed=3, paint="stone", top="stone:0")

    K.main({"nature_rock_a": (rock, "prop")})

Run it with Blender (tools/build_assets.ps1 does this for every script):
    blender --background --factory-startup --python-exit-code 1 \
        --python asset_src/blender/nature/rocks.py -- --out-dir assets/models [--only nature_rock_a]

Conventions
- All coordinates are **Godot space**: metres, +Y up, the model's front faces -Z.
  The kit converts to Blender space (x, -z, y) internally, and the glTF exporter
  converts back, so what you write here is what Godot shows.
- The pivot is the origin: bottom centre of the footprint.
- Colours come only from the palette atlas (palette_def.py). `paint="wood_mid"`
  uses the base tone; `paint="wood_mid:2"` picks tone 2 (0 light .. 3 deep).
- Materials: every face uses "palette" unless `mat=` says otherwise. Special
  slots: mat_water, mat_glass, mat_emissive, and mat_foliage (palette colours
  plus the wind-sway shader). Godot swaps them for the shared materials by name.
- Animated parts are separate parts (objects) with their own origin, e.g.
  `m.part("wheel", origin=(0.3, 0.5, 0))`, so Godot can spin them in place.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import palette_def as P  # noqa: E402

# Triangle budgets from ART section 5: kind -> (soft minimum, hard maximum).
BUDGETS = {
    "prop": (100, 600),
    "machine": (400, 2000),
    "building": (0, 4000),
    "character": (0, 1500),
    "fish": (0, 400),
    "dish": (0, 300),
}

SPECIAL_MATERIALS = ("mat_water", "mat_glass", "mat_emissive", "mat_foliage")

# Edges sharper than this get bevelled (when a primitive asks for a bevel) and
# split for flat shading on smooth primitives.
SHARP_ANGLE = math.radians(40.0)


# ---------------------------------------------------------------------------
# Coordinate helpers
# ---------------------------------------------------------------------------

def g2b(v):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    return Vector((v[0], -v[2], v[1]))


def b2g(v):
    """Blender (x, y, z) -> Godot (x, z, -y)."""
    return Vector((v[0], v[2], -v[1]))


def rot_matrix(rot):
    """Euler degrees (x, y, z) in Godot space, applied in Godot's YXZ order."""
    rx, ry, rz = (math.radians(a) for a in rot)
    return (Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rx, 3, "X") @ Matrix.Rotation(rz, 3, "Z"))


def _transform(points, at=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    m = rot_matrix(rot)
    s = Vector(scale)
    t = Vector(at)
    return [m @ Vector((p[0] * s[0], p[1] * s[1], p[2] * s[2])) + t for p in points]


# ---------------------------------------------------------------------------
# Painting
# ---------------------------------------------------------------------------

def swatch_uv_blender(ref):
    """Palette ref ('name' or 'name:tone') -> Blender UV (v flipped for glTF)."""
    name, tone = P.parse_ref(ref)
    u, v = P.uv_of(name, tone)
    return (u, 1.0 - v)


class Paint:
    """How to colour a primitive's faces.

    side:   swatch ref for faces that aren't top or bottom (the default colour)
    top:    swatch ref for faces whose normal points up (y > 0.6)
    bottom: swatch ref for faces whose normal points down
    fn:     optional callable(center: Vector, normal: Vector) -> ref or None,
            in Godot space; overrides the rules above when it returns a ref.
    """

    def __init__(self, side, top=None, bottom=None, fn=None):
        self.side = side
        self.top = top
        self.bottom = bottom
        self.fn = fn

    def pick(self, center, normal):
        if self.fn is not None:
            r = self.fn(center, normal)
            if r is not None:
                return r
        if self.top is not None and normal.y > 0.6:
            return self.top
        if self.bottom is not None and normal.y < -0.6:
            return self.bottom
        return self.side


# ---------------------------------------------------------------------------
# Model and Part
# ---------------------------------------------------------------------------

class Part:
    """One exported mesh node. Geometry is given in model space (Godot)."""

    def __init__(self, model, name, origin=(0, 0, 0), parent=None):
        self.model = model
        self.name = name
        self.origin = Vector(origin)
        self.parent = parent
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.verify()
        self.prim_layer = self.bm.faces.layers.int.new("prim")
        self._prim = 0

    # -- core -------------------------------------------------------------
    def add_mesh(self, verts, faces, paint, mat="palette", bevel=0.0, smooth=False,
                 closed=True, bevel_segments=1, smooth_angle=SHARP_ANGLE):
        """Adds raw geometry. verts: Godot-space points; faces: index tuples (CCW
        seen from outside). Returns the list of BMFaces created."""
        if isinstance(paint, str):
            paint = Paint(paint)
        self._prim += 1
        pid = self._prim
        bm = self.bm
        bverts = [bm.verts.new(g2b(v) - g2b(self.origin)) for v in verts]
        new_faces = []
        for f in faces:
            try:
                bf = bm.faces.new([bverts[i] for i in f])
            except ValueError:
                continue  # duplicate face (degenerate input); skip it
            bf[self.prim_layer] = pid
            new_faces.append(bf)
        if closed:
            bmesh.ops.recalc_face_normals(bm, faces=new_faces)
        if bevel > 0.0:
            # An insertion-ordered dict, not a set: set order follows memory
            # addresses, which made the exported bytes differ between runs.
            edges = {}
            for f in new_faces:
                for e in f.edges:
                    if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > SHARP_ANGLE:
                        edges[e] = True
            if edges:
                bmesh.ops.bevel(bm, geom=list(edges), offset=bevel, offset_type="OFFSET",
                                segments=bevel_segments, profile=0.5, affect="EDGES",
                                clamp_overlap=True)
        prim_faces = [f for f in bm.faces if f[self.prim_layer] == pid]
        mat_index = self.model.material_index(mat)
        for f in prim_faces:
            f.normal_update()
            n = b2g(f.normal)
            c = b2g(f.calc_center_median()) + self.origin
            ref = paint.pick(c, n)
            uv = swatch_uv_blender(ref)
            f.material_index = mat_index
            for loop in f.loops:
                loop[self.uv].uv = uv
            f.smooth = smooth
        if smooth:
            for f in prim_faces:
                for e in f.edges:
                    if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > smooth_angle:
                        e.smooth = False
        return prim_faces

    # -- primitives ---------------------------------------------------------
    def box(self, size, at=(0, 0, 0), rot=(0, 0, 0), paint="stone", top=None, bottom=None,
            bevel=0.04, mat="palette", fn=None, taper=(1.0, 1.0)):
        """Beveled box. `at` is the bottom centre. `taper` scales the top face (x, z)."""
        sx, sy, sz = size[0] * 0.5, size[1], size[2] * 0.5
        tx, tz = taper
        pts = [(-sx, 0, -sz), (sx, 0, -sz), (sx, 0, sz), (-sx, 0, sz),
               (-sx * tx, sy, -sz * tz), (sx * tx, sy, -sz * tz), (sx * tx, sy, sz * tz), (-sx * tx, sy, sz * tz)]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
        verts = _transform(pts, at, rot)
        return self.add_mesh(verts, faces, Paint(paint, top, bottom, fn), mat, bevel)

    def cylinder(self, radius, height, at=(0, 0, 0), rot=(0, 0, 0), segments=16, paint="steel",
                 top=None, bottom=None, bevel=0.03, mat="palette", radius_top=None, fn=None,
                 smooth=True, caps=True):
        """Rounded cylinder (bevelled caps, smooth sides). `at` = bottom centre."""
        rt = radius if radius_top is None else radius_top
        return self.lathe([(radius, 0.0), (rt, height)], at=at, rot=rot, segments=segments,
                          paint=paint, top=top, bottom=bottom, bevel=bevel, mat=mat, fn=fn,
                          smooth=smooth, caps=caps)

    def ring(self, r_in, r_out, y0, y1, at=(0, 0, 0), rot=(0, 0, 0), segments=24, paint="steel",
             top=None, bottom=None, bevel=0.025, mat="palette", fn=None):
        """A flat-sided ring (washer / rim band) from y0 to y1, radii r_in..r_out."""
        prof = [(r_in, y0), (r_out, y0), (r_out, y1), (r_in, y1)]
        return self.lathe(prof, at=at, rot=rot, segments=segments, paint=paint, top=top,
                          bottom=bottom, bevel=bevel, mat=mat, fn=fn, caps=False, closed=True,
                          smooth=True)

    def lathe(self, profile, at=(0, 0, 0), rot=(0, 0, 0), segments=16, paint="steel", top=None,
              bottom=None, bevel=0.0, mat="palette", smooth=True, caps=True, fn=None,
              scale=(1, 1, 1), smooth_angle=SHARP_ANGLE, phase=0.0, closed=False):
        """Revolves a profile [(radius, y), ...] (bottom to top) around +Y.
        A radius of 0 at either end closes it with a pole; otherwise `caps` adds
        flat n-gon caps. `closed` joins the last profile point back to the first
        (for rings and tori; no caps)."""
        pts = []
        faces = []
        rings = []
        for (r, y) in profile:
            if r <= 1e-6:
                rings.append([len(pts)])
                pts.append((0.0, y, 0.0))
                continue
            ring = []
            for i in range(segments):
                a = 2.0 * math.pi * (i / segments) + phase
                ring.append(len(pts))
                pts.append((math.cos(a) * r, y, math.sin(a) * r))
            rings.append(ring)
        pairs = [(k, k + 1) for k in range(len(rings) - 1)]
        if closed:
            pairs.append((len(rings) - 1, 0))
            caps = False
        for ka, kb in pairs:
            a, b = rings[ka], rings[kb]
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                for i in range(segments):
                    faces.append((a[0], b[(i + 1) % segments], b[i]))
            elif len(b) == 1:
                for i in range(segments):
                    faces.append((a[i], a[(i + 1) % segments], b[0]))
            else:
                for i in range(segments):
                    j = (i + 1) % segments
                    faces.append((a[i], a[j], b[j], b[i]))
        if caps:
            if len(rings[0]) > 1:
                faces.append(tuple(rings[0]))
            if len(rings[-1]) > 1:
                faces.append(tuple(reversed(rings[-1])))
        verts = _transform(pts, at, rot, scale)
        return self.add_mesh(verts, faces, Paint(paint, top, bottom, fn), mat, bevel, smooth,
                             smooth_angle=smooth_angle)

    def sphere(self, radius, at=(0, 0, 0), rot=(0, 0, 0), segments=12, rings=6, paint="stone",
               top=None, bottom=None, mat="palette", smooth=True, scale=(1, 1, 1), fn=None):
        """Low-poly UV sphere centred on `at`."""
        prof = []
        for k in range(rings + 1):
            t = math.pi * k / rings
            prof.append((math.sin(t) * radius, -math.cos(t) * radius))
        return self.lathe(prof, at=at, rot=rot, segments=segments, paint=paint, top=top,
                          bottom=bottom, mat=mat, smooth=smooth, scale=scale, fn=fn,
                          smooth_angle=math.radians(70))

    def capsule(self, radius, height, at=(0, 0, 0), rot=(0, 0, 0), segments=12, cap_rings=3,
                paint="stone", mat="palette", fn=None, scale=(1, 1, 1), bottom_radius=None):
        """Capsule standing on `at` (bottom), total height `height`."""
        rb = radius if bottom_radius is None else bottom_radius
        prof = []
        for k in range(cap_rings + 1):
            t = (math.pi * 0.5) * k / cap_rings
            prof.append((math.sin(t) * rb, rb - math.cos(t) * rb))
        for k in range(cap_rings + 1):
            t = (math.pi * 0.5) * k / cap_rings
            prof.append((math.cos(t) * radius, height - radius + math.sin(t) * radius))
        prof[0] = (0.0, 0.0)
        prof[-1] = (0.0, height)
        return self.lathe(prof, at=at, rot=rot, segments=segments, paint=paint, mat=mat,
                          smooth=True, fn=fn, scale=scale, smooth_angle=math.radians(70))

    def prism(self, outline, depth, at=(0, 0, 0), rot=(0, 0, 0), plane="xy", paint="wood_mid",
              top=None, bottom=None, bevel=0.0, mat="palette", fn=None, centered=True):
        """Extrudes a 2D polygon (CCW). plane 'xy': outline in x/y, extruded along z
        (centred on `at` when centered). plane 'xz': a floor plan extruded up along y
        from `at`."""
        n = len(outline)
        pts = []
        if plane == "xy":
            z0 = -depth * 0.5 if centered else 0.0
            for (x, y) in outline:
                pts.append((x, y, z0 + depth))
            for (x, y) in outline:
                pts.append((x, y, z0))
            front = tuple(range(n))
            back = tuple(reversed(range(n, 2 * n)))
        elif plane == "xz":
            for (x, z) in outline:
                pts.append((x, 0.0, z))
            for (x, z) in outline:
                pts.append((x, depth, z))
            front = tuple(reversed(range(n)))
            back = tuple(range(n, 2 * n))
        else:
            raise ValueError("plane must be 'xy' or 'xz'")
        faces = [front, back]
        for i in range(n):
            j = (i + 1) % n
            faces.append((i, n + i, n + j, j) if plane == "xy" else (i, j, n + j, n + i))
        verts = _transform(pts, at, rot)
        return self.add_mesh(verts, faces, Paint(paint, top, bottom, fn), mat, bevel)

    def plane(self, size, at=(0, 0, 0), rot=(0, 0, 0), paint="paddy_water", mat="palette",
              subdiv=1):
        """Flat upward-facing rectangle (size x, z), centred on `at`. Not closed."""
        sx, sz = size
        pts = []
        faces = []
        n = subdiv + 1
        for j in range(n):
            for i in range(n):
                pts.append((-sx * 0.5 + sx * i / subdiv, 0.0, -sz * 0.5 + sz * j / subdiv))
        for j in range(subdiv):
            for i in range(subdiv):
                a = j * n + i
                faces.append((a, a + n, a + n + 1, a + 1))
        verts = _transform(pts, at, rot)
        return self.add_mesh(verts, faces, Paint(paint), mat, 0.0, False, closed=False)

    def disc(self, radius, at=(0, 0, 0), rot=(0, 0, 0), segments=16, paint="paddy_water",
             mat="palette"):
        """Flat upward-facing n-gon disc centred on `at`. Not closed."""
        pts = [(math.cos(2 * math.pi * i / segments) * radius, 0.0,
                math.sin(2 * math.pi * i / segments) * radius) for i in range(segments)]
        faces = [tuple(reversed(range(segments)))]
        verts = _transform(pts, at, rot)
        return self.add_mesh(verts, faces, Paint(paint), mat, 0.0, False, closed=False)

    def tube(self, path, radius, segments=10, paint="steel", mat="palette", caps=True,
             smooth=True, fn=None, radii=None):
        """Extrudes a circle along a polyline (Godot-space points). `radii` may give a
        radius per path point. Uses parallel-transport frames, so bends don't twist."""
        path = [Vector(p) for p in path]
        rs = radii if radii is not None else [radius] * len(path)
        pts = []
        faces = []
        prev_n = None
        for k, p in enumerate(path):
            if k == 0:
                t = (path[1] - path[0]).normalized()
            elif k == len(path) - 1:
                t = (path[-1] - path[-2]).normalized()
            else:
                t = ((path[k] - path[k - 1]).normalized() + (path[k + 1] - path[k]).normalized()).normalized()
            if prev_n is None:
                ref = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
                nrm = t.cross(ref).normalized()
            else:
                nrm = (prev_n - t * prev_n.dot(t)).normalized()
            prev_n = nrm
            bin_ = t.cross(nrm).normalized()
            # Mitre: widen the ring at bends so the tube keeps its thickness.
            scale = 1.0
            if 0 < k < len(path) - 1:
                d = (path[k] - path[k - 1]).normalized().dot(t)
                scale = 1.0 / max(d, 0.5)
            for i in range(segments):
                a = 2.0 * math.pi * i / segments
                off = (nrm * math.cos(a) + bin_ * math.sin(a)) * rs[k]
                # only stretch along the bend direction
                if scale != 1.0:
                    bend = ((path[k + 1] - path[k]).normalized() - (path[k] - path[k - 1]).normalized())
                    if bend.length > 1e-6:
                        bend.normalize()
                        off = off + bend * off.dot(bend) * (scale - 1.0)
                pts.append(p + off)
        for k in range(len(path) - 1):
            for i in range(segments):
                j = (i + 1) % segments
                a0, a1 = k * segments + i, k * segments + j
                b0, b1 = (k + 1) * segments + i, (k + 1) * segments + j
                faces.append((a0, b0, b1, a1))
        if caps:
            faces.append(tuple(range(segments)))
            last = (len(path) - 1) * segments
            faces.append(tuple(reversed(range(last, last + segments))))
        return self.add_mesh(pts, faces, Paint(paint, fn=fn), mat, 0.0, smooth)

    def blob(self, radius, at=(0, 0, 0), seed=1, jitter=0.18, segments=8, rings=5,
             scale=(1, 1, 1), paint="stone", top=None, bottom=None, smooth=False, mat="palette",
             flat_bottom=True, fn=None, rot=(0, 0, 0)):
        """Deterministically jittered low-poly sphere: rocks, bush clumps, canopies."""
        rng = random.Random(seed)
        prof = []
        for k in range(rings + 1):
            t = math.pi * k / rings
            prof.append((math.sin(t) * radius, -math.cos(t) * radius))
        pts = []
        rings_idx = []
        for (r, y) in prof:
            if r <= 1e-6:
                rings_idx.append([len(pts)])
                pts.append([0.0, y, 0.0])
                continue
            ring = []
            for i in range(segments):
                a = 2.0 * math.pi * i / segments + (0.5 * (len(rings_idx) % 2)) * (2 * math.pi / segments)
                ring.append(len(pts))
                pts.append([math.cos(a) * r, y, math.sin(a) * r])
            rings_idx.append(ring)
        for p in pts:
            f = 1.0 + rng.uniform(-jitter, jitter)
            p[0] *= f
            p[1] *= 1.0 + rng.uniform(-jitter, jitter) * 0.6
            p[2] *= f
            if flat_bottom and p[1] < -radius * 0.45:
                p[1] = -radius * 0.45
        faces = []
        for k in range(len(rings_idx) - 1):
            a, b = rings_idx[k], rings_idx[k + 1]
            if len(a) == 1:
                for i in range(segments):
                    faces.append((a[0], b[(i + 1) % segments], b[i]))
            elif len(b) == 1:
                for i in range(segments):
                    faces.append((a[i], a[(i + 1) % segments], b[0]))
            else:
                for i in range(segments):
                    j = (i + 1) % segments
                    faces.append((a[i], a[j], b[j], b[i]))
        verts = _transform([tuple(p) for p in pts], at, rot, scale)
        return self.add_mesh(verts, faces, Paint(paint, top, bottom, fn), mat, 0.0, smooth,
                             smooth_angle=math.radians(75))

    # -- utilities ----------------------------------------------------------
    def triangles(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


class Model:
    """A model = a set of parts exported to one .glb (`<category>_<name>.glb`)."""

    def __init__(self, name, kind):
        if kind not in BUDGETS:
            raise ValueError("unknown budget kind '%s'" % kind)
        self.name = name
        self.kind = kind
        self.parts = []
        self.materials = []
        # Optional whole-model scale (Godot axes), applied at export to every
        # part and origin. Lets a family (a bean and its hats) share proportions.
        self.scale = (1.0, 1.0, 1.0)

    def part(self, name, origin=(0, 0, 0), parent=None):
        p = Part(self, name, origin, parent)
        self.parts.append(p)
        return p

    def material_index(self, mat):
        if mat != "palette" and mat not in SPECIAL_MATERIALS:
            raise ValueError("unknown material slot '%s'" % mat)
        if mat not in self.materials:
            self.materials.append(mat)
        return self.materials.index(mat)

    def triangles(self):
        return sum(p.triangles() for p in self.parts)

    def export(self, out_dir):
        reset_scene()
        mats = []
        for name in self.materials:
            m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
            m.diffuse_color = (1.0, 1.0, 1.0, 1.0)
            mats.append(m)
        objects = {}
        sx, sy, sz = self.scale
        if (sx, sy, sz) != (1.0, 1.0, 1.0):
            for p in self.parts:
                bmesh.ops.scale(p.bm, vec=Vector((sx, sz, sy)), verts=list(p.bm.verts))
                p.origin = Vector((p.origin.x * sx, p.origin.y * sy, p.origin.z * sz))
        for p in self.parts:
            mesh = bpy.data.meshes.new(p.name)
            p.bm.to_mesh(mesh)
            for m in mats:
                mesh.materials.append(m)
            obj = bpy.data.objects.new(p.name, mesh)
            bpy.context.scene.collection.objects.link(obj)
            objects[p.name] = (obj, p)
        for name, (obj, p) in objects.items():
            if p.parent is not None:
                parent_obj, parent_part = objects[p.parent]
                obj.parent = parent_obj
                obj.location = g2b(p.origin - parent_part.origin)
            else:
                obj.location = g2b(p.origin)
        os.makedirs(out_dir, exist_ok=True)
        path = os.path.join(out_dir, self.name + ".glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=False, export_yup=True,
            export_apply=False, export_materials="EXPORT", export_image_format="NONE",
            export_texcoords=True, export_normals=True, export_animations=False,
            export_cameras=False, export_lights=False, export_extras=False,
            export_vertex_color="NONE", export_tangents=False)
        return path


def reset_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)


def _args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_dir = "assets/models"
    only = ""
    if "--out-dir" in argv:
        out_dir = argv[argv.index("--out-dir") + 1]
    if "--only" in argv:
        only = argv[argv.index("--only") + 1]
    return out_dir, only


def main(builders):
    """builders: {asset_name: (build_fn(model), budget_kind)}. Builds and exports
    each asset, prints triangle counts against the ART section 5 budgets, and
    raises (non-zero Blender exit with --python-exit-code) if any is over budget."""
    out_dir, only = _args()
    script = os.path.basename(sys.argv[sys.argv.index("--python") + 1]) if "--python" in sys.argv else "?"
    over = []
    built = 0
    for name, (fn, kind) in builders.items():
        if only and only not in name and only not in script:
            continue
        m = Model(name, kind)
        fn(m)
        tris = m.triangles()
        lo, hi = BUDGETS[kind]
        status = "OK"
        if tris > hi:
            status = "OVER BUDGET"
            over.append(name)
        elif tris < lo:
            status = "ok (under the usual range)"
        path = m.export(out_dir)
        built += 1
        parts = ", ".join("%s=%d" % (p.name, p.triangles()) for p in m.parts)
        print("[asset] %-28s %5d tris  budget %s %d-%d  %s  -> %s" % (name, tris, kind, lo, hi, status, path))
        print("[asset]     parts: %s" % parts)
    if over:
        raise RuntimeError("over triangle budget: " + ", ".join(over))
    if only and built == 0:
        print("[asset] nothing matched --only %s in %s" % (only, script))
