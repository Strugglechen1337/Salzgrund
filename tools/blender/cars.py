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
SERIE = (("numberplate", None, ""), ("badge", None, ""), ("wheel_f", None, ""), ("wheel_r", None, ""), ("bumper_front", "", "v1_stange"), ("bumper_rear", "", "h1_stange"), ("hood", "", "v2_haube"), ("trunk", "", "h2_klappe"), ("tailgate", "", "h2_klappe"),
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
        mat = rule[1] or ("lack" if paint else "glas" if "glass" in stuff else "dunkel")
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
        src.take(o, mat, rule[2])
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


def amboss_place(p):
    return ((p.y - 1558.85) * 0.19, (p.z - 1.0) * 0.18, (p.x + 916.6) * 0.18)


def amboss(k):
    """Dreiachs-Laster nach „M939 utility truck“ von 42manako, dazu Räumschild, Drucktanks und Druckkanone."""
    r = 0.56
    k.ground(0.8 + 0.1 + r)
    src = wagen.Vorlage(k, "amboss", amboss_place)
    body, inner, wheels = src.by("Body1")[0], src.by("Interior1")[0], src.by("FrWheel1")[0]
    A, B, C, D = (0, 0, 0.5, 1), (0.5, 0, 0.5, 0.5), (0.5, 0.5, 0.25, 0.5), (0.75, 0.5, 0.25, 0.5)
    spare_ = src.pick(wheels, lambda a, b, n: a[1] > 1.1)
    src.take(spare_, "gummi", "h1_ersatzrad", C)
    for s, c in ((-1, "l"), (1, "r")):
        side = lambda a, b: a[0] * s > 0 and b[0] * s > 0
        src.take(src.pick(body, lambda a, b, n: side(a, b) and min(abs(a[0]), abs(b[0])) > 0.93 and a[1] > 1.6 and b[2] < -0.8 and b[1] - a[1] < 0.6), "dunkel", c + "1_spiegel", A)
        src.take(src.pick(body, lambda a, b, n: side(a, b) and min(abs(a[0]), abs(b[0])) > 0.9 and a[1] > 1.15 and a[2] > -0.2), "lack", c + "2_bord", A, 900)
    src.take(src.pick(body, lambda a, b, n: a[2] > 3.2 and a[1] > 1.2), "lack", "h1_klappe", A, 500)
    src.take(src.pick(body, lambda a, b, n: b[2] < -2.85 and b[0] - a[0] > 1.8), "stahl", "v1_stange", A)
    # Haube und Türen aus dem Führerhaus schneiden
    src.take(src.split(body, lambda x, y, z, nx, ny, nz: abs(x) < 0.62 and y > 1.42 and -2.75 < z < -1.55 and ny > 0.6), "lack", "v2_haube", A)
    for s, c in ((-1, "l"), (1, "r")):
        src.take(src.split(body, lambda x, y, z, nx, ny, nz: x * s > 0.7 and nx * s > 0.75 and 1.05 < y < 1.75 and -1.45 < z < -0.72), "lack", c + "2_tuer", A)
    src.take(body, "lack", "rumpf", A, 20000)
    src.take(inner, "dunkel", "rumpf", B, 3500)
    for o in src.by("Glass1") + src.by("Glass2"):
        src.take(o, "glas")
    for o in src.by("Grills1"):
        src.take(o, "stahl", "rumpf", D)
    for o in (wheels,):
        bpy.data.objects.remove(o)
    ring = hidden_cabin(k, (-1.55, -0.62), (-1.45, -0.66), 0.86, 0.82, 1.72, 2.20, b_post=(), pillar=0.05, bow=0.03)
    slats(k, ring, range(0, 10), (0.2, 0.5, 0.8), "rost", 0.028)
    for s in (-1, 1):
        k.lathe("licht", [(0, -0.01), (0.085, 0.004), (0.06, 0.022), (0, 0.03)], (s * 0.60, 1.29, -2.90), (-90, 0, 0), 22)
        tail(k, s * 0.8, 0.98, 3.36, 0.2, 0.09)
        mg(k, s * 0.84, 1.98, -1.95, 1.0)
        k.tube("stahl", [(s * 0.7, 1.5, -1.95), (s * 0.84, 1.8, -1.95)], 0.035, 8)
    # Räumschild aus Platten
    for s in (-1, 1):
        k.on("v2_schild", k.loft, "rost", [[(s * x, y, -3.45 - (1 - abs(x) / 1.2) * 0.5 - math.sin((y - 0.4) * 2.6) * 0.09 + 0.12) for y in (0.34, 0.52, 0.7, 0.88, 1.02)] for x in (0.02, 0.32, 0.62, 0.92, 1.2)], 0.045, 40)
        for x in (0.3, 0.7, 1.05):
            k.on("v2_schild", k.tube, "stahl", [(s * x, 0.4, -3.4 - (1 - x / 1.2) * 0.46), (s * x, 0.98, -3.4 - (1 - x / 1.2) * 0.46)], 0.035, 7)
        k.tube("stahl", [(s * 0.55, 0.66, -3.5), (s * 0.45, 0.85, -2.9)], 0.06, 10)
        k.lathe("lack2", [(0, -0.75), (0.3, -0.7), (0.4, -0.5), (0.4, 0.5), (0.3, 0.7), (0, 0.75)], (s * 0.41, 1.72, 1.7), (90, 0, 0), 28)
        for z in (1.35, 2.05):
            k.ring("stahl", 0.408, 0.02, (s * 0.41, 1.72, z), (90, 0, 0), 26)
        k.tube("gummi", [(s * 0.41, 1.9, 1.0), (s * 0.34, 2.45, 0.6), (s * 0.12, 2.62, -0.2)], 0.055, 10, steps=6)
    k.box("stahl", (0.5, 0.2, 0.7), (0, 2.50, -0.85), bev=0.04)
    k.lathe("dunkel", [(0.13, -0.6), (0.17, -0.55), (0.18, 0.2), (0.24, 0.5), (0.42, 0.82), (0.44, 0.84), (0.4, 0.84), (0.2, 0.5), (0.12, 0.2), (0, 0.2)], (0, 2.74, -1.0), (-90, 0, 0), 28)
    panel(k, "a2_panzer", "stahl", 0.97, 0.98, 1.66, -1.50, -0.66)
    panel(k, "a4_panzer", "rost", 0.80, 1.05, 1.45, -2.65, -1.72)
    grille(k, ring, 4, range(10, 19), (0.2, 0.42, 0.64, 0.86))
    grille(k, ring, 4, range(30, 39), (0.2, 0.42, 0.64, 0.86))


def rad_amboss(k):
    wagen.wheel(k, "amboss", (0.5, 0.5, 0.25, 0.5), amboss_place, "FrWheel1", lambda a, b, n: a[0] > 0 and b[2] < -1.3)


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
