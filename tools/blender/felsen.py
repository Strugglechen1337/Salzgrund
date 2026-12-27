"""Rote Schlucht: Tafelberge, Felsbögen, Kakteen und Büsche. Modelle mit _k sind die grobe Fassung für die Kollision."""
import bmesh
import math
import random
from mathutils import Vector, noise

TAU = math.tau


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def roll(x):
    return (math.sin(x * 127.1 + 3.7) * 43758.5453) % 1.0


def bench(y, q, seed):
    """Harte Bänke stehen vor, weiche treten zurück: Versatz in Metern."""
    s = y / 1.9 + noise.noise(q * 0.09 + Vector((seed, 0, 0))) * 2.2
    f = s % 1.0
    hard = roll(math.floor(s) + seed)
    return (hard - 0.5) * 1.5 + smooth(0.0, 0.3, f) * 0.45 - smooth(0.82, 1.0, f) * 0.45


def mesa(seed, rad, tall, fine=True, squeeze=0.8, skirt=0.5):
    """Tafelberg: Schutthang unten, senkrechte Wand mit Klüften, ebene Kappe."""
    n, rows = (120, 46) if fine else (30, 9)

    def at(a, y):
        d = Vector((math.cos(a), math.sin(a), 0))
        o = Vector((seed * 3.7, seed * 1.9, seed))
        r = rad * (1 + 0.26 * noise.noise(d * 1.2 + o) + 0.13 * noise.noise(d * 3.1 + o))
        crack = 1 - abs(noise.noise(d * 3.4 + o * 1.3)) * 5
        t = y / tall
        r -= rad * 0.17 * smooth(0.3, 1.0, crack) * (0.3 + 0.7 * smooth(0.05, 0.4, t))
        low = max(0.0, 1 - max(0.0, y) / (tall * 0.34))
        r += rad * skirt * low ** 1.35
        r -= rad * 0.13 * max(0.0, t)
        p = Vector((d.x * r, d.y * r * squeeze, y))
        wall = smooth(0.10, 0.34, t)
        r2 = bench(y, p, seed) * wall
        if not fine:
            r2 += 0.35
        else:
            r2 += noise.fractal(p * 0.33 + o, 0.8, 2.1, 5) * 0.8 * (0.6 + 0.4 * wall) + (0.5 - abs(noise.noise(p * 0.9 + o))) * 0.5 * wall
        return Vector((p.x + d.x * r2, p.y + d.y * r2, y))

    def build(k):
        bm = bmesh.new()
        rings = []
        for j in range(rows + 1):
            y = -2.5 + (tall + 2.5) * j / rows
            rings.append([bm.verts.new(at(TAU * i / n, y)) for i in range(n)])
        # Kappe: gerundete Kante, dann nach innen leicht ansteigend
        for s, up in ((0.955, 0.42), (0.84, 0.75), (0.55, 1.05), (0.25, 1.2)):
            ring = []
            for i in range(n):
                p = at(TAU * i / n, tall)
                q = Vector((p.x * s, p.y * s, tall + up))
                if fine:
                    q.z += noise.fractal(q * 0.3, 0.9, 2.0, 3) * 0.6
                ring.append(bm.verts.new(q))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
        bm.faces.new(rings[-1])
        k.add(bm, "stein", 38)
    return build


def arch(seed, span, tall, thick, fine=True):
    """Natürlicher Bogen in der x-Ebene, darunter fährt man in z-Richtung durch."""
    n, m = (72, 34) if fine else (16, 8)

    def build(k):
        bm = bmesh.new()
        rings = []
        o = Vector((seed * 5.1, seed, seed * 2.3))
        for i in range(n + 1):
            t = i / n
            a = math.pi * t
            # Beine steil, Scheitel flach
            x = -math.copysign(abs(math.cos(a)) ** 0.72, math.cos(a)) * span * 0.5
            y = -2.5 + (tall + 2.5) * math.sin(a) ** 0.62
            foot = 1 - math.sin(a)
            w = thick * (0.72 + 0.95 * foot ** 1.6 + 0.12 * math.sin(seed + t * 9))
            d = thick * (0.8 + 0.9 * foot ** 1.5 + 0.14 * math.sin(seed * 2 + t * 7))
            t2 = min(1.0, max(0.0, t + 0.01))
            t1 = max(0.0, t - 0.01)

            def mid(u):
                b = math.pi * u
                return Vector((-math.copysign(abs(math.cos(b)) ** 0.72, math.cos(b)) * span * 0.5, 0, -2.5 + (tall + 2.5) * max(0.0, math.sin(b)) ** 0.62))
            tan = (mid(t2) - mid(t1)).normalized()
            side = Vector((0, 1, 0))
            up = side.cross(tan).normalized()
            c = Vector((x, 0.8 * math.sin(t * 5 + seed), y))
            ring = []
            for j in range(m):
                b = TAU * j / m
                u = Vector((math.copysign(abs(math.cos(b)) ** 0.75, math.cos(b)), math.copysign(abs(math.sin(b)) ** 0.75, math.sin(b)), 0))
                p = c + side * u.x * d * 0.5 + up * u.y * w * 0.5
                out = (p - c).normalized()
                flat = 1 - abs(out.z)
                r = bench(p.z, p, seed) * 0.75 * flat
                if not fine:
                    r += 0.3
                else:
                    r += noise.fractal(p * 0.36 + o, 0.8, 2.1, 5) * 0.75 + (0.5 - abs(noise.noise(p * 0.8 + o))) * 0.6
                ring.append(bm.verts.new(p + out * r))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(m):
                bm.faces.new((a[i], a[(i + 1) % m], b[(i + 1) % m], b[i]))
        k.add(bm, "stein", 38)
    return build


def limb(k, pts, rad, ribs=11):
    """Gerippter Kaktusarm entlang der Punkte (Blender-Achsen), oben rund."""
    bm = bmesh.new()
    path = []
    for i in range(len(pts) - 1):
        for q in range(5):
            path.append(pts[i].lerp(pts[i + 1], q / 5))
    path.append(pts[-1])
    # Ecken ausrunden
    for _ in range(3):
        path = [path[0]] + [(path[i - 1] + path[i] * 2 + path[i + 1]) / 4 for i in range(1, len(path) - 1)] + [path[-1]]
    L = sum((b - a).length for a, b in zip(path, path[1:]))
    x = Vector((1, 0, 0))
    rings = []
    done = 0.0
    n = ribs * 2
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        x = (x - t * x.dot(t)).normalized()
        y = t.cross(x)
        if i:
            done += (p - path[i - 1]).length
        r = rad * (0.86 + 0.14 * math.sin(done * 1.7 + rad * 20)) * (0.8 + 0.2 * smooth(0, 0.5, done))
        r *= math.sqrt(max(0.0, 1 - max(0.0, 1 - (L - done) / (rad * 1.3)) ** 2)) * 0.98 + 0.02
        rings.append([bm.verts.new(p + (x * math.cos(TAU * j / n) + y * math.sin(TAU * j / n)) * r * (1.0 if j % 2 else 0.80)) for j in range(n)])
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
    bm.faces.new(rings[-1])
    k.add(bm, "holz", 25)


def cactus(seed):
    def build(k):
        rnd = random.Random(seed)
        tall = rnd.uniform(4.6, 5.6)
        limb(k, [Vector((0, 0, -0.4)), Vector((0.05, 0.02, tall * 0.5)), Vector((0.02, 0.1, tall))], 0.31)
        for i in range((2, 3)[seed % 2]):
            a = TAU * i / (2 + seed % 2) + rnd.uniform(-0.5, 0.5)
            y = tall * rnd.uniform(0.34, 0.56)
            d = Vector((math.cos(a), math.sin(a), 0))
            out = rnd.uniform(0.75, 1.0)
            up = rnd.uniform(1.1, 2.1)
            limb(k, [Vector((0, 0, y)), d * out + Vector((0, 0, y + 0.08)), d * (out + 0.08) + Vector((0, 0, y + up))], 0.2, 9)
    return build


def bush(k):
    """Trockener Busch: viele dünne Zweige, am Ende jeweils ein paar schmale Blätter."""
    rnd = random.Random(4)
    for i in range(52):
        a = rnd.uniform(0, TAU)
        lean = rnd.uniform(0.1, 1.35)
        L = rnd.uniform(0.45, 0.95)
        for twig in range(3):
            a2 = a + (twig - 1) * 0.32
            c, s = math.cos(a2), math.sin(a2)
            w0 = 0.012
            rows = []
            for t in (0.0 if twig == 1 else 0.45, 0.7, 1.0):
                mix = a + (a2 - a) * smooth(0.4, 1.0, t)
                d = 0.03 + L * math.sin(lean) * t
                w = w0 * (1.6 if t == 0.7 else 0.5)
                cc, ss = math.cos(mix), math.sin(mix)
                rows.append([(cc * d - ss * w * q, L * math.cos(lean) * t * (1.2 - 0.2 * t) + 0.02, ss * d + cc * w * q) for q in (-1, 1)])
            k.loft("gras", rows, 0, 80)


ALL = {"kaktus0": cactus(2), "kaktus1": cactus(5), "busch": bush}
for i, m in enumerate(((3, 11.0, 17.0, 0.82, 0.5), (8, 8.0, 21.0, 0.95, 0.55), (13, 15.0, 13.0, 0.7, 0.4))):
    ALL["tafel%d" % i] = mesa(m[0], m[1], m[2], True, m[3], m[4])
    ALL["tafel%d_k" % i] = mesa(m[0], m[1], m[2], False, m[3], m[4])
for i, b in enumerate(((4, 21.0, 11.5, 4.6), (9, 27.0, 13.5, 5.6))):
    ALL["bogen%d" % i] = arch(*b)
    ALL["bogen%d_k" % i] = arch(*b, False)
