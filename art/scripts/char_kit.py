"""Low-poly rigid-part builders for characters / enemies (Block R style: rigid parts parented at joints).

Every part is its own object whose ORIGIN IS THE JOINT, parented to its parent part, so Godot can animate
by rotating nodes by name (no skinning). Fronts face -Y (Block 0 convention); Godot rotates the model 180.
"""
import math
import bmesh
import bpy
from mathutils import Matrix, Vector

import fractured_common as fc


# ------------------------------------------------------------------ mesh primitives (bmesh, no bpy.ops)
def _bm_to_mesh(bm, name, mats, mat_index=0):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    for p in me.polygons:
        if p.material_index == 0:
            p.material_index = mat_index
    me.update()
    return me


def taper_box(w0, d0, w1, d1, h, z0=0.0, cx=0.0, cy=0.0, bevel=0.0):
    """Box from z0 (size w0 x d0) to z0+h (size w1 x d1). Returns bmesh."""
    bm = bmesh.new()
    vs = []
    for (w, d, z) in ((w0, d0, z0), (w1, d1, z0 + h)):
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            vs.append(bm.verts.new((cx + sx * w / 2, cy + sy * d / 2, z)))
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    for face in f:
        bm.faces.new([vs[i] for i in face])
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def ball(r, segs=10, rings=6, sx=1.0, sy=1.0, sz=1.0, center=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx + center[0], v.co.y * sy + center[1], v.co.z * sz + center[2]))
    return bm


def cyl(r, h, segs=8, z0=0.0, r_top=None, axis="Z", center=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r,
                          radius2=r if r_top is None else r_top, depth=h)
    for v in bm.verts:
        v.co.z += h / 2 + z0
    if axis == "X":
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "Y"))
    elif axis == "Y":
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center))
    return bm


def prism_bm(pts2d, z0, z1):
    """Vertical prism from a 2D polygon (CCW, XY)."""
    bm = bmesh.new()
    lo = [bm.verts.new((x, y, z0)) for x, y in pts2d]
    hi = [bm.verts.new((x, y, z1)) for x, y in pts2d]
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    n = len(pts2d)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def combine(*bms):
    """Merge several (bmesh, mat_index) into one bmesh with material indices."""
    out = bmesh.new()
    for bm, mi in bms:
        me = bpy.data.meshes.new("_tmp")
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.material_index = mi
        out.from_mesh(me)
        bpy.data.meshes.remove(me)
    return out


def transform(bm, rot=(0, 0, 0), loc=(0, 0, 0)):
    m = (Matrix.Translation(loc) @ Matrix.Rotation(math.radians(rot[2]), 4, "Z") @
         Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X"))
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return bm


# ------------------------------------------------------------------ part objects
class Rig:
    """Builds a hierarchy of rigid parts in one collection."""

    def __init__(self, name, coll, mats):
        self.name = name
        self.coll = coll
        self.mats = mats          # list of materials; mesh material indices refer to this list
        self.root = fc.empty(name, (0, 0, 0), coll, size=0.3)
        self.parts = {}

    def part(self, name, bm, parent=None, joint=(0, 0, 0)):
        """bm geometry is authored in WORLD space; the object's origin is placed at `joint` (world)."""
        bmesh.ops.translate(bm, verts=bm.verts, vec=-Vector(joint))
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(m)
        o = bpy.data.objects.new(name, me)
        self.coll.objects.link(o)
        par = self.parts[parent] if parent else self.root
        o.parent = par
        pw = par.matrix_world.translation if parent else Vector((0, 0, 0))
        o.location = Vector(joint) - (self._world(parent) if parent else Vector((0, 0, 0)))
        o["joint"] = True
        self.parts[name] = o
        o["world_joint"] = list(joint)
        return o

    def _world(self, name):
        return Vector(self.parts[name]["world_joint"])

    def socket(self, name, parent, loc):
        e = bpy.data.objects.new(name, None)
        e.empty_display_size = 0.08
        self.coll.objects.link(e)
        e.parent = self.parts[parent]
        e.location = Vector(loc) - self._world(parent)
        return e

    def tris(self):
        t = 0
        for o in self.parts.values():
            t += fc.tri_count(o)
        return t


# ------------------------------------------------------------------ humanoid
def humanoid(rig, h=1.8, build=1.0, cols=None, stoop=0.0, extras=None):
    """Rigid humanoid ~7.5 heads. cols: dict of material indices for skin, suit, suit_dark, accent, boots,
    hair, trim. Returns the rig. Front faces -Y; character's LEFT is +X."""
    c = cols
    s = h / 1.8
    hip_z = 0.95 * s
    sh_z = 1.47 * s
    neck_z = 1.55 * s
    b = build
    # pelvis + torso
    rig.part("Hips", combine((taper_box(0.32 * b, 0.2, 0.34 * b, 0.21, 0.16 * s, hip_z - 0.08 * s, bevel=0.02), c["suit"]),
                              (taper_box(0.36 * b, 0.23, 0.36 * b, 0.23, 0.05 * s, hip_z - 0.02 * s), c["belt"])),
             None, (0, 0, hip_z))
    torso = combine(
        (taper_box(0.32 * b, 0.2, 0.42 * b, 0.24, (sh_z - hip_z) + 0.02, hip_z + 0.06 * s, bevel=0.025), c["suit"]),
    )
    rig.part("Torso", torso, "Hips", (0, 0, hip_z + 0.06 * s))
    rig.parts["Torso"].rotation_euler = (math.radians(-stoop), 0, 0)
    # neck + head
    head_r = 0.115 * s
    head = combine(
        (cyl(0.055 * s, 0.08 * s, 8, z0=neck_z - 0.02), c["skin"]),
        (ball(head_r, 10, 7, 0.9, 1.0, 1.15, (0, 0, neck_z + 0.06 * s + head_r)), c["skin"]),
        (ball(head_r * 1.04, 10, 5, 0.94, 1.04, 0.75, (0, 0.012, neck_z + 0.11 * s + head_r)), c["hair"]),
        # eyes/visor line so the face reads
        (taper_box(0.13 * s, 0.02, 0.13 * s, 0.02, 0.025 * s, neck_z + 0.06 * s + head_r * 1.1, cy=-head_r * 0.95), c["eyes"]),
    )
    rig.part("Head", head, "Torso", (0, 0, neck_z))
    # arms (joint at shoulder; hang down)
    ua, la = 0.30 * s, 0.27 * s
    for side, sx in (("L", 1), ("R", -1)):
        x = sx * (0.21 * b + 0.05)
        upper = combine((taper_box(0.11 * b, 0.11, 0.09 * b, 0.1, -ua, sh_z, cx=x, bevel=0.015), c["suit"]),
                        (taper_box(0.15 * b, 0.15, 0.13 * b, 0.13, 0.08, sh_z - 0.05, cx=x, bevel=0.02), c["trim"]))
        rig.part("ArmU_" + side, upper, "Torso", (x, 0, sh_z))
        lower = combine((taper_box(0.085 * b, 0.09, 0.07 * b, 0.075, -la, sh_z - ua, cx=x, bevel=0.012), c["suit"]),
                        (ball(0.05 * s, 8, 5, 1, 1.1, 1.2, (x, 0, sh_z - ua - la - 0.04 * s)), c["skin"]))
        rig.part("ArmL_" + side, lower, "ArmU_" + side, (x, 0, sh_z - ua))
        rig.socket("SOCKET_Hand_" + side, "ArmL_" + side, (x, -0.02, sh_z - ua - la - 0.05 * s))
    # legs (joint at hip)
    ul, ll = 0.45 * s, 0.44 * s
    for side, sx in (("L", 1), ("R", -1)):
        x = sx * 0.095 * b
        thigh = taper_box(0.15 * b, 0.16, 0.12 * b, 0.13, -ul, hip_z, cx=x, bevel=0.015)
        rig.part("LegU_" + side, combine((thigh, c["suit"])), "Hips", (x, 0, hip_z))
        shin = combine((taper_box(0.11 * b, 0.12, 0.09 * b, 0.1, -ll + 0.08 * s, hip_z - ul, cx=x, bevel=0.012), c["suit"]),
                       (taper_box(0.12 * b, 0.13, 0.12 * b, 0.13, 0.09 * s, hip_z - ul - 0.05 * s, cx=x), c["pads"]),
                       (taper_box(0.12 * b, 0.26 * s, 0.11 * b, 0.2 * s, 0.09 * s, 0.0, cx=x, cy=-0.04 * s, bevel=0.02), c["boots"]))
        rig.part("LegL_" + side, shin, "LegU_" + side, (x, 0, hip_z - ul))
    return rig
