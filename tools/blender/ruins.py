"""Bauten für Raffinerie, Schrottplatz und versandete Stadt. Wird von models.py geladen und benutzt dessen Bausteine."""
import bmesh
import math
import random
from mathutils import Matrix, Vector, noise

import wasteland
from fassaden import Fassade, Wall

TAU = math.tau


def slab(k, m, size, pos, r=(0, 0, 0)):
    """Schlichter Quader ohne gebrochene Kanten."""
    return k.box(m, size, pos, r, 0.0, seg=1)


def wall(k, m, w, h, pos, ry=0, holes=(), top=None, t=0.3, step=0.7):
    """Wand entlang x mit Öffnungen (x0, x1, y0, y1) und zackiger Oberkante top(x). pos ist die Mitte des Fußes."""
    xs, ys = {-w / 2, w / 2}, {0.0, h}
    for x0, x1, y0, y1 in holes:
        xs |= {x0, x1}
        ys |= {y0, min(y1, h)}
    if top:
        n = max(2, int(w / step * 1.4))
        xs |= {-w / 2 + w * i / n for i in range(n + 1)}
        ys |= {h * i / int(h / 0.36) for i in range(int(h / 0.36))}

    def thin(q):
        out = []
        for v in sorted(q):
            if not out or v - out[-1] > 0.04:
                out.append(v)
        return out
    xs, ys = thin(xs), thin(ys)
    nx, ny = len(xs) - 1, len(ys) - 1

    def solid(i, j):
        if not (0 <= i < nx and 0 <= j < ny):
            return False
        c, y = (xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2
        return (not top or y < top(c)) and not any(x0 < c < x1 and y0 < y < y1 for x0, x1, y0, y1 in holes)
    full = [[solid(i, j) for j in range(ny)] for i in range(nx)]
    if top:
        # Was nach dem Einsturz in der Luft hinge, fällt mit
        for i in range(nx):
            for j in range(1, ny):
                if full[i][j] and not any(full[a][b] for a, b in ((i, j - 1), (i - 1, j), (i + 1, j)) if 0 <= a < nx):
                    full[i][j] = False
    ok = lambda i, j: 0 <= i < nx and 0 <= j < ny and full[i][j]
    bm = bmesh.new()
    spot = {}
    rnd = random.Random(int(w * 100 + h * 10))

    def at(i, j, s):
        if (i, j, s) not in spot:
            dx = dy = 0.0
            if top and 0 < i < nx and j > 0:
                # Nur Bruchkanten verziehen, Fensteröffnungen bleiben gerade
                near = [(a, b) for a in (i - 1, i) for b in (j - 1, j)]
                loose = [q for q in near if not ok(*q)]
                hole = any(x0 - 0.05 < xs[i] < x1 + 0.05 and y0 - 0.05 < ys[j] < y1 + 0.05 for x0, x1, y0, y1 in holes)
                if loose and len(loose) < 4 and not hole:
                    dx, dy = rnd.uniform(-0.14, 0.14), rnd.uniform(-0.15, 0.10)
            for q in (0, 1):
                spot[(i, j, q)] = bm.verts.new((xs[i] + dx + (rnd.uniform(-0.05, 0.05) if dx else 0), (q - 0.5) * t, ys[j] + dy + (rnd.uniform(-0.05, 0.05) if dx else 0)))
        return spot[(i, j, s)]
    for i in range(nx):
        for j in range(ny):
            if not full[i][j]:
                continue
            for s in (0, 1):
                bm.faces.new((at(i, j, s), at(i + 1, j, s), at(i + 1, j + 1, s), at(i, j + 1, s)))
            for (a, b), p, q in (((i - 1, j), (i, j), (i, j + 1)), ((i + 1, j), (i + 1, j), (i + 1, j + 1)), ((i, j - 1), (i, j), (i + 1, j)), ((i, j + 1), (i, j + 1), (i + 1, j + 1))):
                if not ok(a, b) and b >= 0:
                    bm.faces.new((at(*p, 0), at(*q, 0), at(*q, 1), at(*p, 1)))
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts, edges=bm.edges)
    bm.transform(Matrix.Translation(k.V(*pos)) @ k.rot(0, ry, 0))
    return k.add(bm, m, 30)


def cooler(k, w, x, y, s=1.0):
    """Klimagerät an der Wand w: Kasten mit Lüfter auf zwei Winkeln."""
    n0 = len(k.parts)
    k.box("weiss", (0.95, 0.68, 0.4), (0, 0.34, 0.24), bev=0.025)
    k.ring("dunkel", 0.24, 0.018, (-0.16, 0.34, 0.45), (90, 0, 0), 16)
    k.cyl("dunkel", 0.235, 0.02, (-0.16, 0.34, 0.443), (90, 0, 0), 16, 0.0)
    for i in range(3):
        k.box("stahl", (0.46, 0.012, 0.012), (-0.16, 0.22 + i * 0.12, 0.455), bev=0.0, seg=1)
    for i in range(6):
        k.box("dunkel", (0.22, 0.02, 0.012), (0.32, 0.14 + i * 0.08, 0.442), bev=0.0, seg=1)
    for q in (-0.36, 0.36):
        k.box("rost", (0.05, 0.05, 0.5), (q, -0.03, 0.22), bev=0.0, seg=1)
        k.tube("rost", [(q, -0.4, 0.0), (q, -0.04, 0.44)], 0.018, 4)
    k.tube("gummi", [(0.45, 0.1, 0.1), (0.62, 0.0, 0.05), (0.62, -0.7, 0.03)], 0.022, 5)
    M = Matrix.Translation(k.V(*w.at(x, y))) @ k.rot(0, w.face, 0) @ Matrix.Diagonal((s, s, s, 1))
    for o in k.parts[n0:]:
        o.data.transform(M)


def frame(k, x, y, z, w, h, ry, m="holz"):
    """Fensterrahmen mit Sprossen."""
    M = k.rot(0, ry, 0)

    def at(px, py):
        q = M @ Vector((px, 0, py))
        return (x + q.x, y + q.z, z - q.y)
    for a, b in (((-w / 2, 0), (w / 2, 0)), ((-w / 2, h), (w / 2, h)), ((-w / 2, 0), (-w / 2, h)), ((w / 2, 0), (w / 2, h)), ((0, 0), (0, h))):
        k.tube(m, [at(*a), at(*b)], 0.05, 4)


def broken(rnd, low, high, x0, x1):
    """Oberkante, die zwischen x0 und x1 weggebrochen ist."""
    bits = [rnd.uniform(-0.45, 0.45) for _ in range(60)]

    def f(x):
        q = max(0.0, min(1.0, min(x - x0, x1 - x) / 1.6))
        return high - (high - low) * q + bits[int((x + 30) / 0.7) % 60] * (0.25 + q)
    return f


def lumps(k, rnd, n, reach, m=("beton", "ziegel", "putz"), big=0.9, high=0.5):
    """Trümmerstücke, in der Mitte höher aufgetürmt."""
    for _ in range(n):
        a, r = rnd.uniform(0, TAU), rnd.random() ** 0.7
        s = rnd.uniform(0.25, 1) * big
        k.box(rnd.choice(m), (s * rnd.uniform(0.6, 1.6), s * rnd.uniform(0.25, 0.7), s * rnd.uniform(0.6, 1.3)),
              (math.cos(a) * r * reach[0], (1 - r) * high + s * 0.1, math.sin(a) * r * reach[1]), (rnd.uniform(-35, 35), rnd.uniform(0, 180), rnd.uniform(-35, 35)), 0.04, seg=1, top=(rnd.uniform(0.7, 1), rnd.uniform(0.7, 1)))


# ------------------------------------------------------------ Stadt

BIG, BIG1, SMALL, PAIR = ("wohn", "window_centered_large_02"), ("wohn", "window_centered_large_01"), ("wohn", "window_centered_small_02"), ("wohn", "window_centered_double_02")
DOOR, GATE, PLAIN = ("wohn", "door_centered_small_01"), ("wohn", "door_centered_large_01"), ("wohn", "door_centered_small_02")
SHOP, HIGH = ("werk", "window_centered_large_01"), ("werk", "window_tall_large_02")


def awning(k, x0, x1, y, z, out, drop=0.7, side=-1, stripes=("lack2", "weiss")):
    """Gestreifte Markise über einem Laden, zur Straße hin durchhängend; side: -1 nach vorn (-z)."""
    n = max(2, round((x1 - x0) / 0.42))
    for i in range(n):
        a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        rows = [[(x, y - drop * f - 0.10 * math.sin(math.pi * f) - 0.03 * math.sin(x * 5) * f, z + side * out * f) for x in (a, b)] for f in (0, 0.35, 0.7, 1.0)]
        rows.append([(x, y - drop - 0.24 - 0.06 * ((i * 7) % 3), z + side * (out + 0.02)) for x in (a, b)])
        k.loft(stripes[i % len(stripes)], rows, 0.012, 60)
    for x in (x0, x1):
        k.tube("stahl", [(x, y - drop - 0.02, z + side * out), (x, y - drop - 0.35, z)], 0.02, 5)
    k.tube("stahl", [(x0, y - drop, z + side * out), (x1, y - drop, z + side * out)], 0.022, 5)


def house0(k):
    """Ladenzeile 12 x 9 m, das Dach auf einer Seite eingebrochen."""
    rnd = random.Random(21)
    F = Fassade(k)
    W, D, H, t = 12.0, 9.0, 3.6, 0.3
    # Fundament: reicht am Hang bis in den Boden
    slab(k, "beton", (W + 0.36, 2.0, D + 0.36), (0, -1.02, 0))
    front = Wall(F, (0, 0, -D / 2), 0, t, -1, broken(rnd, 1.6, H, 3.6, 8))
    back = Wall(F, (0, 0, D / 2), 0, t)
    left = Wall(F, (-W / 2, 0, 0), 90, t, -1)
    right = Wall(F, (W / 2, 0, 0), 90, t, 1, broken(rnd, 1.2, H, -1, 8))
    win = [(-5.3, -3.2, 0.6, 2.4), (-2.4, -1.3, 0.0, 2.45), (-0.6, 1.5, 0.6, 2.4), (2.3, 3.4, 0.0, 2.5)]
    rear, west, east = [(-4.6, -3.0, 0.9, 2.5), (0.6, 2.6, 0.6, 2.5), (3.6, 4.7, 0.0, 2.2)], [(-2.6, -1.0, 0.9, 2.5), (1.2, 2.8, 0.9, 2.5)], [(-3.4, -1.8, 0.9, 2.5)]
    wall(k, "putz", W, H, front.pos, 0, win, front.top, t)
    wall(k, "putz", W, H, back.pos, 0, rear, None, t)
    wall(k, "putz", D, H, left.pos, 90, west, None, t)
    wall(k, "putz", D, H, right.pos, 90, east, right.top, t)
    wall(k, "ziegel", D - 0.4, H, (1.9, 0, 0), 90, [(-1, 0.2, 0, 2.2)])
    front.shut("laden", "rollershutter_window_01_graffiti", win[0])
    front.window(DOOR, win[1])
    front.window(SHOP, win[2])
    back.window(BIG, rear[0])
    back.shut("laden", "rollershutter_window_01_graffiti", rear[1])
    back.window(PLAIN, rear[2])
    left.window(BIG, west[0])
    left.window(BIG, west[1])
    right.window(BIG, east[0])
    for w, a, b, holes in ((front, -W / 2, W / 2, win), (back, -W / 2, W / 2, rear), (left, -D / 2, D / 2, west), (right, -D / 2, D / 2, east)):
        w.run("wohn", "base_standard_01", 0.0, a, b, 0.6, 0.45, gaps=[(h[0] - 0.12, h[1] + 0.12) for h in holes if h[2] < 0.5], need=0.8)
        w.run("wohn", "cornice_standard_standard_01", H - 0.52, a, b, 1.0, 1.6, need=H - 0.2)
    front.run("wohn", "crown_standard_standard_01", H - 0.3, -W / 2 - 0.1, W / 2, 0.95, faces=420, need=H - 0.3)
    left.run("wohn", "crown_standard_standard_01", H - 0.3, -D / 2, D / 2 + 0.1, 0.95, faces=420)
    # Ladenschild ohne Schrift und Markise
    k.box("lack2", (7.2, 0.62, 0.12), (-2.0, 2.86, -D / 2 - 0.24), (0, 0, -1.2), 0.02)
    k.box("weiss", (6.9, 0.40, 0.03), (-2.0, 2.86, -D / 2 - 0.31), (0, 0, -1.2), 0.01, seg=1)
    awning(k, -5.4, -3.1, 2.62, -D / 2 - 0.3, 1.25)
    awning(k, -0.7, 1.6, 2.58, -D / 2 - 0.3, 1.1, 0.85)
    slab(k, "beton", (7.6, 0.28, D + 0.1), (-2.3, H + 0.14, 0))
    k.box("beton", (4.6, 0.26, D * 0.55), (3.6, 2.5, 1.9), (4, 0, -30), 0.02, seg=1)
    wasteland.rebar(k, -4.0, 4.0, H + 0.1, 0, 1, rnd, 0)
    for i in range(12):
        z = -4.2 + i * 0.75
        k.tube("rost", [(1.4, H + 0.12, z), (2.0, H + 0.05 + rnd.uniform(-0.1, 0.1), z), (2.3 + rnd.uniform(0, 0.4), H - rnd.uniform(0.0, 0.5), z)], 0.022, 4)
    k.cyl("lack2", 0.7, 1.3, (-3.8, H + 0.95, 2.2), seg=20)
    for x, z in ((-1.0, -1.2), (0.3, -1.2)):
        cooler(k, Wall(F, (x, H + 0.34, z), 0, 0.0, -1), 0.0, 0.0, 1.1)
    k.tube("stahl", [(-4.9, H + 0.2, -3), (-4.8, H + 2.6, -3), (-4.6, H + 3.4, -2.8)], 0.03, 5)
    cooler(k, left, 0.1, 2.35)
    back.hang("kasten", "utility_box_01_box", -1.2, 0.0, 700, scale=(1.3, 1, 1.3))
    k.tube("stahl", [(-1.2, 1.4, D / 2 + 0.2), (-1.2, H + 0.2, D / 2 + 0.2)], 0.03, 5)
    lumps(k, random.Random(5), 26, (3.4, 3.4), high=0.6)


def house1(k):
    """Zweistöckiges Eckhaus 11 x 9 m mit aufgerissener Ecke, man sieht die Decken."""
    rnd = random.Random(8)
    F = Fassade(k)
    W, D, S, t = 11.0, 9.0, 3.2, 0.36
    # Fundament: reicht am Hang bis in den Boden
    slab(k, "beton", (W + 0.42, 2.0, D + 0.42), (0, -1.02, 0))
    H = S * 2 + 0.8
    row = [(-4.5, -2.9), (-1.5, 0.1), (1.8, 3.4)]
    front = Wall(F, (0, 0, -D / 2), 0, t, -1, broken(rnd, 1.4, H, 2.4, 9))
    back = Wall(F, (0, 0, D / 2), 0, t, 1, broken(rnd, 4.6, H, -1.5, 3.5))
    left = Wall(F, (-W / 2, 0, 0), 90, t, -1)
    right = Wall(F, (W / 2, 0, 0), 90, t, 1, broken(rnd, 0.9, H, 0.2, 9))
    up = [(a, b, S + 0.7, S + 2.4) for a, b in row]
    door = (-1.35, -0.1, 0.0, 2.6)
    street = [(-4.9, -2.7, 0.6, 2.45), door, (1.7, 3.5, 0.6, 2.45)] + [up[0], (-1.35, -0.1, S + 0.13, S + 2.4), up[2]]
    rear = [(a, b, 0.7, 2.4) for a, b in row[:2]] + [(3.2, 4.3, 0.0, 2.3)] + up
    side = [(a, b, y, y + 1.7) for y in (0.7, S + 0.7) for a, b in ((-2.9, -1.3), (1.3, 2.9))]
    wall(k, "putz", W, H, front.pos, 0, street, front.top, t)
    wall(k, "putz", W, H, back.pos, 0, rear, back.top, t)
    wall(k, "putz", D, H, left.pos, 90, side, None, t)
    wall(k, "putz", D, H, right.pos, 90, side, right.top, t)
    front.shut("laden", "rollershutter_window_01_graffiti", street[0])
    front.window(DOOR, door)
    front.window(BIG1, up[0])
    front.window(PLAIN, street[4])
    for h in rear[:2] + up:
        back.window(BIG, h)
    back.window(PLAIN, rear[2])
    for h in side:
        left.window(BIG, h)
        right.window(BIG, h)
    for w, a, b, holes in ((front, -W / 2, W / 2, street), (back, -W / 2, W / 2, rear), (left, -D / 2, D / 2, side), (right, -D / 2, D / 2, side)):
        w.run("wohn", "base_standard_01", 0.0, a, b, 0.66, 0.5, gaps=[(h[0] - 0.12, h[1] + 0.12) for h in holes if h[2] < 0.5], need=0.8)
        w.run("wohn", "cornice_standard_standard_01", S - 0.14, a, b, 1.5, 2.2, need=S + 0.3)
        w.run("wohn", "crown_standard_standard_01", H - 0.62, a - 0.1, b + 0.1, 1.0, faces=420, need=H - 0.45)
    # Ecklisenen
    for x, z in ((-W / 2, -D / 2), (-W / 2, D / 2), (W / 2, D / 2)):
        k.box("weiss", (0.52, H - 0.6, 0.52), (x, (H - 0.6) / 2, z), bev=0.03, seg=1)
    slab(k, "beton", (W - 0.3, 0.26, D * 0.56), (0, S, D * 0.21))
    slab(k, "beton", (W * 0.58, 0.26, D * 0.44), (-W * 0.2, S, -D * 0.27))
    slab(k, "beton", (W * 0.6, 0.26, D - 0.3), (-W * 0.19, S * 2, 0))
    k.box("beton", (4.4, 0.24, 3.6), (3.0, 1.7, -2.3), (18, 12, -34), 0.02, seg=1)
    for i in range(9):
        z = -4.2 + i * 0.95
        k.tube("rost", [(1.0, S * 2, z), (1.7, S * 2 - 0.03, z), (2.1 + rnd.uniform(0, 0.5), S * 2 - rnd.uniform(0.1, 0.8), z + rnd.uniform(-0.1, 0.1))], 0.024, 4)
    for i in range(7):
        x = 1.2 + i * 0.6
        k.tube("rost", [(x, S, -0.4), (x, S - 0.02, -0.9), (x + rnd.uniform(-0.2, 0.2), S - rnd.uniform(0.1, 0.7), -1.4 - rnd.uniform(0, 0.4))], 0.024, 4)
    # Innen: tapezierte Wände in anderer Farbe
    wall(k, "lack2", D - 0.5, S, (0.8, 0, 0), 90, [(-0.6, 0.6, 0, 2.1)], None, 0.18)
    wall(k, "ziegel", W * 0.5, S, (-2.5, S + 0.1, 0.6), 0, [(0.2, 1.3, 0, 2.1)], broken(rnd, 1.8, S, 0.8, 4), 0.18)
    # Balkon
    slab(k, "beton", (3.4, 0.2, 1.3), (-0.8, S, -D / 2 - 0.7))
    for i in range(9):
        k.tube("rost", [(-2.45 + i * 0.41, S + 0.1, -D / 2 - 1.3), (-2.45 + i * 0.41, S + 1.0, -D / 2 - 1.3)], 0.018, 4)
    k.tube("rost", [(-2.5, S + 1.0, -D / 2 - 0.1), (-2.5, S + 1.0, -D / 2 - 1.3), (0.9, S + 1.0, -D / 2 - 1.3), (0.9, S + 1.0, -D / 2 - 0.1)], 0.03, 5, steps=1)
    awning(k, -5.0, -2.6, 2.95, -D / 2 - 0.3, 1.3)
    left.stair(0.0, S + 0.05, S, 2)
    cooler(k, right, -3.7, 4.6)
    cooler(k, back, -2.2, 4.4)
    back.hang("kasten", "utility_box_01_box", 1.5, 0.0, 700, scale=(1.3, 1, 1.4))
    k.tube("stahl", [(5.0, 0, D / 2 + 0.3), (5.0, 5.6, D / 2 + 0.3)], 0.07, 7)
    n0 = len(k.parts)
    lumps(k, random.Random(6), 34, (3.2, 3.0), high=0.9)
    wasteland.move(k, n0, (3.6, 0, -3.0), (0, 0, 0))


def house2(k):
    """Betonskelett 15 x 11 m, vier Stockwerke; das Erdgeschoss ist offen und längs (z) durchfahrbar."""
    # Fundament: reicht am Hang bis in den Boden
    for x in (-7.0, -3.4, 3.4, 7.0):
        for z in (-5.0, 0.0, 5.0):
            slab(k, "beton", (1.1, 1.8, 1.1), (x, -0.75, z))
    rnd = random.Random(31)
    F = Fassade(k)
    W, D, S = 15.0, 11.0, 3.7
    xs, zs = (-7.0, -3.4, 3.4, 7.0), (-5.0, 0.0, 5.0)
    for f in range(4):
        y = f * S + (0.9 if f else 0)
        h = S + (0.9 if f == 0 else 0)
        for x in xs:
            for z in zs:
                if f == 3 and (x > 3 or z < -4):
                    continue
                k.box("beton", (0.5, h, 0.5), (x, y + h / 2, z), bev=0.03, seg=1)
        ty = y + h
        if f < 3:
            slab(k, "beton", (W, 0.34, D), (0, ty, 0))
            for s in (-1, 1):
                slab(k, "weiss" if f == 0 else "beton", (W + 0.1, 0.55, 0.4), (0, ty - 0.2, s * (D / 2 - 0.4)))
        else:
            slab(k, "beton", (W * 0.62, 0.34, D * 0.6), (-W * 0.18, ty, D * 0.18))
            k.box("beton", (5.2, 0.3, 5.0), (4.6, y + 1.7, 1.4), (6, 10, -36), 0.02, seg=1)
    t = 0.22
    for f in (1, 2):
        y = f * S + 1.1
        for i, (x0, x1) in enumerate(zip(xs, xs[1:])):
            for s in (-1, 1):
                if rnd.random() < 0.14:
                    continue
                w = x1 - x0 - 0.5
                wide = w > 4
                holes = [(-2.6, -0.5, 0.8, 2.5), (0.5, 2.6, 0.8, 2.5)] if wide else [(-1.05, 1.05, 0.8, 2.5)]
                top = broken(rnd, rnd.uniform(0.6, 2.4), S, -1, 1) if rnd.random() < 0.3 else None
                q = Wall(F, ((x0 + x1) / 2, y, s * (D / 2 - 0.3)), 0, t, s, top)
                wall(k, "ziegel" if rnd.random() < 0.2 else "putz", w, S - 0.35, q.pos, 0, holes, top, t)
                for h in holes:
                    q.window(SHOP, h)
                if rnd.random() < 0.5 and not top:
                    cooler(k, q, 0.0 if wide else -1.2, 0.05)
        for x in (-7.0, 7.0):
            for z0 in (-2.5, 2.5):
                if rnd.random() < 0.85:
                    top = broken(rnd, 1.0, S, -2, 0.6) if rnd.random() < 0.3 else None
                    q = Wall(F, (x, y, z0), 90, t, 1 if x > 0 else -1, top)
                    wall(k, "ziegel" if rnd.random() < 0.2 else "putz", 4.4, S - 0.35, q.pos, 90, [(-1.05, 1.05, 0.8, 2.5)], top, t)
                    q.window(SHOP, (-1.05, 1.05, 0.8, 2.5))
    # Balkone mit farbigen Brüstungen
    for f, x in ((1, -5.2), (2, 5.2), (2, 0.0)):
        y = f * S + 0.95
        for s in ((1,) if f == 1 else (-1, 1)):
            slab(k, "beton", (3.2, 0.2, 1.2), (x, y, s * (D / 2 + 0.5)))
            k.box("lack2", (3.2, 0.95, 0.06), (x, y + 0.58, s * (D / 2 + 1.08)), (rnd.uniform(-4, 4), 0, rnd.uniform(-1.5, 1.5)), 0.01, seg=1)
            for e in (-1, 1):
                k.box("lack2", (0.06, 0.95, 1.1), (x + e * 1.57, y + 0.58, s * (D / 2 + 0.52)), bev=0.01, seg=1)
    Wall(F, (0, 0, 0), 90, 14.5, -1).stair(0.2, S + 0.95, S, 3)
    for i in range(16):
        x = -7 + i * 0.93
        k.tube("rost", [(x, S * 3 + 0.9, -D / 2 + 0.1), (x, S * 3 + 0.9, -D / 2 - 0.3), (x + rnd.uniform(-0.2, 0.2), S * 3 + 0.9 - rnd.uniform(0.1, 0.9), -D / 2 - 0.5)], 0.026, 4)
    for x in (3.4, 7.0):
        for z in (-0.2, 0.2):
            k.tube("rost", [(x + z, S * 3 + 1, 5), (x + z * 1.3, S * 3 + 2.1, 5 + z), (x + z * 3, S * 3 + 2.8, 5.2)], 0.03, 4)
    # Treppenhaus an der Seite
    for i in range(10):
        slab(k, "beton", (0.32, 0.2, 1.5), (-6.6 + i * 0.32, 0.3 + i * 0.22, 4.0))
    for z in (-1.6, 1.0):
        slab(k, "putz", (3.1, 3.2, 0.2), (-5.2, 1.6, z))
    core = Wall(F, (-5.2, 0, -1.6), 0, 0.2, -1)
    core.hang("tor", "rollershutter_door_graffiti", 0.5, 0.0, off=0.05)
    core.hang("kasten", "utility_box_01_box", -1.0, 0.0, 700)


def factory(k):
    """Backsteinfabrik 21 x 14 m, drei Geschosse mit hohen Fenstern und Rolltoren; steht nur als Kulisse hinter dem Rand."""
    rnd = random.Random(44)
    F = Fassade(k)
    W, D, S, t = 21.0, 14.0, 3.9, 0.4
    H = S * 3 + 0.7
    sides = [Wall(F, (0, 0, -D / 2), 0, t, -1, broken(rnd, 8.0, H, 6.0, 14)), Wall(F, (0, 0, D / 2), 0, t, 1, broken(rnd, 7.0, H, -14, -6)),
             Wall(F, (-W / 2, 0, 0), 90, t, -1, broken(rnd, 8.5, H, -12, -4)), Wall(F, (W / 2, 0, 0), 90, t, 1, broken(rnd, 8.0, H, 3, 12))]
    for i, w in enumerate(sides):
        L = W if i < 2 else D
        n = 6 if i < 2 else 4
        holes = []
        for j in range(n):
            c = -L / 2 + L * (j + 0.5) / n
            for f in range(3):
                holes.append((c - 1.1, c + 1.1, f * S + (0.0 if f == 0 else 0.7), f * S + 3.2))
        wall(k, "ziegel", L, H, w.pos, w.ry, holes, w.top, t)
        for j, h in enumerate(holes):
            if h[2] < 0.5:
                w.shut("tor", "rollershutter_door_graffiti" if j % 2 else "rollershutter_door", h, 0.0)
            else:
                w.window(HIGH, h)
        for f in (1, 2):
            w.run("werk", "cornice02_standard_standard_01", f * S + 0.35, -L / 2, L / 2, 1.5, 1.5, need=f * S + 0.8)
        w.run("werk", "crown_standard_standard_01", H - 0.35, -L / 2 - 0.1, L / 2 + 0.1, 1.5, 1.5, need=H - 0.4)
        for j in range(n + 1):
            x = -L / 2 + L * j / n
            up = min(H, w.top(x)) if w.top else H
            q = w.at(x, up / 2, 0.02)
            k.box("ziegel", (0.7, up, 0.5) if i < 2 else (0.5, up, 0.7), q, bev=0.03, seg=1)
    slab(k, "beton", (W - 0.5, 0.3, D - 0.5), (0, S, 0))
    slab(k, "beton", (W - 0.5, 0.3, D - 0.5), (0, S * 2, 0))
    slab(k, "beton", (W * 0.7, 0.3, D - 0.5), (-W * 0.08, H - 0.7, 0))
    k.cyl("lack2", 1.7, 3.2, (-5.0, H + 2.4, 2.0), seg=24, bev=0.08)
    for x in (-6.0, -4.0):
        for z in (1.0, 3.0):
            k.tube("stahl", [(x, H - 0.6, z), (x, H + 0.9, z)], 0.09, 5)
    k.lathe("rost", [(1.9, 0.0), (0.0, 0.8)], (-5.0, H + 4.0, 2.0), seg=24)
    k.cyl("ziegel", 0.9, 11.0, (6.0, H + 1.0, 3.0), seg=16, bev=0.05, rad2=0.7)


def fuel(k):
    """Tankstelle: Dach 13 x 8 m auf vier Stützen, Zapfsäulen, Preistafel."""
    rnd = random.Random(4)
    n0 = len(k.parts)
    k.box("weiss", (13, 0.7, 8), (0, 5.1, 0), bev=0.05)
    k.box("lack2", (13.08, 0.3, 8.08), (0, 5.2, 0), bev=0.04)
    k.box("dunkel", (12.4, 0.05, 7.4), (0, 4.73, 0), bev=0.0, seg=1)
    wasteland.move(k, n0, (0, 0, 0), (2.4, 0, -3.0))
    for x in (-4.4, 4.4):
        for z in (-2.2, 2.2):
            k.box("stahl", (0.36, 5.0, 0.36), (x, 2.4, z), bev=0.03)
            k.box("beton", (0.8, 0.5, 0.8), (x, 0.1, z), bev=0.05)
        k.box("beton", (1.4, 0.24, 6.4), (x, 0.1, 0), bev=0.06)
        for z in (-0.9, 0.9):
            k.box("lack", (0.62, 1.5, 0.5), (x, 0.95, z), (rnd.uniform(-5, 5), rnd.uniform(-20, 20), rnd.uniform(-6, 6)), 0.05)
            k.box("dunkel", (0.5, 0.34, 0.54), (x, 1.36, z), bev=0.02)
            k.tube("gummi", [(x + 0.34, 1.3, z), (x + 0.62, 0.7, z + 0.2), (x + 0.4, 0.28, z + 0.5), (x + 0.1, 0.3, z + 0.9)], 0.03, 6)
    for i in range(6):
        k.box("dunkel", (0.9, 0.1, 0.4), (-5 + i * 2, 4.7, 1.4 if i % 2 else -1.4), (0, 0, rnd.uniform(-8, 8)), 0.02)
    k.box("stahl", (0.3, 8.0, 0.3), (8.0, 3.8, -3.4), bev=0.03)
    k.box("stahl", (0.3, 8.0, 0.3), (9.8, 3.8, -3.4), bev=0.03)
    k.box("lack2", (2.6, 1.4, 0.34), (8.9, 7.4, -3.4), (0, 0, 3), 0.04)
    for i in range(3):
        k.box("weiss", (2.3, 0.62, 0.3), (8.9, 6.1 - i * 0.75, -3.4), (0, 0, rnd.uniform(-3, 3)), 0.02)


def church(k):
    """Glockenturm 6 x 6 m, 17 m hoch, mit Mauerresten des Kirchenschiffs (nach +z)."""
    rnd = random.Random(12)
    W, H = 6.0, 13.0
    # Fundament: reicht am Hang bis in den Boden
    slab(k, "beton", (W + 0.56, 2.0, W + 0.56), (0, -1.02, 0))
    arch = [(-0.9, 0.9, 9.4, 11.6), (-0.4, 0.4, 5.2, 6.6)]
    for z, r in ((-W / 2, 0), (W / 2, 0)):
        wall(k, "putz", W, H, (0, 0, z), r, arch + ([(-1.1, 1.1, 0, 3.0)] if z < 0 else []), None, 0.5)
    for x in (-W / 2, W / 2):
        wall(k, "putz", W, H, (x, 0, 0), 90, arch, None, 0.5)
    F = Fassade(k)
    for i, (x, z, ry, out) in enumerate(((0, -W / 2, 0, -1), (0, W / 2, 0, 1), (-W / 2, 0, 90, -1), (W / 2, 0, 90, 1))):
        q = Wall(F, (x, 0, z), ry, 0.5, out)
        for y, high in ((4.2, 1.6), (8.4, 1.6)):
            q.run("wohn", "cornice_standard_standard_01", y, -W / 2 - 0.5, W / 2 + 0.5, high, 6.0)
        q.run("wohn", "crown_standard_standard_01", 12.3, -W / 2 - 0.5, W / 2 + 0.5, 1.1, 1.7, faces=460)
        q.window(SMALL, (-0.4, 0.4, 5.2, 6.6))
        q.run("wohn", "base_standard_01", 0.0, -W / 2 - 0.4, W / 2 + 0.4, 1.2, 1.6, gaps=[(-1.3, 1.3)] if i == 0 else ())
        if i == 0:
            q.window(GATE, (-1.1, 1.1, 0.0, 3.0))
    for y, o in ((4.4, 0.05), (8.6, 0.05), (12.9, 0.3)):
        slab(k, "beton", (W + o * 2 + 0.4, 0.3, W + o * 2 + 0.4), (0, y, 0))
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box("weiss", (0.9, H, 0.9), (sx * W / 2, H / 2, sz * W / 2), bev=0.04, seg=1)
    # Turmhelm: Gerippe, zur Hälfte gedeckt
    tip = (0.5, 18.4, 0.2)
    for i in range(8):
        a, b = TAU * (i + 0.5) / 8, TAU * (i + 1.5) / 8
        p = [(math.cos(q) * 3.6, 13.0, math.sin(q) * 3.6) for q in (a, b)]
        k.tube("holz", [p[0], tip], 0.09, 5)
        for f in (0.3, 0.6):
            q = [tuple(p[j][c] * (1 - f) + tip[c] * f for c in range(3)) for j in (0, 1)]
            k.tube("holz", q, 0.05, 4)
        if i in (0, 1, 2, 5):
            f = rnd.uniform(0.55, 0.95)
            up = [tuple(p[j][c] * (1 - f) + tip[c] * f for c in range(3)) for j in (0, 1)]
            k.loft("lack2", [p, up], 0.05, 20)
    k.tube("stahl", [tip, (0.7, 20.2, 0.3)], 0.05, 5)
    k.tube("stahl", [(0.15, 19.5, 0.3), (1.15, 19.6, 0.3)], 0.045, 5)
    k.lathe("messing", [(0.0, 1.0), (0.35, 0.95), (0.5, 0.5), (0.62, 0.15), (0.8, 0.0), (0.72, 0.0)], (0, 9.7, 0), seg=20)
    k.tube("holz", [(-2.8, 10.9, 0), (2.8, 10.9, 0)], 0.12, 6)
    for x in (-4.6, 4.6):
        wall(k, "putz", 11, 5.4, (x, 0, W / 2 + 5.5), 90, [(-3.6, -2.4, 1.6, 4.0), (0.4, 1.6, 1.6, 4.0)], broken(rnd, 1.2, 5.4, -3.5 if x < 0 else -9, 9 if x < 0 else 2), 0.45)
    lumps(k, random.Random(9), 24, (3.4, 4.4), high=0.4)


def pole(k):
    """Hölzerner Leitungsmast, 9 m."""
    k.tube("holz", [(0, -1, 0), (0.05, 4, 0), (0.12, 9, 0.05)], 0.14, 8)
    for y, w in ((8.4, 2.4), (7.5, 1.8)):
        k.box("holz", (w, 0.16, 0.14), (0.12, y, 0.14), bev=0.01)
        for s in (-1, -0.5, 0.5, 1):
            k.cyl("weiss", 0.055, 0.2, (0.12 + s * w * 0.46, y + 0.18, 0.14), seg=8)
    k.cyl("stahl", 0.32, 0.9, (0.45, 6.4, 0.1), seg=14)
    for i in range(9):
        k.tube("rost", [(-0.05, 1.6 + i * 0.6, 0), (0.24 if i % 2 else -0.24, 1.62 + i * 0.6, 0)], 0.02, 4)


def rubble(k):
    """Trümmerhaufen, etwa 7 x 6 m."""
    rnd = random.Random(17)
    for i in range(4):
        k.box("beton", (rnd.uniform(1.6, 3.0), 0.26, rnd.uniform(1.4, 2.4)), (rnd.uniform(-1.6, 1.6), 0.45 + i * 0.3, rnd.uniform(-1.4, 1.4)), (rnd.uniform(-24, 24), rnd.uniform(0, 180), rnd.uniform(-24, 24)), 0.03, seg=1)
    lumps(k, rnd, 70, (3.4, 3.0), big=0.95, high=1.0)
    for i in range(14):
        a = rnd.uniform(0, TAU)
        x, z = math.cos(a) * rnd.uniform(0.3, 2), math.sin(a) * rnd.uniform(0.3, 2)
        k.tube("rost", [(x, 0.4, z), (x * 1.2, 1.2, z * 1.2), (x * 1.5 + rnd.uniform(-0.5, 0.5), rnd.uniform(1.4, 2.4), z * 1.5)], 0.025, 4)


# ------------------------------------------------------------ Raffinerie

def sphere_tank(k):
    """Kugeltank, Radius 5,2, auf Stützen."""
    R, C = 5.2, 7.0
    k.lathe("lack", [(0, -R)] + [(R * math.sin(math.pi * i / 22), -R * math.cos(math.pi * i / 22)) for i in range(1, 22)] + [(0, R)], (0, C, 0), seg=44)
    for y in (-2.4, 0.0, 2.4):
        k.ring("stahl", math.sqrt(R * R - y * y) + 0.02, 0.05, (0, C + y, 0), n=40)
    for i in range(8):
        a, b = TAU * i / 8, TAU * (i + 1) / 8
        x, z = math.cos(a), math.sin(a)
        k.tube("lack2", [(x * (R + 0.1), -0.4, z * (R + 0.1)), (x * (R + 0.05), C + 0.6, z * (R + 0.05))], 0.24, 10)
        k.lathe("beton", [(0.7, -0.6), (0.65, 0.3), (0.2, 0.34)], (x * (R + 0.1), 0, z * (R + 0.1)), seg=14)
        for y0, y1 in ((0.6, 4.6), (4.6, 0.6)):
            k.tube("stahl", [(x * R, y0, z * R), (math.cos(b) * R, y1, math.sin(b) * R)], 0.05, 5)
    out = []
    for i in range(26):
        a = -1.2 + i * 0.09
        y = i * 0.46
        r = max(R + 0.9, 0)
        out.append((math.cos(a) * (r + 0.5), y + 1.0, math.sin(a) * (r + 0.5)))
        k.box("stahl", (0.95, 0.05, 0.4), (math.cos(a) * r, y, math.sin(a) * r), (0, -math.degrees(a), 0), 0.0, seg=1)
    k.tube("warn", out, 0.03, 5, steps=1)
    k.lathe("stahl", [(1.6, 0), (1.6, 0.1), (0, 0.1)], (0, C + R - 0.05, 0), seg=20)
    k.ring("warn", 1.55, 0.03, (0, C + R + 0.95, 0), n=20)
    for i in range(8):
        a = TAU * i / 8
        k.tube("warn", [(math.cos(a) * 1.55, C + R, math.sin(a) * 1.55), (math.cos(a) * 1.55, C + R + 0.95, math.sin(a) * 1.55)], 0.024, 4)
    k.tube("rost", [(0, C - R + 0.2, 0), (0, 1.0, 0), (0.6, 0.6, 0), (4.0, 0.6, 0.4), (7.0, 0.5, 0.6)], 0.2, 10)
    k.ring("lack2", 0.3, 0.04, (3, 1.15, 0.3), n=14)


def hall(k):
    """Werkhalle 16 x 26 m, längs durchfahrbar, Blech teils abgerissen."""
    rnd = random.Random(14)
    W, L, H, G = 16.0, 26.0, 6.4, 2.4
    n = 5
    for i in range(n):
        z = -L / 2 + L * i / (n - 1)
        for s in (-1, 1):
            k.box("lack2", (0.4, H, 0.34), (s * W / 2, H / 2 - 0.2, z), bev=0.02, seg=1)
            k.box("beton", (1.0, 0.7, 1.0), (s * W / 2, 0.0, z), bev=0.05, seg=1)
            k.tube("lack2", [(s * W / 2, H - 0.2, z), (0, H + G, z)], 0.17, 4)
            k.tube("lack2", [(s * W / 4, H - 0.2, z), (s * W / 4, H + G / 2, z)], 0.07, 4)
            k.tube("lack2", [(s * W / 4, H - 0.2, z), (0, H + G, z)], 0.06, 4)
        k.tube("lack2", [(-W / 2, H - 0.2, z), (W / 2, H - 0.2, z)], 0.12, 4)
    for s in (-1, 1):
        for y in (1.6, 3.9, H - 0.2):
            k.box("stahl", (0.12, 0.2, L), (s * W / 2, y, 0), bev=0.0, seg=1)
        for i in range(n - 1):
            for j in range(3):
                z = -L / 2 + L * i / (n - 1) + 1.1 + j * 2.15
                if rnd.random() < 0.7:
                    low = 0.0 if rnd.random() < 0.6 else 2.4
                    wasteland.corrugated(k, rnd.choice(["lack", "lack", "rost", "stahl"]), 2.2, H - low, (s * (W / 2 + 0.24), low, z), (0, 90, 0), 5)
        run = math.hypot(W / 2, G)
        tilt = math.degrees(math.atan2(W / 2, G))
        for i in range(n - 1):
            for j in range(3):
                z = -L / 2 + L * i / (n - 1) + 1.1 + j * 2.15
                if rnd.random() < 0.74:
                    M = Matrix.Translation(k.V(s * W / 2, H + 0.1, z)) @ k.rot(0, 90 * s, 0) @ k.rot(-tilt, 0, 0)
                    n0 = len(k.parts)
                    wasteland.corrugated(k, rnd.choice(["lack", "rost", "rost", "stahl"]), 2.2, run, (0, 0, 0), (0, 0, 0), 5)
                    for ob in k.parts[n0:]:
                        ob.data.transform(M)
        for f in (0.3, 0.65, 0.97):
            k.tube("stahl", [(s * W / 2 * (1 - f), H + G * f, -L / 2), (s * W / 2 * (1 - f), H + G * f, L / 2)], 0.07, 4)
    # Kranbahn mit Katze
    k.box("warn", (W - 0.8, 0.5, 0.5), (0, H - 0.8, 3.0), bev=0.03)
    k.box("dunkel", (1.2, 0.7, 1.0), (2.0, H - 1.3, 3.0), bev=0.04)
    k.tube("seil", [(2.0, H - 1.6, 3.0), (2.0, 4.3, 3.0)], 0.03, 5)
    for z in (-9.0, 0.5, 9.0):
        k.lathe("licht", [(0.3, 0.0), (0.2, 0.06), (0, 0.08)], (0, H - 0.5, z), (180, 0, 0), 14)
        k.lathe("dunkel", [(0.1, 0.4), (0.34, 0.0), (0.4, -0.02)], (0, H - 0.5, z), seg=14)


def floodlight(k):
    """Flutlichtmast, 13 m, strahlt nach -z."""
    k.lathe("beton", [(0.9, -0.6), (0.85, 0.4), (0.3, 0.44)], (0, 0, 0), seg=16)
    k.tube("stahl", [(0, 0.3, 0), (0, 12.4, 0)], 0.17, 9)
    k.box("stahl", (3.4, 0.16, 0.16), (0, 12.4, -0.1), bev=0.02)
    k.box("stahl", (2.6, 0.14, 0.14), (0, 11.5, -0.1), bev=0.02)
    for x, y in ((-1.4, 12.75), (-0.5, 12.75), (0.5, 12.75), (1.4, 12.75), (-0.9, 11.85), (0.9, 11.85)):
        k.box("dunkel", (0.72, 0.6, 0.3), (x, y, -0.2), (-28, 0, 0), 0.03)
        k.box("licht", (0.6, 0.48, 0.05), (x, y - 0.07, -0.36), (-28, 0, 0), 0.01, seg=1)
    for i in range(22):
        k.tube("stahl", [(-0.2, 0.8 + i * 0.5, 0.24), (0.2, 0.8 + i * 0.5, 0.24)], 0.018, 4)
    for s in (-1, 1):
        k.tube("stahl", [(s * 0.2, 0.6, 0.24), (s * 0.2, 11.6, 0.24)], 0.022, 4)
    k.box("lack", (0.5, 0.8, 0.3), (0, 1.5, -0.3), bev=0.03)


def concrete_wall(k):
    """Mauerfeld 6 m breit, 4,4 m hoch, mit Stacheldraht."""
    rnd = random.Random(3)
    k.box("beton", (5.7, 4.6, 0.24), (0, 1.9, 0), bev=0.03)
    k.box("beton", (0.44, 5.2, 0.5), (-3.0, 2.0, 0), bev=0.04)
    for y in (0.8, 2.0, 3.2):
        k.box("beton", (5.4, 0.1, 0.32), (0, y, 0), bev=0.02, seg=1)
    k.tube("rost", [(-3, 4.5, 0), (-3, 5.0, -0.2), (-3, 5.3, -0.6)], 0.04, 5)
    for y, z in ((4.75, -0.08), (5.02, -0.22), (5.28, -0.58)):
        k.tube("rost", [(-3, y, z), (0, y - 0.12, z), (3, y, z)], 0.014, 4)
    for i in range(6):
        x = rnd.uniform(-2.6, 2.6)
        k.tube("rost", [(x, 4.0, -0.13), (x + 0.1, 4.4 + rnd.uniform(0, 0.4), -0.16), (x + rnd.uniform(-0.3, 0.3), 4.7, -0.3)], 0.016, 4)


def chimney(k):
    """Gemauerter Schornstein mit Warnringen, 31 m."""
    k.box("beton", (6.4, 1.8, 6.4), (0, 0.3, 0), bev=0.1)
    k.lathe("ziegel", [(2.5, 1.0), (2.3, 5.0), (1.9, 16.0), (1.6, 27.0), (1.75, 30.0), (1.75, 31.0), (1.35, 31.0), (1.3, 28.0)], (0, 0, 0), seg=26, smooth=50)
    for y, r, m in ((21.0, 1.78, "weiss"), (23.5, 1.71, "lack2"), (26.0, 1.65, "weiss")):
        k.lathe(m, [(r + 0.03, 0), (r - 0.03, 2.0)], (0, y, 0), seg=26)
    for y in (6, 11, 16, 20, 29):
        r = 2.3 - (y - 5) * 0.034
        k.ring("stahl", r + 0.02, 0.06, (0, y, 0), n=26)
    for i in range(58):
        y = 2.0 + i * 0.5
        r = 2.44 - (y - 1) * 0.034
        k.tube("stahl", [(-0.2, y, -r - 0.16), (0.2, y, -r - 0.16)], 0.018, 4)
    for a in (0.4, 2.5, 4.6):
        for y in (20.4, 30.6):
            k.cyl("rueck", 0.16, 0.26, (math.cos(a) * 1.95, y, math.sin(a) * 1.95), seg=10)


def furnace(k):
    """Ofenanlage 9 x 7 m mit zwei Abzügen, Brennern und Rohrschlangen."""
    for sx in (-1, 1):
        for sz in (-1, 0, 1):
            k.box("beton", (0.8, 2.4, 0.8), (sx * 3.8, 1.0, sz * 2.8), bev=0.05, seg=1)
    k.box("lack", (9.0, 6.0, 7.0), (0, 5.2, 0), bev=0.06)
    for x in range(5):
        k.box("stahl", (0.2, 6.1, 7.2), (-4.2 + x * 2.1, 5.2, 0), bev=0.02, seg=1)
    for y in (2.3, 5.2, 8.1):
        k.box("stahl", (9.3, 0.2, 7.3), (0, y, 0), bev=0.02, seg=1)
    for x in (-2.3, 2.3):
        k.box("lack2", (3.0, 1.6, 4.0), (x, 8.9, 0), bev=0.05, top=(0.5, 0.45))
        k.lathe("lack2", [(0.85, 0), (0.8, 8.5), (0.95, 8.6), (0.95, 9.0), (0.7, 9.0)], (x, 9.5, 0), seg=22)
        for y in (12, 15):
            k.ring("stahl", 0.86, 0.05, (x, y, 0), n=20)
    for x in range(4):
        for s in (-1, 1):
            k.cyl("dunkel", 0.34, 0.3, (-3.15 + x * 2.1, 3.4, s * 3.6), (90, 0, 0), 14)
            k.lathe("licht", [(0.2, 0.0), (0, 0.03)], (-3.15 + x * 2.1, 3.4, s * 3.76), (-90 * s, 0, 0), 10)
            k.tube("rost", [(-3.15 + x * 2.1, 3.1, s * 3.75), (-3.15 + x * 2.1, 2.4, s * 3.9), (-3.15 + x * 2.1, 1.9, s * 3.9)], 0.07, 6)
        k.tube("rost", [(-3.15 + x * 2.1, 8.3, -3.7), (-3.15 + x * 2.1, 6.6, -3.95), (-3.15 + x * 2.1, 4.6, -3.95)], 0.13, 8)
    for s in (-1, 1):
        k.tube("rost", [(-5.4, 1.9, s * 3.9), (5.4, 1.9, s * 3.9)], 0.16, 8)
    k.lathe("stahl", [(0, 0), (0.9, 0), (0.9, 0.08), (0, 0.08)], (5.0, 5.2, 0), seg=4)
    k.box("stahl", (1.2, 0.08, 7.4), (5.1, 5.2, 0), bev=0.0, seg=1)
    for z in (-3.6, -1.8, 0, 1.8, 3.6):
        k.tube("warn", [(5.65, 5.2, z), (5.65, 6.3, z)], 0.028, 4)
    k.tube("warn", [(5.65, 6.3, -3.6), (5.65, 6.3, 3.6)], 0.03, 5)


# ------------------------------------------------------------ Schrottplatz

def press(k):
    """Schrottpresse, längs (z) durchfahrbar: Bodenplatte, vier Säulen, Kopf mit Zylindern."""
    k.box("stahl", (8.6, 0.24, 7.0), (0, -0.02, 0), bev=0.05)
    for z in (-3.6, 3.6):
        k.box("warn", (6.4, 0.1, 0.6), (0, 0.06, z), (10 if z < 0 else -10, 0, 0), 0.02)
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.box("lack", (0.95, 9.0, 0.95), (sx * 3.8, 4.4, sz * 2.7), bev=0.06)
            k.box("stahl", (0.3, 7.6, 0.4), (sx * 3.2, 4.0, sz * 2.7), bev=0.02)
            k.box("beton", (1.7, 0.9, 1.7), (sx * 3.9, 0.1, sz * 2.7), bev=0.08)
        k.box("lack", (0.6, 1.0, 5.0), (sx * 3.8, 8.2, 0), bev=0.05)
        k.box("lack", (0.5, 0.5, 5.0), (sx * 3.9, 4.6, 0), bev=0.04)
        for i in range(6):
            k.box("warn" if i % 2 else "dunkel", (0.03, 0.5, 0.5), (sx * 4.29, 1.1 + i * 0.5, -2.7), bev=0.0, seg=1)
            k.box("warn" if i % 2 else "dunkel", (0.96, 0.5, 0.03), (sx * 3.8, 1.1 + i * 0.5, -3.19), bev=0.0, seg=1)
            k.box("warn" if i % 2 else "dunkel", (0.96, 0.5, 0.03), (sx * 3.8, 1.1 + i * 0.5, 3.19), bev=0.0, seg=1)
    k.box("lack", (8.8, 1.7, 6.6), (0, 9.4, 0), bev=0.1)
    k.box("lack2", (3.4, 1.2, 2.6), (0, 10.8, 0), bev=0.08)
    for x in (-2.0, 2.0):
        for z in (-1.4, 1.4):
            k.cyl("stahl", 0.55, 2.2, (x, 10.6, z), seg=20)
            k.cyl("dunkel", 0.62, 0.3, (x, 11.6, z), seg=20)
            k.tube("gummi", [(x, 11.4, z), (x * 0.7, 12.1, z * 0.6), (x * 0.4, 11.3, z * 0.2)], 0.07, 6)
    k.box("lack2", (1.4, 2.0, 1.8), (5.4, 1.2, 0.4), bev=0.06)
    k.box("glas", (0.05, 0.6, 1.2), (6.12, 1.6, 0.4), bev=0.0, seg=1)
    k.tube("rost", [(5.4, 2.2, 0.4), (5.2, 5.0, 0.8), (4.6, 8.6, 0.8)], 0.1, 7)
    for s in (-1, 1):
        for z in (-3.3, 3.3):
            k.lathe("rueck", [(0.2, 0), (0.17, 0.22), (0, 0.28)], (s * 3.8, 10.25, z * 0.9), seg=12)


def ram(k):
    """Pressplatte mit Kolbenstangen; Unterkante bei y = 0."""
    k.box("stahl", (6.2, 0.7, 5.6), (0, 0.42, 0), bev=0.06)
    for x in range(5):
        for z in range(4):
            k.box("rost", (0.7, 0.14, 0.7), (-2.4 + x * 1.2, 0.03, -2.0 + z * 1.33), bev=0.05, seg=1, top=(1.25, 1.25))
    k.box("lack2", (4.6, 0.6, 3.6), (0, 1.0, 0), bev=0.06)
    for x in (-2.0, 2.0):
        for z in (-1.4, 1.4):
            k.cyl("messing", 0.3, 8.6, (x, 5.4, z), seg=18)
    for i in range(8):
        k.box("warn" if i % 2 else "dunkel", (0.78, 0.3, 0.03), (-2.73 + i * 0.78, 0.5, -2.82), bev=0.0, seg=1)
        k.box("warn" if i % 2 else "dunkel", (0.78, 0.3, 0.03), (-2.73 + i * 0.78, 0.5, 2.82), bev=0.0, seg=1)


def crane(k):
    """Portalkran, Spannweite 34 m entlang x, 12 m hoch."""
    S, H = 17.0, 12.0
    for s in (-1, 1):
        for z in (-4.0, 4.0):
            k.tube("warn", [(s * S, 0.7, z), (s * (S - 0.4), H, z * 0.36)], 0.3, 4)
            k.box("dunkel", (0.7, 0.9, 2.2), (s * S, 0.5, z), bev=0.06)
            for q in (-0.6, 0.6):
                k.cyl("stahl", 0.36, 0.3, (s * S, 0.36, z + q), (0, 0, 90), 16)
        k.box("warn", (0.5, 0.5, 8.0), (s * S, 1.2, 0), bev=0.04)
        k.tube("warn", [(s * S, 1.4, -3.8), (s * (S - 0.2), 6.4, 2.6)], 0.09, 4)
        k.tube("warn", [(s * S, 1.4, 3.8), (s * (S - 0.2), 6.4, -2.6)], 0.09, 4)
    n = 17
    for z in (-1.2, 1.2):
        for y in (H, H + 1.9):
            k.box("warn", (S * 2 + 1.4, 0.24, 0.24), (0, y, z), bev=0.02, seg=1)
        for i in range(n):
            x0, x1 = -S + 2 * S * i / n, -S + 2 * S * (i + 1) / n
            k.tube("warn", [(x0, H if i % 2 else H + 1.9, z), (x1, H + 1.9 if i % 2 else H, z)], 0.07, 4)
    for i in range(n + 1):
        x = -S + 2 * S * i / n
        k.box("warn", (0.12, 0.12, 2.4), (x, H, 0), bev=0.0, seg=1)
        k.box("warn", (0.12, 0.12, 2.4), (x, H + 1.9, 0), bev=0.0, seg=1)
    k.box("lack2", (2.4, 2.3, 2.2), (-S + 3.4, H - 1.5, 0), bev=0.08)
    k.box("glas", (2.42, 0.9, 1.9), (-S + 3.45, H - 1.2, 0), bev=0.02)
    for x in (-S, S):
        k.lathe("rueck", [(0.18, 0), (0.15, 0.2), (0, 0.26)], (x, H + 2.0, 0), seg=10)


def magnet(k):
    """Laufkatze mit Hebemagnet: Aufhängung bei y = 0, Magnet 5 m tiefer."""
    k.box("dunkel", (2.2, 0.8, 2.6), (0, 0.4, 0), bev=0.06)
    k.cyl("stahl", 0.4, 1.8, (0, 0.6, 0), (90, 0, 0), 16)
    for x in (-0.35, 0.35):
        k.tube("seil", [(x, 0.2, 0), (x * 0.5, -3.9, 0)], 0.045, 5)
    k.box("warn", (0.7, 0.6, 0.4), (0, -4.0, 0), bev=0.05)
    for i in range(3):
        a = TAU * i / 3
        k.tube("dunkel", [(0, -4.2, 0), (math.cos(a) * 1.0, -4.9, math.sin(a) * 1.0)], 0.05, 5)
    k.lathe("stahl", [(0, 0.35), (0.9, 0.35), (1.35, 0.2), (1.4, 0.0), (1.4, -0.3), (1.2, -0.36), (0, -0.3)], (0, -5.1, 0), seg=28)
    k.lathe("warn", [(1.42, -0.08), (1.42, 0.08)], (0, -5.15, 0), seg=28)


def conveyor(k):
    """Förderband als Sprungrampe: 5 m breit, steigt auf 15 m Länge von 0 auf 4,2 m (nach -z)."""
    L, W, UP = 15.0, 5.0, 4.2
    tilt = math.degrees(math.atan2(UP, L))
    run = math.hypot(L, UP)
    n0 = len(k.parts)
    k.box("gummi", (W - 0.7, 0.1, run), (0, 0, 0), bev=0.01, seg=1)
    for i in range(24):
        k.box("gummi", (W - 0.8, 0.05, 0.09), (0, 0.06, -run / 2 + 0.4 + i * run / 24.6), bev=0.01, seg=1)
    for s in (-1, 1):
        k.box("warn", (0.34, 0.5, run), (s * (W / 2 - 0.17), -0.1, 0), bev=0.03)
        for i in range(12):
            k.cyl("stahl", 0.12, 0.2, (s * (W / 2 + 0.02), -0.06, -run / 2 + 0.7 + i * 1.28), (0, 0, 90), 10)
    k.box("stahl", (W - 0.6, 0.16, run - 0.4), (0, -0.28, 0), bev=0.02, seg=1)
    for z in (-run / 2, run / 2):
        k.cyl("stahl", 0.3, W - 0.7, (0, -0.22, z), (0, 0, 90), 18)
    wasteland.move(k, n0, (0, UP / 2, 0), (tilt, 0, 0))
    for s in (-1, 1):
        for z, y in ((-6.6, 3.6), (-2.6, 2.5)):
            k.tube("rost", [(s * 2.3, y, z), (s * 2.6, -0.6, z)], 0.15, 6)
        k.tube("rost", [(s * 2.3, 3.5, -6.6), (s * 2.5, 0, -2.6)], 0.07, 5)
        k.tube("rost", [(-2.3 * s, 3.4, -6.6), (2.5 * s, 0.2, -6.6)], 0.07, 5)
    k.box("lack2", (1.0, 0.8, 1.2), (3.0, 0.5, 3.2), bev=0.05)


def fence(k):
    """Blechzaun, 6 m breit, gut 4 m hoch, aus Resten zusammengenagelt."""
    rnd = random.Random(41)
    for i in range(5):
        wasteland.corrugated(k, rnd.choice(["rost", "lack", "stahl", "lack2", "rost"]), 1.3, rnd.uniform(3.5, 4.6), (-2.45 + i * 1.22, -0.3, rnd.uniform(-0.03, 0.03)), (0, 0, rnd.uniform(-2, 2)), 4)
    for y in (0.9, 3.0):
        k.box("holz", (6.1, 0.16, 0.1), (0, y, 0.12), (0, 0, rnd.uniform(-1, 1)), 0.0, seg=1)
    k.box("rost", (0.22, 5.0, 0.22), (-3.0, 2.0, 0.2), bev=0.0, seg=1)
    k.tube("rost", [(-3.0, 1.0, 0.3), (-3.0, 0.0, 2.2)], 0.07, 4)
    k.box("stahl", (1.7, 1.1, 0.05), (1.2, 1.5, -0.08), (0, 0, 6), 0.0, seg=1)


def cube(k):
    """Zum Würfel gepresstes Auto."""
    rnd = random.Random(19)
    for i in range(5):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=4, use_grid_fill=True)
        for v in bm.verts:
            v.co = Vector((v.co.x * rnd.choice([1.9]), v.co.y * 1.9, v.co.z * 0.42 + 0.2 + i * 0.27))
            n = noise.noise_vector(v.co * 1.7 + Vector((i * 9, 0, 0))) * 0.16 + noise.noise_vector(v.co * 5 + Vector((0, i * 9, 0))) * 0.07
            v.co += Vector((n.x, n.y, n.z * 0.8))
        k.add(bm, ["lack", "rost", "lack2", "lack", "stahl"][i], 24)
    for i in range(14):
        a = rnd.uniform(0, TAU)
        x, z = math.cos(a) * 1.0, math.sin(a) * 1.0
        k.tube(rnd.choice(["rost", "stahl", "dunkel"]), [(x * 0.8, rnd.uniform(0.2, 1.3), z * 0.8), (x * 1.05, rnd.uniform(0.2, 1.4), z * 1.05), (x * 1.2 + rnd.uniform(-0.3, 0.3), rnd.uniform(0.2, 1.6), z * 1.2)], 0.03, 5)
    k.lathe("gummi", [(0.24, -0.1), (0.34, -0.12), (0.38, 0), (0.34, 0.12), (0.24, 0.1)], (0.85, 0.7, -0.7), (90, 30, 0), 18)


def bus(k):
    """Ausgebrannter Bus, 11 x 2,5 x 3 m, entlang z; Boden bei y = 0."""
    L, W, H = 11.0, 2.5, 3.0
    wins = [(-L / 2 + 0.7 + i * 1.62, -L / 2 + 2.0 + i * 1.62, 1.25, 2.15) for i in range(6)]
    n0 = len(k.parts)
    for s in (-1, 1):
        door = [(4.0, 5.0, 0.0, 2.15)] if s > 0 else []
        wall(k, "lack", L, 2.5, (s * W / 2, 0.4, 0), 90, [w for w in wins if not (s > 0 and w[1] > 3.9)] + door, None, 0.09)
        k.tube("lack", [(s * W / 2, 2.85, -L / 2), (s * W / 2, 2.85, L / 2)], 0.12, 7)
        k.box("lack2", (0.05, 0.3, L), (s * (W / 2 + 0.04), 1.05, 0), bev=0.0, seg=1)
        for z in (-3.5, 3.1):
            k.lathe("dunkel", [(0.62, 0), (0.6, 0.06), (0, 0.02)], (s * (W / 2 + 0.01), 0.5, z), (0, 0, -90 * s), 20)
            k.lathe("felge", [(0.42, 0), (0.3, 0.06), (0.1, 0.02), (0, 0.04)], (s * (W / 2 + 0.05), 0.36, z), (0, 0, -90 * s), 18)
    wall(k, "lack", W, 2.5, (0, 0.4, -L / 2), 0, [(-1.05, 1.05, 0.95, 2.1)], None, 0.09)
    wall(k, "lack", W, 2.5, (0, 0.4, L / 2), 0, [(-0.8, 0.8, 1.2, 2.0)], None, 0.09)
    k.loft("lack", [[(-W / 2 + 0.05, 2.88, z), (-0.8, 3.02, z), (0, 3.06, z), (0.8, 3.02, z), (W / 2 - 0.05, 2.88, z)] for z in (-L / 2, -2, 1.5, L / 2)], 0.04)
    k.box("dunkel", (W - 0.1, 0.16, L - 0.1), (0, 0.5, 0), bev=0.0, seg=1)
    for i in range(8):
        for s in (-1, 1):
            if (i * 3 + s) % 5 == 0:
                continue
            k.box("rost", (0.9, 0.12, 0.45), (s * 0.7, 0.95, -4.2 + i * 1.1), bev=0.02, seg=1)
            k.box("rost", (0.9, 0.65, 0.1), (s * 0.7, 1.3, -4.0 + i * 1.1), (8, 0, 0), 0.02, seg=1)
    for s in (-1, 1):
        k.lathe("dunkel", [(0.17, 0), (0.14, 0.05), (0, -0.04)], (s * 0.9, 0.85, -L / 2 - 0.05), (-90, 0, 0), 14)
    k.box("stahl", (W, 0.28, 0.16), (0, 0.45, -L / 2 - 0.1), (0, 0, 3), 0.04)
    off = Vector((3, 1, 7))
    for ob in k.parts[n0:]:
        for v in ob.data.vertices:
            v.co += noise.noise_vector(v.co * 0.5 + off) * 0.12


ALL = {
    "haus0": house0, "haus1": house1, "haus2": house2, "tankstelle": fuel, "kirche": church, "strommast": pole, "truemmer": rubble,
    "kugeltank": sphere_tank, "halle": hall, "flutlicht": floodlight, "mauer": concrete_wall, "schornstein": chimney, "ofen": furnace,
    "presse": press, "pressplatte": ram, "kran": crane, "magnet": magnet, "foerderband": conveyor, "zaun": fence, "wuerfel": cube, "bus": bus, "fabrik": factory,
}
