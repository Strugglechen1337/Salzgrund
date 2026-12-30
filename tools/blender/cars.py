"""Die sechs Autos. Wird von models.py geladen und benutzt dessen Bausteine.

Höhen zählen hier ab Fahrbahn; ground() verschiebt alles auf den Ursprung im Spiel (Mitte des Kollisionskörpers).
"""
import bmesh
import bpy
import math
import random
from mathutils import Matrix, Vector

import wagen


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

# Bauteile der Wagen von Daniel Zhabotinsky: Namensteil -> Stoff, Bauteil. Kennzeichen und Schriftzüge bleiben weg.
SERIE = (("numberplate", None, ""), ("badge", None, ""), ("wheel_f", None, ""), ("wheelstock", None, ""), ("wheelhub", None, ""), ("grand_trim", "stahl", "rumpf"), ("bullbar", "stahl", "v1_buegel"), ("extra_a", "stahl", "rumpf"), ("wheel_r", None, ""), ("bumper_front", "", "v1_stange"), ("bumper_rear", "", "h1_stange"), ("hood", "", "v2_haube"), ("trunk", "", "h2_klappe"), ("tailgate", "", "h2_klappe"),
         ("brakelight", "rueck", "rumpf"), ("taillight", "rueck", "rumpf"), ("blinker", "rueck", "rumpf"), ("reverse", "licht", "rumpf"), ("headlights_glass", None, ""), ("headlight", "licht", "rumpf"))


def serie(k, name, scale, lift, r, axles, bore, track, doors, sill, belt, x_door):
    """Gemeinsamer Bauplan: Radläufe weiten, Türen (z von, bis) zwischen Schweller und Fensterlinie herausschneiden, Stoffe zuordnen."""
    sx, sy, sz = scale
    src = wagen.Vorlage(k, name, lambda p: (-p.y * sx, p.z * sy + lift, -p.x * sz))
    for o in list(src.obs.values()):
        key, stuff = o.name.lower(), o["stoff"].lower()
        rule = next((q for q in SERIE if q[0] in key), ("", "", "rumpf"))
        if rule[1] is None:
            bpy.data.objects.remove(o)
            continue
        paint = "body" in stuff
        mat = rule[1] or ("lack" if paint else "glas" if "glass" in stuff else "stahl" if "bumper" in key and "inner" not in key else "dunkel")
        if rule[2] == "rumpf" and mat in ("lack", "dunkel") or "bumper" in key:
            for z in axles:
                for s in (-1, 1):
                    src.bore(o, bore, s * track, r + 0.02, z)
        if paint and rule[2] == "rumpf":
            for z0, z1 in doors:
                for z in (z0, z1):
                    src.slice(o, (0, 0, z), (0, 0, 1))
            for y in (sill, belt):
                src.slice(o, (0, y, 0), (0, 1, 0))
            for s in (-1, 1):
                for i, (z0, z1) in enumerate(doors):
                    d = src.split(o, lambda x, y, z, nx, ny, nz: x * s > x_door and sill < y < belt and z0 < z < z1 and nx * s > 0.3)
                    if len(d.data.polygons):
                        src.take(d, "lack", "lr"[s > 0] + "2_tuer%d" % i)
        src.take(o, mat, rule[2], None, 2600 if "suspension" in key or "interior" in key else None)
    return src


def wespe(k):
    """Rallye-Limousine nach „Kiri '86“ von Daniel Zhabotinsky, dazu Dachlampen, Träger, Kotflügel und Reserverad."""
    r = 0.38
    k.ground(0.45 + 0.1 + r)
    serie(k, "wespe2", (1.04, 1.08, 1.0), 0.12, r, (-1.325, 1.135), r + 0.06, 0.95, ((-0.66, 0.16), (0.17, 0.82)), 0.52, 1.03, 0.6)
    ring = hidden_cabin(k, (-0.97, 1.64), (-0.20, 0.98), 0.75, 0.585, 1.07, 1.50, b_post=(), bow=0.07)
    slats(k, ring, range(19, 30), (0.3, 0.55, 0.8), "dunkel", 0.016)
    for s in (-1, 1):
        c = "lr"[s > 0]
        headlamp(k, s * 0.24, 0.74, -2.26, 0.105)
        k.tube("stahl", [(s * 0.24, 0.62, -2.2), (s * 0.24, 0.5, -2.12)], 0.02, 7)
        k.on(c + "3_kotv", k.fender, s * 0.88, -1.325, r + 0.09, 0.19, "stahl", r)
        k.on(c + "3_koth", k.fender, s * 0.88, 1.135, r + 0.09, 0.19, "stahl", r)
        k.box("gummi", (0.24, 0.28, 0.02), (s * 0.82, 0.36, 1.66), (-6, 0, 0), 0.005)
        mg(k, s * 0.62, 1.15, -1.18, 0.7)
    k.on("v2_haube", k.box, "lack2", (0.5, 0.11, 0.5), (0, 1.04, -1.42), (5, 0, 0), 0.04, top=(0.8, 0.8), seg=3)
    k.on("v2_haube", k.box, "dunkel", (0.4, 0.06, 0.04), (0, 1.045, -1.68), (5, 0, 0), 0.01)
    k.on("v1_buegel", bullbar, k, 0.76, 0.42, 0.68, -2.32)
    k.on("h1_buegel", k.tube, "stahl", [(-0.7, 0.55, 2.05), (-0.6, 0.52, 2.26), (0, 0.5, 2.3), (0.6, 0.52, 2.26), (0.7, 0.55, 2.05)], 0.036, 10)
    # Dach: Lampenbalken, Träger, Kanister, Gepäck
    k.box("dunkel", (1.0, 0.04, 0.06), (0, 1.59, -0.12), bev=0.01)
    for x in (-0.38, -0.13, 0.13, 0.38):
        headlamp(k, x, 1.655, -0.16, 0.085)
        k.tube("dunkel", [(x, 1.5, -0.1), (x, 1.6, -0.12)], 0.014, 6)
    for x in (-0.48, 0.48):
        k.tube("stahl", [(x, 1.50, 0.05), (x, 1.62, 0.1), (x, 1.62, 0.92), (x, 1.49, 1.0)], 0.018, 7)
    for z in (0.15, 0.4, 0.65, 0.9):
        k.tube("stahl", [(-0.48, 1.62, z), (0.48, 1.62, z)], 0.014, 6)
    k.on("h2_kanister", jerry, k, -0.3, 1.84, 0.32)
    k.on("h2_kanister", jerry, k, -0.1, 1.84, 0.32, "rost")
    k.on("h2_gepaeck", k.cyl, "plane", 0.13, 0.7, (0.25, 1.76, 0.6), (90, 0, 0), 18, 0.05)
    k.on("h1_ersatzrad", spare, k, 0, 1.24, 1.84, 0.35, 0.2, (14, 0, 0))
    k.on("h2_auspuff", pipes, k, 0.5, 0.4, 0.8, 2.22, 0.05)
    k.tube("dunkel", [(-0.62, 1.1, 1.75), (-0.66, 2.1, 1.95)], 0.006, 5)
    panel(k, "a2_panzer", "stahl", 0.905, 0.50, 0.96, -0.68, 0.12)
    panel(k, "a2_panzer", "stahl", 0.905, 0.50, 0.96, 0.15, 0.68)
    panel(k, "a4_panzer", "rost", 0.90, 0.86, 1.02, 0.72, 1.72)
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))
    under(k, r, 1.76, (-1.325, 1.135), -1.9, 1.8, 0.38)


def dromedar(k):
    """Geländewagen nach „Lightbody Lifted '85“ von Daniel Zhabotinsky, dazu Plane als Höcker, Schnorchel, Dachlampen und Kanister."""
    r = 0.48
    k.ground(0.6 + 0.1 + r)
    serie(k, "dromedar2", (1.02, 1.0, 0.92), 0.12, r, (-1.458, 1.21), r + 0.07, 0.98, ((-0.80, -0.03),), 0.68, 1.28, 0.62)
    ring = hidden_cabin(k, (-1.05, 0.42), (-0.60, 0.30), 0.80, 0.65, 1.34, 1.71, b_post=(), bow=0.05)
    slats(k, ring, range(0, 10), (0.3, 0.8), "rost", 0.02)
    for s in (-1, 1):
        c = "lr"[s > 0]
        k.on(c + "3_kotv", k.fender, s * 0.93, -1.458, r + 0.10, 0.2, "dunkel", r)
        k.on(c + "3_koth", k.fender, s * 0.93, 1.21, r + 0.10, 0.2, "dunkel", r)
        mg(k, s * 0.66, 1.48, -1.45, 0.8)
        k.on("v1_buegel", k.ring, "rost", 0.055, 0.016, (s * 0.6, 0.62, -2.3), (0, 90, 0), 10)
    # Winde im Bügel
    k.on("v1_buegel", k.cyl, "dunkel", 0.07, 0.36, (0, 0.78, -2.3), (0, 0, 90), 16)
    for i in range(7):
        k.on("v1_buegel", k.ring, "seil", 0.075, 0.011, (-0.12 + i * 0.04, 0.78, -2.3), (0, 0, 90), 14)
    # Schnorchel und Dachlampen
    k.tube("dunkel", [(0.88, 1.16, -1.2), (0.96, 1.3, -1.06), (0.86, 1.6, -0.82), (0.76, 1.94, -0.58)], 0.042, 12)
    k.box("dunkel", (0.13, 0.17, 0.11), (0.76, 2.0, -0.6), bev=0.03)
    k.box("dunkel", (1.1, 0.04, 0.05), (0, 1.84, -0.5), bev=0.01)
    for x in (-0.45, -0.15, 0.15, 0.45):
        headlamp(k, x, 1.90, -0.54, 0.08)
        k.tube("dunkel", [(x, 1.76, -0.48), (x, 1.85, -0.5)], 0.014, 6)
    # Plane über Spriegeln: der Höcker
    def arc(z, sag, grow=0.0):
        pts = []
        for i in range(17):
            a = math.pi * i / 16
            c, q = math.cos(a), math.sin(a)
            pts.append((-(0.86 + grow) * math.copysign(abs(c) ** 0.55, c), 1.30 + (0.86 + grow - sag) * q ** 0.62, z))
        return pts
    hoops = (0.50, 1.04, 1.58, 2.12)
    for z in hoops:
        k.tube("stahl", arc(z, 0.02), 0.018, 7, steps=1)
    rows = []
    for i in range(13):
        t = i / 12
        rows.append(arc(0.44 + t * 1.74, 0.055 * math.sin(math.pi * ((t * 3) % 1.0)) ** 2 if 0 < i < 12 else 0.0, 0.02))
    k.on("h2_plane", k.loft, "plane", rows, 0.014, 50)
    for z in (0.78, 1.32, 1.86):
        k.on("h2_plane", k.tube, "seil", arc(z, 0.02, 0.035), 0.010, 5, steps=1)
    # Ladung darunter, sichtbar, wenn die Plane weg ist
    k.box("holz", (0.7, 0.4, 0.6), (-0.3, 1.12, 0.9), (0, 6, 0), 0.015)
    k.cyl("lack2", 0.27, 0.75, (0.36, 1.2, 1.3), (0, 0, 0), 22, 0.02)
    k.box("plane", (0.6, 0.3, 0.5), (-0.28, 1.05, 1.65), bev=0.1, seg=4)
    k.on("h1_ersatzrad", spare, k, 0.0, 1.16, 2.36, 0.42, 0.24, (90, 0, 0))
    for s in (-1, 1):
        k.on("h2_kanister", jerry, k, s * 0.62, 1.04, 2.34, ("lack2", "rost")[s > 0], 90)
    k.on("h1_stange", k.tube, "stahl", [(-0.75, 0.72, 2.36), (0.75, 0.72, 2.36)], 0.04, 10)
    k.on("h2_auspuff", pipes, k, -0.5, 0.52, 1.0, 2.3, 0.045)
    panel(k, "a2_panzer", "stahl", 0.955, 0.68, 1.16, -0.86, 0.36)
    panel(k, "a4_panzer", "rost", 0.955, 0.86, 1.28, 0.46, 0.80)
    panel(k, "a4_panzer", "rost", 0.955, 0.92, 1.28, 1.76, 2.12)
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))
    under(k, r, 1.8, (-1.458, 1.21), -1.9, 1.9, 0.52)


def panel(k, name, m, x, y0, y1, z0, z1, tilt=0.0):
    """Vernietetes Blech beidseits auf der Flanke."""
    for s in (-1, 1):
        k.on(name, k.box, m, (0.022, y1 - y0, z1 - z0), (s * x, (y0 + y1) / 2, (z0 + z1) / 2), (0, 0, s * tilt), 0.008, seg=1)
        k.on(name, k.rivets, [(s * (x + 0.014 - math.tan(math.radians(tilt)) * (y - (y0 + y1) / 2)), y, z) for y in (y0 + 0.05, y1 - 0.05) for z in [z0 + 0.06 + (z1 - z0 - 0.12) * i / 3 for i in range(4)]], 0.015)


def hidden_cabin(k, *a, **kw):
    """Nur die Scheibenfläche für Gitter und Panzerung, ohne sichtbare Teile."""
    n = len(k.parts)
    ring = cabin(k, *a, **kw)
    for o in k.parts[n:]:
        bpy.data.objects.remove(o)
    del k.parts[n:]
    return ring


def glutofen(k):
    """Alter Pick-up nach „Rusty Abandoned Truck“ von Rashad Ibrahimli, dazu Brennstofftank, Schläuche und Flammenlanze."""
    r = 0.46
    k.ground(0.6 + 0.1 + r)
    src = wagen.Vorlage(k, "glutofen", lambda p: (-p.x * 0.158, p.z * 0.16 + 0.15, p.y * 0.169 + 0.31))
    full = (0, 0, 1, 1)
    for key, mat, group in (("KUZA_15", "lack", "rumpf"), ("SALON", "dunkel", "rumpf"), ("ENGINE", "stahl", "rumpf"), ("ROL_9", "dunkel", "rumpf"), ("KUZA.001", "stahl", "rumpf"),
                            ("QAPI.001", "lack", "r2_tuer"), ("QAPI_7", "lack", "l2_tuer"), ("KAPOT", "lack", "v2_haube"), ("BAQAJ", "lack", "h2_klappe"),
                            ("ON-BUFER_5", "stahl", "v1_stange"), ("ON-BUFER.001", "stahl", "h1_stange"), ("ARXA", "stahl", "h2_klappe")):
        for o in src.by(key):
            src.take(o, mat, group, full)
    ring = hidden_cabin(k, (-1.18, 0.16), (-0.52, 0.10), 0.86, 0.70, 1.47, 1.98, b_post=(), pillar=0.05)
    slats(k, ring, range(0, 10), (0.14, 0.34, 0.9), "rost", 0.026)
    slats(k, ring, range(20, 30), (0.3, 0.55, 0.8), "stahl", 0.016)
    for s in (-1, 1):
        k.lathe("licht", [(0, -0.01), (0.075, 0.004), (0.05, 0.02), (0, 0.026)], (s * 0.70, 1.10, -2.435), (-90, 0, 0), 22)
        mg(k, s * 0.66, 1.62, -1.75, 0.8)
        k.on("h2_auspuff", pipes, k, s * 0.70, 1.40, 0.42, 0.44, 0.05, 0.85)
    for i in range(7):
        k.on("v1_buegel", k.lathe, "stahl", [(0.06, 0), (0.045, 0.12), (0, 0.3)], (-0.78 + i * 0.26, 0.76, -2.60), (-90, 0, 0), 10)
    k.on("v1_buegel", k.box, "rost", (1.86, 0.16, 0.06), (0, 0.76, -2.58), bev=0.015)
    # Tank auf der Ladefläche
    k.lathe("lack2", [(0, -0.92), (0.2, -0.9), (0.36, -0.82), (0.44, -0.66), (0.45, 0.66), (0.36, 0.82), (0.2, 0.9), (0, 0.92)], (0, 1.62, 1.42), (90, 0, 0), 34, 60)
    for z in (0.8, 1.42, 2.04):
        k.ring("stahl", 0.455, 0.024, (0, 1.62, z), (90, 0, 0), 30)
        k.box("stahl", (1.0, 0.3, 0.08), (0, 1.24, z), bev=0.02)
    k.cyl("stahl", 0.12, 0.12, (0, 2.09, 1.2), (0, 0, 0), 18)
    k.ring("messing", 0.1, 0.016, (0, 2.20, 1.2), n=18)
    k.lathe("messing", [(0, -0.03), (0.08, -0.03), (0.085, 0.02), (0, 0.025)], (0.16, 2.10, 1.55), (60, 0, 0), 18)
    k.tube("gummi", [(0.1, 2.09, 1.15), (0.34, 2.32, 0.75), (0.3, 2.3, 0.25), (0.12, 2.2, -0.15)], 0.04, 10, steps=6)
    k.tube("gummi", [(-0.12, 2.09, 1.15), (-0.36, 2.28, 0.7), (-0.28, 2.26, 0.2), (-0.1, 2.2, -0.15)], 0.03, 9, steps=6)
    for i in range(3):
        k.cyl("rost", 0.1, 0.62, (0.62 * (1 if i % 2 else -1), 1.46, 1.0 + i * 0.4), (0, 0, 0), 16, 0.04)
    # Flammenlanze
    y = 2.24
    k.box("stahl", (0.34, 0.12, 0.5), (0, y - 0.11, -0.22), bev=0.03)
    k.cyl("dunkel", 0.075, 1.0, (0, y, -0.65), (90, 0, 0), 18)
    k.cyl("rost", 0.1, 0.34, (0, y, -1.1), (90, 0, 0), 18)
    k.lathe("dunkel", [(0.09, 0), (0.13, 0.12), (0.12, 0.13), (0.07, 0.02)], (0, y, -1.26), (-90, 0, 0), 18)
    k.tube("messing", [(0.1, y, -0.4), (0.13, y - 0.05, -1.0), (0.06, y - 0.1, -1.3)], 0.013, 6)
    panel(k, "a2_panzer", "stahl", 1.03, 0.76, 1.24, -0.88, 0.16)
    panel(k, "a4_panzer", "rost", 1.03, 0.92, 1.32, 0.28, 0.86)
    panel(k, "a4_panzer", "rost", 1.03, 0.92, 1.32, 1.98, 2.52)
    grille(k, ring, 4, range(10, 19), (0.25, 0.5, 0.75))
    grille(k, ring, 4, range(30, 39), (0.25, 0.5, 0.75))
    under(k, r, 1.9, (-1.70, 1.35), -2.2, 2.4)


def amboss(k):
    """Schwerer Sechsrad-Laster, ganz selbst gebaut: lange Haube, Kabine, Pritsche mit Drucktanks, Räumschild und Druckkanone."""
    r = 0.56
    k.ground(0.8 + 0.1 + r)
    b = Body(k, [(-2.86, 0.60), (-2.68, 0.68), (-1.3, 0.76), (-1.2, 0.78)], [(-2.86, 0.90), (-1.2, 0.88)],
             [(-2.86, 1.42), (-1.2, 1.56)], [(-2.86, 1.50), (-2.62, 1.60), (-1.2, 1.72)], square=0.55, tuck=1.0)
    b.wheel_y = r
    b.build((), r)
    b.hood(-2.62, -1.33)
    b.seam((-2.7, 0.36), (-1.25, 0.36))
    for i in range(7):
        b.seam((-2.25 + i * 0.11, 0.52), (-2.25 + i * 0.11, 0.72), "dunkel", 0.016)
    c = Body(k, [(-1.25, 0.92), (-1.1, 0.97), (0.0, 0.99), (0.14, 0.95)], [(-1.25, 0.82), (0.14, 0.82)], [(-1.25, 1.62), (0.14, 1.64)], [(-1.25, 1.66), (0.14, 1.68)], square=1.0, tuck=0.97)
    c.wheel_y = r
    c.build((), r, 16)
    c.doors(-1.04, -0.1)
    ring = cabin(k, (-1.22, 0.10), (-1.02, 0.05), 0.93, 0.85, 1.65, 2.28, b_post=(0.8,), pillar=0.055, bow=0.05)
    slats(k, ring, range(0, 10), (0.15, 0.32, 0.68, 0.85), "rost", 0.03)
    # Sonnenblende, Dachträger, Suchscheinwerfer
    k.box("lack2", (1.6, 0.035, 0.26), (0, 2.25, -1.17), (14, 0, 0), 0.012)
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.72, 2.27, -0.86), (s * 0.72, 2.37, -0.84), (s * 0.72, 2.37, 0.0), (s * 0.72, 2.27, 0.02)], 0.02, 8)
        k.lathe("licht", [(0, -0.01), (0.07, 0.004), (0.05, 0.02), (0, 0.026)], (s * 0.56, 2.37, -0.98), (-90, 0, 0), 20)
        k.lathe("dunkel", [(0, 0.1), (0.06, 0.09), (0.085, 0.0), (0.075, -0.012)], (s * 0.56, 2.37, -0.97), (90, 0, 0), 20)
    # Kühler mit Schutzgitter und Stoßstange
    k.box("stahl", (1.12, 0.62, 0.06), (0, 1.18, -2.87), bev=0.03)
    k.box("dunkel", (1.0, 0.5, 0.05), (0, 1.18, -2.895), bev=0.02)
    for i in range(11):
        k.box("stahl", (0.028, 0.48, 0.05), (-0.45 + i * 0.09, 1.18, -2.92), bev=0.008, seg=1)
    k.on("v1_stange", k.box, "stahl", (1.98, 0.24, 0.16), (0, 0.76, -2.99), bev=0.035)
    k.on("v1_stange", k.rivets, [(x * 0.3, 0.76, -3.075) for x in (-3, -2, 2, 3)], 0.022)
    for s in (-1, 1):
        d = "lr"[s > 0]
        # vorn: bulliger Kotflügel mit Lampentopf
        k.on(d + "3_kotv", k.fender, s * 0.87, -2.1, r + 0.13, 0.46, "lack", r)
        headlamp(k, s * 0.86, 1.33, -2.52, 0.12)
        k.tube("stahl", [(s * 0.66, 1.12, -2.5), (s * 0.86, 1.2, -2.48)], 0.028, 8)
        for z in (1.08, 2.2):
            k.on(d + "3_kot%d" % round(z * 10), k.fender, s * 0.87, z, r + 0.08, 0.44, "stahl", r)
        # Trittstufen, Tanks, hohe Auspuffrohre
        for y, x in ((0.5, 0.96), (0.74, 0.93)):
            k.box("stahl", (0.26, 0.05, 0.62), (s * x, y, -0.82), bev=0.015)
        for z in (-1.1, -0.54):
            k.box("stahl", (0.05, 0.42, 0.05), (s * 0.9, 0.62, z), bev=0.01)
        k.cyl("lack2", 0.24, 0.82, (s * 0.84, 0.66, -0.02), (90, 0, 0), 26, 0.05)
        for z in (-0.28, 0.24):
            k.ring("stahl", 0.247, 0.015, (s * 0.84, 0.66, z), (90, 0, 0), 22)
        k.cyl("stahl", 0.05, 0.05, (s * 0.84, 0.92, 0.1), (0, 0, 0), 14)
        k.tube("rost", [(s * 0.6, 0.8, 0.26), (s * 0.94, 1.15, 0.24), (s * 0.94, 2.45, 0.24), (s * 0.94, 2.66, 0.34)], 0.062, 14)
        k.on("%s1_blende" % d, k.cyl, "stahl", 0.092, 0.72, (s * 0.94, 1.86, 0.24), (0, 0, 0), 20)
        mg(k, s * 0.80, 1.90, -1.80, 1.0)
        k.tube("stahl", [(s * 0.66, 1.48, -1.80), (s * 0.80, 1.73, -1.80)], 0.035, 8)
        k.on(d + "1_spiegel", k.tube, "dunkel", [(s * 0.93, 2.18, -1.1), (s * 1.15, 2.2, -1.16), (s * 1.15, 1.76, -1.16), (s * 0.94, 1.72, -1.1)], 0.014, 6)
        k.on(d + "1_spiegel", k.box, "dunkel", (0.05, 0.36, 0.18), (s * 1.16, 1.98, -1.16), bev=0.02)
        tail(k, s * 0.8, 0.96, 3.24, 0.2, 0.09)
        k.on("h1_lappen", k.box, "gummi", (0.42, 0.42, 0.02), (s * 0.87, 0.55, 2.92), (6, 0, 0), 0.006, seg=1)
    # Pritsche: Dielen, Querträger, Bordwände aus Brettern
    for i in range(8):
        k.box("holz", (0.245, 0.06, 2.88), (-0.875 + i * 0.25, 1.24, 1.78), bev=0.012, seg=1)
    for i in range(6):
        k.box("stahl", (1.96, 0.09, 0.09), (0, 1.17, 0.45 + i * 0.53), bev=0.012, seg=1)
    k.box("stahl", (2.02, 0.12, 0.05), (0, 1.22, 3.23), bev=0.012)
    k.box("stahl", (1.96, 0.75, 0.05), (0, 1.62, 0.36), bev=0.015)
    for s in (-1, 1):
        d = "lr"[s > 0]
        for i in range(4):
            for y in (1.38, 1.56, 1.74):
                k.on(d + "2_bord", k.box, "lack", (0.04, 0.15, 0.70), (s * 1.0, y, 0.73 + i * 0.71), bev=0.01, seg=1)
        for i in range(5):
            k.on(d + "2_bord", k.box, "stahl", (0.07, 0.64, 0.055), (s * 1.012, 1.53, 0.385 + i * 0.708), bev=0.01, seg=1)
    for y in (1.38, 1.56, 1.74):
        k.on("h1_klappe", k.box, "lack", (1.94, 0.15, 0.04), (0, y, 3.23), bev=0.01, seg=1)
    for x in (-0.7, 0, 0.7):
        k.on("h1_klappe", k.box, "stahl", (0.06, 0.6, 0.065), (x, 1.55, 3.235), bev=0.01, seg=1)
    # Räumschild aus Platten
    for s in (-1, 1):
        k.on("v2_schild", k.loft, "rost", [[(s * x, y, -3.45 - (1 - abs(x) / 1.2) * 0.5 - math.sin((y - 0.4) * 2.6) * 0.09 + 0.12) for y in (0.34, 0.52, 0.7, 0.88, 1.02)] for x in (0.02, 0.32, 0.62, 0.92, 1.2)], 0.045, 40)
        for x in (0.3, 0.7, 1.05):
            k.on("v2_schild", k.tube, "stahl", [(s * x, 0.4, -3.4 - (1 - x / 1.2) * 0.46), (s * x, 0.98, -3.4 - (1 - x / 1.2) * 0.46)], 0.035, 7)
        k.tube("stahl", [(s * 0.55, 0.66, -3.5), (s * 0.45, 0.78, -2.8)], 0.06, 10)
        # Drucktanks auf Böcken, Schläuche zur Kanone
        k.lathe("lack2", [(0, -0.75), (0.3, -0.7), (0.4, -0.5), (0.4, 0.5), (0.3, 0.7), (0, 0.75)], (s * 0.43, 1.74, 1.45), (90, 0, 0), 30)
        for z in (1.1, 1.8):
            k.ring("stahl", 0.408, 0.02, (s * 0.43, 1.74, z), (90, 0, 0), 28)
            k.box("stahl", (0.7, 0.16, 0.08), (s * 0.43, 1.33, z), bev=0.015)
        k.lathe("messing", [(0, -0.03), (0.07, -0.03), (0.075, 0.02), (0, 0.025)], (s * 0.43, 1.86, 2.18), (90, 0, 0), 18)
        k.tube("gummi", [(s * 0.43, 2.1, 1.0), (s * 0.38, 2.5, 0.62), (s * 0.12, 2.56, -0.05)], 0.055, 10, steps=6)
    k.on("h1_ersatzrad", spare, k, 0, 1.76, 2.72, 0.46, 0.3, (90, 0, 0))
    k.on("h2_kanister", jerry, k, -0.62, 1.28, 2.62, "rost", 0)
    k.on("h2_kanister", jerry, k, 0.62, 1.28, 2.62, "lack2", 0)
    k.box("stahl", (0.5, 0.2, 0.7), (0, 2.38, -0.5), bev=0.04)
    k.lathe("dunkel", [(0.13, -0.6), (0.17, -0.55), (0.18, 0.2), (0.24, 0.5), (0.42, 0.82), (0.44, 0.84), (0.4, 0.84), (0.2, 0.5), (0.12, 0.2), (0, 0.2)], (0, 2.62, -0.7), (-90, 0, 0), 32)
    for y in (-0.42, 0.06):
        k.ring("rost", 0.185, 0.018, (0, 2.62, -0.7 - y), (90, 0, 0), 24)
    c.armor(2, [(-1.12, -0.6, 0.42, 0.84), (-0.56, 0.04, 0.42, 0.84)])
    b.armor(4, [(-2.4, -1.4, 0.44, 0.62)], "rost")
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))
    k.chassis(1.95, 5.9, (-2.1, 1.08, 2.2), 0.80, r, False)


def natter(k):
    """Flacher Sprinter nach „Doutrive '78“ von Daniel Zhabotinsky: freiliegender Motor auf der Ladefläche und Stahlflügel."""
    r = 0.40
    k.ground(0.38 + 0.1 + r)
    serie(k, "natter2", (1.10, 0.90, 0.97), 0.09, r, (-1.363, 1.285), r + 0.05, 0.98, ((-0.60, 0.50),), 0.40, 0.86, 0.66)
    ring = hidden_cabin(k, (-0.82, 0.50), (-0.22, 0.42), 0.79, 0.64, 0.88, 1.19, b_post=(), bow=0.08)
    slats(k, ring, range(0, 10), (0.5,), "rost", 0.022)
    # Motor auf der Ladefläche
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
        k.box("licht", (0.17, 0.12, 0.05), (s * 0.63, 0.70, -1.965), (0, s * -10, 0), 0.02)
        k.on("h2_fluegel", k.box, "stahl", (0.03, 0.42, 0.3), (s * 0.6, 1.1, 1.86), (-10, 0, 0), 0.01, top=(1, 0.7))
        k.on("h2_fluegel", k.box, "dunkel", (0.025, 0.2, 0.46), (s * 0.95, 1.33, 1.95), bev=0.01)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.945, -1.363, r + 0.07, 0.12, "lack", r)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.955, 1.285, r + 0.07, 0.15, "lack", r)
        mg(k, s * 0.66, 0.96, -1.1, 0.66)
    k.on("h2_fluegel", k.box, "lack2", (1.9, 0.035, 0.36), (0, 1.38, 1.95), (-8, 0, 0), 0.012)
    k.on("h2_fluegel", k.box, "lack2", (1.88, 0.03, 0.14), (0, 1.43, 2.12), (-26, 0, 0), 0.01)
    # Rammkeil: zwei Stahlschienen vor der Nase
    for s in (-1, 1):
        k.on("v1_buegel", k.loft, "rost", [[(s * x, y, z - (0.62 - x) * 0.4) for y, z in ((0.24, -2.56), (0.38, -2.50), (0.5, -2.34))] for x in (0.02, 0.22, 0.42, 0.62, 0.82)], 0.035, 40)
        k.on("v1_buegel", k.tube, "stahl", [(s * 0.4, 0.38, -2.54), (s * 0.4, 0.4, -1.95)], 0.04, 9)
    k.box("dunkel", (1.7, 0.05, 0.3), (0, 0.29, -2.0), bev=0.015)
    panel(k, "a2_panzer", "stahl", 0.955, 0.40, 0.80, -0.70, -0.06)
    panel(k, "a2_panzer", "stahl", 0.955, 0.40, 0.80, -0.03, 0.62)
    panel(k, "a4_panzer", "rost", 0.95, 0.62, 0.86, 1.72, 2.08)
    grille(k, ring, 4, range(10, 19), (0.3, 0.55, 0.8))
    grille(k, ring, 4, range(30, 39), (0.3, 0.55, 0.8))
    under(k, r, 1.86, (-1.363, 1.285), -1.9, 1.8, 0.38)


def kojote_place(p):
    return (-(p.x + 6.2) * 0.0725, (p.z + 11.3) * 0.083, p.y * 0.083 - 0.686)


def rad_kojote(k):
    wagen.wheel(k, "kojote", None, kojote_place, "pCylinder122")


def kojote(k):
    """Offener Rohrrahmen-Buggy nach „Low Poly Buggy“ von ivan, dazu Bleche und die Harpunenwinde auf dem Bügel."""
    r = 0.46
    k.ground(0.5 + 0.1 + r)
    src = wagen.Vorlage(k, "kojote", kojote_place)
    for o in list(src.obs.values()):
        name, n = o["von"], len(o.data.polygons)
        if name == "pCylinder124":
            src.take(src.split(o, lambda x, y, z, nx, ny, nz: math.hypot(x, y - 0.995, z - 2.195) < 0.27), "felge", "h1_ersatzrad")
            src.take(o, "gummi", "h1_ersatzrad")
            continue
        if name in ("pCylinder120", "pCylinder121", "pCylinder122", "pCylinder123"):
            bpy.data.objects.remove(o)
            continue
        mat, faces = "lack", None
        if "pTorus4" in name:
            mat, faces = "lack2", 420
        elif "pCube3" in name:
            mat = "dunkel"
        elif name.startswith("pTorus") or name.startswith("Cube"):
            mat, faces = "dunkel", 90
        elif name.startswith("pGear"):
            mat, faces = "stahl", 700
        elif n > 900:
            faces = int(n * 0.45)
        src.take(o, mat, "rumpf", None, faces)
    # Enterhaken mit Winde
    d = -0.40
    k.box("stahl", (0.3, 0.1, 0.42), (0, 1.9 + d, 0.3), bev=0.02)
    k.cyl("dunkel", 0.055, 0.9, (0, 2.02 + d, 0.05), (90, 0, 0), 14)
    k.cyl("seil", 0.13, 0.22, (0, 2.0 + d, 0.58), (0, 0, 90), 20, 0.03)
    for x in (-0.13, 0.13):
        k.cyl("stahl", 0.17, 0.02, (x, 2.0 + d, 0.58), (0, 0, 90), 22)
    k.lathe("stahl", [(0.02, 0), (0.05, 0.05), (0, 0.34)], (0, 2.02 + d, -0.42), (-90, 0, 0), 10)
    for i in range(3):
        a = math.tau * i / 3 + 0.5
        k.tube("stahl", [(0, 2.02 + d, -0.7), (math.cos(a) * 0.12, 2.02 + d + math.sin(a) * 0.12, -0.6), (math.cos(a) * 0.17, 2.02 + d + math.sin(a) * 0.17, -0.45)], 0.016, 6)
    k.tube("seil", [(0, 1.98 + d, 0.48), (0, 1.94 + d, 0.2), (0, 1.98 + d, -0.35)], 0.012, 5)
    k.on("h2_kanister", jerry, k, 0.42, 1.16, 1.02, "rost", 0)
    k.on("h2_kanister", jerry, k, -0.42, 1.16, 1.02, "lack2", 0)
    for x in (-0.3, -0.1, 0.1, 0.3):
        headlamp(k, x, 1.50, 0.02, 0.065)
    k.on("h3_dach", k.box, "rost", (0.86, 0.02, 0.62), (0, 1.475, 0.36), bev=0.006, seg=1)
    k.on("v1_buegel", bullbar, k, 0.42, 0.52, 0.84, -2.16, "stahl", 0.028, 1)
    for s in (-1, 1):
        mg(k, s * 0.44, 1.12, -1.15, 0.75)
        headlamp(k, s * 0.2, 0.98, -1.98, 0.095)
        k.tube("stahl", [(s * 0.2, 0.8, -1.94), (s * 0.2, 0.94, -1.94)], 0.018, 7)
        tail(k, s * 0.34, 0.86, 2.12, 0.1, 0.08)
        k.on("lr"[s > 0] + "3_koth", k.fender, s * 0.96, 1.35, r + 0.1, 0.32, "rost", r)
        k.on("lr"[s > 0] + "3_kotv", k.fender, s * 0.77, -1.4, r + 0.1, 0.26, "rost", r)
        for stage, m, x, y0, y1, z0, z1 in ((2, "stahl", 0.70, 0.52, 0.92, -0.66, 0.5), (4, "rost", 0.62, 0.98, 1.36, -0.02, 0.66)):
            k.on("a%d_panzer" % stage, k.box, m, (0.03, y1 - y0, z1 - z0), (s * x, (y0 + y1) / 2, (z0 + z1) / 2), (0, 0, 0 if stage == 2 else s * 8), 0.01, seg=1)
            k.on("a%d_panzer" % stage, k.rivets, [(s * (x + 0.02), y, z) for y in (y0 + 0.05, y1 - 0.05) for z in (z0 + 0.06, (z0 + z1) / 2, z1 - 0.06)], 0.018)


def keiler(k):
    """Schwerer Straßenkreuzer nach „Fairheaven LT '80“ von Daniel Zhabotinsky: geduckt, breit, mit Seitenrohren, Hutze und Bürzel."""
    r = 0.40
    k.ground(0.52 + 0.1 + r)
    serie(k, "keiler", (1.06, 0.94, 0.95), 0.08, r, (-1.344, 1.173), r + 0.05, 0.96, ((-0.80, 0.21), (0.22, 0.92)), 0.42, 0.89, 0.62)
    ring = hidden_cabin(k, (-0.82, 1.40), (-0.30, 1.05), 0.785, 0.62, 0.94, 1.29, b_post=(), bow=0.06)
    # Lamellen über dem Heckfenster
    n = len(ring(0))
    for i in range(5):
        t = 0.12 + i * 0.17
        a = [ring(t, 0.02)[q % n] for q in range(20, 29)]
        c = [ring(t + 0.1, 0.07)[q % n] for q in range(20, 29)]
        k.loft("dunkel", [a, [(x, y + 0.01, z + 0.02) for x, y, z in c]], 0.012)
    for s in (-1, 1):
        c = "lr"[s > 0]
        k.on(c + "3_kotv", k.fender, s * 0.915, -1.344, r + 0.06, 0.13, "dunkel", r)
        k.on(c + "3_koth", k.fender, s * 0.925, 1.173, r + 0.06, 0.14, "dunkel", r)
        # Seitenrohre: Krümmer in ein langes Rohr
        k.tube("stahl", [(s * 0.84, 0.38, -0.84), (s * 0.95, 0.33, -0.55), (s * 0.97, 0.32, 0.1), (s * 0.97, 0.32, 0.62)], 0.052, 14)
        k.lathe("dunkel", [(0.06, -0.1), (0.066, 0.04), (0.052, 0.04), (0.04, -0.06), (0, -0.06)], (s * 0.97, 0.32, 0.66), (90, 0, 0), 16)
        k.cyl("rost", 0.07, 0.56, (s * 0.97, 0.32, 0.02), (90, 0, 0), 18, 0.03)
        for i in range(3):
            k.tube("rost", [(s * 0.86, 0.56, -0.84 + i * 0.1), (s * 0.95, 0.48, -0.76 + i * 0.12), (s * 0.96, 0.35, -0.6 + i * 0.13)], 0.03, 9)
        mg(k, s * 0.62, 1.09, -1.25, 0.72)
        k.box("gummi", (0.26, 0.24, 0.018), (s * 0.84, 0.38, 1.72), (-8, 0, 0), 0.004)
        k.on("v1_stange", k.box, "stahl", (0.05, 0.22, 0.06), (s * 0.4, 0.44, -2.44), bev=0.012)
        k.on("h2_auspuff", pipes, k, s * 0.5, 0.36, 1.4, 2.42, 0.045)
    # Flache Hutze, auf die der Ausbau den Lader setzt
    k.on("v2_haube", k.box, "dunkel", (0.5, 0.07, 0.62), (0, 0.965, -1.42), (2, 0, 0), 0.025, top=(0.86, 0.86))
    # Rammbügel vorn, Bürzel und Antenne hinten
    k.on("v1_buegel", bullbar, k, 0.8, 0.40, 0.74, -2.5, "stahl", 0.038, 2)
    k.on("h2_fluegel", k.loft, "lack", [[(x, 0.965 - 0.02 * abs(x), 2.0), (x, 1.0 - 0.02 * abs(x), 2.16), (x, 1.075 - 0.03 * abs(x), 2.29)] for x in (-0.72, -0.5, -0.25, 0, 0.25, 0.5, 0.72)], 0.018, 40)
    k.tube("dunkel", [(-0.7, 0.98, 1.6), (-0.74, 1.85, 1.76)], 0.006, 5)
    panel(k, "a2_panzer", "stahl", 0.955, 0.44, 0.86, -0.82, -0.02)
    panel(k, "a2_panzer", "stahl", 0.955, 0.44, 0.86, 0.01, 0.68)
    panel(k, "a4_panzer", "rost", 0.95, 0.60, 0.88, 1.68, 2.2)
    grille(k, ring, 4, range(10, 19), (0.2, 0.45, 0.7, 0.92))
    grille(k, ring, 4, range(30, 39), (0.2, 0.45, 0.7, 0.92))
    under(k, r, 1.86, (-1.344, 1.173), -2.1, 2.0, 0.40)


def bison(k):
    """Schwerer Halbketten-Panzerumbau: flache abgeschrägte Wanne, Panzerschürzen, Turmkanzel und Doppel-Auspuff."""
    r = 0.50
    k.ground(0.69 + 0.1 + r)
    b = Body(k,
             [(-2.42, 0.94), (-1.95, 1.08), (1.95, 1.08), (2.42, 0.96)],
             [(-2.42, 0.52), (-1.9, 0.42), (1.95, 0.42), (2.42, 0.54)],
             [(-2.42, 0.86), (-1.65, 1.12), (1.85, 1.12), (2.42, 0.96)],
             [(-2.42, 0.92), (-1.55, 1.24), (1.85, 1.24), (2.42, 1.04)],
             "lack", tuck=0.96, square=0.88)
    b.wheel_y = r + 0.04
    b.build((-1.65, 0.25, 1.48), r + 0.08, n=36)
    b.hood(-2.22, -0.82, 0.36)
    # Gepanzerte Kanzel mit schräger Frontscheibe und Schutzgitter
    ring = cabin(k, (-0.78, 1.28), (-0.36, 0.96), 0.84, 0.66, 1.22, 1.82, "lack", pillar=0.055, b_post=(0.5,), crown=0.02, bow=0.03)
    grille(k, ring, 4, range(10, 19), (0.25, 0.55, 0.85))
    grille(k, ring, 4, range(30, 39), (0.25, 0.55, 0.85))
    # Kettenkästen / Panzerschürzen hinten für den echten Halbketten-Look
    for s in (-1, 1):
        c = "lr"[s > 0]
        k.box("dunkel", (0.48, 0.36, 2.38), (s * 0.92, 0.84, 0.86), bev=0.03)
        k.on(c + "2_schuerze", k.box, "lack2", (0.06, 0.52, 2.48), (s * 1.13, 0.72, 0.86), (0, 0, s * -6), 0.015, seg=1)
        k.on(c + "2_schuerze", k.rivets, [(s * 1.17, y, z) for y in (0.52, 0.90) for z in (-0.2, 0.35, 0.9, 1.45, 1.95)], 0.02)
        k.on(c + "3_kotv", k.fender, s * 1.04, -1.65, r + 0.09, 0.24, "stahl", r)
        # Doppelte hohe Auspuffschlote hinten
        k.on("h2_auspuff", pipes, k, s * 0.78, 0.92, 1.35, 2.26, 0.062, up=0.95)
        k.on("h2_kanister", jerry, k, s * 0.44, 1.28, 2.08, "rost" if s < 0 else "lack2", 0)
        headlamp(k, s * 0.66, 1.02, -2.38, 0.115)
        tail(k, s * 0.72, 0.92, 2.44, 0.22, 0.10)
        mg(k, s * 0.68, 1.34, -1.42, 0.92)
        # Seitliche Munitionskisten & Zusatzpanzerung
        k.on("a2_panzer", k.box, "stahl", (0.07, 0.44, 1.5), (s * 1.11, 0.88, -0.82), bev=0.015, seg=1)
        k.on("a4_panzer", k.box, "rost", (0.08, 0.48, 0.95), (s * 1.12, 1.18, 1.68), (0, 0, s * 10), 0.015, seg=1)
    # Schwerer keilförmiger Front-Räumschild (abreißbar)
    k.on("v1_buegel", k.box, "stahl", (2.16, 0.56, 0.24), (0, 0.54, -2.58), (-22, 0, 0), 0.03)
    k.on("v1_buegel", k.box, "warn", (2.18, 0.14, 0.26), (0, 0.76, -2.52), (-22, 0, 0), 0.02)
    k.on("v1_buegel", bullbar, k, 0.96, 0.54, 1.05, -2.56, "stahl", 0.042, 2)
    # Dachluke & Antenne auf der Kanzel
    k.cyl("stahl", 0.34, 0.08, (0.0, 1.87, 0.32), (0, 0, 0), 18, 0.02)
    k.tube("dunkel", [(-0.62, 1.84, 0.82), (-0.68, 2.65, 0.96)], 0.008, 5)
    under(k, r, 1.92, (-1.65, 0.25, 1.48), -2.2, 2.2, 0.52)


def skorpion(k):
    """Schnelles Endzeit-Dreirad-Trike: schmale spitze Gabel vorn mit Einzelrad, breite Hinterachse, offener Käfig und Stachel-Heck."""
    r = 0.42
    k.ground(0.48 + 0.1 + r)
    # Schmal zulaufender spitzer Rumpf (hinten breit für Motor & Hinterachse, vorn schmal für die Gabel)
    b = Body(k,
             [(-1.72, 0.18), (-1.15, 0.36), (-0.35, 0.62), (0.65, 0.78), (1.65, 0.72), (1.98, 0.48)],
             [(-1.72, 0.52), (-0.95, 0.38), (1.45, 0.36), (1.98, 0.46)],
             [(-1.72, 0.72), (-0.85, 0.84), (0.85, 0.92), (1.98, 0.88)],
             [(-1.72, 0.76), (-0.85, 0.92), (0.85, 1.02), (1.98, 0.94)],
             "lack", tuck=0.88, square=0.25)
    b.wheel_y = r + 0.04
    b.build((1.18,), r + 0.08, n=32)
    # Vordere Gabelholme rund um das zentrierte Vorderrad (z = -1.48)
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.21, r, -1.48), (s * 0.22, 0.96, -1.04), (s * 0.18, 1.12, -0.82)], 0.038, 10)
        k.tube("dunkel", [(s * 0.21, r + 0.06, -1.48), (s * 0.26, 0.58, -0.78)], 0.026, 8)
    k.cyl("dunkel", 0.042, 0.48, (0, r, -1.48), (0, 0, 90), 12)
    k.on("v1_buegel", k.fender, 0.0, -1.48, r + 0.09, 0.28, "lack2", r)
    k.on("v2_haube", k.box, "lack", (0.44, 0.14, 0.84), (0, 0.96, -0.78), (12, 0, 0), 0.04, top=(0.72, 0.85))
    # Offener Überrollkäfig und Sitz
    seats(k, 0.18, 0.62, w=0.0)
    k.box("glas", (0.64, 0.24, 0.04), (0, 1.08, -0.34), (-38, 0, 0), 0.01)
    for s in (-1, 1):
        c = "lr"[s > 0]
        k.tube("stahl", [(s * 0.42, 0.88, -0.42), (s * 0.44, 1.36, -0.05), (s * 0.46, 1.42, 0.62), (s * 0.58, 0.96, 1.22)], 0.032, 9)
        # Seitliche Tanks & Schutzbleche hinten
        k.on(c + "2_tank", k.cyl, "lack2", 0.14, 0.88, (s * 0.72, 0.68, 0.12), (90, 0, 0), 16, 0.04)
        k.on(c + "3_koth", k.fender, s * 0.82, 1.18, r + 0.08, 0.34, "rost", r)
        # Hochgezogene Skorpion-Auspuffrohre hinten
        k.on("h2_auspuff", pipes, k, s * 0.34, 0.84, 0.88, 1.88, 0.048, up=0.52)
        headlamp(k, s * 0.24, 0.88, -1.16, 0.085)
        tail(k, s * 0.42, 0.84, 1.98, 0.14, 0.08)
        mg(k, s * 0.48, 0.98, -0.58, 0.72)
        k.on("a1_gitter", k.tube, "dunkel", [(s * 0.32, 1.0, -0.38), (s * 0.36, 1.34, -0.06)], 0.014, 5)
        k.on("a2_panzer", k.box, "stahl", (0.04, 0.34, 0.92), (s * 0.80, 0.68, 0.12), (0, 0, s * -12), 0.012, seg=1)
        k.on("a4_panzer", k.box, "rost", (0.05, 0.30, 0.72), (s * 0.74, 0.96, 1.24), (0, 0, s * 14), 0.012, seg=1)
    k.tube("stahl", [(-0.44, 1.36, -0.05), (0.44, 1.36, -0.05)], 0.03, 8)
    k.tube("stahl", [(-0.46, 1.42, 0.62), (0.46, 1.42, 0.62)], 0.03, 8)
    # Freiliegender Heckmotor & Skorpion-Stachel-Spoiler
    k.box("dunkel", (0.56, 0.34, 0.68), (0, 1.06, 1.22), bev=0.03)
    k.on("h2_fluegel", k.box, "lack2", (1.28, 0.07, 0.34), (0, 1.56, 1.82), (-18, 0, 0), 0.015)
    for s in (-1, 1):
        k.on("h2_fluegel", k.box, "stahl", (0.05, 0.52, 0.18), (s * 0.44, 1.26, 1.72), (16, 0, 0), 0.01)
    # Hinterachse
    k.cyl("dunkel", 0.055, 1.56, (0, r, 1.18), (0, 0, 90), 12)


def fremd(k, src, rules, drop, axles, bore, track, r, doors, sill, belt, x_door, hood, trunk):
    """Karosserie aus einem Guss zerlegen: Radläufe ausbohren, Türen, Haube und Klappe herausschneiden, den Rest nach Stoff zuordnen."""
    for o in list(src.obs.values()):
        key = o.name
        if any(q in key for q in drop):
            bpy.data.objects.remove(o)
            del src.obs[key]
            continue
        mat = next((m for q, m in rules if q in key), "dunkel")
        if mat in ("lack", "dunkel"):
            for z in axles:
                for s in (-1, 1):
                    src.bore(o, bore, s * track, r + 0.02, z)
        if mat == "lack":
            for z0, z1 in doors:
                for z in (z0, z1):
                    src.slice(o, (0, 0, z), (0, 0, 1))
            for y in (sill, belt):
                src.slice(o, (0, y, 0), (0, 1, 0))
            for s in (-1, 1):
                for i, (z0, z1) in enumerate(doors):
                    d = src.split(o, lambda x, y, z, nx, ny, nz: x * s > x_door and sill < y < belt and z0 < z < z1 and nx * s > 0.3)
                    if len(d.data.polygons):
                        src.take(d, "lack", "lr"[s > 0] + "2_tuer%d" % i)
            for name, (x1, y0, z0, z1) in (("v2_haube", hood), ("h2_klappe", trunk)):
                for z in (z0, z1):
                    src.slice(o, (0, 0, z), (0, 0, 1))
                for x in (-x1, x1):
                    src.slice(o, (x, 0, 0), (1, 0, 0))
                d = src.split(o, lambda x, y, z, nx, ny, nz: abs(x) < x1 and y > y0 and z0 < z < z1 and ny > 0.45)
                if len(d.data.polygons):
                    src.take(d, "lack", name)
        src.take(o, mat, "rumpf")


def schakal(k):
    """Jagdlimousine nach „Generic Toyama XR Sedan“ von mk2design: hochgelegt, Rammbügel mit Reißzähnen, Harpune und Seilwinde auf dem Dach."""
    r = 0.42
    k.ground(0.48 + 0.1 + r)
    src = wagen.Vorlage(k, "wespe", lambda p: (-p.x * 1.05, p.z * 1.06 + 0.12, p.y * 1.0 - 0.02))
    # Der große Heckflügel weicht der Winde
    for o in src.by("Body_Paint_Body_Paint_0"):
        src.take(src.pick(o, lambda a, b, n: a[1] > 1.02 and a[2] > 1.55), "lack2", "h2_fluegel")
    fremd(k, src, (("Body_Paint", "lack"), ("Details_Body_Chrome", "stahl"), ("Glass_Red", "rueck"), ("Glass_Orange", "rueck"), ("Glass", "glas"), ("Caliper", "stahl")), ("Shadow", "Wheel_"),
          (-1.26, 1.26), r + 0.07, 0.88, r, ((-0.56, 0.31), (0.32, 0.80)), 0.46, 0.97, 0.6, (0.60, 0.80, -1.86, -0.92), (0.60, 0.95, 1.62, 2.02))
    ring = hidden_cabin(k, (-0.86, 1.52), (-0.16, 0.72), 0.77, 0.59, 1.10, 1.60, b_post=(), bow=0.08)
    slats(k, ring, range(0, 10), (0.22, 0.86), "rost", 0.02)
    slats(k, ring, range(20, 29), (0.3, 0.55, 0.8), "dunkel", 0.016)
    for s in (-1, 1):
        c = "lr"[s > 0]
        k.on(c + "3_kotv", k.fender, s * 0.90, -1.26, r + 0.09, 0.2, "stahl", r)
        k.on(c + "3_koth", k.fender, s * 0.90, 1.26, r + 0.09, 0.2, "stahl", r)
        k.lathe("licht", [(0, -0.01), (0.072, 0.004), (0.05, 0.02), (0, 0.026)], (s * 0.62, 0.80, -2.10), (-90, 0, 0), 20)
        headlamp(k, s * 0.27, 0.98, -2.24, 0.1)
        k.tube("stahl", [(s * 0.27, 0.86, -2.24), (s * 0.27, 0.72, -2.26)], 0.02, 7)
        mg(k, s * 0.63, 1.20, -1.12, 0.72)
        k.box("gummi", (0.24, 0.3, 0.02), (s * 0.84, 0.36, 1.80), (-6, 0, 0), 0.005)
        # Schweller aus Rohr, daran die Fender
        k.tube("stahl", [(s * 0.86, 0.36, -0.76), (s * 0.95, 0.33, -0.6), (s * 0.95, 0.33, 0.6), (s * 0.86, 0.36, 0.76)], 0.04, 10)
        k.on("h2_auspuff", pipes, k, s * 0.42, 0.34, 1.2, 2.24, 0.05)
    # Rammbügel mit Reißzähnen
    k.on("v1_buegel", bullbar, k, 0.80, 0.42, 0.86, -2.36, "stahl", 0.036, 2)
    k.on("v1_buegel", k.box, "rost", (1.44, 0.2, 0.05), (0, 0.40, -2.38), (-8, 0, 0), 0.012)
    for i in range(8):
        x = -0.63 + i * 0.18
        k.on("v1_buegel", k.lathe, "weiss", [(0.05, 0), (0.036, 0.1), (0, 0.24)], (x, 0.44, -2.40), (-62 if i % 2 else -118, 0, 0), 8)
    # Dachgestell: Harpune vorn, Seiltrommel hinten, Umlenkrolle dazwischen
    for x in (-0.46, 0.46):
        k.tube("stahl", [(x, 1.56, -0.22), (x, 1.72, -0.14), (x, 1.72, 0.74), (x, 1.54, 0.86)], 0.024, 8)
    for z in (-0.1, 0.3, 0.7):
        k.tube("stahl", [(-0.46, 1.72, z), (0.46, 1.72, z)], 0.02, 7)
    k.box("stahl", (0.22, 0.1, 0.8), (0, 1.79, 0.0), bev=0.02)
    k.cyl("dunkel", 0.06, 1.1, (0, 1.90, -0.18), (90, 0, 0), 16)
    k.ring("messing", 0.07, 0.016, (0, 1.90, -0.6), (90, 0, 0), 16)
    k.lathe("stahl", [(0.024, 0), (0.024, 0.22), (0.075, 0.24), (0, 0.5)], (0, 1.90, -0.72), (-90, 0, 0), 10)
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        k.tube("stahl", [(math.cos(a) * 0.03, 1.90 + math.sin(a) * 0.03, -1.12), (math.cos(a) * 0.12, 1.90 + math.sin(a) * 0.12, -0.92)], 0.012, 5)
    k.on("h2_winde", k.cyl, "seil", 0.15, 0.42, (0, 1.88, 0.62), (0, 0, 90), 24, 0.02)
    for i in range(9):
        k.on("h2_winde", k.ring, "seil", 0.158, 0.014, (-0.18 + i * 0.045, 1.88, 0.62), (0, 0, 90), 20)
    for x in (-0.23, 0.23):
        k.on("h2_winde", k.cyl, "stahl", 0.215, 0.025, (x, 1.88, 0.62), (0, 0, 90), 26)
    k.on("h2_winde", k.box, "lack2", (0.2, 0.2, 0.26), (0.38, 1.86, 0.62), bev=0.03)
    k.tube("seil", [(0.03, 2.0, 0.56), (0.02, 1.98, 0.3), (0.0, 1.95, -0.1), (0.0, 1.92, -0.66)], 0.011, 5)
    for x in (-0.36, 0.36):
        headlamp(k, x, 1.80, -0.24, 0.08)
    k.on("h1_ersatzrad", spare, k, 0, 1.16, 1.86, 0.36, 0.2, (12, 0, 0))
    k.on("h2_kanister", jerry, k, -0.52, 1.2, 1.80, "rost")
    k.tube("dunkel", [(0.64, 1.08, 1.72), (0.68, 2.0, 1.9)], 0.006, 5)
    panel(k, "a2_panzer", "stahl", 0.945, 0.47, 0.92, -0.56, 0.12)
    panel(k, "a2_panzer", "stahl", 0.945, 0.47, 0.92, 0.15, 0.74)
    panel(k, "a4_panzer", "rost", 0.93, 0.82, 1.02, 1.36, 1.98)
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))
    under(k, r, 1.8, (-1.26, 1.26), -1.9, 1.8, 0.42)


def witwe(k):
    """Hotrod aus einem Kleinwagen nach „Compact SUV concept car“ von MaG80: offener Motor, acht Spinnenbeine als Käfig, Ölfass mit Düsen im Heck."""
    r = 0.42
    k.ground(0.52 + 0.1 + r)
    src = wagen.Vorlage(k, "dromedar", lambda p: (-p.x * 0.455, p.z * 0.415 + 0.73, p.y * 0.475 + 0.01))
    fremd(k, src, (("CarPaint", "lack"), ("LightGlass", "glas"), ("LightR", "rueck"), ("LightO", "messing"), ("LightW", "weiss"), ("Glass", "glas"), ("Grill", "stahl")), ("Shadow", "Wheel"),
          (-1.20, 1.19), r + 0.07, 0.84, r, ((-0.72, 0.42),), 0.62, 1.06, 0.6, (0.50, 0.86, -1.68, -0.98), (0.55, 0.80, 1.60, 1.90))
    ring = hidden_cabin(k, (-0.98, 1.66), (-0.20, 1.26), 0.80, 0.60, 1.14, 1.58, b_post=(), bow=0.07)
    slats(k, ring, range(0, 10), (0.55,), "stahl", 0.018)
    # Motor ragt aus der Haube
    k.box("dunkel", (0.56, 0.34, 0.62), (0, 1.02, -1.36), bev=0.04)
    for s in (-1, 1):
        k.box("stahl", (0.18, 0.14, 0.6), (s * 0.2, 1.20, -1.36), (0, 0, s * -30), 0.03)
        for i in range(4):
            z = -1.60 + i * 0.16
            k.tube("messing", [(s * 0.09, 1.2, z), (s * 0.075, 1.32, z), (s * 0.075, 1.42, z)], 0.034, 10)
            k.lathe("stahl", [(0.034, 0), (0.05, 0.05), (0.045, 0.05), (0.028, 0)], (s * 0.075, 1.42, z), (0, 0, 0), 12)
            k.tube("rost", [(s * 0.28, 1.12, z), (s * 0.62, 1.10, z + 0.02), (s * 0.90, 0.86, z + 0.22), (s * 0.94, 0.52, -0.66 + i * 0.05)], 0.028, 8)
        k.cyl("rost", 0.07, 1.1, (s * 0.94, 0.44, -0.06), (90, 0, 0), 18, 0.03)
        k.lathe("dunkel", [(0.074, -0.1), (0.08, 0.05), (0.062, 0.05), (0.05, -0.05), (0, -0.05)], (s * 0.94, 0.44, 0.52), (90, 0, 0), 16)
        c = "lr"[s > 0]
        k.on(c + "3_kotv", k.fender, s * 0.86, -1.20, r + 0.09, 0.2, "dunkel", r)
        k.on(c + "3_koth", k.fender, s * 0.88, 1.19, r + 0.09, 0.3, "dunkel", r)
        mg(k, s * 0.60, 1.18, -0.98, 0.7)
        headlamp(k, s * 0.60, 0.92, -2.02, 0.1)
        # Vier Beine je Seite: vom Dachkörper hoch, Knie, hinunter zum Schweller
        for i, (z0, z1) in enumerate(((0.24, -0.86), (0.42, -0.02), (0.62, 0.66), (0.80, 1.72))):
            knee = (s * 0.90, 1.92 - 0.05 * (i in (0, 3)), z0 + (z1 - z0) * 0.55)
            k.on("%s2_bein%d" % (c, i), k.tube, "dunkel", [(s * 0.12, 1.70, z0), (s * 0.52, 1.95, z0 + (z1 - z0) * 0.25), knee, (s * 0.99, 1.3, z0 + (z1 - z0) * 0.9), (s * 0.93, 0.5 if 0 < i < 3 else 0.88, z1)], 0.034, 9)
            k.on("%s2_bein%d" % (c, i), k.cyl, "stahl", 0.05, 0.09, knee, (0, 0, 30 * s), 12, 0.02)
    # Leib der Spinne auf dem Dach
    k.lathe("dunkel", [(0, -0.42), (0.16, -0.38), (0.24, -0.2), (0.26, 0.05), (0.18, 0.3), (0, 0.38)], (0, 1.70, 0.72), (90, 0, 0), 26, 60)
    k.lathe("dunkel", [(0, -0.2), (0.12, -0.14), (0.15, 0.0), (0.1, 0.14), (0, 0.19)], (0, 1.70, 0.22), (90, 0, 0), 20, 60)
    # Rote Sanduhr auf dem Hinterleib
    for z, a in ((0.61, 90), (0.75, -90)):
        k.box("lack2", (0.2, 0.13, 0.03), (0, 1.957, z), (a, 0, 0), 0.0, (0.12, 1))
    for s in (-1, 1):
        for i in range(2):
            k.cyl("rueck", 0.026, 0.03, (s * (0.05 + i * 0.05), 1.74 + i * 0.02, 0.045 + i * 0.03), (90, 0, 0), 10)
    # Ölfass quer im Heck mit Leitungen zu den Düsen
    k.on("h2_fass", k.cyl, "lack2", 0.24, 0.9, (0, 1.06, 2.06), (0, 0, 90), 28, 0.03)
    for x in (-0.3, 0.0, 0.3):
        k.on("h2_fass", k.ring, "stahl", 0.246, 0.018, (x, 1.06, 2.06), (0, 0, 90), 26)
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.3, 0.82, 2.02), (s * 0.32, 0.6, 1.96), (s * 0.3, 0.5, 1.7)], 0.03, 8)
        k.on("h1_duese", k.tube, "gummi", [(s * 0.36, 0.9, 2.18), (s * 0.5, 0.7, 2.24), (s * 0.56, 0.44, 2.14)], 0.032, 8)
        k.on("h1_duese", k.lathe, "stahl", [(0.035, 0), (0.05, 0.1), (0.075, 0.16), (0.05, 0.16), (0, 0.1)], (s * 0.56, 0.42, 2.14), (130, 0, 0), 14)
        tail(k, s * 0.62, 0.92, 1.98, 0.12, 0.08)
    # Schnauze: niedriger Bügel mit zwei Giftzähnen
    k.on("v1_buegel", bullbar, k, 0.72, 0.42, 0.72, -2.14, "dunkel", 0.034, 1)
    for s in (-1, 1):
        k.on("v1_buegel", k.lathe, "weiss", [(0.06, 0), (0.045, 0.16), (0, 0.42)], (s * 0.2, 0.56, -2.18), (-150, 0, s * -10), 10)
    panel(k, "a2_panzer", "stahl", 0.90, 0.60, 1.02, -0.72, -0.04)
    panel(k, "a2_panzer", "stahl", 0.90, 0.60, 1.02, -0.01, 0.68)
    panel(k, "a4_panzer", "rost", 0.86, 0.98, 1.2, 1.0, 1.72)
    grille(k, ring, 4, range(10, 19), (0.2, 0.45, 0.7))
    grille(k, ring, 4, range(30, 39), (0.2, 0.45, 0.7))
    under(k, r, 1.76, (-1.20, 1.19), -1.7, 1.7, 0.46)


def mammut(k):
    """Muldenkipper nach „Mining Haul Truck“ von Mint: Mulde abgesenkt und mit Schrott beladen, vorn ein hydraulischer Räumschild."""
    r = 0.64
    k.ground(0.75 + 0.1 + r)
    full = (0, 0, 1, 1)
    src = wagen.Vorlage(k, "mammut", lambda p: (-p.x * 2.7, (p.z + 0.735) * 2.5 + 0.14, p.y * 3.0 - 0.1))
    o = next(iter(src.obs.values()))

    def at(*pts):
        # Bildpunkte der Seitenansicht (476 je Einheit) -> (z, y) im Spiel
        return [((a - 500) / 476 * 3.0 - 0.1, ((400 - b) / 476 + 0.735) * 2.5 + 0.14) for a, b in pts]
    # Räder, Streben und Spiegel weg
    for z in (-1.708, 1.178):
        src.split(o, lambda x, y, zz, *_: abs(x) > 0.565 and math.hypot(zz - z, (y - 0.738) * 1.2) < 0.735)
    src.inside(o, at((640, 440), (660, 455), (575, 565), (552, 550)), wide=(0.0, 1.0))
    src.inside(o, at((70, 395), (118, 395), (118, 474), (70, 474)))
    # Mulde lösen, oberes Ende kappen, absenken und ein Stück nach hinten setzen
    bed = src.inside(o, at((480, 0), (480, 312), (501, 326), (501, 352), (560, 394), (636, 432), (642, 447), (712, 470), (742, 478), (762, 502), (826, 505), (832, 520), (980, 520), (980, 0)))
    src.slice(bed, (0, at((0, 118))[0][1], at((652, 0))[0][0]), (0, 0.70, 0.71))
    top = at((652, 118))[0]
    src.split(bed, lambda x, y, z, *_: (y - top[1]) * 0.70 + (z - top[0]) * 0.71 > 0 and y > 2.5)
    (pz, py), a = at((760, 480))[0], math.radians(26)
    src.move(bed, lambda x, y, z: (x, py + (z - pz) * math.sin(a) + (y - py) * math.cos(a), pz + 0.5 + (z - pz) * math.cos(a) - (y - py) * math.sin(a)))
    src.take(bed, "lack", "h2_mulde", full)
    # Seitenbleche unter dem Deck fallen einzeln ab
    for s in (-1, 1):
        side = src.split(o, lambda x, y, z, nx, *_: x * s > 0.7 and -0.95 < z < 0.1 and 1.55 < y < 2.2 and nx * s > 0.5)
        src.take(side, "lack", "lr"[s > 0] + "2_blech", full)
    src.take(o, "lack", "rumpf", full)
    k.box("dunkel", (1.5, 0.5, 0.5), (0, 1.95, -0.35), bev=0.05)
    k.box("dunkel", (1.0, 0.4, 4.4), (0, 0.98, -0.1), bev=0.05)
    k.box("stahl", (2.3, 0.05, 1.2), (0, 2.02, -0.5), bev=0.01)
    for z in (-1.71, 1.18):
        k.cyl("dunkel", 0.12, 1.7, (0, r, z), (0, 0, 90), 16)
        k.lathe("dunkel", [(0, -0.3), (0.22, -0.2), (0.28, 0), (0.22, 0.2), (0, 0.3)], (0, r, z), (0, 0, 90), 18)
    for s in (-1, 1):
        d = "lr"[s > 0]
        # Kippzylinder unter der Mulde, Auspuffrohre hinter der Kabine
        k.cyl("dunkel", 0.075, 0.7, (s * 0.62, 1.22, 0.35), (62, 0, 0), 16)
        k.cyl("stahl", 0.045, 0.5, (s * 0.62, 1.42, 0.72), (62, 0, 0), 14)
        headlamp(k, s * 0.92, 1.62, -2.74, 0.12)
        headlamp(k, s * 0.62, 2.62, -2.34, 0.09)
        k.on(d + "1_spiegel", k.tube, "dunkel", [(s * 1.12, 1.78, -2.66), (s * 1.32, 1.86, -2.7), (s * 1.32, 2.2, -2.7)], 0.018, 6)
        k.on(d + "1_spiegel", k.box, "dunkel", (0.2, 0.36, 0.05), (s * 1.32, 2.12, -2.7), bev=0.02)
        k.tube("rost", [(s * 1.08, 1.5, -0.2), (s * 1.24, 1.8, -0.16), (s * 1.24, 2.9, -0.16), (s * 1.24, 3.1, -0.02)], 0.075, 14)
        k.on(d + "1_blende", k.cyl, "stahl", 0.105, 0.7, (s * 1.24, 2.4, -0.16), (0, 0, 0), 20)
        mg(k, s * 0.86, 2.62, -1.7, 1.1)
        tail(k, s * 0.36, 1.02, 2.12, 0.2, 0.1)
        # Geländer auf dem Deck
        k.on(d + "2_gelaender", k.tube, "stahl", [(s * 1.16, 2.38, -2.6), (s * 1.16, 2.72, -2.58), (s * 1.16, 2.72, -0.5), (s * 1.16, 2.38, -0.48)], 0.022, 8)
        for z in (-1.9, -1.2):
            k.on(d + "2_gelaender", k.tube, "stahl", [(s * 1.16, 2.36, z), (s * 1.16, 2.72, z)], 0.018, 7)
        # Leiter vorn am Kühler
        for i in range(5):
            k.tube("stahl", [(s * 0.62, 0.72 + i * 0.2, -2.93), (s * 0.84, 0.72 + i * 0.2, -2.93)], 0.014, 6)
        # Hydraulik des Schilds
        k.box("rost", (0.16, 0.2, 0.9), (s * 0.66, 0.72, -2.76), (-4, 0, 0), 0.03)
        k.cyl("dunkel", 0.075, 0.5, (s * 0.44, 1.02, -2.96), (70, 0, 0), 16)
        k.on("v2_schild", k.cyl, "stahl", 0.045, 0.3, (s * 0.44, 0.95, -3.15), (70, 0, 0), 14)
    # Der Schild: gewölbte Platte aus Feldern, Rippen, Schneide, Zähne
    rows = [[(x, y, -3.52 + 0.24 * math.sin((y - 0.2) / 1.12 * math.pi) - 0.1 * abs(x / 1.4) ** 3) for y in (0.2, 0.36, 0.55, 0.76, 0.98, 1.16, 1.32)] for x in (-1.4, -1.38, -0.94, -0.47, 0, 0.47, 0.94, 1.38, 1.4)]
    k.on("v2_schild", k.loft, "lack", rows, 0.05, 40)
    for x in (-1.38, -0.7, 0, 0.7, 1.38):
        k.on("v2_schild", k.box, "stahl", (0.06, 1.06, 0.16), (x, 0.76, -3.28), bev=0.015, seg=1)
    for y in (0.4, 1.12):
        k.on("v2_schild", k.box, "stahl", (2.76, 0.1, 0.08), (0, y, -3.26), bev=0.015, seg=1)
    k.on("v2_schild", k.box, "rost", (2.86, 0.2, 0.07), (0, 0.22, -3.58), (24, 0, 0), 0.012)
    for i in range(8):
        k.on("v2_schild", k.box, "stahl", (0.15, 0.3, 0.08), (-1.19 + i * 0.34, 0.2, -3.68), (38, 0, 0), 0.015, (1.0, 0.5))
    for s in (-1, 1):
        k.on("v2_schild", k.box, "warn", (0.3, 0.16, 0.02), (s * 1.16, 1.2, -3.56), (8, 0, 0), 0.0)
        k.on("v2_schild", k.rivets, [(s * x, 1.28, -3.5) for x in (0.2, 0.45, 0.7, 0.95)], 0.024)
    # Ladung: Felsbrocken und Schrott
    for i, (x, y, z, q) in enumerate(((-0.55, 2.42, 0.85, 0.50), (0.35, 2.46, 0.95, 0.56), (-0.15, 2.50, 1.45, 0.58), (0.66, 2.40, 1.6, 0.46), (-0.74, 2.38, 1.7, 0.44), (0.15, 2.38, 2.15, 0.50), (-0.5, 2.36, 2.3, 0.36), (0.7, 2.34, 2.35, 0.34))):
        k.on("h2_mulde", k.lathe, "stein", [(0, -q * 0.7), (q * 0.8, -q * 0.45), (q, 0.02), (q * 0.7, q * 0.5), (0, q * 0.62)], (x, y, z), (i * 47, i * 71, i * 29), 7, 12)
    k.on("h2_mulde", k.box, "dunkel", (2.1, 0.05, 2.3), (0, 2.02, 1.45), (-6, 0, 0), 0.01)
    k.on("h2_mulde", k.cyl, "rost", 0.28, 0.85, (-0.62, 2.82, 1.3), (70, 40, 0), 20)
    k.on("h2_mulde", k.tube, "rost", [(0.8, 2.4, 0.6), (0.5, 2.95, 1.1), (0.2, 3.1, 2.0)], 0.05, 8)
    # Panzerung: Kühlergitter, Deckbleche, Seitenplatten
    for i in range(6):
        k.on("a1_gitter", k.tube, "stahl", [(-0.42 + i * 0.168, 0.86, -3.0), (-0.42 + i * 0.168, 1.62, -3.0)], 0.02, 7)
    panel(k, "a2_panzer", "stahl", 1.2, 1.55, 2.1, -0.95, 0.0)
    panel(k, "a4_panzer", "rost", 1.24, 1.55, 2.05, 0.5, 2.3)
    k.on("a5_sehschlitz", k.box, "stahl", (0.9, 0.36, 0.05), (0.62, 2.0, -2.12), (-18, 0, 0), 0.015)


def geier(k):
    """Alter Pickup nach „Stepside 57 Pickup“ von Low Poly 3D Models: hochgelegt, Flügel aus Blech, Startrampe mit Drohne auf der Pritsche."""
    r = 0.48
    k.ground(0.55 + 0.1 + r)
    src = wagen.Vorlage(k, "geier", lambda p: (-p.x * 1.0, p.z + 0.33, p.y), True)
    lack, chrom = (0, 0, 2 / 3, 1), (2 / 3, 0, 1 / 3, 1)
    drop = ("needle", "gauge", "tell_", "pedal", "satin", "battery", "plate_white", "rubber_mat", "Wheel", "Steer", "Shifter", "Pedal", "TurnSignal")
    look = {"turquoise_paint": ("lack", lack), "weathered_chrome": ("stahl", chrom), "headlamp_lens": ("licht", None), "indicator_lens": ("messing", None), "window_glass": ("glas", None), "dull_chrome": ("stahl", None),
            "bed_wood": ("holz", None), "brake_lens": ("rueck", None), "tail_lens": ("rueck", None), "reverse_lens": ("weiss", None), "engine_orange": ("rost", None), "exhaust_steel": ("rost", None), "vinyl_seat": ("plane", None), "seat_pleat": ("plane", None)}
    for o in list(src.obs.values()):
        von, stoff = o["von"], o["stoff"]
        if any(q in von + stoff for q in drop):
            continue
        mat, tile = look.get(stoff, ("dunkel", None))
        group = "rumpf"
        for key, g in (("Door_FL", "l2_tuer"), ("Door_FR", "r2_tuer"), ("Hood", "v2_haube"), ("Tailgate", "h2_klappe")):
            if key in von:
                group = g
        if group == "rumpf" and stoff == "weathered_chrome":
            # Stoßstangen hängen an ihren eigenen Schrauben
            for g, test in (("v1_stange", lambda lo, hi, n: hi[2] < -2.05 and hi[1] < 0.98), ("h1_stange", lambda lo, hi, n: lo[2] > 2.0 and hi[1] < 1.0)):
                d = src.pick(o, test)
                if len(d.data.polygons):
                    src.take(d, mat, g, tile)
        src.take(o, mat, group, tile)
    ring = hidden_cabin(k, (-0.74, 0.32), (-0.42, 0.28), 0.80, 0.66, 1.56, 2.08, b_post=(), pillar=0.05)
    slats(k, ring, range(0, 10), (0.2, 0.5, 0.8), "rost", 0.022)
    under(k, r, 1.9, (-1.36, 1.36), -2.0, 2.0, 0.60)
    for s in (-1, 1):
        d = "lr"[s > 0]
        mg(k, s * 0.52, 1.72, -1.35, 0.8)
        headlamp(k, s * 0.42, 2.34, -0.42, 0.09)
        headlamp(k, s * 0.14, 2.34, -0.44, 0.09)
        # Schwingen: gestaffelte Blechfedern, die schräg nach hinten stehen
        for i in range(6):
            z, up = 0.62 + i * 0.27, 0.62 - i * 0.05
            k.on("%s2_schwinge%d" % (d, i // 2), k.loft, "rost" if i % 2 else "stahl",
                 [[(s * 0.88, 1.36, z), (s * 0.88, 1.36, z + 0.24)], [(s * 1.0, 1.36 + up * 0.5, z + 0.16), (s * 1.0, 1.36 + up * 0.5, z + 0.42)], [(s * 1.18, 1.36 + up, z + 0.44), (s * 1.18, 1.36 + up * 0.94, z + 0.60)]], 0.02, 60)
        k.tube("stahl", [(s * 0.87, 1.40, 0.5), (s * 0.89, 1.42, 1.3), (s * 0.87, 1.40, 2.2)], 0.03, 8)
        k.on("h2_auspuff", pipes, k, s * 0.86, 1.2, 0.36, 0.40, 0.05, 0.9)
        k.tube("stahl", [(s * 0.86, 0.6, -0.86), (s * 0.99, 0.56, -0.7), (s * 0.99, 0.56, 0.66), (s * 0.86, 0.6, 0.8)], 0.045, 10)
        # Krallen am Rammbügel
        k.on("v1_buegel", k.lathe, "weiss", [(0.055, 0), (0.042, 0.14), (0, 0.36)], (s * 0.3, 0.78, -2.62), (-125, 0, s * -8), 10)
        k.on("v1_buegel", k.lathe, "weiss", [(0.055, 0), (0.042, 0.14), (0, 0.36)], (s * 0.62, 0.78, -2.54), (-125, 0, s * -16), 10)
    k.on("v1_buegel", bullbar, k, 0.86, 0.66, 1.22, -2.62, "stahl", 0.04, 2)
    # Schnabel über dem Kühler
    k.on("v2_haube", k.lathe, "rost", [(0.17, 0), (0.14, 0.2), (0.07, 0.42), (0, 0.6)], (0, 1.42, -2.1), (-112, 0, 0), 12, 30)
    k.tube("stahl", [(-0.6, 2.18, -0.36), (-0.6, 2.32, -0.36), (0.6, 2.32, -0.36), (0.6, 2.18, -0.36)], 0.024, 8)
    # Startrampe auf der Pritsche, schräg nach oben, darauf die Drohne
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.34, 1.12, 0.55), (s * 0.34, 1.78, 1.95)], 0.04, 9)
        k.tube("stahl", [(s * 0.34, 1.05, 1.9), (s * 0.34, 1.76, 1.9)], 0.035, 8)
    for i in range(5):
        k.tube("stahl", [(-0.34, 1.19 + i * 0.13, 0.7 + i * 0.28), (0.34, 1.19 + i * 0.13, 0.7 + i * 0.28)], 0.022, 7)
    n = len(k.parts)
    k.on("h2_drohne", drohne, k)
    M = Matrix.Translation(k.V(0, 1.74, 1.36)) @ k.rot(-25, 0, 0) @ Matrix.Translation(k.V(0, 0, 0)).inverted()
    for p in k.parts[n:]:
        p.data.transform(M)
        p["teil"] = "h2_drohne"
    k.on("h2_kanister", jerry, k, 0.6, 1.02, 2.0, "rost")
    panel(k, "a2_panzer", "stahl", 0.985, 0.72, 1.30, -0.70, 0.18)
    panel(k, "a4_panzer", "rost", 0.92, 1.08, 1.4, 0.45, 0.78)
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))


def drohne(k):
    """Angriffsdrohne aus Schrott: Rumpf, vier Arme mit Ringen, zwei Läufe. Die Rotoren sind ein eigenes Teil."""
    k.lathe("lack2", [(0, -0.42), (0.1, -0.38), (0.16, -0.2), (0.17, 0.1), (0.11, 0.34), (0.05, 0.44), (0, 0.45)], (0, 0, 0), (90, 0, 0), 14, 40)
    k.lathe("rueck", [(0.06, 0), (0.05, 0.03), (0, 0.045)], (0, -0.02, -0.41), (-90, 0, 0), 12)
    k.box("rost", (0.14, 0.1, 0.34), (0, 0.15, 0.04), bev=0.02)
    for s in (-1, 1):
        for z in (-0.3, 0.34):
            k.tube("stahl", [(s * 0.1, 0.03, z * 0.5), (s * 0.44, 0.08, z)], 0.024, 6)
            k.ring("dunkel", 0.24, 0.016, (s * 0.44, 0.11, z), n=18)
            k.cyl("dunkel", 0.045, 0.12, (s * 0.44, 0.09, z), (0, 0, 0), 10)
        k.cyl("dunkel", 0.022, 0.5, (s * 0.09, -0.17, -0.3), (90, 0, 0), 8)
        k.tube("stahl", [(s * 0.12, -0.12, 0.2), (s * 0.2, -0.26, 0.2), (s * 0.2, -0.27, -0.24)], 0.014, 5)
    k.on("rotor", rotoren, k)


def rotoren(k):
    for s in (-1, 1):
        for i, z in enumerate((-0.3, 0.34)):
            k.box("dunkel", (0.42, 0.008, 0.045), (s * 0.44, 0.155, z), (0, 40 + i * 70 * s, 6), 0.0, seg=1)


def maulwurf(k):
    """Kettenpanzer nach „Bulldozer“ von Mint: schmaler Schild mit Grabkrallen, vergitterte Kabine, Erdramme im Heck. Die Ketten baut das Spiel."""
    r = 0.43
    k.ground(0.6 + 0.1 + r)
    full = (0, 0, 1, 1)
    src = wagen.Vorlage(k, "maulwurf", lambda p: (-p.x * 2.0, (p.z + 0.605) * 1.8, p.y * 2.4 - 0.1))
    o = max(src.obs.values(), key=lambda q: len(q.data.polygons))
    blade = src.pick(o, lambda lo, hi, n: hi[2] < -1.55)
    # Ketten und Laufwerk weg, das Heckteil mit dem Reißzahn auch
    src.split(o, lambda x, y, z, *_: abs(x) > 0.638 and y < 0.875 and -1.6 < z < 1.9)
    src.split(o, lambda x, y, z, *_: z > 1.82 and y < 1.2)
    # Schild: schmaler, etwas höher über dem Boden
    src.move(blade, lambda x, y, z: (x * 0.76, y * 0.92 + 0.16, z + 0.1))
    src.take(blade, "lack", "v2_schild", full)
    for s in (-1, 1):
        arm = src.split(o, lambda x, y, z, *_: x * s > 0.44 and z < -0.62 and y > 0.7)
        src.take(arm, "lack", "v2_schild", full)
        side = src.split(o, lambda x, y, z, nx, *_: x * s > 0.62 and 0.98 < y < 1.75 and 0.15 < z and nx * s > 0.4)
        src.take(side, "lack", "lr"[s > 0] + "3_kasten", full)
    src.take(o, "lack", "rumpf", full)
    k.box("dunkel", (1.26, 0.5, 2.9), (0, 0.62, 0.15), bev=0.05)
    k.box("dunkel", (1.16, 0.6, 1.4), (0, 1.3, 1.05), bev=0.05)
    for s in (-1, 1):
        d = "lr"[s > 0]
        # Laufwerksträger zwischen den Rädern, Kettenblech darüber
        k.box("rost", (0.2, 0.2, 1.7), (s * 0.80, r, 0.14), bev=0.04)
        k.box("dunkel", (0.34, 0.1, 1.2), (s * 0.80, r + 0.14, 0.14), bev=0.02)
        for z in (-0.46, 0.74):
            k.cyl("stahl", 0.06, 0.34, (s * 0.88, r + 0.27, z), (0, 0, 90), 12)
        for i, (z0, z1) in enumerate(((-1.55, -0.45), (-0.43, 0.67), (0.69, 1.82))):
            k.on("%s%d_kettenblech%d" % (d, 2 + i % 2, i), k.box, "lack", (0.56, 0.035, z1 - z0), (s * 0.90, 0.99, (z0 + z1) / 2), bev=0.01, seg=1)
            k.on("%s%d_kettenblech%d" % (d, 2 + i % 2, i), k.box, "lack", (0.03, 0.26, z1 - z0), (s * 1.17, 0.87, (z0 + z1) / 2), bev=0.01, seg=1)
            k.on("%s%d_kettenblech%d" % (d, 2 + i % 2, i), k.rivets, [(s * 1.19, 0.94, z0 + 0.12 + j * (z1 - z0 - 0.24) / 3) for j in range(4)], 0.02)
        headlamp(k, s * 0.34, 2.24, 0.34, 0.085)
        mg(k, s * 0.86, 1.36, -0.55, 0.95)
        k.box("stahl", (0.12, 0.3, 0.3), (s * 0.84, 1.12, -0.5), bev=0.02)
        # Schubarme zum Schild
        k.box("rost", (0.14, 0.2, 0.7), (s * 0.5, 0.52, -1.35), (4, 0, 0), 0.03)
        # Grabkrallen: gebogen, je drei an jeder Seite
        for i in range(3):
            x = 0.42 + i * 0.32
            k.on("v2_schild", claw, k, s * x, 0.40, -1.98, s * (4 + i * 7))
        # Gitter vor den Seitenfenstern
        for i in range(6):
            k.tube("stahl", [(s * 0.60, 1.50, 0.44 + i * 0.2), (s * 0.56, 1.98, 0.44 + i * 0.2)], 0.018, 6)
        k.on("%s1_kiste" % d, k.box, "lack2", (0.34, 0.3, 0.66), (s * 0.88, 1.18, 0.36), bev=0.03)
        tail(k, s * 0.66, 1.2, 1.96, 0.18, 0.09)
        k.tube("rost", [(s * 0.2, 1.4, -0.35), (s * 0.2, 1.75, -0.35), (s * 0.24, 1.86, -0.24)], 0.05, 12)
    for y in (1.56, 1.72, 1.88):
        k.tube("stahl", [(-0.42, y, 0.28 + (y - 1.5) * 0.12), (0.42, y, 0.28 + (y - 1.5) * 0.12)], 0.018, 6)
    # Erdramme: Führung, Zylinder und schwerer Stempel hinter der Kabine
    for s in (-1, 1):
        k.box("stahl", (0.09, 1.7, 0.14), (s * 0.40, 1.42, 2.04), bev=0.02)
        k.box("rost", (0.1, 0.16, 0.36), (s * 0.40, 1.9, 1.86), bev=0.02)
    k.box("stahl", (0.96, 0.14, 0.24), (0, 2.26, 2.04), bev=0.03)
    k.cyl("lack2", 0.17, 0.8, (0, 1.8, 2.04), (0, 0, 0), 22, 0.03)
    k.on("h2_ramme", k.cyl, "stahl", 0.09, 0.7, (0, 1.2, 2.04), (0, 0, 0), 18)
    k.on("h2_ramme", k.lathe, "rost", [(0.0, 0.3), (0.2, 0.3), (0.26, 0.24), (0.34, 0.06), (0.36, 0), (0.36, -0.12), (0.3, -0.16), (0, -0.16)], (0, 0.66, 2.04), (0, 0, 0), 24)
    k.on("h2_ramme", k.box, "warn", (0.6, 0.08, 0.02), (0, 0.78, 1.76), bev=0.0)
    for x in (-0.24, 0.24):
        k.tube("gummi", [(x, 2.1, 2.0), (x * 1.6, 2.2, 1.75), (x * 1.4, 1.9, 1.6)], 0.028, 8, steps=5)
    panel(k, "a2_panzer", "stahl", 0.66, 1.42, 2.0, 0.26, 0.92)
    panel(k, "a4_panzer", "rost", 0.68, 1.42, 1.96, 0.95, 1.55)
    for i in range(5):
        k.on("a1_gitter", k.tube, "stahl", [(-0.32 + i * 0.16, 0.62, -1.18), (-0.32 + i * 0.16, 1.42, -1.18)], 0.018, 6)


def claw(k, x, y, z, turn):
    pts = [(x, y + 0.12, z + 0.22), (x, y + 0.14, z - 0.1), (x + math.sin(math.radians(turn)) * 0.1, y - 0.02, z - 0.32), (x + math.sin(math.radians(turn)) * 0.16, y - 0.26, z - 0.40)]
    k.tube("stahl", pts[:3], 0.055, 9)
    k.lathe("weiss", [(0.062, 0), (0.05, 0.14), (0, 0.38)], pts[2], (-155, 0, turn), 9)


def rad_kette(k):
    """Laufrad einer Kette: gelochte Stahlscheibe mit Zähnen. Radius 0,82, darüber liegen die Kettenglieder."""
    side = (0, 0, 90)
    k.lathe("dunkel", [(0.62, -0.3), (0.76, -0.3), (0.8, -0.26), (0.8, 0.26), (0.76, 0.3), (0.62, 0.3)], (0, 0, 0), side, 28)
    for s in (-1, 1):
        k.lathe("felge", [(0.7, 0), (0.62, 0.03), (0.5, -0.04), (0.3, -0.02), (0.24, 0.08), (0.14, 0.1), (0, 0.11)], (s * 0.27, 0, 0), (0, 0, -90 * s), 28)
        for i in range(6):
            a = math.tau * i / 6
            k.cyl("dunkel", 0.085, 0.03, (s * 0.262, math.sin(a) * 0.46, math.cos(a) * 0.46), side, 12)
            k.cyl("stahl", 0.03, 0.05, (s * 0.36, math.sin(a + 0.5) * 0.18, math.cos(a + 0.5) * 0.18), side, 6)
    for i in range(14):
        a = math.tau * i / 14
        k.box("stahl", (0.1, 0.09, 0.09), (0, math.sin(a) * 0.83, math.cos(a) * 0.83), (-math.degrees(a), 0, 0), 0.0, seg=1)


def kettenglied(k):
    """Ein Glied, Länge 1 entlang z, Breite 1 entlang x, Außenseite nach oben. Das Spiel legt sie zur Kette aus."""
    k.box("dunkel", (1.0, 0.035, 0.94), (0, 0, 0), bev=0.0)
    k.box("stahl", (1.0, 0.05, 0.16), (0, 0.035, -0.3), bev=0.0, top=(1, 0.5))
    for s in (-1, 1):
        k.box("dunkel", (0.1, 0.05, 0.98), (s * 0.18, -0.035, 0), bev=0.0)


ALL = {"fahrzeug0": wespe, "fahrzeug1": dromedar, "fahrzeug2": glutofen, "fahrzeug3": amboss, "fahrzeug4": natter, "fahrzeug5": kojote, "fahrzeug6": keiler, "fahrzeug7": bison, "fahrzeug8": skorpion, "fahrzeug9": schakal, "fahrzeug10": witwe, "fahrzeug11": mammut, "fahrzeug12": geier, "fahrzeug13": maulwurf, "drohne": drohne, "rad_kette": rad_kette, "kettenglied": kettenglied}
