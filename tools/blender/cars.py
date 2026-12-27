"""Die sechs Autos. Wird von models.py geladen und benutzt dessen Bausteine.

Höhen zählen hier ab Fahrbahn; ground() verschiebt alles auf den Ursprung im Spiel (Mitte des Kollisionskörpers).
"""
import bmesh
import bpy
import math
import random
from mathutils import Matrix, Vector


def ease(keys, z):
    """Weicher Verlauf durch Stützstellen [(z, Wert), ...] ohne Überschwingen."""
    if z <= keys[0][0]:
        return keys[0][1]
    for (a, va), (b, vb) in zip(keys, keys[1:]):
        if z <= b:
            t = (z - a) / (b - a)
            return va + (vb - va) * (t * t * (3 - 2 * t) * 0.6 + t * 0.4)
    return keys[-1][1]


class Body:
    """Karosserie aus Längsverläufen: halbe Breite, Unterkante, Schulter und Mittellinie oben."""

    def __init__(self, k, width, low, side, top, m="lack", tuck=0.93, square=0.0):
        self.k, self.w, self.lo, self.si, self.to, self.m, self.tuck, self.square = k, width, low, side, top, m, tuck, square
        self.z0, self.z1 = width[0][0], width[-1][0]

    def section(self, z):
        w, lo, si, to = (ease(q, z) for q in (self.w, self.lo, self.si, self.to))
        s = self.square
        mid = lo + (si - lo) * 0.55
        return [(0, to), (w * 0.35, to - 0.004), (w * 0.66, to - (to - si) * 0.16 - 0.006), (w * (0.86 + 0.06 * s), to - (to - si) * (0.5 - 0.25 * s) - 0.012), (w * (0.955 + 0.03 * s), si - 0.012 * (1 - s)),
                (w * 0.99, si - (si - mid) * 0.3), (w, mid), (w * 0.992, mid - (mid - lo) * 0.45), (w * (self.tuck + 0.03), lo + 0.05), (w * self.tuck * 0.96, lo), (0, lo)]

    def point(self, z, u, off=0.0):
        s = self.section(z)
        f = max(0, min(u, 0.9999)) * (len(s) - 1)
        i = int(f)
        a, b = s[i], s[i + 1]
        return (a[0] + (b[0] - a[0]) * (f - i) + (off if i > 3 else 0), a[1] + (b[1] - a[1]) * (f - i) + (off if i <= 3 else 0), z)

    def build(self, arches, r, n=44):
        k = self.k
        bm = bmesh.new()
        rows = []
        zs = [self.z0 + (self.z1 - self.z0) * i / n for i in range(n + 1)]
        for z in zs:
            half = self.section(z)
            ring = half + [(-x, y) for x, y in reversed(half[1:-1])]
            rows.append([bm.verts.new(k.V(x, y, z)) for x, y in ring])
        for a, b in zip(rows, rows[1:]):
            for i in range(len(a)):
                bm.faces.new((a[i], a[(i + 1) % len(a)], b[(i + 1) % len(a)], b[i]))
        for ring in (rows[0], rows[-1]):
            f = bm.faces.new(ring)
        ends = [e for e in bm.edges if len(e.link_faces) == 2 and any(len(f.verts) > 4 for f in e.link_faces)]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.bevel(bm, geom=ends, offset=0.05, segments=4, profile=0.5, affect="EDGES", clamp_overlap=True)
        ob = k.add(bm, self.m, 32)
        w = max(v for _, v in self.w)
        for z in arches:
            for s in (-1, 1):
                self.cut(ob, k.cyl("dunkel", r, 0.62, (s * (w - 0.1), self.wheel_y, z), (0, 0, 90), 40, 0.0001))
        return ob

    def cut(self, ob, tool):
        k = self.k
        mod = ob.modifiers.new("schnitt", "BOOLEAN")
        mod.operation, mod.object, mod.solver = "DIFFERENCE", tool, "EXACT"
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        ob.modifiers.clear()
        ob.data = me
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(32))
        k.parts.remove(tool)
        bpy.data.objects.remove(tool)

    def seam(self, a, b, m="dunkel", rad=0.007, both=True, off=0.0, n=14):
        """Fuge oder Zierleiste auf der Haut von (z, u) nach (z, u)."""
        for s in ((-1, 1) if both else (1,)):
            pts = []
            for i in range(n + 1):
                t = i / n
                x, y, z = self.point(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, off)
                pts.append((s * x, y, z))
            self.k.tube(m, pts, rad, 5, steps=1)

    def door(self, z0, z1, u0=0.42, u1=0.8):
        for a, b in (((z0, u0), (z0, u1)), ((z1, u0), (z1, u1)), ((z0, u1), (z1, u1))):
            self.seam(a, b)
        x, y, z = self.point(z1 - 0.16, 0.5, 0.012)
        for s in (-1, 1):
            self.k.box("stahl", (0.03, 0.03, 0.14), (s * x, y, z), bev=0.01)

    def skin(self, m, s, z0, z1, u0, u1, gap, thick, n=8):
        rows = []
        for i in range(n + 1):
            z = z0 + (z1 - z0) * i / n
            rows.append([(s * p[0], p[1], p[2]) for p in (self.point(z, u0 + (u1 - u0) * j / 6, gap) for j in range(7))])
        self.k.loft(m, rows, thick, 30)

    def hood(self, z0, z1, u1=0.34):
        """Haube, die abreißen kann; darunter liegt der dunkle Motorraum mit Block und Leitungen."""
        k = self.k
        for s in (-1, 1):
            k.on("v2_haube", self.skin, "lack", s, z0, z1, 0.0, u1, 0.022, 0.012, 10)
            self.skin("dunkel", s, z0 + 0.03, z1 - 0.03, 0.0, u1 - 0.02, 0.004, 0.004)
        zm = (z0 + z1) / 2
        x, y, _ = self.point(zm, 0.0)
        k.box("stahl", (0.34, 0.02, (z1 - z0) * 0.5), (0, y + 0.004, zm), bev=0.006)
        for s in (-1, 1):
            k.tube("messing", [(s * 0.24, y - 0.01, z0 + 0.12), (s * 0.27, y + 0.006, zm), (s * 0.18, y - 0.01, z1 - 0.1)], 0.014, 6)

    def doors(self, z0, z1, u0=0.43, u1=0.79, m="lack"):
        """Türen beidseits als eigene Bleche, dahinter der dunkle Rahmen."""
        k = self.k
        for s in (-1, 1):
            name = "lr"[s > 0] + "2_tuer%d" % round(abs(z0 * 10))
            k.on(name, self.skin, m, s, z0, z1, u0, u1, 0.02, 0.012)
            self.skin("dunkel", s, z0 + 0.03, z1 - 0.03, u0 + 0.01, u1 - 0.01, 0.004, 0.004)
            x, y, z = self.point(z1 - 0.16, 0.5, 0.034)
            k.on(name, k.box, "stahl", (0.03, 0.03, 0.14), (s * x, y, z), bev=0.01)

    def plate(self, z0, z1, u0, u1, m="rost", gap=0.036, both=True):
        for s in ((-1, 1) if both else (1,)):
            self.k.on("lr"[s > 0] + "1_blech%d" % round(abs(z0 * 10)), self.plate1, s, z0, z1, u0, u1, m, gap)

    def armor(self, stage, spots, m="stahl"):
        """Panzerung aus dem Ausbau: dicke, vernietete Platten, die ab der Stufe stage sichtbar werden."""
        for z0, z1, u0, u1 in spots:
            for s in (-1, 1):
                self.k.on("a%d_panzer" % stage, self.plate1, s, z0, z1, u0, u1, m, 0.058)

    def plate1(self, s, z0, z1, u0, u1, m, gap):
        """Aufgenietetes Panzerblech, das der Karosserie folgt."""
        k = self.k
        for s in (s,):
            rows = []
            for i in range(5):
                z = z0 + (z1 - z0) * i / 4
                rows.append([(s * p[0], p[1], p[2]) for p in (self.point(z, u0 + (u1 - u0) * j / 5, gap) for j in range(6))])
            k.loft(m, rows, 0.016, 30)
            pts = []
            for i in range(5):
                z = z0 + 0.04 + (z1 - z0 - 0.08) * i / 4
                for u in (u0 + (u1 - u0) * 0.06, u1 - (u1 - u0) * 0.06):
                    p = self.point(z, u, gap + 0.012)
                    pts.append((s * p[0], p[1], p[2]))
            k.rivets(pts, 0.016)


def cabin(k, base, roof, wb, wr, yb, yr, m="lack", pillar=0.04, b_post=(0.45,), crown=0.035, bow=0.09):
    """Fahrgastzelle: base/roof = (z vorn, z hinten) unten und oben, wb/wr = halbe Breiten."""
    def ring(t, grow=0.0):
        z0, z1 = base[0] + (roof[0] - base[0]) * t, base[1] + (roof[1] - base[1]) * t
        w = wb + (wr - wb) * t ** 1.15 + grow
        y = yb + (yr - yb) * t
        c = 0.13
        pts = []
        for i in range(9):  # Front, leicht gewölbt
            u = -1 + i / 4
            pts.append((u * (w - c), y, z0 - grow - bow * (1 - u * u) - 0.0))
        pts.append((w - c * 0.3, y, z0 - grow + c * 0.35))
        for i in range(9):
            pts.append((w + 0.012 * math.sin(math.pi * i / 8), y, z0 + c + (z1 - z0 - 2 * c) * i / 8))
        pts.append((w - c * 0.3, y, z1 + grow - c * 0.35))
        for i in range(9):
            u = 1 - i / 4
            pts.append((u * (w - c), y, z1 + grow + bow * 0.5 * (1 - u * u)))
        pts.append((-w + c * 0.3, y, z1 + grow - c * 0.35))
        for i in range(9):
            pts.append((-w - 0.012 * math.sin(math.pi * i / 8), y, z1 - c - (z1 - z0 - 2 * c) * i / 8))
        pts.append((-w + c * 0.3, y, z0 - grow + c * 0.35))
        return pts

    bm = bmesh.new()
    rows = [[bm.verts.new(k.V(*p)) for p in ring(i / 7 * 0.985)] for i in range(8)]
    n = len(rows[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rows[-1])
    k.add(bm, "glas", 40)
    # Dach mit Wölbung und Regenrinne
    bm = bmesh.new()
    c = (0, 0, (roof[0] + roof[1]) / 2)
    rings = []
    for t, h in ((1.0, -0.055), (1.0, 0.0), (0.93, 0.022), (0.6, 0.022 + crown * 0.8), (0.25, 0.022 + crown)):
        g = 0.018
        rings.append([bm.verts.new(k.V(p[0] * t, yr + h, c[2] + (p[2] - c[2]) * t)) for p in ring(1.0, g)])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    bm.faces.new(rings[-1])
    k.add(bm, m, 35)
    # Säulen, Rahmen und Dichtungen
    def post(i, rad, mm=m):
        k.tube(mm, [ring(j / 6, 0.004)[i % n] for j in range(7)], rad, 8, steps=1)
    for i in (9, 19, 29, 39):
        post(i, pillar)
    for b in b_post:
        post(10 + round(8 * b), pillar * 0.95)
        post(30 + round(8 * (1 - b)), pillar * 0.95)
    low = ring(0.0, 0.01)
    k.tube(m, low, pillar * 0.75, 8, True, 1)
    k.tube("dunkel", ring(0.045, 0.022), 0.012, 6, True, 1)
    return ring


def slats(k, ring, idx, ts, m="rost", rad=0.028):
    """Gitterstäbe vor Scheiben, idx = Ringpunkte."""
    n = len(ring(0))
    for t in ts:
        k.tube(m, [ring(t, 0.05)[i % n] for i in idx], rad, 6, steps=1)


def grille(k, ring, stage, idx, ts, rad=0.017):
    """Schutz vor den Scheiben: Stufe 1 feines Drahtgitter, Stufe 4 dicke Stäbe, Stufe 5 Platten mit Sehschlitz."""
    n = len(ring(0))
    if idx[0] == 10:
        grille(k, ring, stage, range(0, 9), ts, rad)
    lo, hi = ts[0], ts[-1]
    fine = [lo + (hi - lo) * i / 6 for i in range(7)]
    for t in fine:
        k.on("a1_gitter", k.tube, "dunkel", [ring(t, 0.045)[i % n] for i in idx], 0.0065, 4, steps=1)
    pts = list(idx)
    for a, b in zip(pts, pts[1:]):
        for q in (0.0, 0.5):
            row = []
            for t in (lo, (lo + hi) / 2, hi):
                p0, p1 = ring(t, 0.047)[a % n], ring(t, 0.047)[b % n]
                row.append(tuple(p0[c] + (p1[c] - p0[c]) * q for c in range(3)))
            k.on("a1_gitter", k.tube, "dunkel", row, 0.0065, 4, steps=1)
    for t0, t1, m in ((lo - 0.06, lo + (hi - lo) * 0.40, "stahl"), (lo + (hi - lo) * 0.62, hi + 0.05, "stahl")):
        k.on("a5_schlitz", k.loft, m, [[ring(t, 0.06)[i % n] for i in pts] for t in (t0, (t0 + t1) / 2, t1)], 0.022, 30)
        k.on("a5_schlitz", k.rivets, [ring(t, 0.075)[i % n] for t in (t0 + 0.05, t1 - 0.05) for i in pts[1:-1]], 0.015)
    for t in ts:
        k.on("a%d_panzer" % stage, k.tube, "stahl", [ring(t, 0.075)[i % n] for i in idx], rad, 6, steps=1)
    for i in list(idx)[1:-1:2]:
        k.on("a%d_panzer" % stage, k.tube, "stahl", [ring(t, 0.078)[i % n] for t in (ts[0], (ts[0] + ts[-1]) / 2, ts[-1])], rad * 0.8, 5, steps=1)


def seats(k, z, y, w=0.36):
    for s in (-1, 1):
        k.box("dunkel", (0.44, 0.14, 0.46), (s * w, y, z), bev=0.05, seg=3)
        k.box("dunkel", (0.44, 0.62, 0.13), (s * w, y + 0.32, z + 0.26), (14, 0, 0), 0.05, seg=3)


def headlamp(k, x, y, z, r=0.1):
    k.lathe("stahl", [(r * 1.18, -0.1), (r * 1.2, 0.0), (r * 1.12, 0.025), (r, 0.02), (r * 0.8, -0.03), (0, -0.05)], (x, y, z), (-90, 0, 0), 22)
    k.lathe("licht", [(0, -0.02), (r * 0.96, 0.008), (r * 0.6, 0.028), (0, 0.036)], (x, y, z), (-90, 0, 0), 22)


def tail(k, x, y, z, w=0.16, h=0.09):
    k.box("dunkel", (w + 0.03, h + 0.03, 0.04), (x, y, z), bev=0.012)
    k.box("rueck", (w, h, 0.04), (x, y, z + 0.012), bev=0.012)


def pipes(k, x, y, z0, z1, rad=0.045, up=0.0):
    pts = [(x * 0.75, y + 0.02, z0 - 0.15), (x, y, z0), (x, y, (z0 + z1) / 2), (x, y, z1)]
    if up:
        pts += [(x, y + up * 0.5, z1 + 0.12), (x, y + up, z1 + 0.16)]
    k.tube("rost", pts, rad, 12)
    a = pts[-1]
    k.lathe("dunkel", [(rad * 1.3, -0.1), (rad * 1.35, 0.03), (rad * 1.1, 0.03), (rad * 0.8, -0.06), (0, -0.06)], a, (0 if up else 90, 0, 0), 14)


def jerry(k, x, y, z, m="lack2", ry=0):
    k.box(m, (0.16, 0.4, 0.31), (x, y, z), (0, ry, 0), 0.035, seg=3)
    k.tube(m, [(x, y + 0.2, z - 0.09), (x, y + 0.26, z - 0.05), (x, y + 0.26, z + 0.08), (x, y + 0.2, z + 0.12)], 0.016, 6)
    k.cyl("stahl", 0.03, 0.05, (x, y + 0.21, z - 0.12), (20, 0, 0), 10)


def spare(k, x, y, z, r, w, rot):
    """Reserverad in einfacher Form."""
    s = r
    k.lathe("gummi", [(0.6 * s, -w * 0.4), (0.8 * s, -w * 0.5), (0.95 * s, -w * 0.42), (s, -w * 0.3), (s, w * 0.3), (0.95 * s, w * 0.42), (0.8 * s, w * 0.5), (0.6 * s, w * 0.4)], (x, y, z), rot, 30)
    k.lathe("felge", [(0.62 * s, -w * 0.4), (0.55 * s, -w * 0.2), (0.4 * s, -w * 0.1), (0.2 * s, w * 0.12), (0, w * 0.14)], (x, y, z), rot, 24)
    for i in range(18):
        a = math.tau * i / 18
        M = Matrix.Translation(k.V(x, y, z)) @ k.rot(*rot) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((s * 1.0, 0, 0))
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1, matrix=M @ Matrix.Diagonal((0.05, s * 0.2, w * 0.86, 1)))
        k.add(bm, "gummi", 30)


def under(k, r, width, axles, z0, z1, y=None):
    """Unterboden: Rahmen, Achsen, Dreiecklenker, Federbeine, Motorwanne."""
    y = r + 0.05 if y is None else y
    for s in (-1, 1):
        k.box("dunkel", (0.09, 0.12, z1 - z0), (s * 0.42, y + 0.04, (z0 + z1) / 2), bev=0.01)
    for z in axles:
        k.cyl("dunkel", 0.05, width - 0.1, (0, r, z), (0, 0, 90), 12)
        k.lathe("dunkel", [(0, -0.15), (0.12, -0.1), (0.15, 0), (0.12, 0.1), (0, 0.15)], (0, r, z), (0, 0, 90), 14)
        for s in (-1, 1):
            for dz in (-0.2, 0.2):
                k.tube("stahl", [(s * 0.4, y, z + dz), (s * (width / 2 - 0.22), r - 0.03, z)], 0.022, 7)
            x = s * (width / 2 - 0.3)
            k.cyl("lack2", 0.035, 0.42, (x, r + 0.24, z + 0.05), (0, 0, s * 14), 10)
            for i in range(6):
                k.ring("stahl", 0.062, 0.011, (x - s * 0.0, r + 0.1 + i * 0.055, z + 0.05), (0, 0, s * 14), 12)
    k.box("dunkel", (0.62, 0.2, 0.8), (0, y + 0.02, axles[0] + 0.1), bev=0.06, top=(1.15, 1.1))


def bullbar(k, w, y0, y1, z, m="stahl", rad=0.035, mid=2):
    for s in (-1, 1):
        k.tube(m, [(s * w * 0.35, y0 - 0.04, z + 0.22), (s * w * 0.42, y0, z), (s * w * 0.4, y1, z + 0.03), (0, y1 + 0.02, z - 0.02)], rad, 10)
        k.tube(m, [(s * w * 0.42, y0 + 0.05, z), (s * w * 0.95, y0 + 0.08, z + 0.08), (s * w * 1.0, y0 + 0.1, z + 0.42)], rad, 10)
    for i in range(mid):
        y = y0 + (y1 - y0) * (i + 0.7) / (mid + 0.5)
        k.tube(m, [(-w * 0.41, y, z), (0, y, z - 0.03), (w * 0.41, y, z)], rad * 0.75, 8)


def mg(k, x, y, z, s=0.85):
    n = len(k.parts)
    k.gun(0.0001, 0, 0)
    M = Matrix.Translation(k.V(x, y, z)) @ Matrix.Scale(s, 4)
    O = Matrix.Translation(k.V(0, 0, 0)).inverted()
    for p in k.parts[n:]:
        p.data.transform(M @ O)
    k.cyl("stahl", 0.05, 0.16, (x, y - 0.17, z), (0, 0, 0), 10)


# ------------------------------------------------------------ die Wagen

def wespe(k):
    """Rallye-Kompaktwagen: kurz, breit gestellt, Dachlampen, offene Heckklappe mit Reserverad."""
    r = 0.42
    k.ground(0.45 + 0.1 + r)
    b = Body(k, [(-1.86, 0.70), (-1.6, 0.80), (-1.0, 0.845), (0.6, 0.85), (1.4, 0.84), (1.78, 0.76)],
             [(-1.86, 0.52), (-1.5, 0.44), (1.3, 0.44), (1.78, 0.56)],
             [(-1.86, 0.80), (-1.4, 0.88), (-0.6, 0.95), (1.2, 1.0), (1.78, 0.98)],
             [(-1.86, 0.84), (-1.55, 0.93), (-0.72, 1.04), (0.0, 1.06), (1.5, 1.06), (1.78, 1.0)])
    b.wheel_y = r
    b.build((-1.18, 1.2), r + 0.1)
    b.doors(-0.55, 0.52)
    b.hood(-1.52, -0.8)
    b.seam((-1.74, 0.3), (-0.8, 0.3))
    b.seam((-0.78, 0.0), (-0.78, 0.36))
    b.seam((-1.7, 0.66), (1.7, 0.66), "dunkel", 0.016)
    b.plate(-0.5, 0.45, 0.6, 0.82)
    ring = cabin(k, (-0.86, 1.62), (-0.18, 1.12), 0.74, 0.60, 1.03, 1.52, b_post=(0.42,))
    slats(k, ring, range(19, 30), (0.3, 0.55, 0.8), "dunkel", 0.016)
    slats(k, ring, range(0, 10), (0.88,), "lack", 0.05)
    # Front: Grill, Lampen, Haubenhutze
    k.box("dunkel", (1.0, 0.13, 0.05), (0, 0.74, -1.85), bev=0.02)
    for i in range(3):
        k.box("stahl", (0.98, 0.012, 0.05), (0, 0.70 + i * 0.04, -1.868), bev=0.004, seg=1)
    for s in (-1, 1):
        headlamp(k, s * 0.56, 0.745, -1.86, 0.082)
        headlamp(k, s * 0.2, 0.64, -1.97, 0.1)
        tail(k, s * 0.6, 0.86, 1.78)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.86, -1.18, r + 0.09, 0.2, "stahl", r)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.86, 1.2, r + 0.09, 0.2, "stahl", r)
        k.box("gummi", (0.24, 0.3, 0.02), (s * 0.82, 0.38, 1.74), (-6, 0, 0), 0.005)
        mg(k, s * 0.62, 1.12, -1.05, 0.7)
        k.tube("dunkel", [(s * 0.76, 1.1, -0.62), (s * 0.9, 1.15, -0.62)], 0.014, 6)
        k.on("lr"[s > 0] + "1_spiegel", k.box, "dunkel", (0.07, 0.11, 0.17), (s * 0.95, 1.17, -0.62), bev=0.03, seg=3)
    k.on("v2_haube", k.box, "lack2", (0.5, 0.11, 0.5), (0, 1.05, -1.16), (4, 0, 0), 0.04, top=(0.8, 0.8), seg=3)
    k.on("v2_haube", k.box, "dunkel", (0.4, 0.06, 0.04), (0, 1.06, -1.42), (4, 0, 0), 0.01)
    k.on("v1_buegel", bullbar, k, 0.72, 0.42, 0.66, -2.0)
    k.tube("stahl", [(-0.6, 0.5, 1.9), (0, 0.48, 1.95), (0.6, 0.5, 1.9)], 0.04, 10)
    # Dach: Lampenbalken, Träger, Kanister
    k.box("dunkel", (1.0, 0.04, 0.06), (0, 1.62, -0.16), bev=0.01)
    for x in (-0.38, -0.13, 0.13, 0.38):
        headlamp(k, x, 1.67, -0.2, 0.085)
    for x in (-0.5, 0.5):
        k.tube("stahl", [(x, 1.56, 0.05), (x, 1.64, 0.1), (x, 1.64, 1.02), (x, 1.55, 1.1)], 0.018, 7)
    for z in (0.15, 0.45, 0.75, 1.0):
        k.tube("stahl", [(-0.5, 1.64, z), (0.5, 1.64, z)], 0.014, 6)
    k.on("h2_kanister", jerry, k, -0.3, 1.86, 0.35)
    k.on("h2_kanister", jerry, k, -0.1, 1.86, 0.35, "rost")
    k.on("h2_gepaeck", k.cyl, "plane", 0.13, 0.75, (0.25, 1.78, 0.7), (90, 0, 0), 18, 0.05)
    k.on("h1_ersatzrad", spare, k, 0, 1.18, 1.74, 0.36, 0.2, (68, 0, 0))
    k.on("h2_auspuff", pipes, k, 0.45, 0.42, 0.6, 1.92, 0.05)
    k.tube("dunkel", [(-0.62, 1.55, 1.0), (-0.66, 2.35, 1.12)], 0.006, 5)
    b.armor(2, [(-0.62, -0.02, 0.44, 0.74), (0.02, 0.6, 0.44, 0.74)])
    b.armor(4, [(0.62, 0.8, 0.44, 0.72), (-0.72, -0.64, 0.44, 0.72)], "rost")
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))
    under(k, r, 1.72, (-1.18, 1.2), -1.7, 1.65)


def dromedar(k):
    """Kantiger Geländewagen: steile Scheiben, Schnorchel, Dachkorb, Reserverad hinten."""
    r = 0.5
    k.ground(0.6 + 0.1 + r)
    w = 0.86
    b = Body(k, [(-2.02, 0.80), (-1.9, w), (1.9, w), (2.0, 0.84)], [(-2.02, 0.72), (-1.6, 0.62), (1.6, 0.62), (2.0, 0.7)],
             [(-2.02, 1.18), (-0.8, 1.24), (2.0, 1.24)], [(-2.02, 1.22), (-1.85, 1.28), (-0.7, 1.31), (2.0, 1.3)], square=1.0, tuck=0.97)
    b.wheel_y = r
    b.build((-1.3, 1.32), r + 0.12)
    b.doors(-0.62, 0.22)
    b.doors(0.24, 0.9)
    b.hood(-1.9, -0.78)
    for u in (0.66,):
        b.seam((-1.95, u), (1.95, u), "lack", 0.014)
    b.seam((-0.72, 0.0), (-0.72, 0.4))
    b.seam((-1.95, 0.32), (-0.72, 0.32))
    b.plate(0.28, 0.88, 0.45, 0.8, "stahl")
    ring = cabin(k, (-0.78, 1.96), (-0.55, 1.9), 0.80, 0.74, 1.29, 1.86, b_post=(0.35, 0.62), pillar=0.05, crown=0.02, bow=0.03)
    slats(k, ring, range(0, 10), (0.25, 0.75), "rost", 0.022)
    slats(k, ring, range(15, 20), (0.2, 0.4, 0.6, 0.8), "stahl", 0.014)
    slats(k, ring, range(29, 35), (0.2, 0.4, 0.6, 0.8), "stahl", 0.014)
    # Kühlermaske mit senkrechten Stäben
    k.box("dunkel", (0.86, 0.34, 0.05), (0, 1.0, -2.02), bev=0.03)
    for i in range(9):
        k.box("lack", (0.035, 0.32, 0.05), (-0.36 + i * 0.09, 1.0, -2.045), bev=0.008, seg=1)
    for s in (-1, 1):
        headlamp(k, s * 0.6, 1.02, -2.03, 0.115)
        k.box("rueck", (0.1, 0.06, 0.03), (s * 0.64, 1.2, -2.0), bev=0.01)
        tail(k, s * 0.72, 1.05, 2.0, 0.1, 0.2)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.9, -1.3, r + 0.11, 0.24, "dunkel", r)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.9, 1.32, r + 0.11, 0.24, "dunkel", r)
        k.tube("stahl", [(s * 0.92, 0.58, -0.75), (s * 0.98, 0.52, -0.6), (s * 0.98, 0.52, 0.6), (s * 0.92, 0.58, 0.75)], 0.04, 10)
        mg(k, s * 0.66, 1.46, -1.35, 0.8)
        k.tube("dunkel", [(s * 0.84, 1.42, -0.62), (s * 1.0, 1.46, -0.66)], 0.016, 6)
        k.on("lr"[s > 0] + "1_spiegel", k.box, "dunkel", (0.05, 0.22, 0.15), (s * 1.04, 1.5, -0.66), bev=0.02)
        k.box("rost", (0.3, 0.09, 1.3), (s * 0.5, 2.05, 0.75), bev=0.02) if s > 0 else None
    k.on("v1_buegel", k.box, "stahl", (1.75, 0.2, 0.18), (0, 0.72, -2.2), bev=0.03)
    k.cyl("dunkel", 0.075, 0.4, (0, 0.88, -2.2), (0, 0, 90), 16)
    for i in range(7):
        k.ring("seil", 0.08, 0.011, (-0.12 + i * 0.04, 0.88, -2.2), (0, 0, 90), 14)
    for s in (-1, 1):
        k.on("v1_buegel", k.tube, "stahl", [(s * 0.32, 0.72, -2.3), (s * 0.34, 1.22, -2.26), (0, 1.26, -2.27)], 0.038, 10)
        k.ring("rost", 0.055, 0.016, (s * 0.6, 0.68, -2.32), (0, 90, 0), 10)
    # Schnorchel, Haubenverschlüsse, Dachkorb
    k.tube("dunkel", [(0.84, 1.2, -1.0), (0.92, 1.3, -0.8), (0.86, 1.62, -0.7), (0.8, 1.98, -0.6)], 0.045, 12)
    k.box("dunkel", (0.13, 0.17, 0.11), (0.8, 2.04, -0.62), bev=0.03)
    for y in (1.98, 2.12):
        pts = [(-0.76, y, -0.5), (0.76, y, -0.5), (0.76, y, 1.85), (-0.76, y, 1.85)]
        for a, c in zip(pts, pts[1:] + pts[:1]):
            k.tube("stahl", [a, c], 0.017, 7)
    for i in range(8):
        k.tube("stahl", [(-0.76, 1.98, -0.45 + i * 0.32), (0.76, 1.98, -0.45 + i * 0.32)], 0.012, 6)
        for s in (-1, 1):
            k.tube("stahl", [(s * 0.76, 1.94, -0.45 + i * 0.32), (s * 0.76, 2.12, -0.45 + i * 0.32)], 0.012, 6)
    for i in range(3):
        k.on("h2_kanister", jerry, k, -0.56 + i * 0.2, 2.2, -0.2, ("lack2", "rost", "lack2")[i])
    k.on("h2_gepaeck", k.box, "plane", (0.85, 0.24, 0.7), (-0.25, 2.12, 0.55), bev=0.1, seg=4)
    k.on("h2_gepaeck", k.cyl, "plane", 0.12, 1.2, (-0.1, 2.12, 1.35), (0, 0, 90), 18, 0.05)
    for x in (-0.55, -0.2, 0.2, 0.55):
        headlamp(k, x, 2.12, -0.56, 0.08)
    k.on("h1_ersatzrad", spare, k, 0.15, 1.3, 2.16, 0.46, 0.26, (90, 0, 0))
    k.tube("stahl", [(-0.75, 0.7, 2.1), (0.75, 0.7, 2.1)], 0.05, 10)
    k.on("h2_auspuff", pipes, k, -0.5, 0.52, 1.0, 2.15, 0.045)
    b.armor(2, [(-0.64, 0.04, 0.42, 0.78), (0.08, 0.72, 0.42, 0.78)])
    b.armor(4, [(-1.9, -1.86, 0.42, 0.7), (1.84, 1.9, 0.42, 0.7)], "rost")
    grille(k, ring, 4, range(10, 16), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(34, 39), (0.2, 0.42, 0.64, 0.86))
    under(k, r, 1.8, (-1.3, 1.32), -1.9, 1.9)


def glutofen(k):
    """Pick-up mit liegendem Brennstofftank, Schläuchen und Flammenlanze auf dem Dach."""
    r = 0.5
    k.ground(0.6 + 0.1 + r)
    b = Body(k, [(-2.4, 0.80), (-2.2, 0.90), (-1.2, 0.93), (2.2, 0.93), (2.42, 0.90)], [(-2.4, 0.68), (-2.0, 0.6), (2.0, 0.6), (2.42, 0.66)],
             [(-2.4, 1.06), (-1.0, 1.16), (2.42, 1.16)], [(-2.4, 1.10), (-2.2, 1.17), (-0.95, 1.25), (2.42, 1.22)], square=0.6, tuck=0.95)
    b.wheel_y = r
    ob = b.build((-1.55, 1.5), r + 0.13)
    b.cut(ob, k.box("dunkel", (1.56, 0.7, 1.86), (0, 1.32, 1.4), bev=0.0))
    b.doors(-0.8, 0.18)
    b.hood(-2.2, -1.02)
    b.seam((-0.98, 0.0), (-0.98, 0.42))
    b.seam((-2.25, 0.3), (-0.98, 0.3))
    b.seam((0.36, 0.38), (0.36, 0.82))
    b.seam((-2.3, 0.6), (2.35, 0.6), "stahl", 0.018)
    b.plate(-0.72, 0.1, 0.62, 0.84, "rost")
    b.plate(0.45, 0.95, 0.42, 0.7, "lack2")
    ring = cabin(k, (-1.0, 0.34), (-0.45, 0.22), 0.82, 0.68, 1.23, 1.80, b_post=(), pillar=0.05)
    slats(k, ring, range(0, 10), (0.12, 0.3, 0.92), "rost", 0.03)
    slats(k, ring, range(20, 30), (0.3, 0.55, 0.8), "stahl", 0.016)
    # Front
    k.box("dunkel", (1.2, 0.26, 0.05), (0, 0.93, -2.4), bev=0.03)
    for i in range(4):
        k.box("stahl", (1.18, 0.022, 0.05), (0, 0.84 + i * 0.06, -2.425), bev=0.006, seg=1)
    for s in (-1, 1):
        k.box("stahl", (0.25, 0.2, 0.05), (s * 0.68, 0.93, -2.38), bev=0.03)
        headlamp(k, s * 0.68, 0.93, -2.39, 0.085)
        tail(k, s * 0.84, 0.98, 2.42, 0.1, 0.2)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.96, -1.55, r + 0.12, 0.26, "lack", r)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.96, 1.5, r + 0.12, 0.26, "lack", r)
        mg(k, s * 0.68, 1.36, -1.6, 0.8)
        k.on("h2_auspuff", pipes, k, s * 0.72, 1.24, 0.42, 0.44, 0.05, 0.8)
        k.tube("dunkel", [(s * 0.86, 1.34, -0.75), (s * 1.04, 1.38, -0.78)], 0.016, 6)
        k.on("lr"[s > 0] + "1_spiegel", k.box, "dunkel", (0.06, 0.24, 0.16), (s * 1.08, 1.42, -0.78), bev=0.02)
    k.on("v1_buegel", k.box, "rost", (1.9, 0.24, 0.16), (0, 0.68, -2.55), bev=0.03)
    for i in range(7):
        k.on("v1_buegel", k.lathe, "stahl", [(0.06, 0), (0.045, 0.12), (0, 0.3)], (-0.78 + i * 0.26, 0.68, -2.62), (-90, 0, 0), 10)
    k.box("stahl", (1.8, 0.16, 0.12), (0, 0.66, 2.5), bev=0.03)
    k.on("v2_haube", k.box, "lack2", (0.56, 0.12, 0.7), (0, 1.26, -1.6), (3, 0, 0), 0.04, top=(0.85, 0.8), seg=3)
    # Tank auf der Ladefläche
    k.lathe("lack2", [(0, -0.92), (0.2, -0.9), (0.36, -0.82), (0.44, -0.66), (0.45, 0.66), (0.36, 0.82), (0.2, 0.9), (0, 0.92)], (0, 1.5, 1.42), (90, 0, 0), 34, 60)
    for z in (0.8, 1.42, 2.04):
        k.ring("stahl", 0.455, 0.024, (0, 1.5, z), (90, 0, 0), 30)
        k.box("stahl", (1.0, 0.3, 0.08), (0, 1.14, z), bev=0.02)
    k.cyl("stahl", 0.12, 0.12, (0, 1.97, 1.2), (0, 0, 0), 18)
    k.ring("messing", 0.1, 0.016, (0, 2.08, 1.2), n=18)
    k.lathe("messing", [(0, -0.03), (0.08, -0.03), (0.085, 0.02), (0, 0.025)], (0.16, 1.98, 1.55), (60, 0, 0), 18)
    k.tube("gummi", [(0.1, 1.97, 1.15), (0.34, 2.15, 0.75), (0.3, 2.1, 0.25), (0.12, 1.98, -0.05)], 0.04, 10, steps=6)
    k.tube("gummi", [(-0.12, 1.97, 1.15), (-0.36, 2.1, 0.7), (-0.28, 2.06, 0.2), (-0.1, 1.98, -0.05)], 0.03, 9, steps=6)
    for i in range(3):
        k.cyl("rost", 0.1, 0.62, (0.62 * (1 if i % 2 else -1), 1.36, 1.0 + i * 0.4), (0, 0, 0), 16, 0.04)
    # Flammenlanze
    k.box("stahl", (0.34, 0.12, 0.5), (0, 1.92, -0.12), bev=0.03)
    k.cyl("dunkel", 0.075, 1.0, (0, 2.03, -0.55), (90, 0, 0), 18)
    k.cyl("rost", 0.1, 0.34, (0, 2.03, -1.0), (90, 0, 0), 18)
    k.lathe("dunkel", [(0.09, 0), (0.13, 0.12), (0.12, 0.13), (0.07, 0.02)], (0, 2.03, -1.16), (-90, 0, 0), 18)
    k.tube("messing", [(0.1, 2.03, -0.3), (0.13, 1.98, -0.9), (0.06, 1.93, -1.2)], 0.013, 6)
    b.armor(2, [(-0.86, -0.3, 0.42, 0.8), (-0.26, 0.26, 0.42, 0.8)])
    b.armor(4, [(0.4, 0.82, 0.42, 0.8), (2.18, 2.34, 0.42, 0.8)], "rost")
    grille(k, ring, 4, range(10, 19), (0.25, 0.5, 0.75))
    grille(k, ring, 4, range(30, 39), (0.25, 0.5, 0.75))
    under(k, r, 1.9, (-1.55, 1.5), -2.3, 2.3)


def amboss(k):
    """Schwerer Sechsrad-Laster mit Haube, Schneepflug-Schild aus Stahlplatten und Druckkanone."""
    r = 0.62
    k.ground(0.8 + 0.1 + r)
    b = Body(k, [(-2.95, 0.66), (-2.75, 0.74), (-1.3, 0.82), (-1.2, 0.84)], [(-2.95, 0.98), (-1.2, 0.95)],
             [(-2.95, 1.52), (-1.2, 1.66)], [(-2.95, 1.60), (-2.7, 1.69), (-1.2, 1.80)], square=0.55, tuck=1.0)
    b.wheel_y = r
    b.build((), r)
    b.hood(-2.7, -1.35)
    b.seam((-2.8, 0.36), (-1.25, 0.36))
    for i in range(6):
        b.seam((-2.3 + i * 0.12, 0.52), (-2.3 + i * 0.12, 0.72), "dunkel", 0.016)
    c = Body(k, [(-1.25, 1.02), (-1.1, 1.08), (0.25, 1.1), (0.4, 1.06)], [(-1.25, 0.9), (0.4, 0.9)], [(-1.25, 1.72), (0.4, 1.74)], [(-1.25, 1.76), (0.4, 1.78)], square=1.0, tuck=0.97)
    c.wheel_y = r
    c.build((), r, 16)
    c.doors(-1.02, 0.05)
    c.plate(-0.9, -0.05, 0.62, 0.86, "rost")
    ring = cabin(k, (-1.22, 0.36), (-1.0, 0.3), 1.02, 0.94, 1.75, 2.42, b_post=(0.78,), pillar=0.06, bow=0.06)
    slats(k, ring, range(0, 10), (0.15, 0.32, 0.68, 0.85), "rost", 0.034)
    # Kühler, Lampen, Kotflügel
    k.box("stahl", (1.22, 0.66, 0.06), (0, 1.26, -2.96), bev=0.03)
    k.box("dunkel", (1.08, 0.54, 0.05), (0, 1.26, -2.985), bev=0.02)
    for i in range(11):
        k.box("stahl", (0.03, 0.52, 0.05), (-0.48 + i * 0.096, 1.26, -3.01), bev=0.008, seg=1)
    for s in (-1, 1):
        for i in range(3):
            pass
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 1.05, -2.05, r + 0.14, 0.52, "lack", r)
        headlamp(k, s * 0.98, 1.28, -2.62, 0.13)
        k.tube("stahl", [(s * 0.75, 1.2, -2.5), (s * 0.98, 1.2, -2.52)], 0.03, 8)
        for z in (1.35, 2.62):
            k.on("lr"[s > 0] + "3_kot%d" % round(z * 10), k.fender, s * 1.05, z, r + 0.13, 0.54, "stahl", r)
        k.box("stahl", (0.34, 0.07, 1.2), (s * 1.08, 0.78, -0.45), bev=0.02)
        k.cyl("lack2", 0.29, 1.1, (s * 0.98, 0.9, 0.3), (90, 0, 0), 24, 0.06)
        for z in (-0.02, 0.62):
            k.ring("stahl", 0.298, 0.016, (s * 0.98, 0.9, z), (90, 0, 0), 22)
        k.tube("rost", [(s * 1.0, 0.98, 0.55), (s * 1.06, 1.4, 0.52), (s * 1.06, 2.6, 0.52), (s * 1.06, 2.82, 0.64)], 0.075, 14)
        k.cyl("stahl", 0.105, 0.75, (s * 1.06, 1.95, 0.52), (0, 0, 0), 18)
        mg(k, s * 0.92, 1.98, -1.75, 1.0)
        k.tube("stahl", [(s * 0.76, 1.6, -1.75), (s * 0.92, 1.8, -1.75)], 0.035, 8)
        k.tube("dunkel", [(s * 1.05, 2.3, -1.1), (s * 1.32, 2.34, -1.16), (s * 1.32, 1.84, -1.16), (s * 1.05, 1.8, -1.1)], 0.016, 6)
        k.on("lr"[s > 0] + "1_spiegel", k.box, "dunkel", (0.05, 0.42, 0.2), (s * 1.33, 2.08, -1.16), bev=0.02)
        tail(k, s * 0.9, 1.0, 3.12, 0.22, 0.1)
    # Räumschild aus Platten
    for s in (-1, 1):
        k.on("v2_schild", k.loft, "rost", [[(s * x, y, -3.25 - (1 - abs(x) / 1.3) * 0.55 - math.sin((y - 0.4) * 2.6) * 0.09 + 0.12) for y in (0.36, 0.55, 0.75, 0.95, 1.12)] for x in (0.02, 0.35, 0.68, 1.0, 1.3)], 0.045, 40)
        for x in (0.3, 0.75, 1.15):
            k.on("v2_schild", k.tube, "stahl", [(s * x, 0.4, -3.2 - (1 - x / 1.3) * 0.5), (s * x, 1.08, -3.2 - (1 - x / 1.3) * 0.5)], 0.035, 7)
        k.tube("stahl", [(s * 0.6, 0.7, -3.3), (s * 0.45, 0.9, -2.7)], 0.07, 10)
    # Pritsche mit Bordwänden, Ladung und Druckkanone
    k.box("holz", (2.2, 0.1, 2.75), (0, 1.32, 1.78), bev=0.02)
    for s in (-1, 1):
        for i in range(4):
            k.on("lr"[s > 0] + "2_bord", k.box, "lack", (0.06, 0.5, 0.62), (s * 1.08, 1.6, 0.8 + i * 0.68), bev=0.015)
            k.box("stahl", (0.09, 0.6, 0.06), (s * 1.09, 1.58, 0.47 + i * 0.68), bev=0.012)
    k.on("h1_klappe", k.box, "lack", (2.2, 0.5, 0.06), (0, 1.6, 3.14), bev=0.015)
    k.lathe("lack2", [(0, -0.75), (0.3, -0.7), (0.42, -0.5), (0.42, 0.5), (0.3, 0.7), (0, 0.75)], (-0.42, 1.8, 1.9), (90, 0, 0), 28)
    k.lathe("lack2", [(0, -0.75), (0.3, -0.7), (0.42, -0.5), (0.42, 0.5), (0.3, 0.7), (0, 0.75)], (0.42, 1.8, 1.9), (90, 0, 0), 28)
    for x in (-0.42, 0.42):
        for z in (1.55, 2.25):
            k.ring("stahl", 0.428, 0.02, (x, 1.8, z), (90, 0, 0), 26)
    k.tube("gummi", [(-0.42, 1.95, 1.2), (-0.3, 2.45, 0.9), (0, 2.62, 0.55)], 0.06, 10, steps=6)
    k.tube("gummi", [(0.42, 1.95, 1.2), (0.3, 2.45, 0.9), (0, 2.62, 0.55)], 0.06, 10, steps=6)
    k.box("stahl", (0.5, 0.2, 0.7), (0, 2.55, 0.1), bev=0.04)
    k.lathe("dunkel", [(0.13, -0.6), (0.17, -0.55), (0.18, 0.2), (0.24, 0.5), (0.42, 0.82), (0.44, 0.84), (0.4, 0.84), (0.2, 0.5), (0.12, 0.2), (0, 0.2)], (0, 2.78, -0.35), (-90, 0, 0), 28)
    k.on("h1_ersatzrad", spare, k, 0, 1.75, 2.85, 0.5, 0.32, (90, 0, 0))
    c.armor(2, [(-1.1, -0.5, 0.42, 0.84), (-0.46, 0.2, 0.42, 0.84)])
    b.armor(4, [(-2.5, -1.4, 0.44, 0.62)], "rost")
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))
    k.chassis(2.3, 5.9, (-2.05, 1.35, 2.62), 0.86, r, False)


def natter(k):
    """Flacher Keil: niedrige Nase, breite Backen, freiliegender Heckmotor und Stahlflügel."""
    r = 0.42
    k.ground(0.38 + 0.1 + r)
    b = Body(k, [(-2.16, 0.70), (-1.9, 0.82), (-1.2, 0.93), (-0.2, 0.90), (1.0, 0.96), (1.7, 0.97), (2.05, 0.90)],
             [(-2.16, 0.36), (-1.6, 0.32), (1.5, 0.32), (2.05, 0.46)],
             [(-2.16, 0.44), (-1.3, 0.68), (0.0, 0.76), (1.3, 0.86), (2.05, 0.84)],
             [(-2.16, 0.46), (-1.4, 0.68), (-0.7, 0.84), (0.6, 0.90), (1.4, 0.92), (2.05, 0.88)], tuck=0.95)
    b.wheel_y = r
    ob = b.build((-1.32, 1.3), r + 0.09, 52)
    b.cut(ob, k.box("dunkel", (0.92, 0.6, 0.95), (0, 1.05, 1.32), bev=0.0))
    b.doors(-0.42, 0.62)
    b.hood(-1.85, -0.92)
    b.seam((-1.95, 0.28), (-0.62, 0.28))
    b.plate(-0.36, 0.5, 0.64, 0.84)
    b.seam((-2.05, 0.62), (2.0, 0.62), "dunkel", 0.014)
    ring = cabin(k, (-0.86, 0.98), (0.02, 0.6), 0.70, 0.50, 0.85, 1.17, b_post=(), pillar=0.036, bow=0.12, crown=0.025)
    slats(k, ring, range(20, 30), (0.25, 0.5, 0.75), "dunkel", 0.02)
    slats(k, ring, range(0, 10), (0.5,), "rost", 0.022)
    # Motor im Ausschnitt
    k.box("dunkel", (0.62, 0.3, 0.72), (0, 0.8, 1.32), bev=0.05)
    for s in (-1, 1):
        k.box("stahl", (0.2, 0.14, 0.66), (s * 0.2, 0.98, 1.32), (0, 0, s * -28), 0.03)
        for i in range(4):
            z = 1.05 + i * 0.18
            k.tube("messing", [(s * 0.1, 1.0, z), (s * 0.07, 1.12, z), (s * 0.07, 1.22, z)], 0.036, 10)
            k.lathe("stahl", [(0.036, 0), (0.05, 0.05), (0.045, 0.05), (0.03, 0)], (s * 0.07, 1.22, z), (0, 0, 0), 12)
            k.tube("rost", [(s * 0.28, 0.9, z), (s * 0.42, 0.93, z + 0.06), (s * 0.44, 0.84, z + 0.3), (s * 0.36, 0.78, 1.95)], 0.028, 8)
        k.lathe("rost", [(0.06, -0.2), (0.07, 0.1), (0.05, 0.1), (0.04, 0), (0, 0)], (s * 0.34, 0.76, 2.1), (90, 0, 0), 14)
        # Lampen, Einlässe, Flügel
        k.box("dunkel", (0.34, 0.075, 0.12), (s * 0.5, 0.53, -1.96), (22, s * -8, 0), 0.02)
        for x in (0.42, 0.58):
            k.box("licht", (0.12, 0.05, 0.05), (s * x, 0.525, -2.02), (22, s * -8, 0), 0.015)
        k.loft("dunkel", [[(s * 0.955, 0.5, 0.72), (s * 0.965, 0.78, 0.68)], [(s * 1.0, 0.5, 0.98), (s * 1.0, 0.8, 0.98)]], 0.03)
        tail(k, s * 0.62, 0.74, 2.06, 0.34, 0.07)
        k.on("h2_fluegel", k.box, "stahl", (0.03, 0.42, 0.3), (s * 0.6, 1.1, 1.86), (-10, 0, 0), 0.01, top=(1, 0.7))
        k.on("h2_fluegel", k.box, "dunkel", (0.025, 0.2, 0.46), (s * 0.95, 1.33, 1.95), bev=0.01)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.97, -1.32, r + 0.07, 0.12, "lack", r)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 1.0, 1.3, r + 0.07, 0.16, "lack", r)
        mg(k, s * 0.66, 0.86, -0.95, 0.66)
        k.tube("dunkel", [(s * 0.72, 0.92, -0.5), (s * 0.9, 0.98, -0.52)], 0.012, 6)
        k.on("lr"[s > 0] + "1_spiegel", k.box, "dunkel", (0.15, 0.09, 0.09), (s * 0.95, 0.99, -0.52), bev=0.03, seg=3)
    k.on("h2_fluegel", k.box, "lack2", (1.9, 0.035, 0.36), (0, 1.38, 1.95), (-8, 0, 0), 0.012)
    k.on("h2_fluegel", k.box, "lack2", (1.88, 0.03, 0.14), (0, 1.43, 2.12), (-26, 0, 0), 0.01)
    # Rammkeil: zwei Stahlschienen vor der Nase
    for s in (-1, 1):
        k.on("v1_buegel", k.loft, "rost", [[(s * x, y, z - (0.62 - x) * 0.4) for y, z in ((0.26, -2.42), (0.4, -2.36), (0.52, -2.2))] for x in (0.02, 0.22, 0.42, 0.62, 0.82)], 0.035, 40)
        k.on("v1_buegel", k.tube, "stahl", [(s * 0.4, 0.4, -2.4), (s * 0.4, 0.4, -1.9)], 0.04, 9)
    k.box("dunkel", (1.7, 0.05, 0.3), (0, 0.3, -2.1), bev=0.015)
    for i in range(5):
        k.box("dunkel", (0.02, 0.14, 0.4), (-0.6 + i * 0.3, 0.36, 2.0), bev=0.006, seg=1)
    b.armor(2, [(-0.62, 0.0, 0.44, 0.8), (0.04, 0.66, 0.44, 0.8)])
    b.armor(4, [(-0.82, -0.66, 0.44, 0.7), (0.7, 0.78, 0.44, 0.7)], "rost")
    grille(k, ring, 4, range(10, 19), (0.3, 0.55, 0.8))
    grille(k, ring, 4, range(30, 39), (0.3, 0.55, 0.8))
    under(k, r, 1.86, (-1.32, 1.3), -1.9, 1.8, 0.4)


def kojote(k):
    """Offener Rohrrahmen-Buggy: Fachwerk, Schalensitze, Heckmotor, Harpunenwinde auf dem Bügel."""
    r = 0.5
    k.ground(0.5 + 0.1 + r)
    R = 0.032
    m = "lack"
    for s in (-1, 1):
        lo = [(s * 0.34, 0.6, -1.75), (s * 0.62, 0.55, -0.8), (s * 0.7, 0.55, 0.5), (s * 0.5, 0.62, 1.65)]
        hi = [(s * 0.3, 0.82, -1.75), (s * 0.6, 1.02, -0.75), (s * 0.7, 1.02, 0.5), (s * 0.48, 1.08, 1.6)]
        top = [(s * 0.6, 1.02, -0.75), (s * 0.56, 1.72, -0.12), (s * 0.56, 1.78, 0.55), (s * 0.48, 1.08, 1.6)]
        for path in (lo, hi, top):
            k.tube(m, path, R, 10)
        for a, b in ((lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2]), (lo[3], hi[3]), (lo[1], hi[2]), (lo[0], hi[1]), (lo[3], hi[2]), (hi[2], (s * 0.56, 1.78, 0.55)), (hi[1], lo[2]), ((s * 0.56, 1.78, 0.55), (s * 0.6, 0.82, 1.2))):
            k.tube(m, [a, b], R * 0.8, 8)
        # Schwingen, Federbeine
        for z, x0 in ((-1.45, 0.32), (1.3, 0.5)):
            for dz in (-0.22, 0.2):
                k.tube("stahl", [(s * x0, 0.62, z + dz), (s * 0.84, r, z)], 0.026, 8)
            for dz in (-0.1, 0.1):
                k.tube("dunkel", [(s * 0.76, r + 0.04, z + dz), (s * 0.46, 1.12, z + dz + (0.1 if z < 0 else -0.1))], 0.03, 9)
                for i in range(9):
                    t = 0.25 + i * 0.07
                    k.ring("lack2", 0.052, 0.012, (s * (0.76 - 0.3 * t), r + 0.04 + (1.08 - r) * t, z + dz + (0.1 if z < 0 else -0.1) * t), (0, 0, s * 26), 12)
        # Seitenbleche und Lampen
        k.on("lr"[s > 0] + "1_blech", k.loft, "lack2", [[(s * 0.665, 0.6, -0.72), (s * 0.645, 0.98, -0.68)], [(s * 0.725, 0.6, 0.0), (s * 0.725, 1.0, 0.0)], [(s * 0.735, 0.6, 0.46), (s * 0.735, 0.98, 0.46)]], 0.018)
        k.on("lr"[s > 0] + "1_blech", k.rivets, [(s * 0.75, y, z) for y in (0.64, 0.95) for z in (-0.4, -0.1, 0.2, 0.42)], 0.015)
        headlamp(k, s * 0.24, 1.02, -1.62, 0.105)
        k.tube("stahl", [(s * 0.24, 0.84, -1.55), (s * 0.24, 0.98, -1.55)], 0.02, 7)
        tail(k, s * 0.42, 1.02, 1.72, 0.1, 0.08)
        mg(k, s * 0.5, 1.12, -1.05, 0.75)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.86, 1.3, r + 0.12, 0.32, "rost", r)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.86, -1.45, r + 0.12, 0.26, "rost", r)
    for y, z, x in ((1.72, -0.12, 0.56), (1.78, 0.55, 0.56), (1.02, -0.75, 0.6), (0.82, -1.75, 0.3), (0.6, -1.75, 0.34), (1.08, 1.6, 0.48), (0.55, -0.8, 0.62), (0.55, 0.5, 0.7), (1.02, 0.5, 0.7)):
        k.tube(m, [(-x, y, z), (x, y, z)], R * 0.9, 9)
    k.tube(m, [(-0.56, 1.72, -0.12), (0.56, 1.78, 0.55)], R * 0.7, 8)
    # Bug, Bodenblech, Dachblech, Armaturen
    k.on("v2_haube", k.loft, "lack2", [[(-x, y, z), (-x * 0.5, y + 0.03, z), (0, y + 0.04, z), (x * 0.5, y + 0.03, z), (x, y, z)] for x, y, z in ((0.27, 0.84, -1.78), (0.42, 0.92, -1.3), (0.56, 1.05, -0.78))], 0.02, 40)
    k.box("dunkel", (1.2, 0.05, 2.2), (0, 0.54, -0.35), bev=0.01)
    k.on("h3_dach", k.loft, "rost", [[(-0.54, 1.76, -0.1), (0, 1.79, -0.1), (0.54, 1.76, -0.1)], [(-0.54, 1.82, 0.54), (0, 1.85, 0.54), (0.54, 1.82, 0.54)]], 0.018)
    k.box("dunkel", (1.0, 0.18, 0.16), (0, 1.02, -0.62), bev=0.04)
    k.ring("dunkel", 0.17, 0.016, (-0.3, 1.1, -0.4), (68, 0, 0), 20)
    seats(k, 0.05, 0.68, 0.3)
    # Heckmotor
    k.box("dunkel", (0.55, 0.36, 0.7), (0, 0.8, 1.15), bev=0.05)
    k.lathe("stahl", [(0, -0.05), (0.2, -0.05), (0.22, 0), (0.2, 0.05), (0, 0.05)], (0, 0.98, 1.56), (90, 0, 0), 22)
    for s in (-1, 1):
        for i in range(8):
            k.box("stahl", (0.2, 0.2, 0.018), (s * 0.34, 0.8, 0.86 + i * 0.07), bev=0.004, seg=1)
        k.tube("rost", [(s * 0.4, 0.72, 0.95), (s * 0.45, 0.62, 1.3), (s * 0.3, 0.8, 1.75), (s * 0.22, 1.18, 1.9)], 0.042, 11)
        k.lathe("dunkel", [(0.055, 0), (0.075, 0.12), (0.06, 0.12), (0.04, 0.04), (0, 0.04)], (s * 0.22, 1.18, 1.9), (0, 0, 0), 14)
        k.lathe("messing", [(0.1, 0), (0.11, 0.02), (0.11, 0.13), (0.1, 0.15), (0, 0.16)], (s * 0.14, 1.02, 1.15), (0, 0, 0), 18)
    # Enterhaken mit Winde
    k.box("stahl", (0.3, 0.1, 0.42), (0, 1.9, 0.3), bev=0.02)
    k.cyl("dunkel", 0.055, 0.9, (0, 2.02, 0.05), (90, 0, 0), 14)
    k.cyl("seil", 0.13, 0.22, (0, 2.0, 0.58), (0, 0, 90), 20, 0.03)
    for x in (-0.13, 0.13):
        k.cyl("stahl", 0.17, 0.02, (x, 2.0, 0.58), (0, 0, 90), 22)
    k.lathe("stahl", [(0.02, 0), (0.05, 0.05), (0, 0.34)], (0, 2.02, -0.42), (-90, 0, 0), 10)
    for i in range(3):
        a = math.tau * i / 3 + 0.5
        k.tube("stahl", [(0, 2.02, -0.7), (math.cos(a) * 0.12, 2.02 + math.sin(a) * 0.12, -0.6), (math.cos(a) * 0.17, 2.02 + math.sin(a) * 0.17, -0.45)], 0.016, 6)
    k.tube("seil", [(0, 1.98, 0.48), (0, 1.94, 0.2), (0, 1.98, -0.35)], 0.012, 5)
    k.on("h1_ersatzrad", spare, k, 0, 1.36, 1.6, 0.42, 0.24, (64, 0, 0))
    k.on("h2_kanister", jerry, k, 0.5, 1.28, 0.78, "rost", 0)
    k.on("h2_kanister", jerry, k, -0.5, 1.28, 0.78, "lack2", 0)
    for x in (-0.36, -0.12, 0.12, 0.36):
        headlamp(k, x, 1.88, -0.12, 0.07)
    k.on("v1_buegel", bullbar, k, 0.5, 0.52, 0.86, -1.98, "stahl", 0.03, 1)
    for z in (-1.45, 1.3):
        k.cyl("dunkel", 0.045, 1.6, (0, r, z), (0, 0, 90), 12)
    for s in (-1, 1):
        for stage, m, y0, y1, z0, z1 in ((2, "stahl", 0.56, 1.06, -0.66, 0.48), (4, "rost", 1.1, 1.62, -0.05, 0.5)):
            x = 0.78 if stage == 2 else 0.68
            k.on("a%d_panzer" % stage, k.box, m, (0.03, y1 - y0, z1 - z0), (s * x, (y0 + y1) / 2, (z0 + z1) / 2), (0, 0, 0 if stage == 2 else s * 8), 0.01, seg=1)
            k.on("a%d_panzer" % stage, k.rivets, [(s * (x + 0.02), y, z) for y in (y0 + 0.05, y1 - 0.05) for z in (z0 + 0.06, (z0 + z1) / 2, z1 - 0.06)], 0.018)


def keiler(k):
    """Schweres Coupé der alten Schule: lange Haube, Hüftschwung, Fließheck mit Lamellen, Seitenrohre, vier runde Lampen."""
    r = 0.39
    k.ground(0.52 + 0.1 + r)
    b = Body(k, [(-2.38, 0.84), (-2.2, 0.90), (-1.55, 0.945), (-0.9, 0.925), (-0.2, 0.90), (0.5, 0.915), (1.35, 0.985), (1.9, 0.955), (2.3, 0.89)],
             [(-2.38, 0.46), (-1.95, 0.36), (-0.9, 0.30), (1.6, 0.30), (2.0, 0.38), (2.3, 0.50)],
             [(-2.38, 0.84), (-1.6, 0.89), (-0.7, 0.92), (0.5, 0.95), (1.35, 1.03), (2.0, 1.01), (2.3, 0.96)],
             [(-2.38, 0.90), (-2.15, 0.96), (-1.3, 1.0), (-0.75, 1.03), (0.6, 1.05), (1.35, 1.09), (2.0, 1.08), (2.3, 1.01)], square=0.35, tuck=0.93)
    b.wheel_y = r
    ob = b.build((-1.48, 1.42), r + 0.07, 64)
    # Eingelassene Front- und Heckblende
    b.cut(ob, k.box("dunkel", (1.52, 0.27, 0.3), (0, 0.74, -2.42), bev=0.0))
    b.cut(ob, k.box("dunkel", (1.58, 0.2, 0.2), (0, 0.83, 2.34), bev=0.0))
    b.doors(-0.62, 0.62, 0.43, 0.8)
    b.hood(-2.14, -0.84, 0.3)
    b.seam((-2.3, 0.28), (-0.78, 0.28))
    b.seam((-0.78, 0.0), (-0.78, 0.38))
    b.seam((1.72, 0.0), (1.72, 0.34))
    b.seam((1.72, 0.34), (2.26, 0.34))
    b.seam((-1.0, 0.56), (1.0, 0.56), "lack", 0.012)
    b.seam((-0.96, 0.86), (0.86, 0.86), "stahl", 0.016)
    ring = cabin(k, (-0.76, 1.80), (-0.10, 0.70), 0.775, 0.60, 1.035, 1.435, b_post=(0.44,), pillar=0.042, crown=0.03, bow=0.13)
    # Lamellen über dem schrägen Heckfenster
    n = len(ring(0))
    for i in range(7):
        t = 0.10 + i * 0.125
        a = [ring(t, 0.03)[q % n] for q in range(20, 29)]
        c = [ring(t + 0.075, 0.075)[q % n] for q in range(20, 29)]
        k.loft("dunkel", [a, [(x, y + 0.012, z + 0.03) for x, y, z in c]], 0.012)
    for q in (20, 28):
        k.tube("lack", [ring(t, 0.06)[q] for t in (0.04, 0.35, 0.65, 0.97)], 0.02, 7, steps=1)
    # Kühlerhöhle mit Querstäben und vier Lampen
    k.box("dunkel", (1.5, 0.25, 0.03), (0, 0.74, -2.27), bev=0.0)
    for i in range(6):
        k.box("stahl", (0.98, 0.012, 0.07), (0, 0.645 + i * 0.038, -2.30), bev=0.003, seg=1)
    k.box("stahl", (0.016, 0.24, 0.08), (0, 0.74, -2.31), bev=0.004, seg=1)
    for s in (-1, 1):
        headlamp(k, s * 0.64, 0.745, -2.33, 0.088)
        headlamp(k, s * 0.43, 0.745, -2.31, 0.080)
        k.box("licht", (0.17, 0.045, 0.03), (s * 0.62, 0.535, -2.31), (0, s * -8, 0), 0.01)
        # Rückleuchten: breite Doppelbänder in der dunklen Blende
        for x in (0.3, 0.62):
            k.box("rueck", (0.27, 0.105, 0.03), (s * x, 0.83, 2.255), bev=0.012)
            k.tube("stahl", [(s * (x - 0.15), 0.77, 2.272), (s * (x + 0.15), 0.77, 2.272), (s * (x + 0.15), 0.892, 2.272), (s * (x - 0.15), 0.892, 2.272)], 0.008, 5, True, 1)
        # Radläufe mit Verbreiterung
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.905, -1.48, r + 0.05, 0.10, "dunkel", r)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.945, 1.42, r + 0.05, 0.11, "dunkel", r)
        # Seitenrohre: vier Krümmer in ein langes Rohr
        k.tube("stahl", [(s * 0.86, 0.36, -0.86), (s * 0.95, 0.31, -0.5), (s * 0.965, 0.30, 0.2), (s * 0.965, 0.30, 0.78)], 0.052, 14)
        k.lathe("dunkel", [(0.06, -0.1), (0.066, 0.04), (0.052, 0.04), (0.04, -0.06), (0, -0.06)], (s * 0.965, 0.30, 0.82), (90, 0, 0), 16)
        k.cyl("rost", 0.07, 0.62, (s * 0.965, 0.30, 0.1), (90, 0, 0), 18, 0.03)
        for i in range(3):
            k.tube("rost", [(s * 0.82, 0.52, -0.86 + i * 0.11), (s * 0.93, 0.46, -0.78 + i * 0.12), (s * 0.95, 0.33, -0.62 + i * 0.13)], 0.03, 9)
        # Lufthutzen in der Hüfte, Tankdeckel, Spiegel
        k.on("lr"[s > 0] + "1_hutze", k.box, "dunkel", (0.05, 0.15, 0.2), (s * 0.935, 0.86, 0.86), (0, s * -6, 0), 0.02, top=(1, 0.8))
        k.tube("dunkel", [(s * 0.80, 1.06, -0.56), (s * 0.92, 1.12, -0.58)], 0.013, 6)
        k.on("lr"[s > 0] + "1_spiegel", k.lathe, "stahl", [(0, -0.09), (0.05, -0.07), (0.075, 0), (0.07, 0.015), (0, 0.012)], (s * 0.97, 1.14, -0.58), (90, 0, 0), 16)
        k.cyl("dunkel", 0.022, 0.2, (s * 0.24, 0.70, -2.36), (90, 0, 0), 12)
        k.box("gummi", (0.26, 0.24, 0.018), (s * 0.86, 0.38, 2.0), (-8, 0, 0), 0.004)
    k.lathe("stahl", [(0.0, 0.02), (0.06, 0.018), (0.072, 0.0), (0.072, -0.02)], (-0.945, 0.985, 1.62), (0, 0, 74), 20)
    # Stoßstangen: vorn Rohrbügel über Chromlippe, hinten Chrom
    for z, y, w, m in ((-2.44, 0.565, 0.93, 1), (2.38, 0.66, 0.94, -1)):
        rows = []
        for x in [-1, -0.94, -0.75, -0.4, 0, 0.4, 0.75, 0.94, 1]:
            back = (0.36 * abs(x) ** 9 + 0.05 * x * x) * m
            rows.append([(x * w, y + dy, z + back + dz * m) for dy, dz in ((-0.075, 0.05), (-0.055, 0.0), (0, -0.022), (0.055, 0.0), (0.075, 0.05))])
        k.on("v1_buegel" if m > 0 else "h2_stange", k.loft, "stahl", rows, 0.012, 40)
    # Flache Hutze, auf die der Ausbau den Lader setzt
    k.on("v2_haube", k.box, "dunkel", (0.5, 0.05, 0.62), (0, 1.005, -1.42), (1, 0, 0), 0.02)
    # Hinten: Bürzel, Doppelrohre, Kanister, Antenne
    k.on("h2_fluegel", k.loft, "lack", [[(x, 1.075 - 0.02 * abs(x), 2.0), (x, 1.10 - 0.02 * abs(x), 2.18), (x, 1.165 - 0.03 * abs(x), 2.32)] for x in (-0.88, -0.6, -0.3, 0, 0.3, 0.6, 0.88)], 0.018, 40)
    k.tube("dunkel", [(-0.7, 1.08, 1.86), (-0.74, 1.95, 2.02)], 0.006, 5)
    b.armor(2, [(-0.66, -0.02, 0.43, 0.79), (0.02, 0.66, 0.43, 0.79)])
    b.armor(4, [(-0.9, -0.7, 0.43, 0.74), (0.7, 0.88, 0.43, 0.7)], "rost")
    grille(k, ring, 4, range(10, 19), (0.2, 0.45, 0.7, 0.92))
    grille(k, ring, 4, range(30, 39), (0.2, 0.45, 0.7, 0.92))
    under(k, r, 1.86, (-1.48, 1.42), -2.1, 2.0, 0.42)


ALL = {"fahrzeug0": wespe, "fahrzeug1": dromedar, "fahrzeug2": glutofen, "fahrzeug3": amboss, "fahrzeug4": natter, "fahrzeug5": kojote, "fahrzeug6": keiler}
