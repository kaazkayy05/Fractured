"""Connector wings that make every location bigger and physically connected, in Nova + Veyra variants,
plus a city prop kit.

    blender -b --factory-startup -P art/scripts/build_wings.py

Each wing is authored in the coordinate frame of the room it attaches to (so Godot loads it at the same
offset as that room) and exports as export/Fractured_<WING>_<N|V>.glb with -colonly collision.
  W1  Research wing   (N1 frame)  corridor + armory + calibration hall + loading dock, off N1's main exit
  W2  Station concourse (N2 frame) big concourse outside N2's east entrance
  W3  West tunnel     (N2 frame)  N2 west exit -> N3/V3 (rotated +90 deg, origin (-45, 7))
  W4  Reactor links   (R1 frame)  R1 -> R2 (R2 origin bl(48,-3)) -> R3 (R3 origin bl(97.86,-3))
  W5  City props      one glb per reality, each prop a top-level node PROP_* (origin at its base)
"""
import math, os, random, sys
sys.path.insert(0, os.path.dirname(__file__))
import bpy
import fractured_common as fc

BM = fc.box_minmax
fc.reset_scene()
M = fc.append_shared_materials()
ORDER = ["M_NovaSilver", "M_Charcoal", "M_CyanEmissive", "M_AmberWarning", "M_NovaGlass", "M_VeyraConcrete",
         "M_Moss", "M_Bark", "M_LanternWarm", "M_Cloth", "M_Water"]
MATS = [M[k] for k in ORDER]
SIL, CHR, CYN, AMB, GLS, CON, MOS, BRK, LAN, CLO, WAT = range(len(ORDER))
WT = 0.3
CRYSTAL = fc.make_material("M_FractureCrystal", "#8F6BFF", roughness=0.2, emission=2.5)
MATS.append(CRYSTAL)
CRY = len(MATS) - 1


class Part:
    """Accumulates (verts, faces, mat) boxes for one object."""

    def __init__(self):
        self.items = []

    def box(self, x0, x1, y0, y1, z0, z1, m, skip=()):
        v, f = BM(min(x0, x1), max(x0, x1), min(y0, y1), max(y0, y1), z0, z1, skip)
        self.items.append((v, f, m))

    def raw(self, data, m):
        self.items.append((data[0], data[1], m))

    def tilted(self, cx, cy, z0, sx, sy, sz, rz=0.0, rx=0.0, ry=0.0, m=0):
        v, f = fc.box_data(sx, sy, sz, 0, 0, 0)
        v, f = fc.xform((v, f), rot_z=rz, rot_x=rx, rot_y=ry, offset=(cx, cy, z0))
        self.items.append((v, f, m))


class Wing:
    def __init__(self, wid, style):
        self.wid, self.style = wid, style
        self.vis = fc.collection("%s_%s_Export" % (wid, style))
        self.col = fc.collection("%s_%s_Col" % (wid, style), self.vis)
        self.parts = {}
        self.cols = []
        self.rng = random.Random(hash(wid) & 0xFFFF)
        self.nova = style == "N"

    def p(self, name):
        return self.parts.setdefault(name, Part())

    def collide(self, name, x0, x1, y0, y1, z0, z1):
        self.cols.append((name, BM(min(x0, x1), max(x0, x1), min(y0, y1), max(y0, y1), z0, z1)))

    # ------------------------------------------------------------ rooms
    def room(self, name, x0, x1, y0, y1, h, doors=None, open_sides=(), ceiling=True, dh=4.0):
        """doors: {side: [(center, width), ...]} sides N(+y) S(-y) E(+x) W(-x). open_sides get no wall."""
        doors = doors or {}
        fl = self.p(name + "_Floor")
        ext = {s: (0.45 if s in open_sides else WT) for s in "NSEW"}
        fx0, fx1, fy0, fy1 = x0 - ext["W"], x1 + ext["E"], y0 - ext["S"], y1 + ext["N"]
        if self.nova:
            fl.box(fx0, fx1, fy0, fy1, -0.2, 0.0, SIL)
            # charcoal tile seams every 4 m
            x = math.ceil(x0 / 4) * 4
            while x < x1:
                fl.box(x - 0.03, x + 0.03, y0, y1, 0.0, 0.006, CHR)
                x += 4
            y = math.ceil(y0 / 4) * 4
            while y < y1:
                fl.box(x0, x1, y - 0.03, y + 0.03, 0.0, 0.006, CHR)
                y += 4
        else:
            fl.box(fx0, fx1, fy0, fy1, -0.2, 0.0, CON)
            for _ in range(int((x1 - x0) * (y1 - y0) / 14)):
                cx, cy = self.rng.uniform(x0 + 0.5, x1 - 0.5), self.rng.uniform(y0 + 0.5, y1 - 0.5)
                r = self.rng.uniform(0.5, 1.6)
                fl.box(cx - r, cx + r * 0.8, cy - r * 0.7, cy + r, 0.0, 0.015, MOS)
        self.collide("COL_%s_Floor" % name, fx0, fx1, fy0, fy1, -0.2, 0.0)
        wl = self.p(name + "_Walls")
        for side in "NSEW":
            if side in open_sides:
                continue
            if side in "NS":
                a0, a1 = x0 - WT, x1 + WT
                wy0, wy1 = (y1, y1 + WT) if side == "N" else (y0 - WT, y0)
            else:
                a0, a1 = y0, y1
                wy0, wy1 = (x1, x1 + WT) if side == "E" else (x0 - WT, x0)
            gaps = sorted((c - w / 2, c + w / 2) for c, w in doors.get(side, []))
            segs, cur = [], a0
            for g0, g1 in gaps:
                segs.append((cur, g0))
                cur = g1
            segs.append((cur, a1))

            def wbox(s0, s1, z0, z1, m, inset=0.0, part=wl):
                if side in "NS":
                    yy0, yy1 = (wy0 - inset, wy0) if side == "N" else (wy1, wy1 + inset)
                    if inset == 0.0:
                        yy0, yy1 = wy0, wy1
                    part.box(s0, s1, yy0, yy1, z0, z1, m)
                else:
                    xx0, xx1 = (wy0 - inset, wy0) if side == "E" else (wy1, wy1 + inset)
                    if inset == 0.0:
                        xx0, xx1 = wy0, wy1
                    part.box(xx0, xx1, s0, s1, z0, z1, m)

            def wcol(s0, s1, z0, z1):
                if side in "NS":
                    self.collide("COL_%s_W%s" % (name, side), s0, s1, wy0, wy1, z0, z1)
                else:
                    self.collide("COL_%s_W%s" % (name, side), wy0, wy1, s0, s1, z0, z1)

            for s0, s1 in segs:
                if s1 - s0 < 0.01:
                    continue
                wbox(s0, s1, 0, h, SIL if self.nova else CON)
                wcol(s0, s1, 0, h)
                if self.nova:
                    wbox(s0, s1, 0, 0.3, CHR, 0.02)
                    wbox(s0, s1, 2.0, 2.07, CYN, 0.02)
                    wbox(s0, s1, h - 0.4, h, CHR, 0.02)
                else:
                    wbox(s0, s1, 0, self.rng.uniform(0.4, 1.1), MOS, 0.03)
            for g0, g1 in gaps:
                if h > dh:
                    wbox(g0, g1, dh, h, SIL if self.nova else CON)
                    wcol(g0, g1, dh, h)
                fr = self.p(name + "_DoorFrames")
                for e in (g0, g1):
                    wbox(e - 0.12, e + 0.12, 0, dh, CHR if self.nova else BRK, 0.12, fr)
                wbox(g0 - 0.12, g1 + 0.12, dh - 0.15, dh, CHR if self.nova else BRK, 0.12, fr)
                if self.nova:
                    wbox(g0 + 0.05, g1 - 0.05, dh - 0.22, dh - 0.15, CYN, 0.13, fr)
        if ceiling:
            ce = self.p(name + "_Ceiling")
            if self.nova:
                ce.box(fx0, fx1, fy0, fy1, h, h + 0.3, CHR)
                xs = [x0 + 3 + i * 6 for i in range(int((x1 - x0 - 2) // 6) + 1)]
                ys = [y0 + 3 + i * 6 for i in range(int((y1 - y0 - 2) // 6) + 1)]
                for cx in xs:
                    for cy in ys:
                        if cx < x1 - 1 and cy < y1 - 1:
                            ce.box(cx - 1.2, cx + 1.2, cy - 0.25, cy + 0.25, h - 0.06, h, CYN)
            else:
                # broken concrete roof: tiles with holes + hanging vines
                step = 3.0
                y = fy0
                while y < fy1 - 0.01:
                    x = fx0
                    while x < fx1 - 0.01:
                        if self.rng.random() > 0.18:
                            ce.box(x, min(x + step, fx1), y, min(y + step, fy1), h, h + 0.35, CON)
                        elif self.rng.random() > 0.5:
                            vx = x + step / 2
                            ce.box(vx - 0.05, vx + 0.05, y + 1, y + 1.1, h - self.rng.uniform(1.0, 2.5), h, MOS)
                        x += step
                    y += step
        return (x0, x1, y0, y1)

    # ------------------------------------------------------------ props (each adds collision)
    def pillar(self, x, y, h, r=0.4):
        pt = self.p("Pillars")
        if self.nova:
            pt.box(x - r, x + r, y - r, y + r, 0, h, SIL)
            pt.box(x - r - 0.05, x + r + 0.05, y - r - 0.05, y + r + 0.05, 0, 0.4, CHR)
            pt.box(x - r - 0.02, x + r + 0.02, y - 0.05, y + 0.05, 1.2, 3.2, CYN)
        else:
            pt.box(x - r, x + r, y - r, y + r, 0, h, CON)
            for k in range(3):
                a = self.rng.uniform(0, math.tau)
                self.p("Roots").tilted(x + math.cos(a) * r, y + math.sin(a) * r, 0, 0.22, 0.22, h * 0.8,
                                       rz=math.degrees(a), rx=self.rng.uniform(-8, 8), m=BRK)
        self.collide("COL_Pillar", x - r, x + r, y - r, y + r, 0, h)

    def cover(self, x, y, sx, sy, h=1.1):
        """Waist-high cover: Nova crates/barriers, Veyra rubble/roots."""
        pt = self.p("Cover")
        if self.nova:
            pt.box(x - sx / 2, x + sx / 2, y - sy / 2, y + sy / 2, 0, h, CHR)
            pt.box(x - sx / 2 - 0.02, x + sx / 2 + 0.02, y - sy / 2 - 0.02, y + sy / 2 + 0.02, h - 0.12, h - 0.05, AMB)
            pt.box(x - sx / 2 + 0.1, x + sx / 2 - 0.1, y - sy / 2 + 0.1, y + sy / 2 - 0.1, h, h + 0.04, SIL)
        else:
            n = max(2, int(sx * sy * 1.5))
            for _ in range(n):
                cx = x + self.rng.uniform(-sx / 2 + 0.3, sx / 2 - 0.3)
                cy = y + self.rng.uniform(-sy / 2 + 0.3, sy / 2 - 0.3)
                s = self.rng.uniform(0.5, 0.9)
                pt.tilted(cx, cy, 0, s, s * 0.9, h * self.rng.uniform(0.7, 1.1), rz=self.rng.uniform(0, 90),
                          rx=self.rng.uniform(-6, 6), m=CON)
            pt.box(x - sx / 2, x + sx / 2, y - sy / 2, y + sy / 2, h * 0.9, h * 0.95, MOS)
        self.collide("COL_Cover", x - sx / 2, x + sx / 2, y - sy / 2, y + sy / 2, 0, h)

    def desk(self, x, y, w=3.0, rz=0.0):
        pt = self.p("Furniture")
        if self.nova:
            pt.tilted(x, y, 0, w, 0.8, 1.0, rz=rz, m=SIL)
            pt.tilted(x, y, 1.0, w + 0.1, 0.9, 0.06, rz=rz, m=CHR)
            pt.tilted(x, y, 1.06, 0.7, 0.05, 0.45, rz=rz, m=CYN)
        else:
            pt.tilted(x, y, 0, w, 0.8, 0.9, rz=rz + 4, rx=5, m=BRK)
            pt.tilted(x, y, 0.9, w * 0.7, 0.6, 0.08, rz=rz, m=MOS)
        c, s = math.cos(math.radians(rz)), math.sin(math.radians(rz))
        hx, hy = abs(c) * w / 2 + abs(s) * 0.4, abs(s) * w / 2 + abs(c) * 0.4
        self.collide("COL_Desk", x - hx, x + hx, y - hy, y + hy, 0, 1.0)

    def lights(self, pts, z):
        pt = self.p("Lights")
        for x, y in pts:
            if self.nova:
                pt.box(x - 0.3, x + 0.3, y - 0.3, y + 0.3, z - 0.08, z, CYN)
            else:
                pt.box(x - 0.02, x + 0.02, y - 0.02, y + 0.02, z - 1.2, z, BRK)
                pt.box(x - 0.15, x + 0.15, y - 0.15, y + 0.15, z - 1.55, z - 1.2, LAN)

    def crystal(self, x, y, s=1.0):
        pt = self.p("Crystals")
        for k in range(4):
            a = k * 90 + self.rng.uniform(-20, 20)
            pt.tilted(x + math.cos(math.radians(a)) * 0.25 * s, y + math.sin(math.radians(a)) * 0.25 * s, 0,
                      0.25 * s, 0.25 * s, self.rng.uniform(0.8, 1.8) * s, rz=a, rx=self.rng.uniform(-25, 25), m=CRY)

    def wall_roots(self, x0, x1, y, h, n=4, facing=1):
        if self.nova:
            return
        rt = self.p("Roots")
        for _ in range(n):
            x = self.rng.uniform(x0, x1)
            rt.tilted(x, y - 0.12 * facing, 0, 0.25, 0.2, h * self.rng.uniform(0.6, 1.0), rz=0,
                      ry=self.rng.uniform(-25, 25), m=BRK)

    def sign(self, x, y, z, w, rz=0.0):
        if not self.nova:
            return
        pt = self.p("Signs")
        pt.tilted(x, y, z, w, 0.08, 0.6, rz=rz, m=CHR)
        pt.tilted(x, y, z + 0.18, w - 0.3, 0.1, 0.12, rz=rz, m=CYN)

    def gate_row(self, x, y0, y1, gap=1.4):
        """Ticket gates along y at x (Nova) / collapsed gates (Veyra)."""
        pt = self.p("Gates")
        y = y0
        while y < y1:
            if self.nova:
                pt.box(x - 0.6, x + 0.6, y, y + 0.25, 0, 1.05, SIL)
                pt.box(x - 0.55, x + 0.55, y + 0.05, y + 0.2, 1.05, 1.1, CYN)
            else:
                pt.tilted(x, y + 0.12, 0, 1.2, 0.25, 0.8, rx=self.rng.uniform(-15, 15), m=CON)
            self.collide("COL_Gate", x - 0.6, x + 0.6, y, y + 0.25, 0, 1.05)
            y += 0.25 + gap

    # ------------------------------------------------------------ detail dressing (no collision)
    def pipes(self, x0, x1, y, z, axis="x"):
        """Ceiling pipe run (Nova) / climbing root (Veyra)."""
        pt = self.p("Pipes")
        for k, off in enumerate((0.0, 0.32)):
            if self.nova:
                if axis == "x":
                    pt.box(x0, x1, y - 0.1 + off, y + 0.1 + off, z - 0.2, z, CHR if k == 0 else SIL)
                else:
                    pt.box(y - 0.1 + off, y + 0.1 + off, x0, x1, z - 0.2, z, CHR if k == 0 else SIL)
            else:
                n = int(abs(x1 - x0) / 1.5) + 1
                for i in range(n):
                    a = x0 + (x1 - x0) * i / n
                    cx, cy = (a + 0.75, y + off) if axis == "x" else (y + off, a + 0.75)
                    pt.tilted(cx, cy, z - 0.3 + self.rng.uniform(-0.15, 0.15), 1.6 if axis == "x" else 0.22,
                              0.22 if axis == "x" else 1.6, 0.22, rz=self.rng.uniform(-8, 8), m=BRK)
        if self.nova:
            a = x0 + 1.0
            while a < x1 - 0.5:
                if axis == "x":
                    pt.box(a - 0.08, a + 0.08, y - 0.14, y + 0.46, z - 0.24, z + 0.02, CYN)
                else:
                    pt.box(y - 0.14, y + 0.46, a - 0.08, a + 0.08, z - 0.24, z + 0.02, CYN)
                a += 3.0

    def screen(self, x, y, z, w=1.6, rz=0.0):
        """Wall display (Nova) / overgrown dead panel + hanging vines (Veyra)."""
        pt = self.p("Screens")
        if self.nova:
            pt.tilted(x, y, z, w + 0.12, 0.08, w * 0.6 + 0.12, rz=rz, m=CHR)
            pt.tilted(x, y, z + 0.06, w, 0.1, w * 0.6, rz=rz, m=CYN)
        else:
            pt.tilted(x, y, z, w, 0.08, w * 0.6, rz=rz, rx=self.rng.uniform(-6, 6), m=CON)
            for k in range(3):
                pt.tilted(x - w / 2 + 0.3 + k * w / 3, y, z - 1.2, 0.06, 0.12, 1.2 + w * 0.6, rz=rz, m=MOS)

    def stripes(self, x0, x1, y0, y1):
        """Hazard floor stripes (Nova) / moss runner (Veyra)."""
        pt = self.p("FloorDetail")
        if self.nova:
            x = x0
            k = 0
            while x < x1:
                pt.box(x, min(x + 0.5, x1), y0, y1, 0.0, 0.012, AMB if k % 2 == 0 else CHR)
                x += 0.5
                k += 1
        else:
            pt.box(x0, x1, y0, y1, 0.0, 0.02, MOS)

    def mushrooms(self, x, y, n=5):
        if self.nova:
            return
        pt = self.p("Mushrooms")
        for _ in range(n):
            cx, cy = x + self.rng.uniform(-0.8, 0.8), y + self.rng.uniform(-0.8, 0.8)
            h = self.rng.uniform(0.2, 0.7)
            r = self.rng.uniform(0.12, 0.3)
            pt.box(cx - 0.04, cx + 0.04, cy - 0.04, cy + 0.04, 0, h, CLO)
            pt.box(cx - r, cx + r, cy - r, cy + r, h, h + 0.08, LAN)

    # ------------------------------------------------------------ build objects + export
    def finish(self):
        for name, part in self.parts.items():
            if not part.items:
                continue
            v, f, m = fc.with_material_index(part.items)
            me = fc.build_mesh("%s_%s_%s" % (self.wid, self.style, name), (v, f), MATS, face_mats=m, weld=False)
            fc.obj("SM_%s_%s_%s" % (self.wid, self.style, name), me, self.vis)
        groups = {}
        for name, data in self.cols:
            groups.setdefault(name, []).append(data)
        for name, datas in groups.items():
            me = fc.build_mesh(name, fc.merge(*datas), weld=False)
            o = fc.obj("%s_%s-colonly" % (name, self.style), me, self.col)
            o.display_type = "WIRE"
        tris = sum(fc.tri_count(o) for o in self.vis.all_objects)
        path = os.path.join(fc.EXPORT_DIR, "Fractured_%s_%s.glb" % (self.wid, self.style))
        bpy.ops.object.select_all(action="DESELECT")
        for o in self.vis.all_objects:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_extras=True,
                                  export_yup=True, export_apply=True)
        print("WING %s_%s tris=%d cols=%d -> %s" % (self.wid, self.style, tris, len(groups), os.path.basename(path)))


# ======================================================================= W1 research wing (N1 frame)
def build_w1(style):
    w = Wing("W1", style)
    # corridor south from N1's main exit (N1 wall outer face y=-9.3)
    w.room("Corridor", -3, 3, -21, -9.3, 4.5, doors={"S": [(0, 4.4)], "E": [(-15, 2.4)]}, open_sides=("N",))
    w.lights([(0, -12), (0, -16), (0, -20)], 4.5)
    w.wall_roots(-3, 3, -9.3, 4.0, 2)
    # armory / field-kit room off the corridor
    w.room("Armory", 3.3, 11, -19, -11, 4.0, doors={"W": [(-15, 2.4)]})
    w.desk(9.6, -15, 4.0, 90)
    w.cover(6.0, -18.2, 2.0, 0.9, 1.6)
    w.cover(6.0, -11.8, 2.0, 0.9, 1.6)
    w.lights([(7, -15)], 4.0)
    w.sign(7.1, -18.95 + 0.4, 2.6, 2.4)
    # calibration hall / security lobby
    w.room("Hall", -16, 16, -45, -21.3, 7.0, doors={"N": [(0, 4.4)], "S": [(0, 5.0)]}, dh=4.5)
    for x in (-8, 8):
        for y in (-28, -38):
            w.pillar(x, y, 7.0)
    w.desk(0, -24.5, 5.0)
    for (x, y, sx, sy) in [(-12, -31, 3, 1), (12, -31, 3, 1), (-4, -34, 2, 1), (4, -34, 2, 1),
                           (-12, -41, 1, 3), (12, -41, 1, 3), (0, -40, 4, 1)]:
        w.cover(x, y, sx, sy)
    w.lights([(x, y) for x in (-12, 0, 12) for y in (-25, -33, -41)], 7.0)
    w.sign(0, -21.75, 5.0, 6.0)
    w.wall_roots(-16, 16, -21.3, 6.5, 8)
    if style == "V":
        for p in [(-14, -24), (14, -44), (-6, -43), (10, -26), (0, -31)]:
            w.crystal(*p, s=1.2)
    # loading dock outside the hall (exit to the city)
    # detail
    w.pipes(-21, -9.6, -2.6, 4.5, axis="y")
    w.pipes(-15.5, 15.5, -44.4, 7.0)
    w.pipes(-15.5, 15.5, -22.2, 7.0)
    for (x, y, rz) in [(-2.85, -13, 90), (2.85, -18, 90), (-15.85, -30, 90), (15.85, -30, 90), (-15.85, -38, 90), (15.85, -38, 90),
                       (-6, -21.45, 0), (6, -21.45, 0), (10.85, -13, 90)]:
        w.screen(x, y, 2.6, 1.6, rz)
    w.stripes(-2.2, 2.2, -21.6, -20.9)
    w.stripes(-2.5, 2.5, -45.6, -44.9)
    for p in [(-14, -43), (14, -23), (-9, -24), (3, -44), (-2.4, -11), (10, -18)]:
        w.mushrooms(*p)
    w.room("Dock", -7, 7, -53, -45.3, 5.0, doors={"N": [(0, 5.0)]}, open_sides=("S",), ceiling=False)
    w.cover(-4.5, -50, 2.0, 1.5, 1.3)
    w.cover(4.5, -50, 2.0, 1.5, 1.3)
    w.collide("COL_DockRail", -7, 7, -53.5, -53.2, 0, 1.2)
    w.p("Rail").box(-7, 7, -53.5, -53.2, 0, 1.1, CHR if w.nova else BRK)
    w.finish()


# ======================================================================= W2 station concourse (N2 frame)
def build_w2(style):
    w = Wing("W2", style)
    w.room("Concourse", 18.6, 46, -22, 8, 9.0, doors={"W": [(-7, 5.0)]}, dh=4.0)
    for x in (26, 34, 42):
        for y in (-14, 0):
            w.pillar(x, y, 9.0, 0.5)
    w.gate_row(23.5, -13, -1.5)
    for (x, y, sx, sy) in [(30, -18, 3, 1), (38, -6, 1, 3), (30, 4, 3, 1), (40, -19, 2, 2), (43, 4, 2, 1.5)]:
        w.cover(x, y, sx, sy)
    w.desk(37, 6.8, 6.0)
    w.lights([(x, y) for x in (22, 30, 38, 44) for y in (-18, -7, 4)], 9.0)
    w.sign(32, 7.7, 5.0, 8.0)
    w.sign(20, -7, 5.0, 3.0, rz=90)
    w.wall_roots(18.6, 46, 8, 8.0, 10, facing=-1)
    w.pipes(19, 45.5, 7.4, 9.0)
    w.pipes(19, 45.5, -21.4, 9.0)
    for (x, y, rz) in [(26, 7.55, 0), (38, 7.55, 0), (30, -21.55, 0), (42, -21.55, 0), (45.55, -12, 90), (45.55, 0, 90)]:
        w.screen(x, y, 3.0, 2.4, rz)
    w.stripes(18.9, 19.6, -9.5, -4.5)
    for p in [(20, -20), (45, 6), (36, -20), (27, -2)]:
        w.mushrooms(*p, n=7)
    if style == "V":
        for p in [(44, -20), (21, 6), (33, -10), (25, -20)]:
            w.crystal(*p, s=1.4)
        tent = w.p("Shelters")
        for (x, y) in [(28, 6), (44, -1)]:
            tent.tilted(x, y, 0, 2.6, 2.0, 0.1, m=CLO)
            tent.tilted(x, y - 0.5, 0.0, 2.6, 0.08, 1.6, rx=-30, m=CLO)
            tent.tilted(x, y + 0.5, 0.0, 2.6, 0.08, 1.6, rx=30, m=CLO)
    w.finish()


# ======================================================================= W3 west tunnel (N2 frame)
def build_w3(style):
    w = Wing("W3", style)
    w.room("Tunnel", -33.7, -18.6, 4.0, 10.0, 4.5, doors={"E": [(7, 3.4)]}, open_sides=("W",))
    w.lights([(-31, 7), (-26, 7), (-21, 7)], 4.5)
    w.cover(-26, 9.0, 2.0, 1.2)
    w.cover(-30, 5.0, 1.6, 1.2)
    w.wall_roots(-33.7, -18.6, 10.0, 4.0, 5)
    w.pipes(-33.5, -19, 9.4, 4.5)
    w.screen(-24, 4.15, 2.4, 1.4)
    w.mushrooms(-32, 9.0)
    if style == "V":
        w.crystal(-22, 4.8, 0.9)
    w.finish()


# ======================================================================= W4 reactor links (R1 frame)
def build_w4(style):
    w = Wing("W4", style)
    w.room("LinkA", 12.3, 27.7, -6.5, 0.5, 6.0, open_sides=("W", "E"))
    w.room("LinkB", 68.3, 83.7, -6.5, 0.5, 6.0, doors={"E": [(-3, 4.4)]}, open_sides=("W",), dh=4.5)
    for x0 in (12.3, 68.3):
        w.lights([(x0 + 4, -3), (x0 + 11, -3)], 6.0)
        w.cover(x0 + 7.7, -5.4, 2.0, 1.2)
        w.cover(x0 + 7.7, -0.6, 2.0, 1.2)
        w.sign(x0 + 7.7, 0.35, 3.5, 4.0)
        w.wall_roots(x0, x0 + 15.4, 0.5, 5.0, 4)
        w.pipes(x0 + 0.2, x0 + 15.2, -6.1, 6.0)
        w.pipes(x0 + 0.2, x0 + 15.2, 0.0, 6.0)
        w.screen(x0 + 3.5, -6.45, 2.6, 1.4)
        w.screen(x0 + 12, 0.45, 2.6, 1.4)
        w.stripes(x0 + 0.3, x0 + 15.1, -3.4, -2.6)
        w.mushrooms(x0 + 5, -5.8)
        w.mushrooms(x0 + 10, -0.3)
        if style == "V":
            w.crystal(x0 + 2, -5.6, 0.8)
            w.crystal(x0 + 13, -0.4, 0.8)
    w.finish()


# ======================================================================= W5 city props
def build_w5(style):
    coll = fc.collection("W5_%s_Export" % style)
    nova = style == "N"
    rng = random.Random(7)
    props = {}

    def prop(name):
        props[name] = Part()
        return props[name]

    if nova:
        b = prop("Barricade")
        b.box(-1.5, 1.5, -0.3, 0.3, 0, 1.1, CHR)
        b.box(-1.52, 1.52, -0.32, 0.32, 0.8, 0.95, AMB)
        b.box(-1.4, 1.4, -0.05, 0.05, 1.1, 1.18, CYN)
        c = prop("CrateStack")
        c.box(-0.9, 0.3, -0.6, 0.6, 0, 1.2, SIL)
        c.box(0.35, 1.25, -0.5, 0.5, 0, 0.9, CHR)
        c.box(-0.6, 0.2, -0.4, 0.4, 1.2, 2.0, CHR)
        c.box(-0.92, 0.32, -0.62, 0.62, 1.0, 1.06, CYN)
        l = prop("Lamp")
        l.box(-0.08, 0.08, -0.08, 0.08, 0, 4.5, CHR)
        l.box(-0.08, 1.2, -0.12, 0.12, 4.4, 4.55, CHR)
        l.box(0.6, 1.2, -0.15, 0.15, 4.3, 4.4, CYN)
        d = prop("DroneDock")
        d.box(-0.7, 0.7, -0.7, 0.7, 0, 0.3, CHR)
        d.box(-0.15, 0.15, -0.15, 0.15, 0.3, 1.6, SIL)
        d.box(-0.6, 0.6, -0.6, 0.6, 1.6, 1.7, CYN)
        d.box(-0.5, 0.5, -0.5, 0.5, 1.7, 1.75, AMB)
        k = prop("Kiosk")
        k.box(-1.0, 1.0, -0.8, 0.8, 0, 2.6, SIL)
        k.box(-1.1, 1.1, -0.9, 0.9, 2.6, 2.8, CHR)
        k.box(-0.8, 0.8, -0.82, -0.8, 1.2, 2.2, CYN)
        be = prop("Bench")
        be.box(-1.0, 1.0, -0.25, 0.25, 0.42, 0.5, SIL)
        be.box(-1.0, 1.0, 0.2, 0.28, 0.5, 0.95, SIL)
        be.box(-0.9, -0.75, -0.2, 0.2, 0, 0.42, CHR)
        be.box(0.75, 0.9, -0.2, 0.2, 0, 0.42, CHR)
        be.box(-1.0, 1.0, -0.27, -0.25, 0.44, 0.48, CYN)
        t = prop("Tree")              # Nova: planter with a trimmed cube tree
        t.box(-0.8, 0.8, -0.8, 0.8, 0, 0.7, CHR)
        t.box(-0.82, 0.82, -0.82, 0.82, 0.62, 0.7, CYN)
        t.box(-0.7, 0.7, -0.7, 0.7, 0.7, 0.75, MOS)
        t.box(-0.09, 0.09, -0.09, 0.09, 0.7, 2.4, BRK)
        t.box(-0.75, 0.75, -0.75, 0.75, 2.2, 3.4, MOS)
        t.box(-0.5, 0.5, -0.5, 0.5, 3.4, 3.9, MOS)
        s = prop("Sign")              # holo billboard on a pole
        s.box(-0.07, 0.07, -0.07, 0.07, 0, 3.0, CHR)
        s.box(-1.3, 1.3, -0.06, 0.06, 3.0, 4.4, CHR)
        s.box(-1.2, 1.2, -0.08, 0.08, 3.1, 4.3, CYN)
        s.box(-1.2, 0.2, -0.1, 0.1, 3.5, 3.65, AMB)
        bo = prop("Bollard")
        bo.box(-0.15, 0.15, -0.15, 0.15, 0, 0.9, SIL)
        bo.box(-0.16, 0.16, -0.16, 0.16, 0.7, 0.78, CYN)
        v = prop("Vending")
        v.box(-0.6, 0.6, -0.45, 0.45, 0, 2.1, CHR)
        v.box(-0.5, 0.5, -0.47, -0.45, 0.9, 1.95, CYN)
        v.box(-0.5, 0.5, -0.47, -0.45, 0.2, 0.5, AMB)
        r = prop("Rubble")            # Nova: tipped bin + scattered panels
        r.box(-0.35, 0.35, -0.35, 0.35, 0, 1.0, SIL)
        r.box(-0.37, 0.37, -0.37, 0.37, 0.85, 0.92, CYN)
        for i in range(4):
            r.tilted(rng.uniform(-1.2, 1.2), rng.uniform(-1.0, 1.0), 0, rng.uniform(0.3, 0.7), rng.uniform(0.3, 0.7),
                     0.06, rz=rng.uniform(0, 90), m=CHR)
    else:
        b = prop("Barricade")
        for i in range(5):
            b.tilted(-1.2 + i * 0.6, rng.uniform(-0.2, 0.2), 0, 0.6, 0.7, rng.uniform(0.7, 1.2), rz=rng.uniform(0, 40), m=CON)
        b.box(-1.4, 1.4, -0.35, 0.35, 0.85, 0.9, MOS)
        c = prop("CrateStack")
        for i in range(3):
            c.tilted(rng.uniform(-0.6, 0.6), rng.uniform(-0.4, 0.4), i * 0.55, 1.0, 0.8, 0.55, rz=rng.uniform(-20, 20), m=BRK)
        l = prop("Lamp")
        l.box(-0.1, 0.1, -0.1, 0.1, 0, 2.6, BRK)
        l.box(-0.1, 0.8, -0.05, 0.05, 2.5, 2.6, BRK)
        l.box(0.55, 0.8, -0.12, 0.12, 1.9, 2.3, LAN)
        d = prop("DroneDock")         # Veyra: creature den (root arch over moss)
        d.tilted(-1.0, 0, 0, 0.35, 0.35, 2.4, ry=25, m=BRK)
        d.tilted(1.0, 0, 0, 0.35, 0.35, 2.4, ry=-25, m=BRK)
        d.box(-1.6, 1.6, -1.2, 1.2, 0, 0.05, MOS)
        k = prop("Kiosk")             # Veyra: lantern stall / tent
        k.tilted(0, -0.5, 0, 2.4, 0.08, 2.2, rx=-25, m=CLO)
        k.tilted(0, 0.5, 0, 2.4, 0.08, 2.2, rx=25, m=CLO)
        k.box(-1.0, 1.0, -0.4, 0.4, 0, 0.8, BRK)
        k.box(-0.1, 0.1, -0.1, 0.1, 0.8, 1.1, LAN)
        x = prop("Crystal")
        for kk in range(5):
            a = kk * 72 + rng.uniform(-20, 20)
            x.tilted(math.cos(math.radians(a)) * 0.35, math.sin(math.radians(a)) * 0.35, 0, 0.3, 0.3,
                     rng.uniform(1.0, 2.4), rz=a, rx=rng.uniform(-30, 30), m=CRY)
        be = prop("Bench")            # log bench
        be.tilted(0, 0, 0, 2.0, 0.5, 0.45, m=BRK)
        be.box(-0.9, 0.9, -0.2, 0.2, 0.45, 0.48, MOS)
        t = prop("Tree")              # big gnarled tree, layered canopy
        t.tilted(0, 0, 0, 0.5, 0.5, 3.2, rz=10, m=BRK)
        t.tilted(0.25, 0, 2.6, 0.25, 0.25, 1.6, ry=35, m=BRK)
        t.tilted(-0.25, 0.1, 2.4, 0.25, 0.25, 1.6, ry=-35, m=BRK)
        for i in range(3):
            rr = 1.9 - i * 0.5
            t.tilted(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 3.3 + i * 0.7, rr * 2, rr * 2, 0.8,
                     rz=rng.uniform(0, 90), m=MOS)
        for i in range(4):
            a = i * 90 + rng.uniform(-20, 20)
            t.tilted(math.cos(math.radians(a)) * 0.45, math.sin(math.radians(a)) * 0.45, 0, 0.9, 0.2, 0.3, rz=a, m=BRK)
        t.box(-0.06, 0.06, 0.9, 1.0, 2.2, 3.4, LAN)
        s = prop("Sign")              # carved totem with lantern
        s.box(-0.25, 0.25, -0.25, 0.25, 0, 2.6, BRK)
        s.box(-0.32, 0.32, -0.32, 0.32, 1.6, 1.9, MOS)
        s.box(-0.6, 0.6, -0.1, 0.1, 2.3, 2.45, BRK)
        s.box(-0.62, -0.42, -0.12, 0.12, 1.9, 2.3, LAN)
        s.box(0.42, 0.62, -0.12, 0.12, 1.9, 2.3, LAN)
        bo = prop("Bollard")          # glowing mushroom cluster
        for i in range(5):
            cx, cy = rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5)
            h = rng.uniform(0.25, 0.9)
            rr = rng.uniform(0.12, 0.3)
            bo.box(cx - 0.05, cx + 0.05, cy - 0.05, cy + 0.05, 0, h, CLO)
            bo.box(cx - rr, cx + rr, cy - rr, cy + rr, h, h + 0.1, LAN)
        v = prop("Vending")           # lantern post
        v.box(-0.08, 0.08, -0.08, 0.08, 0, 2.2, BRK)
        v.box(-0.2, 0.2, -0.2, 0.2, 2.2, 2.6, LAN)
        v.box(-0.26, 0.26, -0.26, 0.26, 2.6, 2.68, BRK)
        r = prop("Rubble")            # mossy broken concrete
        for i in range(5):
            r.tilted(rng.uniform(-1.0, 1.0), rng.uniform(-0.8, 0.8), 0, rng.uniform(0.4, 0.9), rng.uniform(0.4, 0.9),
                     rng.uniform(0.2, 0.6), rz=rng.uniform(0, 90), rx=rng.uniform(-15, 15), m=CON if i % 2 else MOS)
    objs = []
    for name, part in props.items():
        v, f, m = fc.with_material_index(part.items)
        me = fc.build_mesh("W5_%s_%s" % (style, name), (v, f), MATS, face_mats=m, weld=False)
        objs.append(fc.obj("PROP_%s" % name, me, coll))
    path = os.path.join(fc.EXPORT_DIR, "Fractured_W5_CityProps_%s.glb" % style)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True)
    print("WING W5_%s props=%d" % (style, len(objs)))


for st in ("N", "V"):
    build_w1(st)
    build_w2(st)
    build_w3(st)
    build_w4(st)
    build_w5(st)

# overview render of the research wing (both styles side by side)
fc.setup_workbench()
for c in bpy.data.collections:
    if c.name.endswith("_Col"):
        c.hide_render = True
for o in bpy.data.objects:
    if o.type == "MESH" and ("_Ceiling" in o.name or "-colonly" in o.name):
        o.hide_render = True
    if o.name.startswith("SM_W1_V"):
        o.location.x += 40
    if o.name.startswith("SM_W2") or o.name.startswith("SM_W3") or o.name.startswith("SM_W4") or o.name.startswith("PROP_"):
        o.hide_render = True
cd = bpy.data.cameras.new("Cam")
cd.type = "ORTHO"
cd.ortho_scale = 80
cam = bpy.data.objects.new("Cam", cd)
bpy.context.scene.collection.objects.link(cam)
cam.location = (20, -30, 60)
bpy.context.scene.camera = cam
fc.render(os.path.join(fc.RENDER_DIR, "Wings_W1_topdown.png"), res=(1600, 1000))
fc.save(os.path.join(fc.SOURCE_DIR, "Fractured_Wings.blend"))
print("WINGS DONE")
