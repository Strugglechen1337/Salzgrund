"""Bauten, Schrott und Natur für das Ödland. Wird von models.py geladen und benutzt dessen Bausteine."""
import bmesh
import bpy
import math
import random
import numpy as np
from mathutils import Matrix, Vector, noise

import cars
import wagen

TAU = math.tau


# ------------------------------------------------------------ Highway

def rebar(k, x0, x1, y, z, d, rnd, n=9):
    """Freiliegender Bewehrungsstahl an einer Bruchkante."""
    for i in range(n):
        x = x0 + (x1 - x0) * (i + rnd.uniform(0.2, 0.8)) / n
        L = rnd.uniform(0.5, 1.5)
        k.tube("rost", [(x, y + rnd.uniform(-0.2, 0.2), z - d * 0.3), (x + rnd.uniform(-0.1, 0.1), y + rnd.uniform(-0.2, 0.1), z + d * L * 0.5), (x + rnd.uniform(-0.3, 0.3), y - rnd.uniform(0.1, 0.7), z + d * L)], 0.022, 5)


def deck(k, broken):
    """Fahrbahnplatte 10 x 12 m, Oberkante bei y = 0; broken: abgerissenes Ende bei +z."""
    rnd = random.Random(5 if broken else 3)
    L, W = 12.0, 10.0
    end = L / 2
    if broken:
        # Zackige Kante aus schmalen Streifen
        n = 14
        for i in range(n):
            x = -W / 2 + W * (i + 0.5) / n
            cut = rnd.uniform(0.0, 1.5)
            k.box("beton", (W / n + 0.004, 0.42, L - cut), (x, -0.27, -cut / 2), bev=0.012, seg=1)
            k.box("asphalt", (W / n + 0.004, 0.07, L - cut - rnd.uniform(0.1, 0.7)), (x, -0.035, -cut / 2 - 0.3), bev=0.01, seg=1)
        rebar(k, -4.6, 4.6, -0.25, end - 0.8, 1, rnd, 16)
    else:
        k.box("beton", (W, 0.42, L), (0, -0.27, 0), bev=0.03)
        k.box("asphalt", (W - 0.9, 0.07, L), (0, -0.033, 0), bev=0.01, seg=1)
    for x in (-3.6, -1.2, 1.2, 3.6):
        k.box("beton", (0.5, 0.75, L - (2.0 if broken else 0.04)), (x, -0.8, -1.0 if broken else 0), bev=0.04)
        k.box("beton", (0.8, 0.16, L - (2.0 if broken else 0.04)), (x, -1.12, -1.0 if broken else 0), bev=0.03)
    # Fahrbahnmarkierung und Leitplanken
    for i in range(3):
        k.box("weiss", (0.16, 0.012, 1.7), (0, 0.005, -4.4 + i * 4), bev=0.0, seg=1)
    for s in (-1, 1):
        k.box("weiss", (0.12, 0.012, L - (2.6 if broken else 0)), (s * 4.05, 0.005, -1.3 if broken else 0), bev=0.0, seg=1)
        k.box("beton", (0.42, 0.3, L - (1.4 if broken else 0)), (s * 4.76, 0.1, -0.7 if broken else 0), bev=0.04)
        for i in range(5 if broken else 6):
            z = -5 + i * 2
            lean = rnd.uniform(-7, 7)
            k.box("stahl", (0.09, 0.8, 0.14), (s * 4.76, 0.6, z), (0, 0, lean), 0.01)
        zs = [-6 + i for i in range(10 if broken else 13)]
        rows = [[(s * (4.66 + o) + (rnd.uniform(-0.05, 0.05) if j else 0), 0.86 + h, z) for h, o in ((-0.16, 0), (-0.09, -0.05), (-0.02, 0), (0.02, 0), (0.09, -0.05), (0.16, 0))] for j, z in enumerate(zs)]
        if broken:
            for j, bend in ((-1, 0.9), (-2, 0.35)):
                rows[j] = [(x + s * bend * 0.4, y - bend * 0.7, z) for x, y, z in rows[j]]
        k.loft("stahl", rows, 0.02, 30)


def pillar(k):
    """Brückenpfeiler, Oberkante bei y = 5,8 (Platte liegt auf)."""
    rnd = random.Random(8)
    k.box("beton", (3.0, 1.6, 2.2), (0, -0.4, 0), bev=0.1)
    k.box("beton", (1.9, 5.2, 1.3), (0, 2.6, 0), bev=0.16, seg=3)
    k.box("beton", (8.8, 0.9, 1.5), (0, 5.35, 0), bev=0.08)
    k.box("beton", (5.0, 0.7, 1.45), (0, 4.65, 0), bev=0.08, top=(1.6, 1.0))
    for x in (-3.6, -1.2, 1.2, 3.6):
        k.box("dunkel", (0.6, 0.12, 0.7), (x, 5.86, 0), bev=0.02)
    for i in range(6):
        a = rnd.uniform(0.6, 4.2)
        k.tube("rost", [(0.96, a, -0.4 + i * 0.16), (1.02, a + 0.35, -0.4 + i * 0.16), (0.96, a + 0.7, -0.4 + i * 0.16)], 0.016, 5)


def truss(k):
    """Fachwerkbrücke über die Schlucht: 38 m entlang x, 8 m breit, Fahrbahn bei y = 0."""
    L, W, H = 38.0, 8.0, 5.0
    k.box("holz", (L, 0.12, W - 1.0), (0, -0.07, 0), bev=0.0, seg=1)
    rnd = random.Random(12)
    n = 54
    for i in range(n):
        x = -L / 2 + (i + 0.5) * L / n
        k.box("holz", (L / n * 0.93, 0.09, W - 0.9 + rnd.uniform(-0.2, 0.2)), (x, 0.0 + rnd.uniform(-0.012, 0.012), 0), (0, rnd.uniform(-0.6, 0.6), 0), 0.012, seg=1)
    for z in (-1.8, 1.8):
        for i in range(8):
            k.box("rost", (L / 8 - 0.06, 0.06, 0.7), (-L / 2 + (i + 0.5) * L / 8, 0.07, z), bev=0.012, seg=1)
    for z in (-3, -1, 1, 3):
        k.box("stahl", (L, 0.4, 0.2), (0, -0.34, z), bev=0.02)
    m = 8
    for s in (-1, 1):
        z = s * W / 2
        k.box("lack", (L, 0.42, 0.32), (0, -0.1, z), bev=0.03)
        k.box("lack", (L - 2 * L / m, 0.36, 0.32), (0, H, z), bev=0.03)
        for i in range(m + 1):
            x = -L / 2 + L * i / m
            top = 0 < i < m
            if top:
                k.box("lack", (0.24, H, 0.22), (x, H / 2, z), bev=0.02)
                k.box("lack", (0.9, 0.8, 0.36), (x, H - 0.1, z), bev=0.02)
            k.box("lack", (0.9, 0.7, 0.36), (x, 0.1, z), bev=0.02)
            k.rivets([(x + a, b, z + s * 0.19) for a in (-0.3, 0, 0.3) for b in ((0.0, 0.3, H - 0.3, H) if top else (0.0, 0.3))], 0.035)
        for i in range(m):
            x0, x1 = -L / 2 + L * i / m, -L / 2 + L * (i + 1) / m
            up = i < m / 2
            y0, y1 = (0, H) if up else (H, 0)
            k.tube("lack", [(x0, y0, z), (x1, y1, z)], 0.11, 6)
    for i in range(1, m):
        x = -L / 2 + L * i / m
        k.box("lack", (0.22, 0.26, W), (x, H, 0), bev=0.02)
        if i < m - 1:
            k.tube("stahl", [(x, H, -W / 2), (x + L / m, H, W / 2)], 0.05, 6)
    for sx in (-1, 1):
        k.box("beton", (3.2, 3.4, W + 1.6), (sx * (L / 2 - 0.4), -2.1, 0), bev=0.12)


# ------------------------------------------------------------ Raffinerie

def storage(k):
    """Lagertank, Radius 6, Höhe 8, mit Wendeltreppe."""
    R, H = 6.0, 8.0
    for i in range(4):
        k.lathe("lack", [(R - 0.012 * i, i * 2.0), (R - 0.012 * i, i * 2.0 + 1.97), (R - 0.05, i * 2.0 + 2.0)], (0, 0, 0), seg=56, smooth=40)
        k.ring("lack", R + 0.01, 0.035, (0, i * 2.0 + 1.98, 0), n=56)
    k.lathe("lack2", [(R + 0.16, H - 0.05), (R + 0.16, H + 0.12), (R, H + 0.14), (R * 0.5, H + 0.75), (0, H + 0.95)], (0, 0, 0), seg=56)
    k.lathe("beton", [(R + 0.7, -0.8), (R + 0.6, 0.18), (R - 0.1, 0.22)], (0, 0, 0), seg=48)
    for i in range(14):
        a = TAU * i / 14
        k.tube("lack", [(math.cos(a) * (R + 0.02), 0.1, math.sin(a) * (R + 0.02)), (math.cos(a) * (R + 0.02), H, math.sin(a) * (R + 0.02))], 0.03, 4)
    n = 30
    out = []
    for i in range(n + 1):
        a = -0.6 + i * 0.075
        y = i * H / n
        out.append((math.cos(a) * (R + 1.05), y + 1.0, math.sin(a) * (R + 1.05)))
        k.box("stahl", (1.0, 0.05, 0.42), (math.cos(a) * (R + 0.55), y, math.sin(a) * (R + 0.55)), (0, -math.degrees(a), 0), 0.008, seg=1)
        if i % 3 == 0:
            k.tube("stahl", [(math.cos(a) * (R + 1.05), y, math.sin(a) * (R + 1.05)), out[-1]], 0.022, 5)
    k.tube("warn", out, 0.03, 6, steps=1)
    rail = [(math.cos(TAU * i / 30) * (R + 0.05), H + 1.0, math.sin(TAU * i / 30) * (R + 0.05)) for i in range(30)]
    k.tube("warn", rail, 0.03, 6, True, 1)
    for i in range(0, 30, 2):
        x, y, z = rail[i]
        k.tube("warn", [(x, H, z), (x, y, z)], 0.025, 5)
    for a in (2.2, 2.6, 3.0):
        x, z = math.cos(a), math.sin(a)
        k.tube("rost", [(x * (R - 0.2), 0.8, z * (R - 0.2)), (x * (R + 0.9), 0.8, z * (R + 0.9)), (x * (R + 1.1), 0.4, z * (R + 1.1)), (x * (R + 1.1), -0.6, z * (R + 1.1))], 0.17, 12)
        k.ring("lack2", 0.24, 0.035, (x * (R + 0.8), 1.25, z * (R + 0.8)), n=16)


def column(k):
    """Destillationskolonne mit Bühnen und Fackelrohr, 27 m hoch."""
    k.lathe("beton", [(3.6, -1.0), (3.5, 0.5), (2.4, 0.6)], (0, 0, 0), seg=32)
    k.lathe("lack", [(1.9, 0.5), (1.9, 0.9), (1.65, 1.3), (1.65, 9.0), (1.55, 9.3), (1.3, 9.9), (1.3, 17.6), (1.15, 18.3), (0.5, 18.9), (0.3, 19.0)], (0, 0, 0), seg=36)
    for y in (3.0, 5.0, 7.0, 11.5, 13.5, 15.5):
        k.ring("stahl", 1.68 if y < 9.5 else 1.33, 0.05, (0, y, 0), n=32)
    for y, r in ((4.0, 1.65), (9.6, 1.5), (14.6, 1.3)):
        k.lathe("stahl", [(r, 0), (r + 1.2, 0), (r + 1.2, 0.1), (r, 0.1)], (0, y, 0), seg=28)
        n = 16
        for h in (0.55, 1.05):
            k.ring("warn", r + 1.15, 0.03, (0, y + h, 0), n=28)
        for i in range(n):
            a = TAU * i / n
            k.tube("warn", [(math.cos(a) * (r + 1.15), y, math.sin(a) * (r + 1.15)), (math.cos(a) * (r + 1.15), y + 1.05, math.sin(a) * (r + 1.15))], 0.025, 5)
        for i in range(8):
            a = TAU * i / 8
            k.tube("stahl", [(math.cos(a) * r, y - 0.9, math.sin(a) * r), (math.cos(a) * (r + 1.0), y, math.sin(a) * (r + 1.0))], 0.045, 5)
    for x, z, m, rad, top in ((1.9, 0.6, "rost", 0.2, 18.4), (-1.9, 0.4, "stahl", 0.15, 14.0), (0.4, 1.95, "rost", 0.13, 10.5)):
        k.tube(m, [(x * 2.2, 0.6, z * 2.2), (x * 1.15, 0.8, z * 1.15), (x * 1.05, 3, z * 1.05), (x * 1.05, top - 1.4, z * 1.05), (x * 0.8, top, z * 0.8), (x * 0.3, top + 0.2, z * 0.3)], rad, 10)
        for y in (3, 7, 11):
            if y < top - 2:
                k.ring("stahl", rad + 0.05, 0.03, (x * 1.05, y, z * 1.05), n=12)
    # Fackel
    k.tube("lack2", [(-3.1, 0, -2.4), (-3.1, 13, -2.4), (-3.1, 25.5, -2.4)], 0.32, 14)
    k.lathe("dunkel", [(0.32, 0), (0.5, 0.4), (0.55, 1.6), (0.42, 1.65), (0.38, 0.4), (0, 0.3)], (-3.1, 25.3, -2.4), seg=20)
    for y in (6, 12, 18, 23):
        k.tube("stahl", [(-1.4, min(y, 18), -1.0), (-3.0, y, -2.3)], 0.05, 6)
    for a in (0.6, 2.7, 4.8):
        k.tube("stahl", [(-3.1, 22, -2.4), (-3.1 + math.cos(a) * 9, 0.0, -2.4 + math.sin(a) * 9)], 0.028, 5)
    for i in range(36):
        k.tube("stahl", [(-0.25, 0.8 + i * 0.36, -1.95), (0.25, 0.8 + i * 0.36, -1.95)], 0.02, 4)
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.25, 0.6, -1.95), (s * 0.25, 14.4, -1.95)], 0.028, 5)


def rack(k):
    """Rohrbrücke 14 m entlang z, unterfahrbar."""
    for z in (-6.5, 0, 6.5):
        for s in (-1, 1):
            k.box("lack", (0.28, 5.4, 0.28), (s * 2.6, 2.4, z), bev=0.03)
            k.box("beton", (0.9, 0.7, 0.9), (s * 2.6, 0.0, z), bev=0.06)
        for y in (3.9, 5.0):
            k.box("lack", (5.5, 0.26, 0.24), (0, y, z), bev=0.03)
    for s in (-1, 1):
        k.box("lack", (0.2, 0.24, 13.4), (s * 2.6, 4.45, 0), bev=0.02)
        k.tube("stahl", [(s * 2.6, 0.4, -6.5), (s * 2.6, 4.3, 0)], 0.05, 6)
        k.tube("stahl", [(s * 2.6, 4.3, 0), (s * 2.6, 0.4, 6.5)], 0.05, 6)
    for x, y, rad, m in ((-1.9, 5.45, 0.32, "stahl"), (-1.0, 5.36, 0.23, "rost"), (-0.4, 5.3, 0.17, "lack2"), (0.3, 5.42, 0.29, "stahl"), (1.2, 5.33, 0.2, "rost"), (1.9, 5.4, 0.27, "warn"), (-1.5, 4.24, 0.2, "rost"), (-0.6, 4.2, 0.16, "stahl"), (0.6, 4.28, 0.24, "lack2"), (1.6, 4.22, 0.18, "stahl")):
        k.tube(m, [(x, y, -7.4), (x, y, -2), (x, y, 2), (x, y, 7.2)], rad, 12, steps=1)
        for z in (-4.2, 3.1):
            k.lathe("stahl", [(rad, -0.06), (rad + 0.09, -0.06), (rad + 0.09, 0.06), (rad, 0.06)], (x, y, z + x * 0.3), (90, 0, 0), 14)
    k.tube("rost", [(1.2, 5.33, 7.0), (1.2, 5.3, 7.8), (1.25, 4.6, 8.1), (1.4, 3.4, 8.3)], 0.2, 12)


# ------------------------------------------------------------ Schrott

def crush(k, start, sy, seedv, amount=0.16):
    """Alle Teile ab start zusammendrücken und verbeulen."""
    off = Vector((seedv * 3.1, seedv * 1.7, 0))
    for ob in k.parts[start:]:
        for v in ob.data.vertices:
            n = noise.noise_vector(v.co * 0.9 + off) * amount + noise.noise_vector(v.co * 2.6 + off) * amount * 0.4
            v.co = Vector((v.co.x + n.x, v.co.y + n.y, max(0.0, v.co.z * (sy if v.co.z > 0.9 else 1.0) + (0.9 * (1 - sy) if v.co.z > 0.9 else 0) + n.z * 0.7)))


def sedan(k, m="lack", seedv=1, sy=0.72, wheels=True):
    """Ausgeschlachtete Limousine, Boden bei y = 0."""
    n0 = len(k.parts)
    rnd = random.Random(seedv)
    b = cars.Body(k, [(-2.25, 0.74), (-1.9, 0.86), (0, 0.9), (1.9, 0.87), (2.25, 0.8)], [(-2.25, 0.3), (-1.8, 0.2), (1.8, 0.2), (2.25, 0.32)],
                  [(-2.25, 0.62), (-1.0, 0.78), (2.25, 0.8)], [(-2.25, 0.66), (-2.0, 0.75), (-0.9, 0.88), (1.3, 0.9), (2.25, 0.86)], m)
    b.wheel_y = 0.22
    b.build((-1.4, 1.4), 0.42, 30)
    ring = cars.cabin(k, (-0.85, 1.35), (-0.15, 0.85), 0.78, 0.62, 0.87, 1.36, m, b_post=(0.45,))
    k.parts[-1]
    for s in (-1, 1):
        for z in (-1.4, 1.4):
            if wheels and rnd.random() < 0.55:
                k.lathe("felge", [(0.3, -0.09), (0.26, -0.08), (0.2, 0.0), (0.1, 0.03), (0, 0.03)], (s * 0.76, 0.28, z), (0, 0, 90), 18)
        k.lathe("dunkel", [(0.1, 0), (0.09, 0.03), (0, -0.05)], (s * 0.58, 0.6, -2.24), (90, 0, 0), 14)
    k.box("dunkel", (0.8, 0.14, 0.05), (0, 0.56, -2.25), bev=0.01)
    crush(k, n0, sy, seedv)
    return n0


def move(k, start, pos, r):
    M = Matrix.Translation(Vector((pos[0], -pos[2], pos[1]))) @ k.rot(*r)
    for ob in k.parts[start:]:
        ob.data.transform(M)


def wreck_stack(k):
    """Drei gepresste Wracks übereinander, unten am flachsten."""
    y = 0.0
    for m, name, seedv, sy, pos, r in (("lack", "wrack1", 1, 0.50, (0, 0), (0, 3, 0)), ("lack2", "wrack2", 2, 0.55, (0.1, 0.12), (1.5, 176, 1)), ("lack", "wrack1", 3, 0.7, (-0.1, -0.15), (-1.5, 7, -2))):
        n0 = len(k.parts)
        base = rusty_kind if name == "wrack1" else burnt_kind
        foreign_wreck(k, name, lambda *a, m=m: {"lack": m, "gummi": "gummi"}.get(base(*a), "dunkel"), (2.42, 2.75, 2.42) if name == "wrack1" else (2.3, 2.45, 2.42), 2700)
        crush(k, n0, sy, seedv, 0.07)
        top = max(v.co.z for o in k.parts[n0:] for v in o.data.vertices)
        move(k, n0, (pos[0], y, pos[1]), r)
        y += top * 0.84


def wreck(k):
    move(k, sedan(k, "lack", 6, 0.8), (0, -0.12, 0), (2, 0, 5))
    k.box("rost", (1.1, 0.03, 0.8), (0.5, 0.95, -1.6), (-28, 12, 6), 0.01)


def foreign_wreck(k, name, kind, scale, faces, lean=(0, 0, 0)):
    """Form eines freien Wracks (CC0, siehe QUELLEN.md). Statt des Bildes bekommt jede Fläche einen Werkstoff des Spiels:
    kind(r, g, b, x, y, z) wählt ihn nach der Bildfarbe (linear) und dem Ort."""
    n0 = len(k.parts)
    src = wagen.Vorlage(k, name, lambda p: (-p.x * scale[0], p.z * scale[1], p.y * scale[2]))
    pic = next(i for i in bpy.data.images if "diffuse" in i.name)
    w, h = pic.size
    px = np.empty(w * h * 4, np.float32)
    pic.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)[..., :3]
    o = next(iter(src.obs.values()))
    # Erst verschweißen, sonst reißen die Bleche beim Verkleinern auseinander
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
    bm.to_mesh(o.data)
    bm.free()
    mod = o.modifiers.new("d", "DECIMATE")
    mod.ratio = faces / sum(len(p.vertices) - 2 for p in o.data.polygons)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = me
    low = min(v.co.z for v in me.vertices)
    me.transform(Matrix.Translation((0, 0, -low)))
    uv = me.uv_layers[0].data
    mats = []
    for p in me.polygons:
        q = [uv[i].uv for i in p.loop_indices]
        q.append(sum(q, Vector((0, 0))) / len(q))
        c = sum(px[int(a.y % 1 * (h - 1)), int(a.x % 1 * (w - 1))] for a in q) / len(q)
        c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
        mats.append(kind(*c, *src.pos(p.center)))
    for m in dict.fromkeys(mats):
        order = iter(range(len(o.data.polygons)))
        part = src.split(o, lambda *_: mats[next(order)] == m)
        mats = [q for q in mats if q != m]
        src.take(part, m)
    move(k, n0, (0, -0.05, 0), lean)


def rusty_kind(r, g, b, x, y, z):
    if r > 1.5 * b:
        return "lack"  # Rost und Lackreste zeichnet das Material selbst, feiner als jede Fläche
    if y > 0.82 and -1.0 < z < 1.75 and max(r, g, b) < 0.5:
        return "glas"
    if y < 0.68 and abs(x) > 0.6 and min(abs(z + 1.45), abs(z - 1.4)) < 0.42:
        return "gummi"
    return "dunkel" if max(r, g, b) < 0.09 else "lack"


def burnt_kind(r, g, b, x, y, z):
    return "lack"


def wreck_rusty(k):
    foreign_wreck(k, "wrack1", rusty_kind, (2.42, 2.75, 2.42), 9000, (1, 0, 2))


def wreck_burnt(k):
    foreign_wreck(k, "wrack2", burnt_kind, (2.3, 2.45, 2.42), 9000, (-1, 0, -2))


def tanker(k):
    """Umgekippter Tankauflieger, liegt entlang z, 11 m."""
    n0 = len(k.parts)
    prof = [(0, -5.4), (0.7, -5.35), (1.15, -5.1), (1.25, -4.7), (1.25, 4.7), (1.15, 5.1), (0.7, 5.35), (0, 5.4)]
    k.lathe("lack", prof, (0, 1.9, 0), (90, 0, 0), 40, 50)
    for z in (-4.6, -2.7, -0.9, 0.9, 2.7, 4.6):
        k.ring("stahl", 1.27, 0.045, (0, 1.9, z), (90, 0, 0), 36)
    for z in (-3.6, 0, 3.6):
        k.cyl("stahl", 0.36, 0.2, (0, 3.2, z), (0, 0, 0), 20)
    k.box("stahl", (0.7, 0.06, 9.4), (0.5, 3.12, 0), bev=0.01)
    for s in (-1, 1):
        k.box("lack2", (0.16, 0.3, 9.8), (s * 0.5, 0.62, 0), bev=0.03)
        for z in (2.4, 3.7):
            k.lathe("gummi", [(0.3, -0.14), (0.4, -0.17), (0.5, -0.13), (0.5, 0.13), (0.4, 0.17), (0.3, 0.14)], (s * 0.95, 0.35, z), (0, 0, 90), 24)
            k.lathe("felge", [(0.31, 0), (0.2, 0.04), (0, 0.05)], (s * 1.02, 0.35, z), (0, 0, -90 * s), 18)
        k.box("dunkel", (0.12, 1.0, 0.12), (s * 0.5, 0.2, -2.8), bev=0.02)
    for z in (2.4, 3.7):
        k.cyl("dunkel", 0.08, 2.0, (0, 0.35, z), (0, 0, 90), 12)
    move(k, n0, (1.6, 1.25, 0), (0, 0, 97))


def tyres(k):
    rnd = random.Random(4)
    for x, z, n in ((0, 0, 5), (0.95, 0.15, 3), (-0.4, 0.95, 4), (0.55, 1.0, 2)):
        for i in range(n):
            tyre(k, x + rnd.uniform(-0.07, 0.07), 0.14 + i * 0.27, z + rnd.uniform(-0.07, 0.07), rnd.uniform(0.46, 0.52), 0.27, rnd.uniform(-4, 4))
    tyre(k, -1.0, 0.42, 0.1, 0.48, 0.26, 72)


def tyre(k, x, y, z, s, w, tilt):
    k.lathe("gummi", [(0.58 * s, -w * 0.3), (0.62 * s, -w * 0.42), (0.8 * s, -w * 0.5), (0.95 * s, -w * 0.42), (s, -w * 0.28), (s, w * 0.28), (0.95 * s, w * 0.42), (0.8 * s, w * 0.5), (0.62 * s, w * 0.42), (0.58 * s, w * 0.3)], (x, y, z), (tilt, 0, tilt * 0.5), 22)
    k.lathe("dunkel", [(0.58 * s, -w * 0.3), (0.8 * s, 0), (0.58 * s, w * 0.3)], (x, y, z), (tilt, 0, tilt * 0.5), 22)


def barricade(k):
    """Sperre aus Blechen und angespitzten Trägern, 5 m breit."""
    rnd = random.Random(7)
    x = -2.4
    while x < 2.3:
        w = rnd.uniform(0.5, 0.9)
        h = rnd.uniform(1.3, 2.1)
        k.box(rnd.choice(["rost", "lack", "lack2", "stahl"]), (w, h, 0.05), (x + w / 2, h / 2, rnd.uniform(-0.05, 0.05)), (rnd.uniform(-5, 5), 0, rnd.uniform(-4, 4)), 0.01)
        x += w * 0.92
    for y in (0.5, 1.25):
        k.tube("rost", [(-2.6, y, 0.12), (2.6, y + 0.1, 0.12)], 0.06, 8)
    for i in range(6):
        a = -2.2 + i * 0.88
        k.tube("rost", [(a, 0.0, 1.0), (a + 0.1, 0.9, 0.0), (a + 0.2, 1.7, -0.85)], 0.055, 8)
        k.lathe("stahl", [(0.055, 0), (0, 0.34)], (a + 0.2, 1.68, -0.84), (47, 0, 0), 8)
    k.box("warn", (1.4, 0.4, 0.03), (0.5, 1.0, -0.09), (0, 0, 4), 0.005)
    k.rivets([(rnd.uniform(-2.4, 2.4), rnd.uniform(0.2, 1.4), -0.06) for _ in range(40)], 0.022)


def corrugated(k, m, w, h, pos, r, waves=9):
    """Wellblech, steht auf pos."""
    M = k.rot(*r)
    n = waves * 4
    rows = []
    for i in range(n + 1):
        x = -w / 2 + w * i / n
        d = 0.028 * math.sin(i * TAU / 4)
        row = []
        for y in (0, h * 0.5, h):
            q = M @ Vector((x, -d, y))
            row.append((pos[0] + q.x, pos[1] + q.z, pos[2] - q.y))
        rows.append(row)
    k.loft(m, rows, 0.012, 60)


def hut(k):
    """Hütte aus Wellblech, 6 x 5 m, mit Wassertank auf dem Dach."""
    rnd = random.Random(3)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box("holz", (0.18, 3.1, 0.18), (sx * 2.9, 1.45, sz * 2.4), bev=0.02)
    for i in range(4):
        for s in (-1, 1):
            if s < 0 and i == 1:
                continue
            corrugated(k, rnd.choice(["rost", "lack", "lack2", "stahl"]), 1.56, rnd.uniform(2.55, 2.85), (-2.25 + i * 1.5, 0, s * 2.45), (0, 0, rnd.uniform(-1.5, 1.5)))
    for i in range(3):
        for s in (-1, 1):
            corrugated(k, rnd.choice(["rost", "lack", "lack2", "stahl"]), 1.7, rnd.uniform(2.55, 2.8), (s * 2.95, 0, -1.6 + i * 1.6), (0, 90, rnd.uniform(-1.5, 1.5)))
    k.box("dunkel", (5.7, 2.5, 4.7), (0, 1.25, 0.05), bev=0.0, seg=1)
    k.box("holz", (1.1, 2.1, 0.08), (-0.75, 1.05, -2.52), (0, 0, 0), 0.02)
    for i in range(5):
        corrugated(k, rnd.choice(["rost", "stahl", "rost", "lack"]), 1.5, 6.0, (-2.8 + i * 1.4, 2.75 + (i % 2) * 0.03, 3.0), (-84, 0, 0), 8)
    for x, z in ((-1.2, 0.4), (1.7, -0.9)):
        tyre(k, x, 3.18, z, 0.42, 0.24, 3)
    k.cyl("lack2", 0.85, 1.5, (1.4, 4.1, 1.2), (0, 0, 0), 28, 0.06)
    for y in (3.6, 4.1, 4.6):
        k.ring("stahl", 0.86, 0.02, (1.4, y, 1.2), n=26)
    k.box("holz", (1.9, 0.12, 1.9), (1.4, 3.3, 1.2), bev=0.02)
    k.tube("stahl", [(-2.6, 2.6, 2.2), (-2.6, 6.4, 2.2)], 0.035, 6)
    for i in range(4):
        k.tube("stahl", [(-3.2 + i * 0.05, 5.2 + i * 0.3, 2.2), (-2.0 - i * 0.05, 5.2 + i * 0.3, 2.2)], 0.014, 5)
    k.box("plane", (3.4, 0.05, 2.2), (0.8, 2.5, -3.5), (-9, 0, 0), 0.02)
    for x in (-0.8, 2.4):
        k.tube("holz", [(x, 0, -4.5), (x, 2.36, -4.5)], 0.05, 6)
    k.cyl("rost", 0.3, 0.9, (2.2, 0.45, -3.2), (0, 0, 0), 20)


def tower(k):
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.tube("rost", [(sx * 1.9, -0.6, sz * 1.9), (sx * 1.25, 7.0, sz * 1.25), (sx * 1.25, 9.4, sz * 1.25)], 0.11, 9, steps=2)
        for y in (1.6, 3.4, 5.2):
            f = 1.9 - 0.65 * y / 7
            k.tube("rost", [(sx * f, y, -f), (sx * f, y, f)], 0.06, 7)
            k.tube("rost", [(-f, y, sx * f), (f, y, sx * f)], 0.06, 7)
            k.tube("stahl", [(sx * f, y, -f), (sx * (f - 0.14), y + 1.7, f - 0.14)], 0.035, 6)
            k.tube("stahl", [(-f, y, sx * f), (f - 0.14, y + 1.7, sx * (f - 0.14))], 0.035, 6)
    k.box("holz", (3.2, 0.14, 3.2), (0, 7.0, 0), bev=0.02)
    rnd = random.Random(2)
    for s in (-1, 1):
        for i in range(4):
            k.box(rnd.choice(["rost", "lack", "stahl"]), (0.78, rnd.uniform(0.8, 1.2), 0.05), (-1.17 + i * 0.78, 7.55, s * 1.5), (0, 0, rnd.uniform(-3, 3)), 0.01)
            k.box(rnd.choice(["rost", "lack2", "stahl"]), (0.05, rnd.uniform(0.8, 1.2), 0.78), (s * 1.5, 7.55, -1.17 + i * 0.78), (rnd.uniform(-3, 3), 0, 0), 0.01)
    corrugated(k, "rost", 3.8, 3.9, (0, 9.42, 1.9), (-88, 0, 0), 14)
    k.cyl("stahl", 0.3, 0.4, (0, 8.5, -1.4), (90, 0, 0), 22)
    k.lathe("licht", [(0, -0.02), (0.27, 0.0), (0.15, 0.05), (0, 0.06)], (0, 8.5, -1.6), (-90, 0, 0), 20)
    for i in range(20):
        k.tube("stahl", [(-0.22, i * 0.35, -1.98 + i * 0.033), (0.22, i * 0.35, -1.98 + i * 0.033)], 0.02, 6)


def pylon(k):
    """Hochspannungsmast, 21 m."""
    def w(y):
        return 1.9 - 1.35 * min(y / 14, 1)
    ys = [0, 2.6, 5.0, 7.2, 9.2, 11.0, 12.6, 14.0, 15.8, 17.6, 19.4]
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.tube("stahl", [(sx * w(y), y, sz * w(y)) for y in ys], 0.085, 5, steps=1)
            k.box("beton", (0.9, 1.4, 0.9), (sx * 1.95, -0.4, sz * 1.95), bev=0.06)
    for a, b in zip(ys, ys[1:]):
        for s in (-1, 1):
            for f in (1, -1):
                k.tube("stahl", [(-f * w(a), a, s * w(a)), (f * w(b), b, s * w(b))], 0.035, 4)
                k.tube("stahl", [(s * w(a), a, -f * w(a)), (s * w(b), b, f * w(b))], 0.035, 4)
            k.tube("stahl", [(-w(b), b, s * w(b)), (w(b), b, s * w(b))], 0.035, 4)
    for y, L in ((14.0, 4.6), (17.6, 3.6)):
        for s in (-1, 1):
            for z in (-0.5, 0.5):
                k.tube("stahl", [(s * 0.5, y, z), (s * L, y + 0.25, 0)], 0.055, 5)
                k.tube("stahl", [(s * 0.5, y + 1.7, z), (s * L, y + 0.25, 0)], 0.045, 5)
            k.lathe("dunkel", [(0.03, 0.9), (0.13, 0.8), (0.05, 0.72), (0.13, 0.62), (0.05, 0.54), (0.13, 0.44), (0.05, 0.36), (0.13, 0.26), (0.03, 0.15), (0.03, 0)], (s * L, y - 0.65, 0), seg=12)
    k.lathe("stahl", [(0.55, 19.4), (0, 21)], (0, 0, 0), (0, 0, 0), 4)


def drums(k):
    """Vier Ölfässer auf einer Palette; explodieren."""
    for i in range(5):
        k.box("holz", (1.5, 0.05, 0.22), (0, 0.17, -0.6 + i * 0.3), bev=0.008, seg=1)
    for x in (-0.6, 0, 0.6):
        k.box("holz", (0.12, 0.13, 1.4), (x, 0.08, 0), bev=0.008, seg=1)
    for i, (x, z, m) in enumerate(((-0.36, -0.36, "lack2"), (0.36, -0.34, "lack2"), (-0.33, 0.37, "warn"), (0.37, 0.36, "lack2"))):
        y = 0.2
        k.lathe(m, [(0, 0), (0.3, 0), (0.315, 0.02), (0.3, 0.05), (0.3, 0.29), (0.318, 0.31), (0.3, 0.33), (0.3, 0.6), (0.318, 0.62), (0.3, 0.64), (0.3, 0.88), (0.315, 0.92), (0.29, 0.93), (0.28, 0.9), (0, 0.9)], (x, y, z), (0, i * 40, 0), 24)
        k.cyl("stahl", 0.035, 0.03, (x + 0.16, y + 0.91, z), (0, 0, 0), 10, 0.005)
    k.ring("stahl", 0.72, 0.012, (0, 0.72, 0), (0, 45, 0), 4)


def firebarrel(k):
    k.lathe("rost", [(0, 0), (0.3, 0), (0.31, 0.28), (0.325, 0.3), (0.31, 0.32), (0.31, 0.58), (0.325, 0.6), (0.31, 0.62), (0.305, 0.9), (0.32, 0.91), (0.29, 0.92), (0.28, 0.7), (0, 0.68)], (0, 0, 0), (0, 0, 0), 26)
    for i in range(4):
        a = TAU * i / 4
        k.box("dunkel", (0.1, 0.05, 0.03), (math.sin(a) * 0.31, 0.2, math.cos(a) * 0.31), (0, math.degrees(a), 0), 0.005)
    for i in range(5):
        k.tube("holz", [(math.cos(i * 1.3) * 0.1, 0.6, math.sin(i * 1.3) * 0.1), (math.cos(i * 1.3 + 0.4) * 0.26, 1.08, math.sin(i * 1.3 + 0.4) * 0.26)], 0.035, 6)


def crate(k):
    """Fundkiste: Munitionskiste, der Deckel trägt die Farbe des Inhalts."""
    k.box("stahl", (1.2, 0.62, 0.8), (0, 0, 0), bev=0.035, seg=3)
    k.box("lack", (1.26, 0.16, 0.86), (0, 0.33, 0), bev=0.03, seg=3)
    for x in (-0.42, 0.42):
        k.box("lack", (0.1, 0.66, 0.88), (x, 0, 0), bev=0.012)
        k.box("messing", (0.09, 0.14, 0.04), (x, 0.2, -0.45), bev=0.012)
    for s in (-1, 1):
        k.tube("dunkel", [(s * 0.61, 0.05, -0.16), (s * 0.72, 0.0, -0.12), (s * 0.72, 0.0, 0.12), (s * 0.61, 0.05, 0.16)], 0.02, 7)


def container(k):
    W, H, L = 2.5, 2.6, 6.0
    k.box("lack", (W - 0.2, H - 0.1, L - 0.2), (0, 0, 0), bev=0.02)
    for i in range(19):
        for x in (-1, 1):
            k.box("lack", (0.09, H - 0.2, 0.17), (x * (W / 2 - 0.1), 0, -L / 2 + 0.3 + i * 0.3), bev=0.035, seg=1)
    for i in range(7):
        k.box("lack", (0.17, H - 0.2, 0.09), (-W / 2 + 0.35 + i * 0.3, 0, L / 2 - 0.1), bev=0.035, seg=1)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box("lack", (0.16, H, 0.16), (sx * (W / 2 - 0.08), 0, sz * (L / 2 - 0.08)), bev=0.02)
            for sy in (-1, 1):
                k.box("stahl", (0.22, 0.2, 0.24), (sx * (W / 2 - 0.09), sy * (H / 2 - 0.08), sz * (L / 2 - 0.1)), bev=0.03)
        for sy in (-1, 1):
            k.box("lack", (0.13, 0.14, L), (sx * (W / 2 - 0.07), sy * (H / 2 - 0.07), 0), bev=0.02)
        k.box("lack", (W / 2 - 0.12, H - 0.22, 0.07), (sx * (W / 4 - 0.02), 0, -L / 2 + 0.08), bev=0.02)
        for x in (0.32, 0.86):
            k.tube("stahl", [(sx * x, -H / 2 + 0.14, -L / 2 + 0.01), (sx * x, H / 2 - 0.14, -L / 2 + 0.01)], 0.028, 7)
            k.box("stahl", (0.1, 0.05, 0.08), (sx * x, -0.15, -L / 2 - 0.0), bev=0.01)
    for sy in (-1, 1):
        for sz in (-1, 1):
            k.box("lack", (W, 0.13, 0.13), (0, sy * (H / 2 - 0.07), sz * (L / 2 - 0.07)), bev=0.02)


def ramp(k):
    k.box("rost", (6, 0.18, 11), (0, 0.1, 0), bev=0.04)
    for i in range(5):
        k.box("stahl", (0.22, 0.34, 10.8), (-2.6 + i * 1.3, -0.12, 0), bev=0.03)
    for i in range(14):
        for x in range(5):
            k.box("stahl", (0.5, 0.03, 0.07), (-2.3 + x * 1.15, 0.2, -5 + i * 0.77), (0, 35 if (i + x) % 2 else -35, 0), 0.01, seg=1)
    for s in (-1, 1):
        k.box("warn", (0.24, 0.05, 11), (s * 2.86, 0.2, 0), bev=0.01)
        for z in (2.0, 4.6):
            k.tube("rost", [(s * 2.5, 0.0, z), (s * 2.7, -4.0, z + 0.3)], 0.12, 7)


def windpump(k):
    for i in range(4):
        a = TAU * (i + 0.5) / 4
        k.tube("stahl", [(math.cos(a) * 1.7, -0.5, math.sin(a) * 1.7), (math.cos(a) * 0.25, 9.2, math.sin(a) * 0.25)], 0.06, 6)
        b = TAU * (i + 1.5) / 4
        for y in (0.4, 2.8, 5.0, 7.0):
            r0, r1 = 1.7 - 1.45 * (y + 0.5) / 9.7, 1.7 - 1.45 * (min(y + 2.2, 9) + 0.5) / 9.7
            k.tube("stahl", [(math.cos(a) * r0, y, math.sin(a) * r0), (math.cos(b) * r0, y, math.sin(b) * r0)], 0.03, 5)
            k.tube("stahl", [(math.cos(a) * r0, y, math.sin(a) * r0), (math.cos(b) * r1, y + 2.2, math.sin(b) * r1)], 0.022, 5)
    k.cyl("dunkel", 0.2, 0.9, (0, 9.4, -0.1), (90, 0, 0), 14)
    k.tube("stahl", [(0, 9.4, 0.3), (0, 9.4, 2.4)], 0.04, 6)
    k.box("rost", (0.03, 1.1, 1.3), (0, 9.5, 2.7), (0, 0, 0), 0.01, top=(1, 1.3))


def windrotor(k):
    k.cyl("dunkel", 0.18, 0.2, (0, 0, 0), (90, 0, 0), 14)
    n = 14
    for i in range(n):
        if i in (3, 9):
            continue
        a = TAU * i / n
        c, s = math.cos(a), math.sin(a)
        rows = []
        for r, w in ((0.5, 0.14), (1.2, 0.28), (1.9, 0.38)):
            rows.append([(c * r - s * t * w, s * r + c * t * w, t * 0.16 * 0.6) for t in (-1, 0, 1)])
        k.loft("stahl", rows, 0.012)
        k.tube("rost", [(0, 0, 0), (c * 1.85, s * 1.85, 0.03)], 0.02, 5)
    k.ring("rost", 1.25, 0.018, (0, 0, 0.03), (90, 0, 0), 28)


def lamp_post(k):
    k.tube("stahl", [(0, -0.4, 0), (0.05, 3.5, 0), (0.5, 6.4, 0.1), (1.6, 7.3, 0.2), (2.3, 7.0, 0.25)], 0.085, 9)
    k.box("dunkel", (0.8, 0.14, 0.3), (2.5, 6.9, 0.26), (0, 0, -14), 0.04)
    k.cyl("stahl", 0.17, 0.7, (0, 0.2, 0), (0, 0, 0), 14)


# ------------------------------------------------------------ Natur

def rough(bm, scale, amount, seedv, strata=0.0):
    off = Vector((seedv * 7.1, seedv * 3.3, seedv * 5.7))
    bm.normal_update()
    move_to = []
    for v in bm.verts:
        q = v.co * scale + off
        n = noise.fractal(q, 0.85, 2.1, 5) * amount + (0.5 - abs(noise.noise(q * 0.6))) * amount * 0.8
        if strata:
            # Ausgewaschene Schichten: harte Bänke stehen vor, weiche treten zurück
            h = v.co.z * 0.8 + noise.noise(q * 0.5) * 1.8
            n += strata * (0.5 - abs((h % 1.0) - 0.5) * 2.0) * (1.0 - abs(v.normal.z))
        move_to.append(v.normal * n)
    for v, d in zip(bm.verts, move_to):
        v.co += d


def chipped(seedv, sub, cuts=11):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    rnd = random.Random(seedv)
    for _ in range(cuts):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.35, 1))).normalized()
        c = rnd.uniform(0.55, 0.88)
        for v in bm.verts:
            o = v.co.dot(d) - c
            if o > 0:
                v.co -= d * o * 0.96
    return bm


def rock(seedv):
    def build(k):
        bm = chipped(seedv, 4, 26)
        rough(bm, 1.9, 0.09, seedv)
        k.add(bm, "stein", 28)
    return build


def spire(seedv):
    """Felsnadel, etwa 3 m breit und 7 m hoch, geschichtet."""
    def build(k):
        rnd = random.Random(seedv)
        for i in range(3):
            bm = chipped(seedv * 5 + i, 5, 20)
            s = (1.0, 0.72, 0.55)[i]
            h = (3.9, 2.5, 1.5)[i] * rnd.uniform(0.9, 1.1)
            bm.transform(Matrix.Translation(Vector((rnd.uniform(-0.9, 0.9) * (i > 0) * 1.6, rnd.uniform(-0.9, 0.9) * (i > 0) * 1.6, h * 0.62))) @ Matrix.Rotation(rnd.uniform(-0.12, 0.12), 4, "X") @ Matrix.Diagonal((1.75 * s, 1.55 * s, h, 1)))
            rough(bm, 0.8, 0.34, seedv + i, 0.16)
            k.add(bm, "stein", 32)
    return build


def dead_tree(seedv):
    def build(k):
        rnd = random.Random(seedv)

        def branch(p, d, L, rad, depth):
            pts = [p]
            n = 4
            for i in range(n):
                d = (d + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.12, 0.22), rnd.uniform(-0.3, 0.3)))).normalized()
                pts.append(pts[-1] + d * L / n)
            for i in range(n):
                a, b = pts[i], pts[i + 1]
                bm = bmesh.new()
                dirv = Vector((b.x - a.x, -(b.z - a.z), b.y - a.y))
                M = Matrix.Translation(Vector((a.x, -a.z, a.y)) + dirv / 2) @ dirv.to_track_quat("Z", "Y").to_matrix().to_4x4()
                bmesh.ops.create_cone(bm, cap_ends=False, segments=9 if depth == 0 else 6, radius1=rad * (1 - 0.16 * i), radius2=rad * (1 - 0.16 * (i + 1)), depth=dirv.length * 1.05, matrix=M)
                k.add(bm, "holz", 70)
            if depth < 3:
                for _ in range((4, 3, 2)[depth]):
                    q = pts[rnd.randint(2, n)]
                    nd = (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-0.1, 0.7), rnd.uniform(-1, 1)))).normalized()
                    branch(q, nd, L * rnd.uniform(0.5, 0.72), rad * 0.45, depth + 1)
        branch(Vector((0, -0.3, 0)), Vector((0.08, 1, 0.05)), 3.4, 0.24, 0)
        for i in range(5):
            a = TAU * i / 5 + 0.3
            k.tube("holz", [(math.cos(a) * 0.15, 0.35, math.sin(a) * 0.15), (math.cos(a) * 0.5, 0.05, math.sin(a) * 0.5), (math.cos(a) * 1.0, -0.2, math.sin(a) * 1.0)], 0.07, 6)
    return build


def grass(k):
    """Dürres Grasbüschel."""
    rnd = random.Random(1)
    for i in range(16):
        a = rnd.uniform(0, TAU)
        r = rnd.uniform(0, 0.13)
        L, bend, w = rnd.uniform(0.3, 0.62), rnd.uniform(0.12, 0.42), rnd.uniform(0.012, 0.02)
        c, s = math.cos(a), math.sin(a)
        rows = []
        for t in (0, 0.5, 1):
            d = r + bend * t * t
            rows.append([(c * d - s * w * (1 - t * 0.9) * q, L * t * (1 - 0.18 * t), s * d + c * w * (1 - t * 0.9) * q) for q in (-1, 1)])
        k.loft("gras", rows, 0, 80)


ALL = {
    "fahrbahn": lambda k: deck(k, False), "fahrbahn_bruch": lambda k: deck(k, True), "pfeiler": pillar, "bruecke": truss,
    "tank": storage, "kolonne": column, "rohrbruecke": rack,
    "schrottstapel": wreck_stack, "wrack": wreck, "wrack1": wreck_rusty, "wrack2": wreck_burnt, "tanklaster": tanker, "reifenstapel": tyres, "barrikade": barricade, "huette": hut, "wachturm": tower,
    "mast": pylon, "faesser": drums, "feuertonne": firebarrel, "kiste": crate, "container": container, "rampe": ramp,
    "windpumpe": windpump, "windrotor": windrotor, "laterne": lamp_post,
    "fels0": rock(2), "fels1": rock(6), "fels2": rock(11), "nadel0": spire(3), "nadel1": spire(7), "baum0": dead_tree(4), "baum1": dead_tree(9), "gras": grass,
}
