"""C1-C3 characters, E1-E3 enemies, A1 stabilizer, A2 linked structures, A3 baton.

    blender -b --factory-startup -P art/scripts/build_characters.py

Rigid parts parented at joints (see char_kit.py). Each asset -> export/Fractured_<ID>.glb and a turnaround
render in art/renders/. Source: art/source/Fractured_Characters.blend
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(__file__))
import bpy
import bmesh
from mathutils import Vector

import fractured_common as fc
import char_kit as ck
from char_kit import taper_box, ball, cyl, combine, transform, prism_bm

fc.reset_scene()
S = fc.append_shared_materials()
EXTRA = {
    "M_Skin_A": fc.make_material("M_Skin_A", "#C68B66", roughness=0.7),
    "M_Skin_B": fc.make_material("M_Skin_B", "#E2B59A", roughness=0.7),
    "M_Skin_C": fc.make_material("M_Skin_C", "#8D5A3F", roughness=0.7),
    "M_Hair_Dark": fc.make_material("M_Hair_Dark", "#2A2320", roughness=0.8),
    "M_Hair_Gray": fc.make_material("M_Hair_Gray", "#A8A8A4", roughness=0.8),
    "M_Hair_Brown": fc.make_material("M_Hair_Brown", "#5A3A26", roughness=0.8),
    "M_LabCoat": fc.make_material("M_LabCoat", "#D9DCDF", roughness=0.7),
    "M_Tan": fc.make_material("M_Tan", "#A98B64", roughness=0.85),
    "M_Eyes": fc.make_material("M_Eyes", "#15181B", roughness=0.4),
    "M_EyeAmber": fc.make_material("M_EyeAmber", "#FFB04A", roughness=0.4, emission=4.0),
}
M = dict(S)
M.update(EXTRA)
MAT_ORDER = list(M.keys())
MATS = [M[k] for k in MAT_ORDER]


def mi(name):
    return MAT_ORDER.index(name)


ASSETS = []   # (id, rig)


def new_rig(asset_id):
    coll = fc.collection(asset_id)
    rig = ck.Rig(asset_id, coll, MATS)
    ASSETS.append((asset_id, rig, coll))
    return rig


# ================================================================== C1 player
def build_player():
    r = new_rig("C1_Player")
    cols = dict(skin=mi("M_Skin_A"), suit=mi("M_Charcoal"), belt=mi("M_Bark"), trim=mi("M_NovaSilver"),
                hair=mi("M_Hair_Dark"), eyes=mi("M_Eyes"), pads=mi("M_Cloth"), boots=mi("M_Cloth"))
    ck.humanoid(r, 1.8, 1.0, cols)
    # cyan spine strip (reads from behind) + chest detail
    r.parts["Torso"].data  # noqa
    strip = combine((taper_box(0.04, 0.02, 0.04, 0.02, 0.42, 1.04, cy=0.125), mi("M_CyanEmissive")),
                    (taper_box(0.3, 0.03, 0.34, 0.03, 0.05, 1.3, cy=-0.122), mi("M_NovaSilver")))
    _add_to(r, "Torso", strip)
    # wrist device on LEFT forearm (+X)
    x = 0.26
    dev = combine((taper_box(0.1, 0.11, 0.1, 0.11, 0.07, 1.0, cx=x, bevel=0.01), mi("M_NovaSilver")),
                  (taper_box(0.06, 0.02, 0.06, 0.02, 0.045, 1.012, cx=x, cy=-0.06), mi("M_CyanEmissive")))
    _add_to(r, "ArmL_L", dev)
    # utility belt pouches
    _add_to(r, "Hips", combine((taper_box(0.08, 0.06, 0.08, 0.06, 0.08, 0.9, cx=0.16, cy=-0.08), mi("M_Bark")),
                               (taper_box(0.08, 0.06, 0.08, 0.06, 0.08, 0.9, cx=-0.16, cy=-0.08), mi("M_Bark"))))
    # A3 telescoping baton (extended) in the right hand
    xb = -0.26
    hz = 1.8 * (1.47 - 0.30 - 0.27 - 0.06) / 1.8 + 0.0
    baton = combine((cyl(0.022, 0.18, 8, z0=0), mi("M_Charcoal")),
                    (cyl(0.018, 0.3, 8, z0=0.18), mi("M_NovaSilver")),
                    (cyl(0.014, 0.27, 8, z0=0.48), mi("M_NovaSilver")),
                    (cyl(0.016, 0.03, 8, z0=0.3), mi("M_CyanEmissive")),
                    (cyl(0.016, 0.03, 8, z0=0.62), mi("M_CyanEmissive")))
    # held pointing forward-down: rotate so the baton extends toward -Y
    transform(baton, rot=(-80, 0, 0), loc=(xb, -0.02, hz))
    r.part("Baton", baton, "ArmL_R", (xb, -0.02, hz))
    # A4 Rift Blaster: compact sidearm held in the right hand, barrel along the forearm (so it points forward
    # when the arm is raised to aim). Godot shows either the baton or the blaster.
    hb = hz + 0.04
    blaster = combine(
        (taper_box(0.075, 0.12, 0.075, 0.12, 0.2, hb - 0.2, cx=xb, cy=-0.035, bevel=0.012), mi("M_Charcoal")),     # body
        (taper_box(0.05, 0.05, 0.05, 0.05, 0.16, hb - 0.36, cx=xb, cy=-0.05), mi("M_NovaSilver")),                 # barrel
        (taper_box(0.062, 0.062, 0.062, 0.062, 0.025, hb - 0.375, cx=xb, cy=-0.05), mi("M_CyanEmissive")),        # muzzle ring
        (taper_box(0.08, 0.02, 0.08, 0.02, 0.15, hb - 0.18, cx=xb, cy=-0.1), mi("M_CyanEmissive")),               # top cell
        (taper_box(0.06, 0.13, 0.05, 0.11, 0.06, hb - 0.05, cx=xb, cy=0.07), mi("M_Charcoal")),                    # grip
        (taper_box(0.08, 0.02, 0.08, 0.02, 0.1, hb - 0.12, cx=xb, cy=0.03), mi("M_AmberWarning")))                 # heat strip
    r.part("Blaster", blaster, "ArmL_R", (xb, -0.02, hz))
    return r


def _add_to(rig, part, bm):
    """Merge extra world-space geometry into an existing part."""
    o = rig.parts[part]
    j = Vector(o["world_joint"])
    bmesh.ops.translate(bm, verts=bm.verts, vec=-j)
    tmp = bpy.data.meshes.new("_add")
    bm.to_mesh(tmp)
    bm.free()
    b2 = bmesh.new()
    b2.from_mesh(o.data)
    b2.from_mesh(tmp)
    b2.to_mesh(o.data)
    b2.free()
    bpy.data.meshes.remove(tmp)


# ================================================================== C2 Dr. Voss
def build_voss():
    r = new_rig("C2_Voss")
    cols = dict(skin=mi("M_Skin_B"), suit=mi("M_LabCoat"), belt=mi("M_LabCoat"), trim=mi("M_LabCoat"),
                hair=mi("M_Hair_Gray"), eyes=mi("M_Eyes"), pads=mi("M_Charcoal"), boots=mi("M_Charcoal"))
    s = 1.78 / 1.8
    ck.humanoid(r, 1.78, 0.97, cols, stoop=8)
    # trousers: recolour legs dark
    for p in ("LegU_L", "LegU_R"):
        for poly in r.parts[p].data.polygons:
            poly.material_index = mi("M_Charcoal")
    # coat skirt to mid thigh (split at back) on the hips
    hip = 0.95 * s
    skirt = combine((taper_box(0.38, 0.12, 0.36, 0.1, -0.36, hip + 0.02, cy=-0.07, bevel=0.01), mi("M_LabCoat")),
                    (taper_box(0.16, 0.1, 0.15, 0.09, -0.34, hip + 0.02, cx=0.11, cy=0.07), mi("M_LabCoat")),
                    (taper_box(0.16, 0.1, 0.15, 0.09, -0.34, hip + 0.02, cx=-0.11, cy=0.07), mi("M_LabCoat")))
    _add_to(r, "Hips", skirt)
    # beard + badge
    hz = 1.55 * s
    _add_to(r, "Head", combine((ball(0.085, 8, 5, 1.0, 0.7, 0.8, (0, -0.06, hz + 0.1)), mi("M_Hair_Gray"))))
    _add_to(r, "Torso", combine((taper_box(0.06, 0.02, 0.06, 0.02, 0.08, 1.25, cx=0.1, cy=-0.125), mi("M_CyanEmissive"))))
    # diagnostic tablet in left hand
    x = 0.255
    tab = combine((taper_box(0.2, 0.015, 0.2, 0.015, 0.28, 0.0), mi("M_Charcoal")),
                  (taper_box(0.17, 0.01, 0.17, 0.01, 0.23, 0.025, cy=-0.01), mi("M_CyanEmissive")))
    transform(tab, rot=(-60, 0, 0), loc=(x, -0.1, 0.78))
    r.part("Tablet", tab, "ArmL_L", (x, -0.1, 0.78))
    return r


# ================================================================== C3 Mira
def build_mira():
    r = new_rig("C3_Mira")
    cols = dict(skin=mi("M_Skin_C"), suit=mi("M_Moss"), belt=mi("M_Bark"), trim=mi("M_Moss"),
                hair=mi("M_Hair_Brown"), eyes=mi("M_Eyes"), pads=mi("M_Tan"), boots=mi("M_Bark"))
    s = 1.68 / 1.8
    ck.humanoid(r, 1.68, 0.92, cols)
    for p in ("LegU_L", "LegU_R", "LegL_L", "LegL_R"):
        for poly in r.parts[p].data.polygons:
            if poly.material_index == mi("M_Moss"):
                poly.material_index = mi("M_Tan")
    # patch on one knee (contrasting), rolled sleeve (right forearm shows skin)
    hip = 0.95 * s
    _add_to(r, "LegL_L", combine((taper_box(0.1, 0.02, 0.1, 0.02, 0.1, hip - 0.45 * s - 0.08, cx=0.085, cy=-0.065), mi("M_VeyraConcrete"))))
    for poly in r.parts["ArmL_R"].data.polygons:
        if poly.material_index == mi("M_Moss"):
            poly.material_index = mi("M_Skin_C")
    # tied-back hair bun
    hz = 1.55 * s
    _add_to(r, "Head", combine((ball(0.06, 8, 5, 1, 1, 1, (0, 0.13, hz + 0.17)), mi("M_Hair_Brown"))))
    # cross-body satchel with its own part
    # strap across the chest/back, bag on the right hip; built around the torso centre then tilted
    sat = combine((taper_box(0.05, 0.27, 0.05, 0.27, 0.6, -0.3, cy=0.0), mi("M_Bark")),
                  (taper_box(0.24, 0.1, 0.24, 0.1, 0.2, -0.36, cx=-0.05, cy=0.0, bevel=0.02), mi("M_Bark")))
    transform(sat, rot=(0, 35, 0), loc=(0.0, 0, 1.05))
    r.part("Satchel", sat, "Torso", (0, 0, 1.0))
    return r


# ================================================================== E1 security drone
def build_drone():
    r = new_rig("E1_Drone")
    z = 0.0
    tri = []
    for i in range(3):
        a = math.radians(90 + i * 120)
        tri.append((math.cos(a) * 0.48, -math.sin(a) * 0.48))
    # body: silver top, charcoal underside, cyan rim
    top = prism_bm(list(reversed(tri)) if False else tri, 0.05, 0.22)
    under = prism_bm(tri, -0.06, 0.05)
    for v in under.verts:
        v.co.x *= 0.9
        v.co.y *= 0.9
    rim = prism_bm([(x * 1.04, y * 1.04) for x, y in tri], 0.03, 0.07)
    body = combine((top, mi("M_NovaSilver")), (under, mi("M_Charcoal")), (rim, mi("M_CyanEmissive")))
    r.part("Body", body, None, (0, 0, 0))
    for i, (x, y) in enumerate(tri):
        th = combine((ball(0.17, 10, 6, 1, 1, 0.75, (x, y, 0.05)), mi("M_Charcoal")),
                     (cyl(0.1, 0.05, 10, z0=-0.1, center=(x, y, 0)), mi("M_CyanEmissive")))
        r.part("Thruster_%d" % (i + 1), th, "Body", (x, y, 0.05))
    # optic on the front face (front = -Y): put it at the -Y vertex side
    optic = combine((ball(0.09, 10, 6, 1, 0.7, 1, (0, -0.2, 0.15)), mi("M_CyanEmissive")))
    r.part("Optic", optic, "Body", (0, -0.2, 0.15))
    emit = combine((cyl(0.06, 0.12, 8, z0=-0.2), mi("M_Charcoal")), (ball(0.05, 8, 5, 1, 1, 1, (0, 0, -0.2)), mi("M_AmberWarning")))
    r.part("Emitter", emit, "Body", (0, 0, -0.06))
    return r


# ================================================================== E2 Veyra creature
def build_creature():
    r = new_rig("E2_Creature")
    sh = 1.2
    # spine: chest (heavier) and hips; body runs along Y, head toward -Y
    chest = combine((taper_box(0.62, 0.8, 0.7, 0.7, 0.62, 0.55, cy=-0.35, bevel=0.06), mi("M_Bark")))
    r.part("Chest", chest, None, (0, -0.2, 0.8))
    hips = combine((taper_box(0.5, 0.7, 0.46, 0.6, 0.5, 0.6, cy=0.4, bevel=0.05), mi("M_Bark")))
    r.part("Hips", hips, "Chest", (0, 0.1, 0.85))
    # bark plates on shoulders/spine + moss planes
    for i, (y, z, w) in enumerate([(-0.6, 1.2, 0.7), (-0.3, 1.23, 0.72), (0.0, 1.2, 0.66), (0.3, 1.14, 0.58), (0.55, 1.1, 0.5), (0.8, 1.05, 0.42)]):
        plate = taper_box(w, 0.32, w * 0.7, 0.26, 0.09, z - 0.05, cy=y, bevel=0.02)
        transform(plate, rot=(-12, 0, 0), loc=(0, 0, 0))
        _add_to(r, "Chest" if y < 0.1 else "Hips", combine((plate, mi("M_Bark"))))
        moss = taper_box(w * 0.6, 0.22, w * 0.5, 0.18, 0.02, z + 0.035, cy=y)
        _add_to(r, "Chest" if y < 0.1 else "Hips", combine((moss, mi("M_Moss"))))
    # neck, head, jaw
    neck = combine((taper_box(0.36, 0.4, 0.3, 0.34, 0.3, 0.95, cy=-0.75, bevel=0.03), mi("M_Bark")))
    r.part("Neck", neck, "Chest", (0, -0.7, 1.0))
    head = combine((taper_box(0.42, 0.5, 0.34, 0.42, 0.3, 0.95, cy=-1.05, bevel=0.04), mi("M_Bark")),
                   (ball(0.04, 6, 4, 1, 1, 1, (0.14, -1.27, 1.16)), mi("M_EyeAmber")),
                   (ball(0.04, 6, 4, 1, 1, 1, (-0.14, -1.27, 1.16)), mi("M_EyeAmber")),
                   (taper_box(0.36, 0.3, 0.3, 0.26, 0.1, 1.2, cy=-1.0), mi("M_Moss")))
    r.part("Head", head, "Neck", (0, -0.85, 1.05))
    jaw = combine((taper_box(0.36, 0.48, 0.32, 0.44, 0.12, 0.82, cy=-1.1, bevel=0.03), mi("M_Charcoal")),
                  (taper_box(0.3, 0.04, 0.3, 0.04, 0.06, 0.94, cy=-1.3), mi("M_NovaSilver")))
    r.part("Jaw", jaw, "Head", (0, -0.9, 0.95))
    # legs: front heavier
    for side, sx in (("L", 1), ("R", -1)):
        for end, y, w, parent in (("F", -0.45, 0.2, "Chest"), ("B", 0.55, 0.17, "Hips")):
            x = sx * 0.26
            up = combine((taper_box(w, w * 1.1, w * 0.85, w, -0.45, 0.85, cx=x, cy=y, bevel=0.03), mi("M_Bark")))
            r.part("Leg%s_%s" % (end, side), up, parent, (x, y, 0.85))
            lo = combine((taper_box(w * 0.8, w * 0.9, w * 0.7, w * 0.8, -0.32, 0.4, cx=x, cy=y, bevel=0.02), mi("M_Bark")),
                         (taper_box(w * 1.1, w * 1.4, w * 1.0, w * 1.2, 0.08, 0.0, cx=x, cy=y - 0.04), mi("M_Charcoal")))
            r.part("Paw%s_%s" % (end, side), lo, "Leg%s_%s" % (end, side), (x, y, 0.4))
    # tail
    prev = "Hips"
    for i in range(3):
        y0 = 0.95 + i * 0.28
        seg = combine((taper_box(0.16 - i * 0.04, 0.3, 0.12 - i * 0.03, 0.28, 0.14 - i * 0.03, 0.9 - i * 0.08, cy=y0 + 0.14), mi("M_Bark")))
        r.part("Tail_%d" % (i + 1), seg, prev, (0, y0, 0.95 - i * 0.08))
        prev = "Tail_%d" % (i + 1)
    return r


# ================================================================== E3 reactor guardian (4 m)
def build_guardian():
    r = new_rig("E3_Guardian")
    hip = 1.9
    r.part("Pelvis", combine((taper_box(0.9, 0.6, 1.0, 0.65, 0.4, hip - 0.15, bevel=0.06), mi("M_Charcoal"))), None, (0, 0, hip))
    torso = combine((taper_box(1.1, 0.75, 1.5, 0.95, 1.2, hip + 0.25, bevel=0.08), mi("M_Charcoal")),
                    (taper_box(1.2, 0.05, 1.5, 0.05, 0.12, hip + 1.3, cy=-0.48), mi("M_NovaSilver")))
    r.part("Torso", torso, "Pelvis", (0, 0, hip + 0.25))
    core = combine((ball(0.24, 12, 8, 1, 0.6, 1, (0, -0.5, hip + 0.85)), mi("M_CyanEmissive")),
                   (cyl(0.32, 0.08, 12, axis="Y", center=(0, -0.47, hip + 0.85)), mi("M_NovaSilver")))
    r.part("Core", core, "Torso", (0, -0.5, hip + 0.85))
    head = combine((taper_box(0.5, 0.5, 0.42, 0.45, 0.36, hip + 1.5, cy=-0.05, bevel=0.05), mi("M_Charcoal")),
                   (taper_box(0.36, 0.04, 0.36, 0.04, 0.08, hip + 1.66, cy=-0.29), mi("M_CyanEmissive")))
    r.part("Head", head, "Torso", (0, 0, hip + 1.45))
    for side, sx in (("L", 1), ("R", -1)):
        x = sx * 0.95
        shz = hip + 1.25
        sh = combine((taper_box(0.75, 0.9, 0.55, 0.8, 0.35, shz - 0.05, cx=x, bevel=0.06), mi("M_Charcoal")),
                     (taper_box(0.55, 0.7, 0.4, 0.6, 0.06, shz + 0.3, cx=x), mi("M_AmberWarning")),
                     (taper_box(0.3, 0.3, 0.26, 0.26, -0.75, shz, cx=x), mi("M_NovaSilver")))
        r.part("ArmU_" + side, sh, "Torso", (x, 0, shz))
        fore = combine((taper_box(0.4, 0.45, 0.5, 0.55, -0.85, shz - 0.75, cx=x, bevel=0.05), mi("M_Charcoal")),
                       (taper_box(0.62, 0.62, 0.62, 0.62, -0.32, shz - 1.6, cx=x, bevel=0.05), mi("M_NovaSilver")))
        r.part("ArmL_" + side, fore, "ArmU_" + side, (x, 0, shz - 0.75))
        lx = sx * 0.33
        thigh = combine((taper_box(0.38, 0.42, 0.32, 0.36, -0.9, hip - 0.1, cx=lx, bevel=0.04), mi("M_Charcoal")))
        r.part("LegU_" + side, thigh, "Pelvis", (lx, 0, hip - 0.1))
        shin = combine((taper_box(0.32, 0.36, 0.38, 0.42, -0.85, hip - 1.0, cx=lx, bevel=0.04), mi("M_Charcoal")),
                       (taper_box(0.3, 0.06, 0.3, 0.06, 0.26, hip - 1.15, cx=lx, cy=-0.21), mi("M_AmberWarning")),
                       (taper_box(0.5, 0.75, 0.45, 0.65, 0.18, 0.0, cx=lx, cy=-0.1, bevel=0.03), mi("M_NovaSilver")))
        r.part("LegL_" + side, shin, "LegU_" + side, (lx, 0, hip - 1.0))
    return r


# ================================================================== A1 stabilizer, A2 linked structures
def build_props():
    out = []
    r = new_rig("A1_Stabilizer")
    shell = combine((taper_box(0.8, 0.8, 0.6, 0.6, 0.9, 0.0, bevel=0.04), mi("M_NovaSilver")),
                    (taper_box(0.85, 0.85, 0.85, 0.85, 0.08, 0.0), mi("M_Charcoal")),
                    (taper_box(0.66, 0.66, 0.66, 0.66, 0.1, 0.9), mi("M_Charcoal")))
    r.part("Stab_Shell", shell, None, (0, 0, 0))
    r.part("Stab_Core", combine((taper_box(0.2, 0.05, 0.2, 0.05, 0.4, 0.35, cy=-0.38), mi("M_CyanEmissive"))), "Stab_Shell", (0, -0.38, 0.35))
    for i in range(3):
        r.part("Stab_Indicator_%02d" % (i + 1), combine((taper_box(0.1, 0.1, 0.1, 0.1, 0.1, 1.0, cx=-0.18 + i * 0.18), mi("M_CyanEmissive"))),
               "Stab_Shell", (-0.18 + i * 0.18, 0, 1.0))
    out.append(r)
    # generator
    g = new_rig("A2_Generator")
    gen = combine((taper_box(1.6, 1.0, 1.5, 0.9, 1.0, 0.0, bevel=0.05), mi("M_NovaSilver")),
                  (taper_box(1.0, 0.05, 1.0, 0.05, 0.12, 0.6, cy=-0.47), mi("M_CyanEmissive")),
                  (taper_box(1.0, 0.05, 1.0, 0.05, 0.12, 0.35, cy=-0.47), mi("M_CyanEmissive")),
                  (taper_box(0.8, 0.08, 0.8, 0.08, 0.2, 1.0, cy=0.0), mi("M_Charcoal")),
                  (cyl(0.16, 0.1, 12, axis="X", center=(0.82, 0, 0.6)), mi("M_Charcoal")),
                  (cyl(0.1, 0.11, 12, axis="X", center=(0.83, 0, 0.6)), mi("M_CyanEmissive")))
    g.part("Generator", gen, None, (0, 0, 0))
    out.append(g)
    # support beam: intact / stressed / collapsed (shared origin)
    for state in ("Intact", "Stressed", "Collapsed"):
        s = new_rig("A2_Support_" + state)
        parts = []
        if state == "Collapsed":
            parts += [(transform(taper_box(0.3, 0.3, 0.3, 0.3, 1.6, 0.0), rot=(0, 70, 10), loc=(-0.6, 0.1, 0.2)), mi("M_Charcoal")),
                      (transform(taper_box(0.3, 0.3, 0.3, 0.3, 1.4, 0.0), rot=(0, -75, -15), loc=(0.7, -0.1, 0.2)), mi("M_Charcoal")),
                      (transform(taper_box(0.12, 0.12, 0.12, 0.12, 1.2, 0.0), rot=(80, 0, 40), loc=(0.0, 0.4, 0.1)), mi("M_AmberWarning"))]
        else:
            bend = 0 if state == "Intact" else 9
            for x in (-0.8, 0.8):
                parts.append((transform(taper_box(0.3, 0.3, 0.3, 0.3, 3.0, 0.0), rot=(0, bend * (1 if x < 0 else -1), 0), loc=(x, 0, 0)), mi("M_Charcoal")))
            parts.append((taper_box(1.9, 0.3, 1.9, 0.3, 0.3, 3.0 - (0.2 if bend else 0)), mi("M_Charcoal")))
            for k in range(2):
                d = taper_box(0.1, 0.1, 0.1, 0.1, 2.1, 0.0)
                transform(d, rot=(0, 38 * (1 if k == 0 else -1) + (bend if k == 0 else 0), 0), loc=(-0.65 if k == 0 else 0.65, 0, 0.3))
                parts.append((d, mi("M_AmberWarning")))
        s.part("Support", combine(*parts), None, (0, 0, 0))
        out.append(s)
    return out


build_player()
build_voss()
build_mira()
build_drone()
build_creature()
build_guardian()
build_props()

# ------------------------------------------------------------------ report, render, export
fc.setup_workbench()
report = {}
for asset_id, rig, coll in ASSETS:
    report[asset_id] = rig.tris()
    print("CHAR %-22s tris=%6d parts=%d" % (asset_id, rig.tris(), len(rig.parts)))


def export_asset(asset_id, rig):
    bpy.ops.object.select_all(action="DESELECT")
    rig.root.select_set(True)
    for o in rig.root.children_recursive:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig.root
    path = os.path.join(fc.EXPORT_DIR, "Fractured_%s.glb" % asset_id)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_extras=True,
                              export_apply=False, export_yup=True)
    return path


for asset_id, rig, coll in ASSETS:
    export_asset(asset_id, rig)

# turnaround sheet: every asset in a row, 4 views
sc = bpy.context.scene
x = 0.0
for asset_id, rig, coll in ASSETS:
    rig.root.location.x = x
    x += 5.0 if "Guardian" in asset_id else 2.6
cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = x + 1
cam = bpy.data.objects.new("Cam", cam_data)
sc.collection.objects.link(cam)
sc.camera = cam
for view, (loc, rot) in {"front": ((x / 2 - 1.3, -20, 2.0), (90, 0, 0)), "back": ((x / 2 - 1.3, 20, 2.0), (90, 0, 180)),
                         "side": ((x / 2 - 1.3, -20, 2.0), (90, 0, 0))}.items():
    if view == "side":
        for asset_id, rig, coll in ASSETS:
            rig.root.rotation_euler.z = math.radians(90)
    cam.location = loc
    cam.rotation_euler = [math.radians(a) for a in rot]
    fc.render(os.path.join(fc.RENDER_DIR, "Characters_%s.png" % view), res=(2400, 700))
for asset_id, rig, coll in ASSETS:
    rig.root.rotation_euler.z = 0
    rig.root.location.x = 0
fc.save(os.path.join(fc.SOURCE_DIR, "Fractured_Characters.blend"))
print("CHAR DONE")
